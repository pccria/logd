// Copyright (c) 2026, Pooria Askari Moqaddam. All rights reserved.
// Use of this source code is governed by a BSD-3-Clause license that can be
// found in the LICENSE file.

// ignore_for_file: comment_references

/// Rule E2 — `logd_toon_invalid_config`.
library;

import 'package:analyzer/analysis_rule/analysis_rule.dart';
import 'package:analyzer/analysis_rule/rule_context.dart';
import 'package:analyzer/analysis_rule/rule_visitor_registry.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/error/error.dart';

import '../../utils/ast_helpers.dart';
import '../../utils/type_checkers.dart';

/// **E2** — Fires when `ToonFormatter`, `ToonFileHandler`, or
/// `ToonFileHandler.async` is configured with an invalid compile-time constant
/// `delimiter` (empty or containing newline characters) or `maxDepth` (`< 1`).
///
/// Surfaces invalid TOON configurations at edit time instead of triggering a
/// runtime `ArgumentError` or `AssertionError` during logging setup.
final class ToonInvalidConfig extends AnalysisRule {
  /// Creates a [ToonInvalidConfig] rule.
  ToonInvalidConfig()
    : super(
        name: code.lowerCaseName,
        description:
            'Flag invalid constant delimiter or maxDepth arguments on '
            'ToonFormatter and ToonFileHandler.',
      );

  /// Diagnostic code reported by [ToonInvalidConfig].
  static const LintCode code = LintCode(
    'logd_toon_invalid_config',
    'Invalid TOON configuration: delimiter must be non-empty without '
        'newlines, and maxDepth must be >= 1.',
    correctionMessage:
        "Use a valid delimiter (e.g. '\\t') and set maxDepth >= 1.",
    severity: DiagnosticSeverity.ERROR,
  );

  @override
  DiagnosticCode get diagnosticCode => code;

  @override
  void registerNodeProcessors(
    final RuleVisitorRegistry registry,
    final RuleContext context,
  ) {
    final visitor = _Visitor(this);
    registry
      ..addInstanceCreationExpression(this, visitor)
      ..addMethodInvocation(this, visitor);
  }
}

final class _Visitor extends SimpleAstVisitor<void> {
  _Visitor(this.rule);

  final ToonInvalidConfig rule;

  @override
  void visitInstanceCreationExpression(final InstanceCreationExpression node) {
    final type = node.staticType;
    if (type == null) {
      return;
    }
    final isToon =
        toonFormatterChecker.isAssignableFromType(type) ||
        toonFileHandlerChecker.isAssignableFromType(type);
    if (!isToon) {
      return;
    }
    _validateArgs(node.argumentList);
  }

  @override
  void visitMethodInvocation(final MethodInvocation node) {
    if (!isStaticCall(node, 'ToonFileHandler', 'async')) {
      return;
    }
    final target = node.target;
    if (target is SimpleIdentifier) {
      final el = target.element;
      if (el != null && !isFromPackage(el, 'logd_toon')) {
        return;
      }
    }
    _validateArgs(node.argumentList);
  }

  void _validateArgs(final ArgumentList args) {
    final delimArg = namedArg(args, 'delimiter');
    if (delimArg != null) {
      final expr = delimArg.argumentExpression;
      if (expr is SimpleStringLiteral) {
        final value = expr.value;
        if (value.isEmpty || value.contains('\n') || value.contains('\r')) {
          rule.reportAtNode(delimArg);
        }
      }
    }

    final depthArg = namedArg(args, 'maxDepth');
    if (depthArg != null) {
      final intVal = _extractIntLiteral(depthArg.argumentExpression);
      if (intVal != null && intVal < 1) {
        rule.reportAtNode(depthArg);
      }
    }
  }

  static int? _extractIntLiteral(final Expression expr) {
    if (expr is IntegerLiteral) {
      return expr.value;
    }
    if (expr is PrefixExpression && expr.operator.lexeme == '-') {
      final inner = expr.operand;
      if (inner is IntegerLiteral && inner.value != null) {
        return -inner.value!;
      }
    }
    return null;
  }
}
