import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/models/agent_handoff.dart';
import '../../../core/services/workspace/tool_run_registry.dart';
import '../../../icons/lucide_adapter.dart';
import '../../../l10n/app_localizations.dart';

/// A bounded, read-only view of the durable Plugin Agent handoff result.
/// It never renders the delegated task, raw tool arguments, or source digests.
class AgentHandoffToolSummary extends StatelessWidget {
  const AgentHandoffToolSummary({
    super.key,
    required this.content,
    this.agentName,
    this.isLoading = false,
    this.isAwaitingApproval = false,
    this.toolCallId,
    this.conversationId,
  });

  final String content;
  final String? agentName;
  final bool isLoading;
  final bool isAwaitingApproval;
  final String? toolCallId;
  final String? conversationId;

  AgentHandoffEnvelope? _decodeEnvelope() {
    if (content.isEmpty) return null;
    try {
      return AgentHandoffEnvelope.decode(content);
    } on FormatException {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    ToolRun? liveRun;
    try {
      final registry = context.watch<ToolRunRegistry>();
      final id = toolCallId?.trim() ?? '';
      if (id.isNotEmpty && conversationId != null) {
        liveRun = registry.of(id, conversationId: conversationId);
      }
    } on ProviderNotFoundException {
      liveRun = null;
    }

    if (liveRun == null) {
      return _buildSummary(context, null);
    }
    return AnimatedBuilder(
      animation: liveRun,
      builder: (context, _) => _buildSummary(context, liveRun),
    );
  }

  ({int turns, int toolCalls})? _latestProgress(ToolRun? run) {
    if (run == null) return null;
    final pattern = RegExp(
      r'^agent-progress phase=[A-Za-z]+ turns=(\d+) tool_calls=(\d+)$',
    );
    for (final line in run.tailLines.reversed) {
      final match = pattern.firstMatch(line);
      if (match != null) {
        return (
          turns: int.parse(match.group(1)!),
          toolCalls: int.parse(match.group(2)!),
        );
      }
    }
    return null;
  }

  Widget _buildSummary(BuildContext context, ToolRun? liveRun) {
    final l10n = AppLocalizations.of(context)!;
    final colors = Theme.of(context).colorScheme;
    final progress = _latestProgress(liveRun);

    if (isLoading || isAwaitingApproval) {
      final label = isAwaitingApproval
          ? l10n.toolApprovalPending
          : l10n.workspaceToolRunning;
      final liveColor = isAwaitingApproval ? colors.tertiary : colors.primary;
      return _surface(
        context,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (isLoading && !isAwaitingApproval)
                  SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 1.8,
                      color: liveColor,
                    ),
                  )
                else
                  Icon(
                    isAwaitingApproval ? Lucide.Shield : Lucide.Timer,
                    size: 15,
                    color: liveColor,
                  ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    [
                      label,
                      if (agentName != null && agentName!.trim().isNotEmpty)
                        agentName!.trim(),
                    ].join(' · '),
                    style: TextStyle(
                      color: colors.onSurface,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            if (progress != null) ...[
              const SizedBox(height: 6),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  l10n.agentHandoffMetrics(
                    progress.turns,
                    progress.toolCalls,
                  ),
                  style: TextStyle(
                    color: colors.onSurfaceVariant,
                    fontSize: 11,
                  ),
                ),
              ),
            ],
          ],
        ),
      );
    }

    final envelope = _decodeEnvelope();
    if (envelope == null) return const SizedBox.shrink();

    final status = switch (envelope.status) {
      AgentHandoffStatus.succeeded => l10n.backgroundCompleted,
      AgentHandoffStatus.failed => l10n.backgroundFailed,
      AgentHandoffStatus.denied => l10n.backgroundPermissionDenied,
      AgentHandoffStatus.cancelled => l10n.backgroundCancelled,
      AgentHandoffStatus.timedOut => l10n.workspaceToolTimeout,
    };
    final statusColor = switch (envelope.status) {
      AgentHandoffStatus.succeeded => colors.primary,
      AgentHandoffStatus.failed ||
      AgentHandoffStatus.denied => colors.error,
      AgentHandoffStatus.cancelled ||
      AgentHandoffStatus.timedOut => colors.tertiary,
    };
    final statusIcon = switch (envelope.status) {
      AgentHandoffStatus.succeeded => Lucide.CheckCircle,
      AgentHandoffStatus.failed => Lucide.CircleAlert,
      AgentHandoffStatus.denied => Lucide.Shield,
      AgentHandoffStatus.cancelled => Lucide.XCircle,
      AgentHandoffStatus.timedOut => Lucide.Timer,
    };
    final duration = l10n.workspaceToolDurationMs(envelope.durationMs);
    final resultText = envelope.status == AgentHandoffStatus.succeeded
        ? envelope.resultText.trim()
        : (envelope.errorMessage ?? '').trim();

    return _surface(
      context,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Icon(statusIcon, size: 16, color: statusColor),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      envelope.agentName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: colors.onSurface,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      envelope.pluginName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: colors.onSurfaceVariant,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                status,
                style: TextStyle(
                  color: statusColor,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  l10n.agentHandoffMetrics(
                    envelope.turns,
                    envelope.toolCalls,
                  ),
                  style: TextStyle(
                    color: colors.onSurfaceVariant,
                    fontSize: 11,
                  ),
                ),
              ),
              Icon(Lucide.Timer, size: 12, color: colors.onSurfaceVariant),
              const SizedBox(width: 4),
              Text(
                duration,
                style: TextStyle(
                  color: colors.onSurfaceVariant,
                  fontSize: 11,
                ),
              ),
            ],
          ),
          if (resultText.isNotEmpty) ...[
            const SizedBox(height: 8),
            Divider(height: 1, color: colors.outlineVariant),
            const SizedBox(height: 7),
            if (envelope.status == AgentHandoffStatus.succeeded) ...[
              Text(
                l10n.chatMessageWidgetResult,
                style: TextStyle(
                  color: colors.onSurfaceVariant,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 3),
            ],
            Text(
              resultText,
              maxLines: 5,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: envelope.status == AgentHandoffStatus.succeeded
                    ? colors.onSurface
                    : colors.error,
                fontSize: 12,
                height: 1.35,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _surface(BuildContext context, {required Widget child}) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      key: const ValueKey('agent-handoff-tool-summary'),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest.withValues(alpha: 0.38),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: colors.outlineVariant.withValues(alpha: 0.45),
        ),
      ),
      child: child,
    );
  }
}
