// Copyright (c) 2026, Pooria Askari Moqaddam. All rights reserved.
// Use of this source code is governed by a BSD-3-Clause license that can be
// found in the LICENSE file.

// ignore_for_file: comment_references

/// Rule D1 — `logd_freeze_on_unconfigured_logger`.
library;

import 'package:analyzer/analysis_rule/analysis_rule.dart';
import 'package:analyzer/analysis_rule/rule_context.dart';
import 'package:analyzer/analysis_rule/rule_visitor_registry.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/error/error.dart';

import '../../utils/ast_helpers.dart';

/// **D1** — Fires when `freezeInheritance()` is called directly on the return
/// value of `Logger.get(name)` without any intervening `Logger.configure`
/// call — the "ghost node" pattern.
///
/// `Logger.get(name)` silently materialises an empty `LoggerConfig` if the
/// logger has never been configured. Immediately calling `freezeInheritance()`
/// on such a ghost node copies globally-resolved values into all descendants,
/// making the `exportHierarchy()` output misleading (ghost appears configured).
///
/// ### Bad
/// ```dart
/// Logger.get('app').freezeInheritance(); // ← D1: ghost node freeze
/// ```
///
/// ### Good
/// ```dart
/// Logger.configure('app', logLevel: LogLevel.debug);
/// Logger.get('app').freezeInheritance(); // ✓ explicit config first
/// ```
///
/// > **Note**: This rule uses a simple single-statement cascade pattern
/// > detector. It will not catch multi-statement ghost-freeze sequences where
/// > `get` and `freezeInheritance` are on separate lines without configure in
/// > between.
final class FreezeOnUnconfiguredLogger extends AnalysisRule {
  /// Creates a [FreezeOnUnconfiguredLogger] rule.
  FreezeOnUnconfiguredLogger()
    : super(
        name: code.lowerCaseName,
        description:
            'Flag calling freezeInheritance() directly on an unconfigured '
            'Logger.get(name) ghost node.',
      );

  /// Diagnostic code reported by [FreezeOnUnconfiguredLogger].
  static const LintCode code = LintCode(
    'logd_freeze_on_unconfigured_logger',
    'freezeInheritance() called on a Logger that has never been '
        'configured. This creates a ghost node that misrepresents the '
        'hierarchy in exportHierarchy() and printHierarchy().',
    correctionMessage:
        'Call Logger.configure(name, ...) before freezeInheritance(), '
        'or use InternalLogger.warning to audit ghost nodes.',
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

  final FreezeOnUnconfiguredLogger rule;

  @override
  void visitMethodInvocation(final MethodInvocation node) {
    if (node.methodName.name != 'freezeInheritance') {
      return;
    }

    final target = node.target;
    if (target is! MethodInvocation || !isStaticCall(target, 'Logger', 'get')) {
      return;
    }

    final block = node.thisOrAncestorOfType<Block>();
    final statement = node.thisOrAncestorOfType<Statement>();
    if (block != null && statement != null) {
      final index = block.statements.indexOf(statement);
      if (index > 0) {
        final args = target.argumentList.arguments;
        final loggerNameExpr = args.isNotEmpty
            ? argumentExpression(args.first)
            : null;
        if (loggerNameExpr != null) {
          for (var i = 0; i < index; i++) {
            if (_isConfigureForLogger(block.statements[i], loggerNameExpr)) {
              return;
            }
          }
        }
      }
    }

    rule.reportAtNode(node);
  }

  bool _isConfigureForLogger(
    final Statement stmt,
    final Expression loggerNameExpr,
  ) {
    if (stmt is! ExpressionStatement) {
      return false;
    }
    final expr = stmt.expression;
    if (expr is! MethodInvocation ||
        !isStaticCall(expr, 'Logger', 'configure')) {
      return false;
    }
    final args = expr.argumentList.arguments;
    if (args.isEmpty) {
      return false;
    }
    final configLoggerName = argumentExpression(args.first);
    if (configLoggerName == null) {
      return false;
    }
    if (loggerNameExpr is SimpleStringLiteral &&
        configLoggerName is SimpleStringLiteral) {
      return loggerNameExpr.value == configLoggerName.value;
    }
    return loggerNameExpr.toSource() == configLoggerName.toSource();
  }
}
