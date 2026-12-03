// Copyright (c) 2026, Pooria Askari Moqaddam. All rights reserved.
// Use of this source code is governed by a BSD-3-Clause license that can be
// found in the LICENSE file.

// ignore_for_file: deprecated_member_use

/// Rule E3 — `logd_avoid_deprecated_satellite_api`.
library;

import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/error/error.dart' hide LintCode;
import 'package:analyzer/error/listener.dart';
import 'package:custom_lint_builder/custom_lint_builder.dart';

import '../../utils/ast_helpers.dart';
import '../../utils/type_checkers.dart';

/// **E3** — Fires when deprecated `v0.2.0` satellite APIs are called:
/// - `ToonEncoder.extractPreamble(bytes)` (migrate to `ToonSchema.parseBytes`)
/// - `SqliteHandler.queryLogs(...)` / `SqliteSink.queryLogs(...)` (migrate to
///   `.query()` builder)
class AvoidDeprecatedSatelliteApi extends DartLintRule {
  /// Creates an [AvoidDeprecatedSatelliteApi] rule.
  const AvoidDeprecatedSatelliteApi() : super(code: _code);

  static const LintCode _code = LintCode(
    name: 'logd_avoid_deprecated_satellite_api',
    problemMessage:
        'Deprecated logd satellite API called. Migrate to the v0.2.0 '
        'replacement (ToonSchema.parseBytes or SqliteHandler.query()).',
    correctionMessage:
        'Replace extractPreamble() with ToonSchema.parseBytes(bytes)?.toPreamble() '
        'or queryLogs() with query().',
    errorSeverity: ErrorSeverity.INFO,
  );

  @override
  void run(
    final CustomLintResolver resolver,
    final ErrorReporter reporter,
    final CustomLintContext context,
  ) {
    context.registry.addMethodInvocation((final node) {
      if (_isToonExtractPreamble(node) || _isSqliteQueryLogs(node)) {
        reporter.atNode(node, _code);
      }
    });
  }

  static bool _isToonExtractPreamble(final MethodInvocation node) {
    if (!isStaticCall(node, 'ToonEncoder', 'extractPreamble')) {
      return false;
    }
    final target = node.target;
    if (target is SimpleIdentifier) {
      final libUri = target.element?.library?.uri.toString();
      if (libUri != null && !libUri.startsWith('package:logd_toon/')) {
        return false;
      }
    }
    return true;
  }

  static bool _isSqliteQueryLogs(final MethodInvocation node) {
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

  @override
  List<Fix> getFixes() => [_ReplaceExtractPreambleFix()];
}

class _ReplaceExtractPreambleFix extends DartFix {
  @override
  void run(
    final CustomLintResolver resolver,
    final ChangeReporter reporter,
    final CustomLintContext context,
    final AnalysisError analysisError,
    final List<AnalysisError> others,
  ) {
    context.registry.addMethodInvocation((final node) {
      if (!analysisError.sourceRange.intersects(node.sourceRange)) {
        return;
      }
      if (!AvoidDeprecatedSatelliteApi._isToonExtractPreamble(node)) {
        return;
      }
      final args = node.argumentList.arguments;
      if (args.length != 1) {
        return;
      }
      final bytesExpr = args.first.toSource();
      final replacement = 'ToonSchema.parseBytes($bytesExpr)?.toPreamble()';

      reporter
          .createChangeBuilder(
            message: "Replace with '$replacement'",
            priority: 80,
          )
          .addDartFileEdit((final builder) {
            builder.addSimpleReplacement(node.sourceRange, replacement);
          });
    });
  }
}
