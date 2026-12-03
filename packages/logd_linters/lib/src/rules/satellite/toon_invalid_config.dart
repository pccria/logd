// Copyright (c) 2026, Pooria Askari Moqaddam. All rights reserved.
// Use of this source code is governed by a BSD-3-Clause license that can be
// found in the LICENSE file.

// ignore_for_file: deprecated_member_use

/// Rule E2 — `logd_toon_invalid_config`.
library;

import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/error/error.dart' hide LintCode;
import 'package:analyzer/error/listener.dart';
import 'package:custom_lint_builder/custom_lint_builder.dart';

import '../../utils/ast_helpers.dart';
import '../../utils/type_checkers.dart';

/// **E2** — Fires when `ToonFormatter`, `ToonFileHandler`, or
/// `ToonFileHandler.async` is configured with an invalid compile-time constant
/// `delimiter` (empty or containing newline characters) or `maxDepth` (`< 1`).
///
/// Surfaces invalid TOON configurations at edit time instead of triggering a
/// runtime `ArgumentError` or `AssertionError` during logging setup.
class ToonInvalidConfig extends DartLintRule {
  /// Creates a [ToonInvalidConfig] rule.
  const ToonInvalidConfig() : super(code: _code);

  static const LintCode _code = LintCode(
    name: 'logd_toon_invalid_config',
    problemMessage:
        'Invalid TOON configuration: delimiter must be non-empty without '
        'newlines, and maxDepth must be >= 1.',
    correctionMessage:
        "Use a valid delimiter (e.g. '\\t') and set maxDepth >= 1.",
    errorSeverity: ErrorSeverity.ERROR,
  );

  @override
  void run(
    final CustomLintResolver resolver,
    final ErrorReporter reporter,
    final CustomLintContext context,
  ) {
    context.registry.addInstanceCreationExpression((final node) {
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
      _validateArgs(node.argumentList, reporter);
    });

    context.registry.addMethodInvocation((final node) {
      if (!isStaticCall(node, 'ToonFileHandler', 'async')) {
        return;
      }
      final target = node.target;
      if (target is SimpleIdentifier) {
        final libUri = target.element?.library?.uri.toString();
        if (libUri != null && !libUri.startsWith('package:logd_toon/')) {
          return;
        }
      }
      _validateArgs(node.argumentList, reporter);
    });
  }

  void _validateArgs(final ArgumentList args, final ErrorReporter reporter) {
    final delimArg = namedArg(args, 'delimiter');
    if (delimArg != null) {
      final expr = delimArg.expression;
      if (expr is SimpleStringLiteral) {
        final value = expr.value;
        if (value.isEmpty || value.contains('\n') || value.contains('\r')) {
          reporter.atNode(delimArg, _code);
        }
      }
    }

    final depthArg = namedArg(args, 'maxDepth');
    if (depthArg != null) {
      final intVal = _extractIntLiteral(depthArg.expression);
      if (intVal != null && intVal < 1) {
        reporter.atNode(depthArg, _code);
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
