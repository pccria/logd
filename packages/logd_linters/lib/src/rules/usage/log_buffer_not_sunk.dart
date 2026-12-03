// Copyright (c) 2026, Pooria Askari Moqaddam. All rights reserved.
// Use of this source code is governed by a BSD-3-Clause license that can be
// found in the LICENSE file.

// ignore_for_file: comment_references

/// Rule C3 — `logd_log_buffer_not_sunk`.
library;

import 'package:analysis_server_plugin/edit/dart/correction_producer.dart';
import 'package:analysis_server_plugin/edit/dart/dart_fix_kind_priority.dart';
import 'package:analyzer/analysis_rule/analysis_rule.dart';
import 'package:analyzer/analysis_rule/rule_context.dart';
import 'package:analyzer/analysis_rule/rule_visitor_registry.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/error/error.dart';
import 'package:analyzer_plugin/utilities/change_builder/change_builder_core.dart';
import 'package:analyzer_plugin/utilities/fixes/fixes.dart';

import '../../utils/ast_helpers.dart';
import '../../utils/type_checkers.dart';

/// **C3** — Fires when a `LogBuffer` is obtained in a local function scope
/// without a visible `sink()` call (or ownership transfer via `return`).
///
/// An un-sunk buffer relies on GC finalization and may silently drop data
/// if `autoSinkBuffer` is `false`. Explicit `sink()` is always preferred.
final class LogBufferNotSunk extends AnalysisRule {
  /// Creates a [LogBufferNotSunk] rule.
  LogBufferNotSunk()
    : super(
        name: code.lowerCaseName,
        description:
            'Require local LogBuffer instances to call sink() before leaving '
            'scope.',
      );

  /// Diagnostic code reported by [LogBufferNotSunk].
  static const LintCode code = LintCode(
    'logd_log_buffer_not_sunk',
    'LogBuffer obtained from logger.buffer() was never sunk. '
        'Call buf.sink() to flush the buffer and prevent data loss.',
    correctionMessage: "Add 'buf.sink();' before the buffer goes out of scope.",
    severity: DiagnosticSeverity.WARNING,
  );

  @override
  DiagnosticCode get diagnosticCode => code;

  @override
  void registerNodeProcessors(
    final RuleVisitorRegistry registry,
    final RuleContext context,
  ) {
    registry.addCompilationUnit(
      this,
      UnconsumedVariableVisitor(
        matchesType: logBufferChecker.isAssignableFromType,
        consumedMethods: const {'sink'},
        onUnconsumed: reportAtNode,
      ),
    );
  }
}

/// Quick-fix appending a `.sink()` call before the local scope exits.
final class SinkBufferFix extends ResolvedCorrectionProducer {
  /// Creates a [SinkBufferFix] correction producer.
  SinkBufferFix({required super.context});

  static const _fixKind = FixKind(
    'logd.fix.sinkBuffer',
    DartFixKindPriority.standard,
    "Add 'sink()' call before leaving scope",
  );

  @override
  CorrectionApplicability get applicability =>
      CorrectionApplicability.singleLocation;

  @override
  FixKind get fixKind => _fixKind;

  @override
  Future<void> compute(final ChangeBuilder builder) async {
    final variable = node.thisOrAncestorOfType<VariableDeclaration>();
    if (variable == null) {
      return;
    }

    await insertConsumeCall(
      node: variable,
      file: file,
      lineInfo: unitResult.lineInfo,
      builder: builder,
      statementText: '${variable.name.lexeme}.sink();',
    );
  }
}
