// Copyright (c) 2026, Pooria Askari Moqaddam. All rights reserved.
// Use of this source code is governed by a BSD-3-Clause license that can be
// found in the LICENSE file.

// ignore_for_file: comment_references, deprecated_member_use

/// Rule C3 — `logd_log_buffer_not_sunk`.
library;

import 'package:analyzer/error/error.dart' hide LintCode;
import 'package:analyzer/error/listener.dart';
import 'package:custom_lint_builder/custom_lint_builder.dart';

import '../../utils/ast_helpers.dart';
import '../../utils/type_checkers.dart';

/// **C3** — Fires when a `LogBuffer` is obtained in a local function scope
/// without a visible `sink()` call (or ownership transfer via `return`).
///
/// An un-sunk buffer relies on GC finalization and may silently drop data
/// if `autoSinkBuffer` is `false`. Explicit `sink()` is always preferred.
class LogBufferNotSunk extends DartLintRule {
  /// Creates a [LogBufferNotSunk] rule.
  const LogBufferNotSunk() : super(code: _code);

  static const LintCode _code = LintCode(
    name: 'logd_log_buffer_not_sunk',
    problemMessage:
        'LogBuffer obtained from logger.buffer() was never sunk. '
        'Call buf.sink() to flush the buffer and prevent data loss.',
    correctionMessage: "Add 'buf.sink();' before the buffer goes out of scope.",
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
          matchesType: logBufferChecker.isAssignableFromType,
          consumedMethods: const {'sink'},
          onUnconsumed: (final node) => reporter.atNode(node, _code),
        ),
      );
    });
  }

  @override
  List<Fix> getFixes() => [_SinkFix()];
}

class _SinkFix extends DartFix {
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

      insertConsumeCall(
        node: node,
        resolver: resolver,
        reporter: reporter,
        message: "Add '$varName.sink();'",
        statementText: '$varName.sink();',
      );
    });
  }
}
