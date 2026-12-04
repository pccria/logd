// Copyright (c) 2026, Pooria Askari Moqaddam. All rights reserved.
// Use of this source code is governed by a BSD-3-Clause license that can be
// found in the LICENSE file.

// ignore_for_file: comment_references

/// Rule E3 — `logd_avoid_deprecated_satellite_api`.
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

/// **E3** — Fires when deprecated `v0.2.0` satellite APIs are called:
/// - `ToonEncoder.extractPreamble(bytes)` (migrate to `ToonSchema.parseBytes`)
/// - `SqliteHandler.queryLogs(...)` / `SqliteSink.queryLogs(...)` (migrate to
///   `.query()` builder)
final class AvoidDeprecatedSatelliteApi extends AnalysisRule {
  /// Creates an [AvoidDeprecatedSatelliteApi] rule.
  AvoidDeprecatedSatelliteApi()
    : super(
        name: code.lowerCaseName,
        description:
            'Flag calls to deprecated v0.2.0 satellite helper APIs such as '
            'ToonEncoder.extractPreamble and SqliteHandler.queryLogs.',
      );

  /// Diagnostic code reported by [AvoidDeprecatedSatelliteApi].
  static const LintCode code = LintCode(
    'logd_avoid_deprecated_satellite_api',
    'Deprecated logd satellite API called. Migrate to the v0.2.0 '
        'replacement (ToonSchema.parseBytes or SqliteHandler.query()).',
    correctionMessage:
        'Replace extractPreamble() with '
        'ToonSchema.parseBytes(bytes)?.toPreamble() or queryLogs() with '
        'query().',
    severity: DiagnosticSeverity.INFO,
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

  /// Returns `true` if [node] invokes `ToonEncoder.extractPreamble(...)` from
  /// `package:logd_toon`.
  static bool isToonExtractPreamble(final MethodInvocation node) {
    if (!isStaticCall(node, 'ToonEncoder', 'extractPreamble')) {
      return false;
    }
    final target = node.target;
    if (target is SimpleIdentifier) {
      final el = target.element;
      if (el != null && !isFromPackage(el, 'logd_toon')) {
        return false;
      }
    }
    return true;
  }

  /// Returns `true` if [node] invokes `queryLogs(...)` on `SqliteHandler` or
  /// `SqliteSink`.
  static bool isSqliteQueryLogs(final MethodInvocation node) {
    if (node.methodName.name != 'queryLogs') {
      return false;
    }
    final targetType = node.realTarget?.staticType;
    if (targetType == null) {
      return false;
    }
    return sqliteHandlerChecker.isAssignableFromType(targetType) ||
        sqliteSinkChecker.isAssignableFromType(targetType);
  }
}

final class _Visitor extends SimpleAstVisitor<void> {
  _Visitor(this.rule);

  final AvoidDeprecatedSatelliteApi rule;

  @override
  void visitMethodInvocation(final MethodInvocation node) {
    if (AvoidDeprecatedSatelliteApi.isToonExtractPreamble(node) ||
        AvoidDeprecatedSatelliteApi.isSqliteQueryLogs(node)) {
      rule.reportAtNode(node);
    }
  }
}

/// Quick-fix replacing `ToonEncoder.extractPreamble(bytes)` with
/// `ToonSchema.parseBytes(bytes)?.toPreamble()`.
final class ReplaceExtractPreambleFix extends ResolvedCorrectionProducer {
  /// Creates a [ReplaceExtractPreambleFix] correction producer.
  ReplaceExtractPreambleFix({required super.context});

  static const _fixKind = FixKind(
    'logd.fix.replaceExtractPreamble',
    DartFixKindPriority.standard,
    'Replace with ToonSchema.parseBytes(...)?.toPreamble()',
  );

  @override
  CorrectionApplicability get applicability =>
      CorrectionApplicability.acrossSingleFile;

  @override
  FixKind get fixKind => _fixKind;

  @override
  Future<void> compute(final ChangeBuilder builder) async {
    final invocation = node.thisOrAncestorOfType<MethodInvocation>();
    if (invocation == null ||
        !AvoidDeprecatedSatelliteApi.isToonExtractPreamble(invocation)) {
      return;
    }

    final args = invocation.argumentList.arguments;
    if (args.length != 1) {
      return;
    }
    final bytesExpr = args.first.toSource();
    final replacement = 'ToonSchema.parseBytes($bytesExpr)?.toPreamble()';

    await builder.addDartFileEdit(file, (final fileBuilder) {
      fileBuilder.addSimpleReplacement(
        SourceRange(invocation.offset, invocation.length),
        replacement,
      );
    });
  }
}
