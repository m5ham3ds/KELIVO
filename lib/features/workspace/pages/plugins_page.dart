import 'dart:io';

import 'package:Kelivo/core/models/extension_record.dart';
import 'package:Kelivo/core/models/plugin_component.dart';
import 'package:Kelivo/core/services/extensions/extension_registry_repository.dart';
import 'package:Kelivo/core/services/extensions/plugin_manifest_service.dart';
import 'package:Kelivo/core/services/extensions/plugin_hook_approval_repository.dart';
import 'package:Kelivo/core/services/extensions/plugin_hook_manifest_adapter.dart';
import 'package:Kelivo/core/services/extensions/plugin_hook_registry.dart';
import 'package:Kelivo/shared/utils/file_picker_compat.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

/// Read-only inventory and lifecycle controls for installed Plugin bundles.
/// Components are displayed as descriptors only; this page has no executor.
class PluginsPage extends StatefulWidget {
  const PluginsPage({super.key});

  @override
  State<PluginsPage> createState() => _PluginsPageState();
}

class _PluginsPageState extends State<PluginsPage> {
  PluginManifestService? _service;
  Future<List<ExtensionRecord>>? _plugins;
  bool _busy = false;
  Stream<List<PluginHookApproval>>? _hookApprovals;

  bool get _isArabic =>
      Localizations.localeOf(context).languageCode == 'ar';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _service ??= PluginManifestService(
      registry: context.read<ExtensionRegistryRepository>(),
    );
    _plugins ??= _service!.listPlugins();
    _hookApprovals ??=
        context.read<PluginHookApprovalRepository>().watch();
  }

  void _reload() {
    setState(() => _plugins = _service!.listPlugins());
  }

  Future<void> _importDirectory() async {
    String? directoryPath;
    try {
      directoryPath = await FilePicker.platform.getDirectoryPath(
        dialogTitle: _isArabic ? 'اختر مجلد Plugin' : 'Select Plugin directory',
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _isArabic
                ? 'اختيار المجلد غير مدعوم في هذا النظام؛ استورد ZIP بدلاً منه.'
                : 'Folder selection is unavailable on this platform; import a ZIP instead.',
          ),
        ),
      );
      return;
    }
    if (directoryPath == null || !mounted) return;
    setState(() => _busy = true);
    try {
      final record = await _service!.installDirectory(
        sourceDirectory: Directory(directoryPath),
      );
      if (!mounted) return;
      _reload();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _isArabic
                ? 'تم تثبيت Plugin كبيانات وصفية: ' + record.name
                : 'Plugin installed as metadata: ' + record.name,
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            (_isArabic ? 'تعذر تثبيت Plugin: ' : 'Plugin install failed: ') +
                error.toString(),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _importArchive() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['zip'],
      dialogTitle: _isArabic ? 'اختر أرشيف Plugin' : 'Select Plugin ZIP',
    );
    if (result == null || result.files.isEmpty || !mounted) return;
    final selected = result.files.first;
    if (selected.size > 200 * 1024 * 1024) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _isArabic
                ? 'حجم أرشيف Plugin يتجاوز الحد المسموح'
                : 'Plugin ZIP exceeds the allowed size',
          ),
        ),
      );
      return;
    }

    Directory? temporaryDirectory;
    setState(() => _busy = true);
    try {
      final selectedPath = selected.path;
      late final File archiveFile;
      if (selectedPath != null &&
          selectedPath.isNotEmpty &&
          await File(selectedPath).exists()) {
        archiveFile = File(selectedPath);
      } else {
        temporaryDirectory = await Directory.systemTemp.createTemp(
          'kelivo-plugin-picker-',
        );
        archiveFile = File(
          '${temporaryDirectory.path}/selected-plugin.zip',
        );
        await archiveFile.writeAsBytes(
          await selected.readAsBytes(),
          flush: true,
        );
      }
      final record = await _service!.installArchive(
        archiveFile: archiveFile,
        source: const ExtensionSource(type: 'local'),
      );
      if (!mounted) return;
      _reload();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            (_isArabic ? 'تم استيراد Plugin: ' : 'Imported Plugin: ') +
                record.name,
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            (_isArabic ? 'تعذر استيراد Plugin: ' : 'Plugin import failed: ') +
                error.toString(),
          ),
        ),
      );
    } finally {
      final tempDirectory = temporaryDirectory;
      if (tempDirectory != null && await tempDirectory.exists()) {
        await tempDirectory.delete(recursive: true);
      }
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _togglePlugin(ExtensionRecord plugin) async {
    final target = plugin.status == ExtensionLifecycleStatus.enabled
        ? ExtensionLifecycleStatus.disabled
        : ExtensionLifecycleStatus.enabled;
    final registry = context.read<ExtensionRegistryRepository>();
    setState(() => _busy = true);
    try {
      await registry.transition(
        kind: 'plugin',
        id: plugin.id,
        to: target,
      );
      if (!mounted) return;
      _reload();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            target == ExtensionLifecycleStatus.enabled
                ? (_isArabic ? 'تم تفعيل Plugin: ' : 'Plugin enabled: ') +
                    plugin.name
                : (_isArabic ? 'تم تعطيل Plugin: ' : 'Plugin disabled: ') +
                    plugin.name,
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            (_isArabic ? 'تعذر تغيير حالة Plugin: ' : 'Plugin state update failed: ') +
                error.toString(),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  List<PluginHookManifestBinding> _hookBindings(ExtensionRecord plugin) {
    try {
      return PluginHookManifestAdapter.adapt(
        pluginId: plugin.id,
        pluginSourceDigest: plugin.digest ?? '',
        components: _components(plugin),
      ).bindings;
    } catch (_) {
      return const <PluginHookManifestBinding>[];
    }
  }

  Future<bool> _isCurrentEnabledHookBinding(
    PluginHookManifestBinding binding,
  ) async {
    final registry = context.read<ExtensionRegistryRepository>();
    final plugin = await registry.get('plugin', binding.pluginId);
    if (plugin == null ||
        plugin.status != ExtensionLifecycleStatus.enabled ||
        plugin.digest != binding.pluginSourceDigest) {
      return false;
    }
    try {
      final currentBindings = PluginHookManifestAdapter.adapt(
        pluginId: plugin.id,
        pluginSourceDigest: plugin.digest ?? '',
        components: await registry.componentsForPlugin(plugin.id),
      ).bindings;
      return currentBindings.any(
        (current) =>
            current.key == binding.key &&
            current.manifestEventName == binding.manifestEventName &&
            current.pluginSourceDigest == binding.pluginSourceDigest &&
            current.componentDigest == binding.componentDigest,
      );
    } on Object {
      return false;
    }
  }

  Future<void> _setHookApproval(
    PluginHookManifestBinding binding,
    bool approved,
  ) async {
    if (approved) {
      if (!await _isCurrentEnabledHookBinding(binding)) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _isArabic
                  ? 'تغير Plugin أو ملف Hook؛ حدّث القائمة ثم راجع الحدث مجدداً.'
                  : 'The Plugin or Hook file changed. Refresh the list and review this event again.',
            ),
          ),
        );
        return;
      }
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(
            _isArabic ? 'الموافقة على حدث Hook؟' : 'Approve Hook event?',
          ),
          content: Text(
            _isArabic
                ? 'ستُحفظ الموافقة لهذا الحدث مع بصمة Plugin وبصمة ملف Hooks الحاليين. لا تشغّل هذه الموافقة أي أمر أو Handler؛ التنفيذ غير متاح حتى إضافة Runtime وبوابة صلاحيات مستقلة.'
                : 'This stores consent for this event against the current Plugin and Hook-file digests. It does not run any command or handler; execution remains unavailable until a separate Runtime and permission gate are implemented.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(_isArabic ? 'إلغاء' : 'Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(_isArabic ? 'موافقة' : 'Approve'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
      if (!await _isCurrentEnabledHookBinding(binding)) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _isArabic
                  ? 'تغير Plugin أثناء طلب الموافقة؛ لم تُحفظ الموافقة.'
                  : 'The Plugin changed while approval was open; consent was not saved.',
            ),
          ),
        );
        return;
      }
    }

    setState(() => _busy = true);
    try {
      final repository = context.read<PluginHookApprovalRepository>();
      if (approved) {
        await repository.approve(binding);
      } else {
        await repository.revoke(
          pluginId: binding.pluginId,
          hookId: binding.hookId,
        );
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            approved
                ? (_isArabic ? 'تم حفظ موافقة الحدث: ' : 'Event consent saved: ') +
                    binding.manifestEventName
                : (_isArabic ? 'تم سحب موافقة الحدث: ' : 'Event consent revoked: ') +
                    binding.manifestEventName,
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            (_isArabic ? 'تعذر تحديث الموافقة: ' : 'Could not update consent: ') +
                error.toString(),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _uninstall(ExtensionRecord plugin) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(_isArabic ? 'إزالة Plugin؟' : 'Remove Plugin?'),
        content: Text(
          _isArabic
              ? 'سيتم إزالة الحزمة ومكوناتها المحفوظة: ' + plugin.name
              : 'This removes the saved bundle and its component descriptors: ' +
                  plugin.name,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(_isArabic ? 'إلغاء' : 'Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(_isArabic ? 'إزالة' : 'Remove'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await _service!.uninstallPlugin(plugin.id);
      if (!mounted) return;
      _reload();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            (_isArabic ? 'تعذرت الإزالة: ' : 'Removal failed: ') +
                error.toString(),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  List<PluginComponentDescriptor> _components(ExtensionRecord plugin) {
    final raw = plugin.metadata['components'];
    if (raw is! List) return const <PluginComponentDescriptor>[];
    try {
      return [
        for (final item in raw) PluginComponentDescriptor.fromJson(item),
      ];
    } catch (_) {
      return const <PluginComponentDescriptor>[];
    }
  }

  String _statusLabel(String status) {
    if (!_isArabic) {
      switch (status) {
        case 'disabled_by_default':
          return 'Disabled by default';
        case 'unsupported':
          return 'Unsupported';
        default:
          return 'Inspect only';
      }
    }
    switch (status) {
      case 'disabled_by_default':
        return 'معطّل افتراضياً';
      case 'unsupported':
        return 'غير مدعوم';
      default:
        return 'للفحص فقط';
    }
  }

  @override
  Widget build(BuildContext context) {
    final pluginsFuture = _plugins;
    return Scaffold(
      appBar: AppBar(
        title: Text(_isArabic ? 'إدارة Plugins' : 'Plugins'),
        actions: [
          IconButton(
            tooltip: _isArabic ? 'تحديث' : 'Refresh',
            onPressed: _busy ? null : _reload,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      floatingActionButton: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          FloatingActionButton.small(
            heroTag: 'plugins-import-zip',
            tooltip: _isArabic ? 'استيراد ZIP' : 'Import ZIP',
            onPressed: _busy ? null : _importArchive,
            child: const Icon(Icons.archive_outlined),
          ),
          const SizedBox(width: 12),
          FloatingActionButton.extended(
            heroTag: 'plugins-import-folder',
            onPressed: _busy ? null : _importDirectory,
            icon: _busy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.create_new_folder_outlined),
            label: Text(_isArabic ? 'استيراد مجلد' : 'Import folder'),
          ),
        ],
      ),
      body: Column(
        children: [
          Material(
            color: Theme.of(context).colorScheme.secondaryContainer,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.shield_outlined),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _isArabic
                          ? 'التفعيل يحدّث حالة Plugin فقط. تُحفظ موافقة كل حدث ببصمتي المصدر الدقيقتين، لكنها لا تشغّل أي Handler أو Command أو Script أو خادم MCP؛ ما زال التنفيذ يحتاج Runtime وبوابة صلاحيات مستقلة.'
                          : 'Enabling updates Plugin state only. Hook event consent is stored per exact source digests, but it never executes handlers, Commands, Scripts, or MCP servers; a separate Runtime and permission gate are still required.',
                    ),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: pluginsFuture == null
                ? const Center(child: CircularProgressIndicator())
                : FutureBuilder<List<ExtensionRecord>>(
                    future: pluginsFuture,
                    builder: (context, snapshot) {
                      if (snapshot.connectionState != ConnectionState.done) {
                        return const Center(
                          child: CircularProgressIndicator(),
                        );
                      }
                      if (snapshot.hasError) {
                        return Center(
                          child: Text(snapshot.error.toString()),
                        );
                      }
                      final plugins = snapshot.data ?? const [];
                      if (plugins.isEmpty) {
                        return Center(
                          child: Padding(
                            padding: const EdgeInsets.all(28),
                            child: Text(
                              _isArabic
                                  ? 'لا توجد Plugins مثبتة. استورد مجلد Plugin يحتوي على .claude-plugin/plugin.json.'
                                  : 'No Plugins installed. Import a directory containing .claude-plugin/plugin.json.',
                              textAlign: TextAlign.center,
                            ),
                          ),
                        );
                      }
                      return ListView.builder(
                        padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
                        itemCount: plugins.length,
                        itemBuilder: (context, index) {
                          final plugin = plugins[index];
                          final components = _components(plugin);
                          final hookBindings = _hookBindings(plugin);
                          final warnings = plugin.metadata['warnings'];
                          return Card(
                            child: ExpansionTile(
                              leading: const Icon(Icons.extension_outlined),
                              title: Text(plugin.name),
                              subtitle: Text(
                                [
                                  if (plugin.version != null)
                                    'v' + plugin.version!,
                                  plugin.status.name,
                                  components.length.toString() +
                                      (_isArabic
                                          ? ' مكونات'
                                          : ' components'),
                                ].join(' · '),
                              ),
                              children: [
                                for (final component in components)
                                  ListTile(
                                    dense: true,
                                    leading: const Icon(
                                      Icons.description_outlined,
                                    ),
                                    title: Text(component.name),
                                    subtitle: Text(
                                      component.kind +
                                          ' · ' +
                                          component.relativePath +
                                          '\n' +
                                          _statusLabel(component.status),
                                    ),
                                    isThreeLine: true,
                                  ),
                                if (hookBindings.isNotEmpty)
                                  StreamBuilder<List<PluginHookApproval>>(
                                    stream: _hookApprovals,
                                    initialData: const <PluginHookApproval>[],
                                    builder: (context, approvalSnapshot) {
                                      final approvals =
                                          approvalSnapshot.data ??
                                          const <PluginHookApproval>[];
                                      return Padding(
                                        padding: const EdgeInsets.fromLTRB(
                                          12,
                                          4,
                                          12,
                                          12,
                                        ),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              _isArabic
                                                  ? 'موافقات أحداث Hook'
                                                  : 'Hook event consent',
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .titleSmall,
                                            ),
                                            for (final binding in hookBindings)
                                              Builder(
                                                builder: (context) {
                                                  final approved = approvals.any(
                                                    (item) =>
                                                        item.matches(binding),
                                                  );
                                                  return ListTile(
                                                    dense: true,
                                                    leading: Icon(
                                                      approved
                                                          ? Icons.verified_user_outlined
                                                          : Icons.shield_outlined,
                                                    ),
                                                    title: Text(
                                                      binding.manifestEventName,
                                                    ),
                                                    subtitle: Text(
                                                      _isArabic
                                                          ? 'عدد المجموعات: ' +
                                                              binding.matcherGroupCount.toString() +
                                                              ' · المعالجات: ' +
                                                              binding.handlerCount.toString() +
                                                              '\nالموافقة مرتبطة ببصمتي المصدر ولا تسمح بالتنفيذ.'
                                                          : 'Groups: ' +
                                                              binding.matcherGroupCount.toString() +
                                                              ' · handlers: ' +
                                                              binding.handlerCount.toString() +
                                                              '\nDigest-bound consent only; execution remains disabled.',
                                                    ),
                                                    isThreeLine: true,
                                                    trailing: TextButton.icon(
                                                      onPressed: _busy ||
                                                              approvalSnapshot.hasError ||
                                                              (!approved &&
                                                                  plugin.status !=
                                                                      ExtensionLifecycleStatus.enabled)
                                                          ? null
                                                          : () => _setHookApproval(
                                                              binding,
                                                              !approved,
                                                            ),
                                                      icon: Icon(
                                                        approved
                                                            ? Icons.remove_circle_outline
                                                            : Icons.check_circle_outline,
                                                      ),
                                                      label: Text(
                                                        approved
                                                            ? (_isArabic
                                                                ? 'سحب'
                                                                : 'Revoke')
                                                            : (_isArabic
                                                                ? 'موافقة'
                                                                : 'Approve'),
                                                      ),
                                                    ),
                                                  );
                                                },
                                              ),
                                            if (approvalSnapshot.hasError)
                                              Text(
                                                _isArabic
                                                    ? 'تعذر قراءة سجل الموافقات؛ تم منع اعتماد الأحداث.'
                                                    : 'Could not read consent records; Hook catalog stays blocked.',
                                                style: TextStyle(
                                                  color: Theme.of(context)
                                                      .colorScheme
                                                      .error,
                                                ),
                                              ),
                                          ],
                                        ),
                                      );
                                    },
                                  ),
                                if (warnings is List && warnings.isNotEmpty)
                                  Padding(
                                    padding: const EdgeInsets.all(12),
                                    child: Text(
                                      (_isArabic
                                              ? 'تحذيرات manifest: '
                                              : 'Manifest warnings: ') +
                                          warnings.join('\n'),
                                      style: TextStyle(
                                        color: Theme.of(context)
                                            .colorScheme
                                            .error,
                                      ),
                                    ),
                                  ),
                                if (plugin.status ==
                                        ExtensionLifecycleStatus.installed ||
                                    plugin.status ==
                                        ExtensionLifecycleStatus.disabled ||
                                    plugin.status ==
                                        ExtensionLifecycleStatus.enabled)
                                  Align(
                                    alignment: AlignmentDirectional.centerEnd,
                                    child: TextButton.icon(
                                      onPressed: _busy
                                          ? null
                                          : () => _togglePlugin(plugin),
                                      icon: Icon(
                                        plugin.status ==
                                                ExtensionLifecycleStatus.enabled
                                            ? Icons.pause_circle_outline
                                            : Icons.play_circle_outline,
                                      ),
                                      label: Text(
                                        plugin.status ==
                                                ExtensionLifecycleStatus.enabled
                                            ? (_isArabic ? 'تعطيل' : 'Disable')
                                            : (_isArabic ? 'تفعيل' : 'Enable'),
                                      ),
                                    ),
                                  ),
                                Align(
                                  alignment: AlignmentDirectional.centerEnd,
                                  child: TextButton.icon(
                                    onPressed: _busy
                                        ? null
                                        : () => _uninstall(plugin),
                                    icon: const Icon(Icons.delete_outline),
                                    label: Text(
                                      _isArabic ? 'إزالة' : 'Uninstall',
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
