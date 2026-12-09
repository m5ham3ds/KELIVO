import 'dart:async';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import 'package:Kelivo/core/models/environment_state.dart';
import 'package:Kelivo/core/providers/environment_provider.dart';
import 'package:Kelivo/core/services/sandbox/environment_dependencies.dart';
import 'package:Kelivo/core/services/sandbox/mirror_service.dart';
import 'package:Kelivo/features/workspace/widgets/environment/environment_chrome.dart';
import 'package:Kelivo/features/workspace/widgets/environment/environment_dialogs.dart';
import 'package:Kelivo/features/workspace/widgets/environment/environment_labels.dart';
import 'package:Kelivo/icons/lucide_adapter.dart';
import 'package:Kelivo/l10n/app_localizations.dart';
import 'package:Kelivo/shared/widgets/ios_settings_rows.dart';
import 'package:Kelivo/shared/widgets/ios_tactile.dart';
import 'package:Kelivo/shared/widgets/ios_tile_button.dart';
import 'package:Kelivo/shared/widgets/section_card.dart';

String _title(AppLocalizations l10n, EnvironmentDependency dependency) =>
    switch (dependency) {
      EnvironmentDependency.python => 'Python',
      EnvironmentDependency.node => 'Node.js',
      EnvironmentDependency.git => 'Git',
      EnvironmentDependency.ssh => 'SSH',
      EnvironmentDependency.network => l10n.workspaceEnvDependencyNetwork,
      EnvironmentDependency.archive => l10n.workspaceEnvDependencyArchive,
      EnvironmentDependency.mediaTools => l10n.workspaceEnvDependencyMedia,
      EnvironmentDependency.browserRenderer => l10n.workspaceEnvDependencyBrowserRenderer,
    };
String _detail(AppLocalizations l10n, EnvironmentDependency dependency) =>
    switch (dependency) {
      EnvironmentDependency.python => l10n.workspaceEnvDependencyPython,
      EnvironmentDependency.node => l10n.workspaceEnvDependencyNode,
      EnvironmentDependency.git => l10n.workspaceEnvDependencyGit,
      EnvironmentDependency.ssh => l10n.workspaceEnvDependencySsh,
      EnvironmentDependency.network => 'curl · wget',
      EnvironmentDependency.archive => 'zip · unzip',
      EnvironmentDependency.mediaTools => l10n.workspaceEnvDependencyMediaDetail,
      EnvironmentDependency.browserRenderer => l10n.workspaceEnvDependencyBrowserRendererDetail,
    };
IconData _icon(EnvironmentDependency dependency) => switch (dependency) {
  EnvironmentDependency.python => Lucide.Code,
  EnvironmentDependency.node => Lucide.Boxes,
  EnvironmentDependency.git => LucideIcons.gitBranch,
  EnvironmentDependency.ssh => LucideIcons.key,
  EnvironmentDependency.network => Lucide.Globe,
  EnvironmentDependency.archive => LucideIcons.archive,
  EnvironmentDependency.mediaTools => LucideIcons.film,
  EnvironmentDependency.browserRenderer => Lucide.Globe,
};
String _status(
  AppLocalizations l10n,
  EnvironmentDependencies service,
  EnvironmentDependency dependency,
) {
  if (service.installing == dependency) {
    return l10n.workspaceEnvDependencyInstalling;
  }
  return switch (service.status(dependency)) {
    DependencyStatus.installed => l10n.workspaceEnvDependencyInstalled,
    DependencyStatus.missing => l10n.workspaceEnvPhaseNotInstalled,
    DependencyStatus.unknown => l10n.workspaceEnvDependencyUnknown,
  };
}

String? _failure(AppLocalizations l10n, DependencyFailure? failure) =>
    switch (failure) {
      DependencyFailure.check => l10n.workspaceEnvDependencyCheckFailed,
      DependencyFailure.install => l10n.workspaceEnvDependencyInstallFailed,
      DependencyFailure.cancelled => l10n.workspaceEnvErrorCancelled,
      null => null,
    };

class MediaToolsPage extends StatelessWidget {
  const MediaToolsPage({super.key, required this.service});
  final EnvironmentDependencies service;

  Future<bool> _confirm(BuildContext context, String title, String detail) async {
    final l10n = AppLocalizations.of(context)!;
    return await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: Text(title),
            content: Text(detail),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: Text(l10n.workspaceEnvCancel),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: Text(l10n.workspaceEnvInstall),
              ),
            ],
          ),
        ) ??
        false;
  }

  Future<void> _confirmAndCancel(BuildContext context) async {
    final l10n = AppLocalizations.of(context)!;
    final confirmed = await _confirm(
      context,
      l10n.workspaceEnvCancelConfirmTitle,
      l10n.workspaceEnvCancelConfirmMessage,
    );
    if (confirmed && service.canCancel) await service.cancel();
  }

  Future<void> _confirmAndInstall(BuildContext context) async {
    await service.installMediaTools(
      confirm: () => _confirm(
        context,
        'Install Media tools?',
        'This installs FFmpeg (including FFprobe), yt-dlp, MediaInfo, '
            'FFmpegthumbnailer and ImageMagick in the active environment.',
      ),
    );
  }

  Future<void> _confirmAndInstallTool(
    BuildContext context,
    String command,
    String label,
  ) async {
    await service.installMediaTool(
      command,
      confirm: () => _confirm(
        context,
        'Install $label?',
        'This installs only the $label package in the active environment.',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: service,
      builder: (context, _) {
        final commands = <(String, String, String)>[
          ('FFmpeg', 'ffmpeg', 'ffmpeg package (includes FFprobe)'),
          ('FFprobe', 'ffprobe', 'ffmpeg package (independently verified)'),
          ('yt-dlp', 'yt-dlp', 'yt-dlp package'),
          ('MediaInfo', 'mediainfo', 'mediainfo package'),
          ('FFmpegthumbnailer', 'ffmpegthumbnailer', 'ffmpegthumbnailer package'),
          ('ImageMagick', 'magick', 'imagemagick package (magick / convert)'),
        ];
        final installed = commands.every(
          (item) => service.mediaCommandStatus(item.$2) ==
              DependencyStatus.installed,
        );
        final enabled = !service.busy &&
            service.env.state.phase == EnvironmentPhase.ready &&
            service.supportsPackages;
        return Scaffold(
          appBar: AppBar(
            leading: IosIconButton(
              icon: Lucide.directionalBack(context),
              onTap: () => Navigator.of(context).maybePop(),
            ),
            title: const Text('Media tools'),
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            children: [
              SectionCard(
                children: [
                  for (var i = 0; i < commands.length; i++) ...[
                    if (i > 0) const EnvironmentRowDivider(),
                    IosNavRow(
                      icon: i < 2 ? LucideIcons.film : Lucide.Package,
                      label: commands[i].$1,
                      subtitle: commands[i].$3,
                      detailText: service.installingMediaCommand == commands[i].$2
                          ? l10n.workspaceEnvDependencyInstalling
                          : service.mediaCommandStatus(commands[i].$2) ==
                                  DependencyStatus.installed
                              ? (service.mediaCommandVersion(commands[i].$2) ??
                                  l10n.workspaceEnvDependencyInstalled)
                              : service.mediaCommandStatus(commands[i].$2) ==
                                      DependencyStatus.unknown
                                  ? l10n.workspaceEnvDependencyUnknown
                                  : l10n.workspaceEnvPhaseNotInstalled,
                      trailing: service.mediaCommandStatus(commands[i].$2) ==
                              DependencyStatus.installed
                          ? Icon(Lucide.Check, size: 18, color: cs.primary)
                          : TextButton.icon(
                              key: ValueKey(
                                'environment-media-tool-install-${commands[i].$2}',
                              ),
                              onPressed: enabled
                                  ? () => unawaited(
                                      _confirmAndInstallTool(
                                        context,
                                        commands[i].$2,
                                        commands[i].$1,
                                      ),
                                    )
                                  : null,
                              icon: service.installingMediaCommand == commands[i].$2
                                  ? const SizedBox(
                                      width: 14,
                                      height: 14,
                                      child: CircularProgressIndicator(strokeWidth: 2),
                                    )
                                  : const Icon(Lucide.Download, size: 14),
                              label: Text(l10n.workspaceEnvInstall),
                            ),
                    ),
                  ],
                ],
              ),
              if (service.busy) ...[
                const SizedBox(height: 12),
                const EnvironmentInlineSpinner(radius: 10),
                if (service.isCancelling)
                  IosSectionFooter(text: l10n.workspaceEnvCancelling)
                else if (service.canCancel)
                  IosTileButton(
                    icon: Lucide.X,
                    label: l10n.workspaceEnvCancel,
                    onTap: () => unawaited(_confirmAndCancel(context)),
                  )
                else
                  IosSectionFooter(
                    text: 'Verifying installed packages. Cancellation is disabled.',
                  ),
              ] else
                IosTileButton(
                  key: const ValueKey('environment-media-tools-install-all'),
                  icon: installed ? Lucide.Check : Lucide.Download,
                  label: installed
                      ? 'Media tools installed'
                      : 'Install all Media tools',
                  enabled: enabled,
                  backgroundColor: cs.primary,
                  onTap: () => unawaited(_confirmAndInstall(context)),
                ),
              if (service.log.isNotEmpty) ...[
                IosSectionHeader(text: l10n.workspaceEnvDependencyLog),
                _InstallationLog(text: service.log),
              ],
              if (_failure(l10n, service.failure) case final error?)
                IosSectionFooter(text: error),
            ],
          ),
        );
      },
    );
  }
}

class EnvironmentDependenciesSection extends StatelessWidget {
  const EnvironmentDependenciesSection({
    super.key,
    required this.service,
    required this.enabled,
  });
  final EnvironmentDependencies service;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return ListenableBuilder(
      listenable: service,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          IosSectionHeader(text: 'Environment Presets'),
          SectionCard(
            children: [
              for (final dependency in EnvironmentDependency.values
                  .where((item) => item != EnvironmentDependency.mediaTools)) ...[
                if (dependency.index > 0) const EnvironmentRowDivider(),
                IosNavRow(
                  key: ValueKey('environment-dependency-${dependency.name}'),
                  icon: _icon(dependency),
                  label: _title(l10n, dependency),
                  subtitle: _detail(l10n, dependency),
                  detailText: _status(l10n, service, dependency),
                  onTap:
                      enabled &&
                          (!service.busy || service.installing == dependency)
                      ? () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => EnvironmentDependencyPage(
                              service: service,
                              dependency: dependency,
                            ),
                          ),
                        )
                      : null,
                ),
              ],
              const EnvironmentRowDivider(),
              IosNavRow(
                icon: Lucide.RefreshCw,
                label: service.busy && service.installing == null
                    ? l10n.workspaceEnvDependencyChecking
                    : l10n.workspaceEnvDependencyRefresh,
                trailing: service.busy && service.installing == null
                    ? const EnvironmentInlineSpinner(radius: 8)
                    : const SizedBox.shrink(),
                onTap: enabled && !service.busy
                    ? () => unawaited(service.refresh())
                    : null,
              ),
            ],
          ),
          IosSectionHeader(text: 'Media tools'),
          SectionCard(
            children: [
              IosNavRow(
                key: const ValueKey('environment-dependency-mediaTools'),
                icon: _icon(EnvironmentDependency.mediaTools),
                label: 'Media tools',
                subtitle: 'FFmpeg · FFprobe · yt-dlp · MediaInfo · FFmpegthumbnailer · ImageMagick',
                detailText: _status(l10n, service, EnvironmentDependency.mediaTools),
                onTap: enabled &&
                        (!service.busy ||
                            service.installing == EnvironmentDependency.mediaTools)
                    ? () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => MediaToolsPage(service: service),
                        ),
                      )
                    : null,
              ),
            ],
          ),
          IosSectionFooter(
            text: enabled
                ? l10n.workspaceEnvDependenciesDetail
                : l10n.workspaceEnvDependencyReadyFirst,
          ),
          if (_failure(l10n, service.failure) case final error?)
            IosSectionFooter(text: error),
        ],
      ),
    );
  }
}

class EnvironmentDependencyPage extends StatefulWidget {
  const EnvironmentDependencyPage({
    super.key,
    required this.service,
    required this.dependency,
  });
  final EnvironmentDependencies service;
  final EnvironmentDependency dependency;
  @override
  State<EnvironmentDependencyPage> createState() =>
      _EnvironmentDependencyPageState();
}

class _EnvironmentDependencyPageState extends State<EnvironmentDependencyPage> {
  bool _detecting = false;

  Future<void> _confirmAndCancel(BuildContext context) async {
    final l10n = AppLocalizations.of(context)!;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.workspaceEnvCancelConfirmTitle),
        content: Text(l10n.workspaceEnvCancelConfirmMessage),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.workspaceEnvCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(l10n.workspaceEnvCancelOperation),
          ),
        ],
      ),
    );
    if (confirmed == true && widget.service.canCancel) {
      await widget.service.cancel();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final env = context.watch<EnvironmentProvider>();
    final mirrors = context.watch<MirrorService?>();
    final service = widget.service;
    final dependency = widget.dependency;
    final categories = <MirrorCategory>{
      service.alpine ? MirrorCategory.apk : MirrorCategory.apt,
      if (dependency == EnvironmentDependency.python) MirrorCategory.pip,
      if (dependency == EnvironmentDependency.node ||
          dependency == EnvironmentDependency.browserRenderer)
        MirrorCategory.npm,
    };
    return ListenableBuilder(
      listenable: service,
      builder: (context, _) {
        final enabled =
            env.state.phase == EnvironmentPhase.ready &&
            !service.busy &&
            !_detecting &&
            service.supportsDependency(dependency);
        return Scaffold(
          backgroundColor: cs.surface,
          appBar: AppBar(
            leading: IosIconButton(
              icon: Lucide.directionalBack(context),
              onTap: () => Navigator.of(context).maybePop(),
            ),
            title: Text(_title(l10n, dependency)),
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            children: [
              SectionCard(
                children: [
                  IosNavRow(
                    icon: _icon(dependency),
                    label: _title(l10n, dependency),
                    subtitle: _detail(l10n, dependency),
                    trailing: Text(
                      _status(l10n, service, dependency),
                      style: TextStyle(fontSize: 12, color: cs.primary),
                    ),
                  ),
                ],
              ),
              IosSectionHeader(text: l10n.workspaceEnvDependencySources),
              SectionCard(
                children: [
                  for (final category in categories) ...[
                    if (category != categories.first)
                      const EnvironmentRowDivider(),
                    IosNavRow(
                      icon: Lucide.Package,
                      label: workspaceEnvCategoryLabel(l10n, category),
                      detailText: workspaceEnvSelectionLabel(
                        l10n,
                        env.mirrors[category],
                        category: category,
                      ),
                      onTap: enabled && mirrors != null
                          ? () => unawaited(
                              openMirrorPage(context, category: category),
                            )
                          : null,
                    ),
                  ],
                  const EnvironmentRowDivider(),
                  IosNavRow(
                    icon: Lucide.Gauge,
                    label: l10n.workspaceEnvDetectFastMirrors,
                    trailing: const SizedBox.shrink(),
                    onTap: enabled && mirrors != null
                        ? () async {
                            setState(() => _detecting = true);
                            try {
                              await runDetectFastMirrors(
                                context: context,
                                mirrors: mirrors,
                                categories: categories,
                              );
                            } finally {
                              if (mounted) setState(() => _detecting = false);
                            }
                          }
                        : null,
                  ),
                ],
              ),
              if (dependency == EnvironmentDependency.browserRenderer) ...[
                IosSectionFooter(text: l10n.workspaceEnvBrowserRendererExperimentalNote),
                if (!service.supportsDependency(dependency))
                  IosSectionFooter(text: l10n.workspaceEnvDependencyUnsupported),
              ],
              if (dependency == EnvironmentDependency.mediaTools) ...[
                IosSectionHeader(text: l10n.workspaceEnvMediaVersions),
                SectionCard(
                  children: [
                    for (final command in ['ffmpeg', 'ffprobe']) ...[
                      if (command != 'ffmpeg') const EnvironmentRowDivider(),
                      IosNavRow(
                        icon: LucideIcons.film,
                        label: command,
                        subtitle: l10n.workspaceEnvDependencyMediaDetail,
                        detailText: service.mediaToolVersion(command) ??
                            l10n.workspaceEnvMediaVersionNotDetected,
                      ),
                    ],
                  ],
                ),
              ],
              IosSectionFooter(text: l10n.workspaceEnvDependencySourcesDetail),
              if (_failure(
                    l10n,
                    service.lastAttempt == dependency ? service.failure : null,
                  )
                  case final error?)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    error,
                    style: TextStyle(color: cs.error, fontSize: 13),
                  ),
                ),
              if (service.busy) ...[
                const EnvironmentInlineSpinner(radius: 10),
                const SizedBox(height: 12),
                if (service.isCancelling)
                  IosSectionFooter(text: l10n.workspaceEnvCancelling)
                else if (service.canCancel)
                  IosTileButton(
                    icon: Lucide.X,
                    label: l10n.workspaceEnvCancel,
                    onTap: () => unawaited(_confirmAndCancel(context)),
                  )
                else
                  IosSectionFooter(
                    text: 'Verifying installed packages. Cancellation is disabled.',
                  ),
              ] else if (service.supportsDependency(dependency) &&
                  service.status(dependency) != DependencyStatus.installed)
                IosTileButton(
                  key: const ValueKey('environment-dependency-install'),
                  icon: Lucide.Download,
                  label: service.failure == DependencyFailure.install
                      ? l10n.workspaceEnvRetry
                      : l10n.workspaceEnvInstall,
                  enabled: enabled,
                  backgroundColor: cs.primary,
                  onTap: () => unawaited(service.install(dependency)),
                ),
              if (service.log.isNotEmpty &&
                  service.lastAttempt == dependency) ...[
                IosSectionHeader(text: l10n.workspaceEnvDependencyLog),
                _InstallationLog(text: service.log),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _InstallationLog extends StatefulWidget {
  const _InstallationLog({required this.text});

  final String text;

  @override
  State<_InstallationLog> createState() => _InstallationLogState();
}

class _InstallationLogState extends State<_InstallationLog> {
  final _scrollController = ScrollController();
  bool _followTail = true;
  bool _scrollScheduled = false;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_trackPosition);
    _scrollToTail();
  }

  @override
  void didUpdateWidget(covariant _InstallationLog oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.text != oldWidget.text) _scrollToTail();
  }

  void _trackPosition() {
    _followTail = _scrollController.position.extentAfter <= 24;
  }

  void _scrollToTail() {
    if (!_followTail || _scrollScheduled) return;
    _scrollScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scrollScheduled = false;
      if (!mounted || !_followTail || !_scrollController.hasClients) return;
      _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
    });
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return SectionCard(
      child: SizedBox(
        key: const ValueKey('environment-dependency-log'),
        height: 240,
        width: double.infinity,
        child: Scrollbar(
          controller: _scrollController,
          child: SingleChildScrollView(
            controller: _scrollController,
            primary: false,
            padding: const EdgeInsets.all(12),
            child: SelectableText(
              widget.text,
              style: TextStyle(
                fontSize: 12,
                color: cs.onSurface.withValues(alpha: 0.7),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
