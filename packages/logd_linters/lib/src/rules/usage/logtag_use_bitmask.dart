// Copyright (c) 2026, Pooria Askari Moqaddam. All rights reserved.
// Use of this source code is governed by a BSD-3-Clause license that can be
// found in the LICENSE file.

// ignore_for_file: comment_references

/// Rule C2 — `logd_logtag_use_bitmask`.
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

import '../../utils/type_checkers.dart';

/// **C2** — Fires when a `LogTag` constant is compared using `==` or `!=`
/// instead of a bitwise `&` check.
///
/// `LogTag` values are int bitmasks. Using equality comparison (`==`) only
/// matches an exact single-tag value and silently fails for compound tags
/// (e.g., `LogTag.error | LogTag.timestamp`).
///
/// ### Bad
/// ```dart
/// if (entry.tags == LogTag.error) { ... }    // ← C2
/// if (entry.tags != LogTag.timestamp) { ... } // ← C2
/// ```
///
/// ### Good
/// ```dart
/// if (entry.tags & LogTag.error != 0) { ... }     // ✓ bitmask check
/// if (entry.tags & LogTag.timestamp == 0) { ... }  // ✓ bitmask absence
/// ```
final class LogtagUseBitmask extends AnalysisRule {
  /// Creates a [LogtagUseBitmask] rule.
  LogtagUseBitmask()
    : super(
        name: code.lowerCaseName,
        description:
            'Require bitwise & checks instead of == or != on LogTag '
            'bitmask constants.',
      );

  /// Diagnostic code reported by [LogtagUseBitmask].
  static const LintCode code = LintCode(
    'logd_logtag_use_bitmask',
    'LogTag values are int bitmasks. Use bitwise & instead of == or != '
        'to avoid false negatives with compound tags.',
    correctionMessage:
        "Replace 'tags == LogTag.x' with 'tags & LogTag.x != 0'.",
    severity: DiagnosticSeverity.WARNING,
  );

  @override
  DiagnosticCode get diagnosticCode => code;

  @override
  void registerNodeProcessors(
    final RuleVisitorRegistry registry,
    final RuleContext context,
  ) {
    registry.addBinaryExpression(this, _Visitor(this));
  }
}

final class _Visitor extends SimpleAstVisitor<void> {
  _Visitor(this.rule);

  final LogtagUseBitmask rule;

  @override
  void visitBinaryExpression(final BinaryExpression node) {
    final op = node.operator.type.lexeme;
    if (op != '==' && op != '!=') {
      return;
    }

    if (_referencesLogTag(node.leftOperand) ||
        _referencesLogTag(node.rightOperand)) {
      rule.reportAtNode(node);
    }
  }

  bool _referencesLogTag(final Expression expr) {
    if (expr is PrefixedIdentifier) {
      if (expr.prefix.name != 'LogTag' || expr.identifier.name == 'none') {
        return false;
      }
      final el = expr.prefix.element;
      return el == null || isFromPackage(el, 'logd');
    }
    if (expr is PropertyAccess) {
      final target = expr.target;
      final isLogTagTarget = switch (target) {
        SimpleIdentifier() => target.name == 'LogTag',
        PrefixedIdentifier() => target.identifier.name == 'LogTag',
        _ => false,
      };
      if (isLogTagTarget && expr.propertyName.name != 'none') {
        final el = switch (target) {
          SimpleIdentifier() => target.element,
          PrefixedIdentifier() => target.identifier.element,
          _ => null,
        };
        return el == null || isFromPackage(el, 'logd');
      }
    }
    return false;
  }
}

/// Quick-fix converting `tags == LogTag.x` / `tags != LogTag.x` into bitwise
/// `&` checks.
final class BitmaskFix extends ResolvedCorrectionProducer {
  /// Creates a [BitmaskFix] correction producer.
  BitmaskFix({required super.context});

  static const _fixKind = FixKind(
    'logd.fix.useBitmaskCheck',
    DartFixKindPriority.standard,
    'Use bitwise & check',
  );

  @override
  CorrectionApplicability get applicability =>
      CorrectionApplicability.acrossSingleFile;

  @override
  FixKind get fixKind => _fixKind;

  @override
  Future<void> compute(final ChangeBuilder builder) async {
    final binary = node.thisOrAncestorOfType<BinaryExpression>();
    if (binary == null) {
      return;
    }

    final op = binary.operator.type.lexeme;
    if (op != '==' && op != '!=') {
      return;
    }

    final Expression tagExpr;
    final Expression tagsExpr;
    if (_isLogTagRef(binary.rightOperand)) {
      tagExpr = binary.rightOperand;
      tagsExpr = binary.leftOperand;
    } else if (_isLogTagRef(binary.leftOperand)) {
      tagExpr = binary.leftOperand;
      tagsExpr = binary.rightOperand;
    } else {
      return;
    }

    final resultOp = op == '==' ? '!= 0' : '== 0';
    final leftSource = _formatBitwiseOperand(tagsExpr);
    final replacement = '$leftSource & ${tagExpr.toSource()} $resultOp';

    await builder.addDartFileEdit(file, (final fileBuilder) {
      fileBuilder.addSimpleReplacement(
        SourceRange(binary.offset, binary.length),
        replacement,
      );
    });
  }

  String _formatBitwiseOperand(final Expression expr) {
    final source = expr.toSource();
    final needsParens = switch (expr) {
      ConditionalExpression() => true,
      CascadeExpression() => true,
      AsExpression() => true,
      IsExpression() => true,
      BinaryExpression() => !const {
        '*',
        '/',
        '~/',
        '%',
        '+',
        '-',
        '<<',
        '>>',
        '>>>',
        '&',
      }.contains(expr.operator.type.lexeme),
      _ => false,
    };
    return needsParens ? '($source)' : source;
  }

  bool _isLogTagRef(final Expression expr) {
    if (expr is PrefixedIdentifier) {
      return expr.prefix.name == 'LogTag';
    }
    if (expr is PropertyAccess) {
      final t = expr.target;
      return switch (t) {
        SimpleIdentifier() => t.name == 'LogTag',
        PrefixedIdentifier() => t.identifier.name == 'LogTag',
        _ => false,
      };
    }
    return false;
  }
}
