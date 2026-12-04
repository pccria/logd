// Copyright (c) 2026, Pooria Askari Moqaddam. All rights reserved.
// Use of this source code is governed by a BSD-3-Clause license that can be
// found in the LICENSE file.

// ignore_for_file: comment_references

/// Rule A3 — `logd_checkout_without_release`.
library;

import 'package:analyzer/analysis_rule/analysis_rule.dart';
import 'package:analyzer/analysis_rule/rule_context.dart';
import 'package:analyzer/analysis_rule/rule_visitor_registry.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/error/error.dart';

import '../../utils/ast_helpers.dart';
import '../../utils/type_checkers.dart';

/// **A3** — Fires when a `checkout*()` call result is stored in a local
/// variable that has no corresponding `release()` or `releaseRecursive()`
/// call visible in the same scope.
///
/// Most common in test code that manually exercises the pipeline.
///
/// ### Bad
/// ```dart
/// test('renders header', () {
///   final doc = factory.checkoutDocument(); // ← A3: no release
///   // ...assertions...
/// });
/// ```
///
/// ### Good
/// ```dart
/// test('renders header', () {
///   final doc = factory.checkoutDocument();
///   try {
///     // ...assertions...
///   } finally {
///     doc.releaseRecursive(factory); // ✓
///   }
/// });
/// ```
///
/// > **Note**: This rule performs a simple single-function scan (it does not
/// > trace cross-call-site dataflow). It may produce false negatives when the
/// > release happens in a helper method.
final class CheckoutWithoutRelease extends AnalysisRule {
  /// Creates a [CheckoutWithoutRelease] rule.
  CheckoutWithoutRelease()
    : super(
        name: code.lowerCaseName,
        description:
            'Warn when a checked-out arena object has no visible release() '
            'or releaseRecursive() call in the same scope.',
      );

  /// Diagnostic code reported by [CheckoutWithoutRelease].
  static const LintCode code = LintCode(
    'logd_checkout_without_release',
    'A checked-out LogDocument has no visible releaseRecursive() call '
        'in this scope. This may cause arena pool exhaustion.',
    correctionMessage:
        'Call doc.releaseRecursive(factory) in a finally block after use.',
    severity: DiagnosticSeverity.WARNING,
  );

  /// Names of all factory checkout methods that return pooled arena objects.
  static const _checkoutMethods = {
    'checkoutDocument',
    'checkoutHeader',
    'checkoutMessage',
    'checkoutError',
    'checkoutFooter',
    'checkoutMetadata',
    'checkoutBox',
    'checkoutIndentation',
    'checkoutGroup',
    'checkoutDecorated',
    'checkoutParagraph',
    'checkoutRow',
    'checkoutSection',
    'checkoutFiller',
    'checkoutMap',
    'checkoutList',
    'checkoutAlignment',
    'checkoutTable',
    'checkoutTableRow',
    'checkoutTableCell',
    'checkoutPhysicalDocument',
    'checkoutPhysicalLine',
  };

  @override
  DiagnosticCode get diagnosticCode => code;

  @override
  void registerNodeProcessors(
    final RuleVisitorRegistry registry,
    final RuleContext context,
  ) {
    final path = context.definingUnit.file.path;
    if (isInternalLogdSrcFile(path)) {
      return;
    }
    registry.addCompilationUnit(this, _Visitor(this));
  }
}

final class _Visitor extends RecursiveAstVisitor<void> {
  _Visitor(this.rule);

  final CheckoutWithoutRelease rule;

  // Track checkouts for each active function body scope using a stack.
  final List<Map<String, MethodInvocation>> _scopes = [];

  void _enterScope() {
    _scopes.add({});
  }

  void _exitScope() {
    if (_scopes.isNotEmpty) {
      final checkouts = _scopes.removeLast();
      for (final entry in checkouts.entries) {
        rule.reportAtNode(entry.value);
      }
    }
  }

  @override
  void visitBlockFunctionBody(final BlockFunctionBody node) {
    _enterScope();
    try {
      super.visitBlockFunctionBody(node);
    } finally {
      _exitScope();
    }
  }

  @override
  void visitExpressionFunctionBody(final ExpressionFunctionBody node) {
    _enterScope();
    try {
      super.visitExpressionFunctionBody(node);
    } finally {
      _exitScope();
    }
  }

  @override
  void visitVariableDeclaration(final VariableDeclaration node) {
    super.visitVariableDeclaration(node);

    final init = node.initializer;
    if (init is! MethodInvocation) {
      return;
    }
    if (!CheckoutWithoutRelease._checkoutMethods.contains(
      init.methodName.name,
    )) {
      return;
    }

    final targetType = init.target?.staticType;
    if (targetType != null) {
      if (standardPipelineFactoryChecker.isAssignableFromType(targetType) ||
          !logPipelineFactoryChecker.isAssignableFromType(targetType)) {
        return;
      }
    }

    if (_scopes.isNotEmpty) {
      _scopes.last[node.name.lexeme] = init;
    }
  }

  @override
  void visitMethodInvocation(final MethodInvocation node) {
    super.visitMethodInvocation(node);

    final name = node.methodName.name;
    if (name != 'releaseRecursive' && name != 'release') {
      return;
    }

    final target = node.realTarget;
    if (target is SimpleIdentifier && _removeVar(target.name)) {
      return;
    }

    // Also handle `final doc = factory.checkoutDocument()..release*(factory);`.
    final cascade = node.parent;
    if (cascade is CascadeExpression && cascade.parent is VariableDeclaration) {
      final decl = cascade.parent! as VariableDeclaration;
      if (_removeVar(decl.name.lexeme)) {
        return;
      }
    }

    // Also handle `factory.release(doc)` / `factory.releaseRecursive(doc)`.
    if (node.argumentList.arguments.isNotEmpty) {
      final firstArg = argumentExpression(node.argumentList.arguments.first);
      if (firstArg is SimpleIdentifier) {
        _removeVar(firstArg.name);
      }
    }
  }

  @override
  void visitReturnStatement(final ReturnStatement node) {
    final expr = node.expression;
    if (expr is SimpleIdentifier) {
      _removeVar(expr.name);
    } else if (expr is AwaitExpression && expr.expression is SimpleIdentifier) {
      _removeVar((expr.expression as SimpleIdentifier).name);
    }
    super.visitReturnStatement(node);
  }

  bool _removeVar(final String varName) {
    // Search from the innermost scope outwards.
    for (var i = _scopes.length - 1; i >= 0; i--) {
      if (_scopes[i].containsKey(varName)) {
        _scopes[i].remove(varName);
        return true;
      }
    }
    return false;
  }
}
