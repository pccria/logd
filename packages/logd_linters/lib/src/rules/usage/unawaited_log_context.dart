// Copyright (c) 2026, Pooria Askari Moqaddam. All rights reserved.
// Use of this source code is governed by a BSD-3-Clause license that can be
// found in the LICENSE file.

// ignore_for_file: deprecated_member_use

/// Rule C7 — `logd_unawaited_log_context`.
library;

import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/error/error.dart' hide LintCode;
import 'package:analyzer/error/listener.dart';
import 'package:custom_lint_builder/custom_lint_builder.dart';

import '../../utils/ast_helpers.dart';

/// **C7** — Fires when `LogContext.run` is called with an asynchronous callback
/// (`Future` return type) and the returned `Future` is discarded without being
/// `await`ed or returned.
///
/// Leaving an asynchronous `LogContext.run` scope unawaited causes ambient
/// context values (`traceId`, `requestId`, etc.) to outlive or race with the
/// caller's lifecycle.
class UnawaitedLogContext extends DartLintRule {
  /// Creates an [UnawaitedLogContext] rule.
  const UnawaitedLogContext() : super(code: _code);

  static const LintCode _code = LintCode(
    name: 'logd_unawaited_log_context',
    problemMessage:
        'LogContext.run() returned a Future that is not awaited. Ambient zone '
        'context may be lost or leak across asynchronous boundaries.',
    correctionMessage:
        "Await the returned Future using 'await LogContext.run(...)'.",
    errorSeverity: ErrorSeverity.WARNING,
  );

  @override
  void run(
    final CustomLintResolver resolver,
    final ErrorReporter reporter,
    final CustomLintContext context,
  ) {
    context.registry.addMethodInvocation((final node) {
      if (!isStaticCall(node, 'LogContext', 'run')) {
        return;
      }

      // Verify this LogContext resolves from package:logd when resolved.
      final target = node.target;
      if (target is SimpleIdentifier) {
        final libUri = target.element?.library?.uri.toString();
        if (libUri != null && !libUri.startsWith('package:logd/')) {
          return;
        }
      }

      final returnType = node.staticType;
      if (returnType == null ||
          (!returnType.isDartAsyncFuture && !returnType.isDartAsyncFutureOr)) {
        return;
      }

      // Flag when directly discarded as an ExpressionStatement.
      if (node.parent is ExpressionStatement) {
        reporter.atNode(node, _code);
      }
    });
  }

  @override
  List<Fix> getFixes() => [_AwaitLogContextFix()];
}

class _AwaitLogContextFix extends DartFix {
  @override
  void run(
    final CustomLintResolver resolver,
    final ChangeReporter reporter,
    final CustomLintContext context,
    final AnalysisError analysisError,
    final List<AnalysisError> others,
  ) {
    context.registry.addMethodInvocation((final node) {
      if (!analysisError.sourceRange.intersects(node.sourceRange)) {
        return;
      }
      if (!isStaticCall(node, 'LogContext', 'run')) {
        return;
      }
      final body = node.thisOrAncestorOfType<FunctionBody>();
      if (body == null || !body.isAsynchronous) {
        return;
      }

      reporter
          .createChangeBuilder(
            message: "Add 'await' before LogContext.run",
            priority: 80,
          )
          .addDartFileEdit((final builder) {
            builder.addSimpleInsertion(node.offset, 'await ');
          });
    });
  }
}
