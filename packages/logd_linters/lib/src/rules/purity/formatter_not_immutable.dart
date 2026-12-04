// Copyright (c) 2026, Pooria Askari Moqaddam. All rights reserved.
// Use of this source code is governed by a BSD-3-Clause license that can be
// found in the LICENSE file.

// ignore_for_file: comment_references

/// Rule B3 — `logd_formatter_not_immutable`.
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

/// **B3** — Fires when a class implementing `LogFormatter` is not annotated
/// with `@immutable` or contains non-`final` instance fields.
///
/// Formatters must be stateless and `@immutable`. A formatter instance is
/// shared across all log cycles for the same `Handler`; mutable state would
/// create data races in concurrent or isolate-based logging.
///
/// > **Arena Exception**: `StandardDocument` and `ArenaDocument` on
/// > the `arena_refinement` branch deliberately drop `@immutable`. This rule
/// > excludes those classes to avoid false positives on internal logd code.
///
/// ### Bad
/// ```dart
/// class StatefulFormatter implements LogFormatter {
///   int _callCount = 0; // ← B3: mutable state
///   // ...
/// }
/// ```
///
/// ### Good
/// ```dart
/// @immutable
/// class StructuredFormatter implements LogFormatter {
///   const StructuredFormatter({required this.metadata});
///   @override
///   final Set<LogMetadata> metadata; // ✓ final
/// }
/// ```
final class FormatterNotImmutable extends AnalysisRule {
  /// Creates a [FormatterNotImmutable] rule.
  FormatterNotImmutable()
    : super(
        name: code.lowerCaseName,
        description:
            'Require LogFormatter implementations to be @immutable with final '
            'fields.',
      );

  /// Diagnostic code reported by [FormatterNotImmutable].
  static const LintCode code = LintCode(
    'logd_formatter_not_immutable',
    'LogFormatter implementations must be @immutable with only final '
        'fields. Mutable state creates data races in shared formatter '
        'instances.',
    correctionMessage:
        'Add @immutable and make all instance fields final. '
        'Pass configuration through constructor parameters.',
    severity: DiagnosticSeverity.WARNING,
  );

  /// Internal logd class names that are exempt from this rule.
  static const _arenaExemptions = {'StandardDocument', 'ArenaDocument'};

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

  final FormatterNotImmutable rule;

  @override
  void visitClassDeclaration(final ClassDeclaration node) {
    final element = node.declaredFragment?.element;
    if (element == null) {
      return;
    }

    if (!logFormatterChecker.isSuperOf(element)) {
      return;
    }
    if (FormatterNotImmutable._arenaExemptions.contains(element.name)) {
      return;
    }

    if (!hasImmutableAnnotation(node) || hasMutableFields(node)) {
      rule.reportAtToken(node.namePart.typeName);
    }
  }
}

/// Quick-fix adding `@immutable`, importing `package:meta/meta.dart`, and
/// marking mutable formatter fields `final`.
final class MakeFormatterImmutableFix extends ResolvedCorrectionProducer {
  /// Creates a [MakeFormatterImmutableFix] correction producer.
  MakeFormatterImmutableFix({required super.context});

  static const _fixKind = FixKind(
    'logd.fix.makeFormatterImmutable',
    DartFixKindPriority.standard,
    'Make formatter class immutable',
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
