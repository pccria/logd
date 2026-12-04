// Copyright (c) 2026, Pooria Askari Moqaddam. All rights reserved.
// Use of this source code is governed by a BSD-3-Clause license that can be
// found in the LICENSE file.

// ignore_for_file: comment_references

/// Rule A1 — `logd_document_retained_across_cycles`.
library;

import 'package:analyzer/analysis_rule/analysis_rule.dart';
import 'package:analyzer/analysis_rule/rule_context.dart';
import 'package:analyzer/analysis_rule/rule_visitor_registry.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/error/error.dart';

import '../../utils/ast_helpers.dart';
import '../../utils/type_checkers.dart';

/// **A1** — Fires when a `LogDocument` or `LogNode` value is assigned to an
/// instance field or captured in a closure, which would retain the
/// arena-owned object beyond its log cycle.
///
/// Arena-pooled objects are reset after `releaseRecursive` is called.
/// Retaining a reference causes reading stale / zeroed data.
///
/// ### Bad
/// ```dart
/// class BadFormatter implements LogFormatter {
///   LogDocument? _lastDoc;
///
///   @override
///   void format(LogEntry entry, LogDocument document, LogPipelineFactory f) {
///     _lastDoc = document; // ← A1
///     document.text(entry.message);
///   }
/// }
/// ```
///
/// ### Good
/// ```dart
/// void format(LogEntry entry, LogDocument document, LogPipelineFactory f) {
///   document.text(entry.message); // use only within the call frame
/// }
/// ```
final class DocumentRetainedAcrossCycles extends AnalysisRule {
  /// Creates a [DocumentRetainedAcrossCycles] rule.
  DocumentRetainedAcrossCycles()
    : super(
        name: code.lowerCaseName,
        description:
            'Disallow storing arena-owned LogDocument or LogNode instances '
            'in fields or closures beyond the current log cycle.',
      );

  /// Diagnostic code reported by [DocumentRetainedAcrossCycles].
  static const LintCode code = LintCode(
    'logd_document_retained_across_cycles',
    'A LogDocument or LogNode must not be stored in a field or closure — '
        'arena-owned objects are reset after the log cycle completes.',
    correctionMessage:
        'Use the document only within the format() / decorate() call frame.',
    severity: DiagnosticSeverity.ERROR,
  );

  @override
  DiagnosticCode get diagnosticCode => code;

  @override
  void registerNodeProcessors(
    final RuleVisitorRegistry registry,
    final RuleContext context,
  ) {
    final isTest = isTestFile(context.definingUnit.file.path);
    registry.addAssignmentExpression(this, _Visitor(this, isTest: isTest));
  }
}

final class _Visitor extends SimpleAstVisitor<void> {
  _Visitor(this.rule, {required this.isTest});

  final DocumentRetainedAcrossCycles rule;
  final bool isTest;

  static const _testCallbacks = {
    'setUp',
    'setUpAll',
    'tearDown',
    'tearDownAll',
    'test',
    'testWidgets',
    'group',
  };

  @override
  void visitAssignmentExpression(final AssignmentExpression node) {
    final rightType = node.rightHandSide.staticType;
    if (rightType == null) {
      return;
    }

    final isPooledType =
        logDocumentChecker.isAssignableFromType(rightType) ||
        logNodeChecker.isAssignableFromType(rightType);
    if (!isPooledType) {
      return;
    }

    // Check if assigned to a field or top-level variable (instance, `this.`,
    // `prefix.`, or static — all retain the object beyond its log cycle).
    final left = node.leftHandSide;
    final rawElement = switch (left) {
      SimpleIdentifier() => node.writeElement ?? left.element,
      PropertyAccess() => node.writeElement ?? left.propertyName.element,
      PrefixedIdentifier() => node.writeElement ?? left.identifier.element,
      _ => node.writeElement,
    };
    var element = rawElement;
    if (element is PropertyAccessorElement) {
      element = element.variable;
    }
    if (element is FieldElement) {
      // Attaching a LogNode to another LogNode / LogDocument field builds the
      // current cycle's IR tree and is released recursively with the tree.
      final owner = element.enclosingElement;
      if (logNodeChecker.isAssignableFrom(owner) ||
          logDocumentChecker.isAssignableFrom(owner)) {
        return;
      }
      rule.reportAtNode(node);
      return;
    }
    if (element is TopLevelVariableElement) {
      rule.reportAtNode(node);
      return;
    }

    // Check if captured from an outer function scope inside a nested closure
    // (only flag when the assignment mutates a variable not declared inside
    // that closure itself, skipping standard test lifecycle callbacks).
    final enclosingBody = enclosingFunctionBody(node);
    if (enclosingBody == null) {
      return;
    }
    final enclosingParentBody = enclosingFunctionBody(enclosingBody);
    if (enclosingParentBody == null) {
      return;
    }
    if (isTest && _isTestLifecycleCallback(enclosingBody)) {
      return;
    }
    if (element != null && _isDeclaredWithinClosure(enclosingBody, element)) {
      return;
    }
    rule.reportAtNode(node);
  }

  bool _isTestLifecycleCallback(final FunctionBody closureBody) {
    final parent = closureBody.parent;
    if (parent is FunctionExpression) {
      final argList = parent.parent;
      if (argList is ArgumentList) {
        final call = argList.parent;
        if (call is MethodInvocation &&
            _testCallbacks.contains(call.methodName.name)) {
          return true;
        }
      }
    }
    return false;
  }

  bool _isDeclaredWithinClosure(
    final FunctionBody closureBody,
    final Element target,
  ) {
    final parent = closureBody.parent;
    final FormalParameterList? params = switch (parent) {
      FunctionExpression() => parent.parameters,
      _ => null,
    };
    if (params != null) {
      for (final param in params.parameters) {
        if (param.declaredFragment?.element == target) {
          return true;
        }
      }
    }
    final finder = _LocalDeclarationFinder(target);
    closureBody.accept(finder);
    return finder.found;
  }
}

final class _LocalDeclarationFinder extends RecursiveAstVisitor<void> {
  _LocalDeclarationFinder(this.target);

  final Element target;
  bool found = false;

  @override
  void visitVariableDeclaration(final VariableDeclaration node) {
    if (node.declaredFragment?.element == target) {
      found = true;
      return;
    }
    super.visitVariableDeclaration(node);
  }
}
