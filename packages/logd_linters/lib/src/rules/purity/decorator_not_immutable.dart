// Copyright (c) 2026, Pooria Askari Moqaddam. All rights reserved.
// Use of this source code is governed by a BSD-3-Clause license that can be
// found in the LICENSE file.

// ignore_for_file: comment_references

/// Rule B2 — `logd_decorator_not_immutable`.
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

/// **B2** — Fires when a class extending a `LogDecorator` subtype
/// (`ContentDecorator`, `StructuralDecorator`, or `VisualDecorator`) is not
/// annotated with `@immutable` or contains non-`final` instance fields.
///
/// Decorators must be `@immutable` per the logd code-style contract. Mutable
/// state in a decorator creates hidden coupling between log cycles and makes
/// concurrent logging unsafe.
///
/// ### Bad
/// ```dart
/// class CountingDecorator extends ContentDecorator {
///   int _count = 0; // ← B2: mutable field
///   // ...
/// }
/// ```
///
/// ### Good
/// ```dart
/// @immutable
/// class PrefixDecorator extends ContentDecorator {
///   const PrefixDecorator({required this.prefix});
///   final String prefix; // ✓ final
/// }
/// ```
final class DecoratorNotImmutable extends AnalysisRule {
  /// Creates a [DecoratorNotImmutable] rule.
  DecoratorNotImmutable()
    : super(
        name: code.lowerCaseName,
        description:
            'Require LogDecorator subclasses to be @immutable with final '
            'fields.',
      );

  /// Diagnostic code reported by [DecoratorNotImmutable].
  static const LintCode code = LintCode(
    'logd_decorator_not_immutable',
    'LogDecorator subclasses must be @immutable with only final fields.',
    correctionMessage:
        'Add @immutable and make all instance fields final. '
        'Extract mutable state into constructor parameters.',
    severity: DiagnosticSeverity.WARNING,
  );

  @override
  DiagnosticCode get diagnosticCode => code;

  @override
  void registerNodeProcessors(
    final RuleVisitorRegistry registry,
    final RuleContext context,
  ) {
    registry.addClassDeclaration(this, _Visitor(this));
  }
}

final class _Visitor extends SimpleAstVisitor<void> {
  _Visitor(this.rule);

  final DecoratorNotImmutable rule;

  @override
  void visitClassDeclaration(final ClassDeclaration node) {
    final element = node.declaredFragment?.element;
    if (element == null) {
      return;
    }

    final isDecorator =
        contentDecoratorChecker.isSuperOf(element) ||
        structuralDecoratorChecker.isSuperOf(element) ||
        visualDecoratorChecker.isSuperOf(element);
    if (!isDecorator) {
      return;
    }

    if (!hasImmutableAnnotation(node) || hasMutableFields(node)) {
      rule.reportAtToken(node.namePart.typeName);
    }
  }
}

/// Quick-fix adding `@immutable`, importing `package:meta/meta.dart`, and
/// marking mutable decorator fields `final`.
final class MakeDecoratorImmutableFix extends ResolvedCorrectionProducer {
  /// Creates a [MakeDecoratorImmutableFix] correction producer.
  MakeDecoratorImmutableFix({required super.context});

  static const _fixKind = FixKind(
    'logd.fix.makeDecoratorImmutable',
    DartFixKindPriority.standard,
    'Make decorator class immutable',
  );

  @override
  CorrectionApplicability get applicability =>
      CorrectionApplicability.singleLocation;

  @override
  FixKind get fixKind => _fixKind;

  @override
  Future<void> compute(final ChangeBuilder builder) async {
    final classDecl = node.thisOrAncestorOfType<ClassDeclaration>();
    if (classDecl == null) {
      return;
    }
    await applyImmutableClassFix(
      classDecl: classDecl,
      lineInfo: unitResult.lineInfo,
      file: file,
      builder: builder,
    );
  }
}
