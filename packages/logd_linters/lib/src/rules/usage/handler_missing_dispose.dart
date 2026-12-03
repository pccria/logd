// Copyright (c) 2026, Pooria Askari Moqaddam. All rights reserved.
// Use of this source code is governed by a BSD-3-Clause license that can be
// found in the LICENSE file.

// ignore_for_file: comment_references, deprecated_member_use

/// Rule C6 — `logd_handler_missing_dispose`.
library;

import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/error/error.dart' hide LintCode;
import 'package:analyzer/error/listener.dart';
import 'package:custom_lint_builder/custom_lint_builder.dart';

import '../../utils/ast_helpers.dart';
import '../../utils/type_checkers.dart';

/// **C6** — Fires when an `AsyncHandler` or stateful `logd` / satellite
/// handler or sink (such as `SqliteHandler`, `ToonFileHandler`,
/// `MarkdownFileHandler`, `HtmlFileHandler`, `HttpDashboardHandler`,
/// `GitHubStepSummaryHandler`, `FileSink`, `HttpSink`, `SocketSink`, or
/// `HttpServerSink`) is instantiated in a local function scope without a
/// corresponding call to `dispose()` (or ownership transfer via `return`).
///
/// Failing to call `dispose()` leaks background worker isolates, open files,
/// database connections, HTTP servers, or IPC control ports.
class HandlerMissingDispose extends DartLintRule {
  /// Creates a [HandlerMissingDispose] rule.
  const HandlerMissingDispose() : super(code: _code);

  static const LintCode _code = LintCode(
    name: 'logd_handler_missing_dispose',
    problemMessage:
        'Stateful log handler or sink is instantiated but dispose() is never '
        'called in scope. Call dispose() to release worker isolates, files, '
        'sockets, or database handles.',
    correctionMessage: "Add 'await handler.dispose();' before leaving scope.",
    errorSeverity: ErrorSeverity.WARNING,
  );

  @override
  void run(
    final CustomLintResolver resolver,
    final ErrorReporter reporter,
    final CustomLintContext context,
  ) {
    context.registry.addCompilationUnit((final unit) {
      unit.accept(
        UnconsumedVariableVisitor(
          matchesType: isStatefulDisposableType,
          consumedMethods: const {'dispose'},
          onUnconsumed: (final node) => reporter.atNode(node, _code),
        ),
      );
    });
  }

  @override
  List<Fix> getFixes() => [_DisposeFix()];
}

class _DisposeFix extends DartFix {
  @override
  void run(
    final CustomLintResolver resolver,
    final ChangeReporter reporter,
    final CustomLintContext context,
    final AnalysisError analysisError,
    final List<AnalysisError> others,
  ) {
    context.registry.addVariableDeclaration((final node) {
      if (!analysisError.sourceRange.intersects(node.sourceRange)) {
        return;
      }
      final varName = node.name.lexeme;
      final body = node.thisOrAncestorOfType<FunctionBody>();
      final isAsync = body?.isAsynchronous ?? false;
      final call = isAsync
          ? 'await $varName.dispose();'
          : '$varName.dispose();';

      insertConsumeCall(
        node: node,
        resolver: resolver,
        reporter: reporter,
        message: "Add '$call'",
        statementText: call,
      );
    });
  }
}
