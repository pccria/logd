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
    registry.addAssignmentExpression(this, _Visitor(this));
  }
}

final class _Visitor extends SimpleAstVisitor<void> {
  _Visitor(this.rule);

  final DocumentRetainedAcrossCycles rule;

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

    // Check if assigned to a field (instance or static — both retain
    // the arena-owned object beyond its log cycle).
    final left = node.leftHandSide;
    if (left is SimpleIdentifier) {
      var element = node.writeElement ?? left.element;
      if (element is PropertyAccessorElement) {
        element = element.variable;
      }
      if (element is FieldElement || element is TopLevelVariableElement) {
        rule.reportAtNode(node);
        return;
      }
    }

    // Check if captured in a closure.
    final enclosingBody = enclosingFunctionBody(node);
    if (enclosingBody != null) {
      final method = enclosingMethod(node);
      if (method != null && enclosingBody != method.body) {
        rule.reportAtNode(node);
      }
    }
  }
}
