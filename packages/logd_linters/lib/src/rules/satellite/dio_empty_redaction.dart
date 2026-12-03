// Copyright (c) 2026, Pooria Askari Moqaddam. All rights reserved.
// Use of this source code is governed by a BSD-3-Clause license that can be
// found in the LICENSE file.

// ignore_for_file: deprecated_member_use

/// Rule E1 — `logd_dio_empty_redaction`.
library;

import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/error/error.dart' hide LintCode;
import 'package:analyzer/error/listener.dart';
import 'package:custom_lint_builder/custom_lint_builder.dart';

import '../../utils/ast_helpers.dart';
import '../../utils/type_checkers.dart';

/// **E1** — Fires when `LogdDioOptions` is constructed with an empty
/// `sensitiveHeaders`, `sensitiveQueryParams`, or `sensitiveBodyKeys`
/// collection literal while header or body logging remains active.
///
/// Explicitly passing an empty redaction set disables credential masking and
/// risks leaking `Authorization` tokens, session cookies, and API keys into
/// logs or cURL commands.
class DioEmptyRedaction extends DartLintRule {
  /// Creates a [DioEmptyRedaction] rule.
  const DioEmptyRedaction() : super(code: _code);

  static const LintCode _code = LintCode(
    name: 'logd_dio_empty_redaction',
    problemMessage:
        'Empty redaction set in LogdDioOptions disables credential masking '
        'for sensitive headers, query parameters, or body keys.',
    correctionMessage:
        'Use LogdDioOptions.defaultSensitiveHeaders / defaultSensitiveQueryParams '
        '/ defaultSensitiveBodyKeys instead of an empty set.',
    errorSeverity: ErrorSeverity.WARNING,
  );

  static const _redactionDefaults = <String, String>{
    'sensitiveHeaders': 'LogdDioOptions.defaultSensitiveHeaders',
    'sensitiveQueryParams': 'LogdDioOptions.defaultSensitiveQueryParams',
    'sensitiveBodyKeys': 'LogdDioOptions.defaultSensitiveBodyKeys',
  };

  @override
  void run(
    final CustomLintResolver resolver,
    final ErrorReporter reporter,
    final CustomLintContext context,
  ) {
    context.registry.addInstanceCreationExpression((final node) {
      final type = node.staticType;
      if (type == null || !logdDioOptionsChecker.isAssignableFromType(type)) {
        return;
      }

      final args = node.argumentList;
      final logReqHeaders = _boolArgValue(args, 'logRequestHeaders') ?? true;
      final logRespHeaders = _boolArgValue(args, 'logResponseHeaders') ?? false;
      final logReqBody = _boolArgValue(args, 'logRequestBody') ?? true;
      final logRespBody = _boolArgValue(args, 'logResponseBody') ?? true;

      for (final param in _redactionDefaults.keys) {
        final named = namedArg(args, param);
        if (named == null || !_isEmptyCollectionLiteral(named.expression)) {
          continue;
        }
        if (param == 'sensitiveHeaders' && !logReqHeaders && !logRespHeaders) {
          continue;
        }
        if (param == 'sensitiveBodyKeys' && !logReqBody && !logRespBody) {
          continue;
        }
        reporter.atNode(named, _code);
      }
    });
  }

  static bool? _boolArgValue(final ArgumentList args, final String name) {
    final arg = namedArg(args, name);
    if (arg != null && arg.expression is BooleanLiteral) {
      return (arg.expression as BooleanLiteral).value;
    }
    return null;
  }

  static bool _isEmptyCollectionLiteral(final Expression expr) =>
      expr is SetOrMapLiteral && expr.elements.isEmpty;

  @override
  List<Fix> getFixes() => [_RestoreSensitiveDefaultsFix()];
}

class _RestoreSensitiveDefaultsFix extends DartFix {
  @override
  void run(
    final CustomLintResolver resolver,
    final ChangeReporter reporter,
    final CustomLintContext context,
    final AnalysisError analysisError,
    final List<AnalysisError> others,
  ) {
    context.registry.addNamedExpression((final node) {
      if (!analysisError.sourceRange.intersects(node.sourceRange)) {
        return;
      }
      final param = node.name.label.name;
      final defaultExpr = DioEmptyRedaction._redactionDefaults[param];
      if (defaultExpr == null) {
        return;
      }

      reporter
          .createChangeBuilder(message: "Restore '$defaultExpr'", priority: 80)
          .addDartFileEdit((final builder) {
            builder.addSimpleReplacement(
              node.expression.sourceRange,
              defaultExpr,
            );
          });
    });
  }
}
