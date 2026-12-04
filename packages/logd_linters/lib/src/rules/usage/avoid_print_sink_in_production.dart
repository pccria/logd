// Copyright (c) 2026, Pooria Askari Moqaddam. All rights reserved.
// Use of this source code is governed by a BSD-3-Clause license that can be
// found in the LICENSE file.

// ignore_for_file: comment_references

/// Rule C1 — `logd_avoid_print_sink_in_production`.
library;

import 'package:analysis_server_plugin/edit/dart/correction_producer.dart';
import 'package:analysis_server_plugin/edit/dart/dart_fix_kind_priority.dart';
import 'package:analyzer/analysis_rule/analysis_rule.dart';
import 'package:analyzer/analysis_rule/rule_context.dart';
import 'package:analyzer/analysis_rule/rule_visitor_registry.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/error/error.dart';
import 'package:analyzer/source/source_range.dart';
import 'package:analyzer_plugin/utilities/change_builder/change_builder_core.dart';
import 'package:analyzer_plugin/utilities/fixes/fixes.dart';

import '../../utils/ast_helpers.dart';
import '../../utils/type_checkers.dart';

/// **C1** — Fires when `PrintSink` is used as the `sink:` argument to a
/// `Handler` constructor in non-test code.
///
/// `PrintSink` bypasses the full pipeline encoder (no ANSI, no structured
/// output) and calls `print()` directly. It is intended only for quick
/// debugging and test scenarios.
///
/// ### Bad
/// ```dart
/// final handler = Handler(
///   formatter: StructuredFormatter(metadata: {}),
///   sink: PrintSink(), // ← C1
/// );
/// ```
///
/// ### Good
/// ```dart
/// final handler = Handler(
///   formatter: StructuredFormatter(metadata: {}),
///   sink: ConsoleSink(), // ✓ full pipeline, ANSI-aware
/// );
/// ```
final class AvoidPrintSinkInProduction extends AnalysisRule {
  /// Creates an [AvoidPrintSinkInProduction] rule.
  AvoidPrintSinkInProduction()
    : super(
        name: code.lowerCaseName,
        description:
            'Prefer ConsoleSink or FileSink over PrintSink in non-test code.',
      );

  /// Diagnostic code reported by [AvoidPrintSinkInProduction].
  static const LintCode code = LintCode(
    'logd_avoid_print_sink_in_production',
    'PrintSink bypasses the full encoder pipeline and is intended for '
        'debugging only. Use ConsoleSink or FileSink in production code.',
    correctionMessage: "Replace 'PrintSink()' with 'ConsoleSink()'.",
    severity: DiagnosticSeverity.INFO,
  );

  @override
  DiagnosticCode get diagnosticCode => code;

  @override
  void registerNodeProcessors(
    final RuleVisitorRegistry registry,
    final RuleContext context,
  ) {
    final path = context.definingUnit.file.path;
    if (isTestFile(path) || isInternalLogdSrcFile(path)) {
      return;
    }
    registry.addInstanceCreationExpression(this, _Visitor(this));
  }
}

final class _Visitor extends SimpleAstVisitor<void> {
  _Visitor(this.rule);

  final AvoidPrintSinkInProduction rule;

  @override
  void visitInstanceCreationExpression(final InstanceCreationExpression node) {
    final type = node.staticType;
    if (type == null || !printSinkChecker.isExactlyType(type)) {
      return;
    }
    rule.reportAtNode(node);
  }
}

/// Quick-fix replacing `PrintSink()` with `ConsoleSink()`.
final class PrintSinkFix extends ResolvedCorrectionProducer {
  /// Creates a [PrintSinkFix] correction producer.
  PrintSinkFix({required super.context});

  static const _fixKind = FixKind(
    'logd.fix.replacePrintSink',
    DartFixKindPriority.standard,
    "Replace with 'ConsoleSink()'",
  );

  @override
  CorrectionApplicability get applicability =>
      CorrectionApplicability.acrossSingleFile;

  @override
  FixKind get fixKind => _fixKind;

  @override
  Future<void> compute(final ChangeBuilder builder) async {
    final creation = node.thisOrAncestorOfType<InstanceCreationExpression>();
    if (creation == null) {
      return;
    }
    final type = creation.staticType;
    if (type == null || !printSinkChecker.isExactlyType(type)) {
      return;
    }

    final prefix = creation.constructorName.type.importPrefix?.name;
    final ctorPrefix = prefix == null ? '' : '$prefix.';
    final constKeyword = creation.keyword?.lexeme == 'const' ? 'const ' : '';

    await builder.addDartFileEdit(file, (final fileBuilder) {
      fileBuilder.addSimpleReplacement(
        SourceRange(creation.offset, creation.length),
        '$constKeyword${ctorPrefix}ConsoleSink()',
      );
    });
  }
}
