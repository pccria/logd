// Copyright (c) 2026, Pooria Askari Moqaddam. All rights reserved.
// Use of this source code is governed by a BSD-3-Clause license that can be
// found in the LICENSE file.

// ignore_for_file: comment_references

/// Rule E1 — `logd_dio_empty_redaction`.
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

/// **E1** — Fires when `LogdDioOptions` is constructed with an empty
/// `sensitiveHeaders`, `sensitiveQueryParams`, or `sensitiveBodyKeys`
/// collection literal while header or body logging remains active.
///
/// Explicitly passing an empty redaction set disables credential masking and
/// risks leaking `Authorization` tokens, session cookies, and API keys into
/// logs or cURL commands.
final class DioEmptyRedaction extends AnalysisRule {
  /// Creates a [DioEmptyRedaction] rule.
  DioEmptyRedaction()
    : super(
        name: code.lowerCaseName,
        description:
            'Flag empty sensitive redaction sets in LogdDioOptions when '
            'header or body logging is enabled.',
      );

  /// Diagnostic code reported by [DioEmptyRedaction].
  static const LintCode code = LintCode(
    'logd_dio_empty_redaction',
    'Empty redaction set in LogdDioOptions disables credential masking '
        'for sensitive headers, query parameters, or body keys.',
    correctionMessage:
        'Use LogdDioOptions.defaultSensitiveHeaders / defaultSensitiveQueryParams '
        '/ defaultSensitiveBodyKeys instead of an empty set.',
    severity: DiagnosticSeverity.WARNING,
  );

  /// Mapping from `LogdDioOptions` redaction parameter names to their safe
  /// default static constants.
  static const redactionDefaults = <String, String>{
    'sensitiveHeaders': 'LogdDioOptions.defaultSensitiveHeaders',
    'sensitiveQueryParams': 'LogdDioOptions.defaultSensitiveQueryParams',
    'sensitiveBodyKeys': 'LogdDioOptions.defaultSensitiveBodyKeys',
  };

  @override
  DiagnosticCode get diagnosticCode => code;

  @override
  void registerNodeProcessors(
    final RuleVisitorRegistry registry,
    final RuleContext context,
  ) {
    registry.addInstanceCreationExpression(this, _Visitor(this));
  }
}

final class _Visitor extends SimpleAstVisitor<void> {
  _Visitor(this.rule);

  final DioEmptyRedaction rule;

  @override
  void visitInstanceCreationExpression(final InstanceCreationExpression node) {
    final type = node.staticType;
    if (type == null || !logdDioOptionsChecker.isAssignableFromType(type)) {
      return;
    }

    final args = node.argumentList;
    final logReqHeaders = _boolArgValue(args, 'logRequestHeaders') ?? true;
    final logRespHeaders = _boolArgValue(args, 'logResponseHeaders') ?? false;
    final logReqBody = _boolArgValue(args, 'logRequestBody') ?? true;
    final logRespBody = _boolArgValue(args, 'logResponseBody') ?? true;

    for (final param in DioEmptyRedaction.redactionDefaults.keys) {
      final named = namedArg(args, param);
      if (named == null || !_isEmptyCollectionLiteral(named.value)) {
        continue;
      }
      if (param == 'sensitiveHeaders' && !logReqHeaders && !logRespHeaders) {
        continue;
      }
      if (param == 'sensitiveBodyKeys' && !logReqBody && !logRespBody) {
        continue;
      }
      rule.reportAtNode(named.node);
    }
  }

  static bool? _boolArgValue(final ArgumentList args, final String name) {
    final expr = namedArg(args, name)?.value;
    if (expr is BooleanLiteral) {
      return expr.value;
    }
    return null;
  }

  static bool _isEmptyCollectionLiteral(final Expression expr) =>
      expr is SetOrMapLiteral && expr.elements.isEmpty;
}

/// Quick-fix restoring the matching `LogdDioOptions.defaultSensitive*` constant
/// in place of an empty collection literal.
final class RestoreSensitiveDefaultsFix extends ResolvedCorrectionProducer {
  /// Creates a [RestoreSensitiveDefaultsFix] correction producer.
  RestoreSensitiveDefaultsFix({required super.context});

  static const _fixKind = FixKind(
    'logd.fix.restoreSensitiveDefaults',
    DartFixKindPriority.standard,
    'Restore default sensitive redaction set',
  );

  @override
  CorrectionApplicability get applicability =>
      CorrectionApplicability.acrossSingleFile;

  @override
  FixKind get fixKind => _fixKind;

  @override
  Future<void> compute(final ChangeBuilder builder) async {
    final args = node.thisOrAncestorOfType<ArgumentList>();
    if (args == null) {
      return;
    }

    final offset = diagnostic?.offset ?? node.offset;
    for (final entry in DioEmptyRedaction.redactionDefaults.entries) {
      final match = namedArg(args, entry.key);
      if (match == null) {
        continue;
      }
      if (offset >= match.node.offset && offset <= match.node.end) {
        final expr = match.value;
        await builder.addDartFileEdit(file, (final fileBuilder) {
          fileBuilder.addSimpleReplacement(
            SourceRange(expr.offset, expr.length),
            entry.value,
          );
        });
        return;
      }
    }
  }
}
