// Copyright (c) 2026, Pooria Askari Moqaddam. All rights reserved.
// Use of this source code is governed by a BSD-3-Clause license that can be
// found in the LICENSE file.

// ignore_for_file: comment_references

/// Rule C7 — `logd_unawaited_log_context`.
library;

import 'package:analysis_server_plugin/edit/dart/correction_producer.dart';
import 'package:analysis_server_plugin/edit/dart/dart_fix_kind_priority.dart';
import 'package:analyzer/analysis_rule/analysis_rule.dart';
import 'package:analyzer/analysis_rule/rule_context.dart';
import 'package:analyzer/analysis_rule/rule_visitor_registry.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/error/error.dart';
import 'package:analyzer_plugin/utilities/change_builder/change_builder_core.dart';
import 'package:analyzer_plugin/utilities/fixes/fixes.dart';

import '../../utils/ast_helpers.dart';
import '../../utils/type_checkers.dart';

/// **C7** — Fires when `LogContext.run` is called with an asynchronous callback
/// (`Future` return type) and the returned `Future` is discarded without being
/// `await`ed or returned.
///
/// Leaving an asynchronous `LogContext.run` scope unawaited causes ambient
/// context values (`traceId`, `requestId`, etc.) to outlive or race with the
/// caller's lifecycle.
final class UnawaitedLogContext extends AnalysisRule {
  /// Creates an [UnawaitedLogContext] rule.
  UnawaitedLogContext()
    : super(
        name: code.lowerCaseName,
        description:
            'Require awaiting asynchronous LogContext.run() invocations.',
      );

  /// Diagnostic code reported by [UnawaitedLogContext].
  static const LintCode code = LintCode(
    'logd_unawaited_log_context',
    'LogContext.run() returned a Future that is not awaited. Ambient zone '
        'context may be lost or leak across asynchronous boundaries.',
    correctionMessage:
        "Await the returned Future using 'await LogContext.run(...)'.",
    severity: DiagnosticSeverity.WARNING,
  );

  @override
  DiagnosticCode get diagnosticCode => code;

  @override
  void registerNodeProcessors(
    final RuleVisitorRegistry registry,
    final RuleContext context,
  ) {
    registry.addMethodInvocation(this, _Visitor(this));
  }
}

final class _Visitor extends SimpleAstVisitor<void> {
  _Visitor(this.rule);

  final UnawaitedLogContext rule;

  @override
  void visitMethodInvocation(final MethodInvocation node) {
    if (!isStaticCall(node, 'LogContext', 'run')) {
      return;
    }

    final target = node.target;
    if (target is SimpleIdentifier) {
      final el = target.element;
      if (el != null && !isFromPackage(el, 'logd')) {
        return;
      }
    }

    final returnType = node.staticType;
    if (returnType == null ||
        (!returnType.isDartAsyncFuture && !returnType.isDartAsyncFutureOr)) {
      return;
    }

    if (node.parent is ExpressionStatement) {
      rule.reportAtNode(node);
    }
  }
}

/// Quick-fix prefixing an unawaited `LogContext.run(...)` call with `await`.
final class AwaitLogContextFix extends ResolvedCorrectionProducer {
  /// Creates an [AwaitLogContextFix] correction producer.
  AwaitLogContextFix({required super.context});

  static const _fixKind = FixKind(
    'logd.fix.awaitLogContext',
    DartFixKindPriority.standard,
    "Add 'await' before LogContext.run",
  );

  @override
  CorrectionApplicability get applicability =>
      CorrectionApplicability.acrossSingleFile;

  @override
  FixKind get fixKind => _fixKind;

  @override
  Future<void> compute(final ChangeBuilder builder) async {
    final invocation = node.thisOrAncestorOfType<MethodInvocation>();
    if (invocation == null || !isStaticCall(invocation, 'LogContext', 'run')) {
      return;
    }
    final body = invocation.thisOrAncestorOfType<FunctionBody>();
    if (body == null) {
      return;
    }

    final int? asyncInsertOffset;
    if (body.isAsynchronous) {
      asyncInsertOffset = null;
    } else if (body.isSynchronous && body.keyword == null) {
      if (body is BlockFunctionBody) {
        asyncInsertOffset = body.block.leftBracket.offset;
      } else if (body is ExpressionFunctionBody) {
        asyncInsertOffset = body.functionDefinition.offset;
      } else {
        return;
      }
    } else {
      return;
    }

    await builder.addDartFileEdit(file, (final fileBuilder) {
      if (asyncInsertOffset != null) {
        fileBuilder.addSimpleInsertion(asyncInsertOffset, 'async ');
      }
      fileBuilder.addSimpleInsertion(invocation.offset, 'await ');
    });
  }
}
