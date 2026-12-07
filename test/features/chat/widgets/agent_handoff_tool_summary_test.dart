import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:Kelivo/core/models/agent_handoff.dart';
import 'package:Kelivo/features/chat/widgets/agent_handoff_tool_summary.dart';
import 'package:Kelivo/l10n/app_localizations.dart';

Widget _harness(Widget child) => MaterialApp(
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(
    body: Padding(
      padding: const EdgeInsets.all(16),
      child: child,
    ),
  ),
);

AgentHandoffEnvelope _envelope({
  AgentHandoffStatus status = AgentHandoffStatus.succeeded,
  String? errorCode,
  String? errorMessage,
}) {
  final started = DateTime.utc(2026, 12, 7, 1);
  return AgentHandoffEnvelope(
    handoffId: 'handoff-test-1',
    status: status,
    pluginId: 'review-plugin',
    pluginName: 'Review Plugin',
    agentName: 'Reviewer',
    sourceSha256: AgentHandoffEnvelope.digestText('plugin-source'),
    taskSha256: AgentHandoffEnvelope.digestText('private delegated task'),
    taskCharacters: 'private delegated task'.length,
    resultText: status == AgentHandoffStatus.succeeded
        ? 'Reviewed three files and found one actionable issue.'
        : '',
    startedAtUtc: started,
    finishedAtUtc: started.add(const Duration(seconds: 2)),
    turns: 2,
    toolCalls: 3,
    durationMs: 2000,
    errorCode: errorCode,
    errorMessage: errorMessage,
  );
}

void main() {
  testWidgets('shows the safe Agent result and execution summary', (
    tester,
  ) async {
    final envelope = _envelope().encode();
    await tester.pumpWidget(
      _harness(AgentHandoffToolSummary(content: envelope)),
    );

    final context = tester.element(
      find.byKey(const ValueKey('agent-handoff-tool-summary')),
    );
    final l10n = AppLocalizations.of(context)!;
    expect(find.text('Reviewer'), findsOneWidget);
    expect(find.text('Review Plugin'), findsOneWidget);
    expect(find.text(l10n.backgroundCompleted), findsOneWidget);
    expect(find.text(l10n.agentHandoffMetrics(2, 3)), findsOneWidget);
    expect(find.text(l10n.workspaceToolDurationMs(2000)), findsOneWidget);
    expect(
      find.text('Reviewed three files and found one actionable issue.'),
      findsOneWidget,
    );
    expect(find.text('private delegated task'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('shows a denied execution without revealing its task', (
    tester,
  ) async {
    final envelope = _envelope(
      status: AgentHandoffStatus.denied,
      errorCode: 'approval_denied',
      errorMessage: 'The user did not approve this Agent execution.',
    ).encode();
    await tester.pumpWidget(
      _harness(AgentHandoffToolSummary(content: envelope)),
    );

    final context = tester.element(
      find.byKey(const ValueKey('agent-handoff-tool-summary')),
    );
    final l10n = AppLocalizations.of(context)!;
    expect(find.text('Reviewer'), findsOneWidget);
    expect(find.text(l10n.backgroundPermissionDenied), findsOneWidget);
    expect(
      find.text('The user did not approve this Agent execution.'),
      findsOneWidget,
    );
    expect(find.text('private delegated task'), findsNothing);
  });

  testWidgets('shows running and approval states without a task preview', (
    tester,
  ) async {
    await tester.pumpWidget(
      _harness(
        const AgentHandoffToolSummary(
          content: '',
          agentName: 'Reviewer',
          isLoading: true,
        ),
      ),
    );
    final firstContext = tester.element(
      find.byKey(const ValueKey('agent-handoff-tool-summary')),
    );
    expect(
      find.text(AppLocalizations.of(firstContext)!.workspaceToolRunning),
      findsOneWidget,
    );
    expect(find.text('Reviewer'), findsOneWidget);
    expect(find.text('private delegated task'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(
      _harness(
        const AgentHandoffToolSummary(
          content: '',
          agentName: 'Reviewer',
          isAwaitingApproval: true,
        ),
      ),
    );
    final secondContext = tester.element(
      find.byKey(const ValueKey('agent-handoff-tool-summary')),
    );
    expect(
      find.text(AppLocalizations.of(secondContext)!.toolApprovalPending),
      findsOneWidget,
    );
    expect(find.text('Reviewer'), findsOneWidget);
  });

  testWidgets('does not display malformed or unsupported envelopes', (
    tester,
  ) async {
    await tester.pumpWidget(
      _harness(
        const AgentHandoffToolSummary(content: '{"schema_version":999}'),
      ),
    );
    expect(
      find.byKey(const ValueKey('agent-handoff-tool-summary')),
      findsNothing,
    );
  });
}
