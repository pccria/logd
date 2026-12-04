// Copyright (c) 2026, Pooria Askari Moqaddam. All rights reserved.
// Use of this source code is governed by a BSD-3-Clause license that can be
// found in the LICENSE file.

// ignore_for_file: comment_references

/// Rule C6 — `logd_handler_missing_dispose`.
library;

import 'package:analysis_server_plugin/edit/dart/correction_producer.dart';
import 'package:analysis_server_plugin/edit/dart/dart_fix_kind_priority.dart';
import 'package:analyzer/analysis_rule/analysis_rule.dart';
import 'package:analyzer/analysis_rule/rule_context.dart';
import 'package:analyzer/analysis_rule/rule_visitor_registry.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/error/error.dart';
import 'package:analyzer_plugin/utilities/change_builder/change_builder_core.dart';
import 'package:analyzer_plugin/utilities/fixes/fixes.dart';

import '../../utils/ast_helpers.dart';
import '../../utils/type_checkers.dart';

/// **C6** — Fires when an `AsyncHandler` or stateful `logd` / satellite
/// handler or sink (such as `SqliteHandler`, `ToonFileHandler`,
/// `MarkdownFileHandler`, `HtmlFileHandler`, `HtmlFileSink`,
/// `HttpDashboardHandler`, `GitHubStepSummaryHandler`, `FileSink`, `HttpSink`,
/// `SocketSink`, or `HttpServerSink`) is instantiated in a local function
/// scope without a corresponding call to `dispose()` (or ownership transfer
/// via `return`).
///
/// Failing to call `dispose()` leaks background worker isolates, open files,
/// database connections, HTTP servers, or IPC control ports.
final class HandlerMissingDispose extends AnalysisRule {
  /// Creates a [HandlerMissingDispose] rule.
  HandlerMissingDispose()
    : super(
        name: code.lowerCaseName,
        description:
            'Require local stateful handlers and sinks to call dispose() '
            'before leaving scope.',
      );

  /// Diagnostic code reported by [HandlerMissingDispose].
  static const LintCode code = LintCode(
    'logd_handler_missing_dispose',
    'Stateful log handler or sink is instantiated but dispose() is never '
        'called in scope. Call dispose() to release worker isolates, files, '
        'sockets, or database handles.',
    correctionMessage: "Add 'await handler.dispose();' before leaving scope.",
    severity: DiagnosticSeverity.WARNING,
  );

  @override
  DiagnosticCode get diagnosticCode => code;

  @override
  void registerNodeProcessors(
    final RuleVisitorRegistry registry,
    final RuleContext context,
  ) {
    registry.addCompilationUnit(
      this,
      UnconsumedVariableVisitor(
        matchesType: isStatefulDisposableType,
        consumedMethods: const {'dispose'},
        consumesAllOnLoggerShutdown: true,
        onUnconsumed: reportAtNode,
      ),
    );
  }
}

/// Quick-fix appending a `dispose()` call before the local scope exits.
final class DisposeHandlerFix extends ResolvedCorrectionProducer {
  /// Creates a [DisposeHandlerFix] correction producer.
  DisposeHandlerFix({required super.context});

  static const _fixKind = FixKind(
    'logd.fix.disposeHandler',
    DartFixKindPriority.standard,
    "Add 'dispose()' call before leaving scope",
  );

  @override
  CorrectionApplicability get applicability =>
      CorrectionApplicability.singleLocation;

  @override
  FixKind get fixKind => _fixKind;

  @override
  Future<void> compute(final ChangeBuilder builder) async {
    final variable = node.thisOrAncestorOfType<VariableDeclaration>();
    if (variable == null) {
      return;
    }

    final varName = variable.name.lexeme;
    final body = variable.thisOrAncestorOfType<FunctionBody>();
    final isAsync = body?.isAsynchronous ?? false;
    final call = isAsync ? 'await $varName.dispose();' : '$varName.dispose();';

    await insertConsumeCall(
      node: variable,
      file: file,
      lineInfo: unitResult.lineInfo,
      builder: builder,
      statementText: call,
    );
  }
}
