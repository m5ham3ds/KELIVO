import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../../database/extension_entity_store.dart';
import '../../models/agent_handoff.dart';
import '../workspace/workspace_paths.dart';
import '../workspace/workspace_runtime.dart';

/// Persists immutable, conversation-scoped snapshots of files explicitly
/// published by a delegated Agent. The handoff transcript stores references
/// only; file bytes remain outside all PRoot-mounted directories.
final class AgentHandoffArtifactLedger {
  AgentHandoffArtifactLedger({
    required ExtensionEntityStore store,
    required WorkspacePaths paths,
    required Directory artifactRoot,
    required String conversationId,
  }) : _store = store,
       _paths = paths,
       _artifactRoot = artifactRoot,
       _conversationId = conversationId;

  static const int maxArtifactsPerHandoff = 32;
  static const int maxArtifactBytes = 16 * 1024 * 1024;
  static const int maxTotalArtifactBytes = 64 * 1024 * 1024;
  static const int schemaVersion = 1;

  static const String storageKind =
      ExtensionEntityStore.kindAgentHandoffArtifactLedger;

  final ExtensionEntityStore _store;
  final WorkspacePaths _paths;
  final Directory _artifactRoot;
  final String _conversationId;

  Future<AgentHandoffArtifactReference> register({
    required String handoffId,
    required String path,
    required String name,
  }) async {
    _validateOwner(handoffId);
    _validateName(name);
    if (!_paths.sandboxed) {
      throw const FormatException('agent_artifact_workspace_required');
    }

    final lexical = _paths.resolve(path, cwd: _paths.modelRoot);
    if (lexical.zone != WorkspaceZone.workspace) {
      throw const FormatException('agent_artifact_path_outside_workspace');
    }
    final workspaceRoot = p.normalize(
      await Directory(_paths.workspaceHostRoot).resolveSymbolicLinks(),
    );
    final lexicalPath = p.normalize(lexical.hostPath);
    if (!p.isWithin(workspaceRoot, lexicalPath)) {
      throw const FormatException('agent_artifact_path_outside_workspace');
    }
    final sourceRelative = p.relative(lexicalPath, from: workspaceRoot);
    final source = await _resolveRegularFileWithoutLinks(
      workspaceRoot,
      sourceRelative,
    );
    final resolved = await _paths.resolveReal(
      path,
      cwd: _paths.modelRoot,
    );
    if (resolved.zone != WorkspaceZone.workspace ||
        p.normalize(resolved.hostPath) != p.normalize(source.path)) {
      throw const FormatException('agent_artifact_path_changed');
    }

    final sourceStatBefore = await source.stat();
    if (sourceStatBefore.type != FileSystemEntityType.file ||
        sourceStatBefore.size < 1 ||
        sourceStatBefore.size > maxArtifactBytes) {
      throw const FormatException('agent_artifact_file_size_invalid');
    }
    final sourceHash = await _sha256File(source);
    final sourceDigest = 'sha256:' + sourceHash;
    final sourceStatAfter = await source.stat();
    if (sourceStatAfter.size != sourceStatBefore.size ||
        sourceStatAfter.modified != sourceStatBefore.modified) {
      throw const FormatException('agent_artifact_source_changed');
    }

    final existing = await _store.listByKind(storageKind);
    var handoffCount = 0;
    var totalBytes = 0;
    for (final row in existing) {
      final payload = row.payload;
      if (payload['conversation_id'] != _conversationId ||
          payload['handoff_id'] != handoffId) {
        continue;
      }
      handoffCount++;
      final size = payload['size_bytes'];
      if (size is int && size > 0) totalBytes += size;
    }
    if (handoffCount >= maxArtifactsPerHandoff) {
      throw const FormatException('agent_artifact_count_limit');
    }
    if (totalBytes + sourceStatBefore.size > maxTotalArtifactBytes) {
      throw const FormatException('agent_artifact_total_size_limit');
    }

    final id = const Uuid().v4();
    final conversationDirectoryKey =
        sha256.convert(utf8.encode(_conversationId)).toString();
    final handoffDirectoryKey =
        sha256.convert(utf8.encode(handoffId)).toString();
    final artifactRoot = await _ensureArtifactRoot();
    final snapshotDirectoryRelative = p.join(
      conversationDirectoryKey,
      handoffDirectoryKey,
    );
    await _createDirectoryTreeWithoutLinks(
      artifactRoot,
      snapshotDirectoryRelative,
    );

    final snapshotName = '$id-$name';
    final snapshotRelative = p.posix.join(
      snapshotDirectoryRelative.replaceAll(r'\', '/'),
      snapshotName,
    );
    final snapshotPath = p.join(artifactRoot, snapshotRelative);
    final snapshot = File(snapshotPath);
    try {
      await source.copy(snapshot.path);
      final stored = await _resolveRegularFileWithoutLinks(
        artifactRoot,
        snapshotRelative,
      );
      final storedDigest = await _sha256File(stored);
      if (await stored.length() != sourceStatBefore.size ||
          storedDigest != sourceHash) {
        throw const FormatException('agent_artifact_snapshot_verification_failed');
      }
      final sourceStatFinal = await source.stat();
      if (sourceStatFinal.size != sourceStatBefore.size ||
          sourceStatFinal.modified != sourceStatBefore.modified) {
        throw const FormatException('agent_artifact_source_changed');
      }

      final mimeType = _mimeTypeFor(name);
      final payload = <String, dynamic>{
        'schema_version': schemaVersion,
        'conversation_id': _conversationId,
        'handoff_id': handoffId,
        'name': name,
        'size_bytes': sourceStatBefore.size,
        'sha256': sourceDigest,
        'mime_type': mimeType,
        'source_relative_path': sourceRelative.replaceAll(r'\', '/'),
        'snapshot_relative_path': snapshotRelative.replaceAll(r'\', '/'),
        'created_at_utc': DateTime.now().toUtc().toIso8601String(),
      };
      await _store.upsert(
        storageKind,
        id,
        payload,
        ownerId: _conversationId,
      );
      final reference = AgentHandoffArtifactReference(
        id: id,
        name: name,
        sizeBytes: sourceStatBefore.size,
        sha256: sourceDigest,
        mimeType: mimeType,
      );
      reference.validate();
      return reference;
    } on Object {
      try {
        if (await snapshot.exists()) await snapshot.delete();
      } on Object {
        // A failed registration must not replace the original error.
      }
      rethrow;
    }
  }

  /// Resolves a reference only for its owning conversation and handoff, then
  /// re-hashes the immutable snapshot before exposing the file to a consumer.
  Future<File> resolve({
    required String handoffId,
    required AgentHandoffArtifactReference reference,
  }) async {
    _validateOwner(handoffId);
    reference.validate();
    final row = await _store.get(storageKind, reference.id);
    if (row == null ||
        row.ownerId != _conversationId ||
        row.payload['schema_version'] != schemaVersion ||
        row.payload['conversation_id'] != _conversationId ||
        row.payload['handoff_id'] != handoffId ||
        row.payload['name'] != reference.name ||
        row.payload['size_bytes'] != reference.sizeBytes ||
        row.payload['sha256'] != reference.sha256 ||
        row.payload['mime_type'] != reference.mimeType) {
      throw const FormatException('agent_artifact_reference_not_found');
    }
    final relative = row.payload['snapshot_relative_path'];
    if (relative is! String) {
      throw const FormatException('agent_artifact_record_invalid');
    }
    final artifactRoot = await _ensureArtifactRoot();
    final file = await _resolveRegularFileWithoutLinks(artifactRoot, relative);
    final fileHash = await _sha256File(file);
    if (await file.length() != reference.sizeBytes ||
        'sha256:' + fileHash != reference.sha256) {
      throw const FormatException('agent_artifact_integrity_mismatch');
    }
    return file;
  }

  Future<List<AgentHandoffArtifactReference>> listForHandoff({
    required String handoffId,
  }) async {
    _validateOwner(handoffId);
    final rows = await _store.listByKind(storageKind);
    final references = <AgentHandoffArtifactReference>[];
    for (final row in rows) {
      final payload = row.payload;
      if (payload['conversation_id'] != _conversationId ||
          payload['handoff_id'] != handoffId) {
        continue;
      }
      final size = payload['size_bytes'];
      final digest = payload['sha256'];
      final name = payload['name'];
      final mimeType = payload['mime_type'];
      if (size is! int ||
          digest is! String ||
          name is! String ||
          (mimeType != null && mimeType is! String)) {
        throw const FormatException('agent_artifact_record_invalid');
      }
      final reference = AgentHandoffArtifactReference(
        id: row.id,
        name: name,
        sizeBytes: size,
        sha256: digest,
        mimeType: mimeType as String?,
      );
      await resolve(handoffId: handoffId, reference: reference);
      references.add(reference);
    }
    references.sort((left, right) => left.name.compareTo(right.name));
    return List<AgentHandoffArtifactReference>.unmodifiable(references);
  }

  /// Removes ledger rows and their private snapshots for a failed handoff.
  /// It never deletes files from the user's workspace.
  Future<void> discardHandoff({required String handoffId}) async {
    _validateOwner(handoffId);
    final rows = await _store.listByKind(storageKind);
    final artifactRoot = await _ensureArtifactRoot();
    for (final row in rows) {
      if (row.payload['conversation_id'] != _conversationId ||
          row.payload['handoff_id'] != handoffId) {
        continue;
      }
      final relative = row.payload['snapshot_relative_path'];
      if (relative is String) {
        try {
          final file = await _resolveRegularFileWithoutLinks(
            artifactRoot,
            relative,
          );
          await file.delete();
        } on Object {
          // Continue removing the metadata row; no external path is followed.
        }
      }
      await _store.delete(storageKind, row.id);
    }
  }

  void _validateOwner(String handoffId) {
    if (_conversationId.trim().isEmpty ||
        _conversationId.length > 160 ||
        _conversationId.codeUnits.any(
          (unit) => unit < 0x20 || unit == 0x7f,
        ) ||
        handoffId.trim().isEmpty ||
        handoffId.length > 160 ||
        handoffId.codeUnits.any(
          (unit) => unit < 0x20 || unit == 0x7f,
        )) {
      throw const FormatException('agent_artifact_owner_invalid');
    }
  }

  static void _validateName(String name) {
    if (name.trim().isEmpty ||
        name.length > 120 ||
        name == '.' ||
        name == '..' ||
        name.contains('/') ||
        name.contains(r'\') ||
        name.codeUnits.any(
          (unit) => unit < 0x20 || unit == 0x7f,
        )) {
      throw const FormatException('agent_artifact_name_invalid');
    }
  }

  static Future<File> _resolveRegularFileWithoutLinks(
    String root,
    String relative,
  ) async {
    if (relative.isEmpty ||
        p.isAbsolute(relative) ||
        relative == '.' ||
        relative.split(RegExp(r'[/\\]')).any(
          (segment) => segment.isEmpty || segment == '.' || segment == '..',
        )) {
      throw const FormatException('agent_artifact_path_invalid');
    }
    final segments = p.split(relative);
    var current = p.normalize(root);
    for (var index = 0; index < segments.length; index++) {
      current = p.join(current, segments[index]);
      final type = await FileSystemEntity.type(
        current,
        followLinks: false,
      );
      if (type == FileSystemEntityType.link) {
        throw const FormatException('agent_artifact_symlink_rejected');
      }
      final isLast = index == segments.length - 1;
      if (isLast && type != FileSystemEntityType.file) {
        throw const FormatException('agent_artifact_file_missing');
      }
      if (!isLast && type != FileSystemEntityType.directory) {
        throw const FormatException('agent_artifact_directory_invalid');
      }
    }
    final file = File(current);
    final canonical = p.normalize(await file.resolveSymbolicLinks());
    if (!p.isWithin(root, canonical)) {
      throw const FormatException('agent_artifact_path_escape');
    }
    return File(canonical);
  }

  Future<String> _ensureArtifactRoot() async {
    await _artifactRoot.create(recursive: true);
    final canonical = p.normalize(
      await _artifactRoot.resolveSymbolicLinks(),
    );
    if (canonical.isEmpty) {
      throw const FormatException('agent_artifact_root_invalid');
    }
    return canonical;
  }

  static Future<void> _createDirectoryTreeWithoutLinks(
    String root,
    String relative,
  ) async {
    if (relative.isEmpty ||
        p.isAbsolute(relative) ||
        relative.split(RegExp(r'[/\\]')).any(
          (segment) => segment.isEmpty || segment == '.' || segment == '..',
        )) {
      throw const FormatException('agent_artifact_directory_invalid');
    }
    final canonicalRoot = p.normalize(
      await Directory(root).resolveSymbolicLinks(),
    );
    var current = canonicalRoot;
    for (final segment in p.split(relative)) {
      current = p.join(current, segment);
      var type = await FileSystemEntity.type(
        current,
        followLinks: false,
      );
      if (type == FileSystemEntityType.link) {
        throw const FormatException('agent_artifact_symlink_rejected');
      }
      if (type == FileSystemEntityType.notFound) {
        await Directory(current).create();
        type = await FileSystemEntity.type(
          current,
          followLinks: false,
        );
      }
      if (type != FileSystemEntityType.directory) {
        throw const FormatException('agent_artifact_directory_invalid');
      }
      final canonical = p.normalize(
        await Directory(current).resolveSymbolicLinks(),
      );
      if (!p.isWithin(canonicalRoot, canonical)) {
        throw const FormatException('agent_artifact_path_escape');
      }
      current = canonical;
    }
  }

  static Future<String> _sha256File(File file) async {
    final digest = await sha256.bind(file.openRead()).first;
    return digest.toString();
  }

  static String _mimeTypeFor(String name) {
    final extension = p.extension(name).toLowerCase();
    return switch (extension) {
      '.txt' => 'text/plain',
      '.md' => 'text/markdown',
      '.json' => 'application/json',
      '.csv' => 'text/csv',
      '.html' => 'text/html',
      '.xml' => 'application/xml',
      '.pdf' => 'application/pdf',
      '.png' => 'image/png',
      '.jpg' || '.jpeg' => 'image/jpeg',
      '.webp' => 'image/webp',
      '.gif' => 'image/gif',
      '.mp3' => 'audio/mpeg',
      '.wav' => 'audio/wav',
      '.mp4' => 'video/mp4',
      '.zip' => 'application/zip',
      _ => 'application/octet-stream',
    };
  }
}
