// Copyright (c) 2026, Pooria Askari Moqaddam. All rights reserved.
// Use of this source code is governed by a BSD-3-Clause license that can be
// found in the LICENSE file.

// ignore_for_file: comment_references

/// Rule A2 — `logd_missing_release_in_engine`.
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

/// **A2** — Fires when a class implementing `LogEngine` has an `execute`
/// method body that does not contain a `try-finally` block with a
/// `releaseRecursive` call.
///
/// Every custom engine MUST call `document.releaseRecursive(factory)` in a
/// `finally` block. Without this, any exception in the formatter or sink
/// leaves the arena in a partially-filled, corrupted state.
///
/// ### Bad
/// ```dart
/// class LeakyEngine implements LogEngine {
///   @override
///   Future<void> execute(entry, formatter, decorators, sink) async {
///     final doc = factory.checkoutDocument();
///     formatter.format(entry, doc, factory);
///     await sink.output(doc, entry, entry.level, factory);
///     doc.releaseRecursive(factory); // ← A2: not in a finally block
///   }
/// }
/// ```
///
/// ### Good
/// ```dart
/// @override
/// Future<void> execute(...) async {
///   final doc = factory.checkoutDocument();
///   try {
///     formatter.format(entry, doc, factory);
///     await sink.output(doc, entry, entry.level, factory);
///   } finally {
///     doc.releaseRecursive(factory); // ✓
///   }
/// }
/// ```
final class MissingReleaseInEngine extends AnalysisRule {
  /// Creates a [MissingReleaseInEngine] rule.
  MissingReleaseInEngine()
    : super(
        name: code.lowerCaseName,
        description:
            'Require LogEngine.execute implementations to release pooled '
            'documents inside a try-finally block.',
      );

  /// Diagnostic code reported by [MissingReleaseInEngine].
  static const LintCode code = LintCode(
    'logd_missing_release_in_engine',
    'LogEngine.execute() must call document.releaseRecursive(factory) '
        'inside a try-finally block to guarantee arena cleanup on exceptions.',
    correctionMessage:
        'Wrap the execute body in try-finally and call '
        'document.releaseRecursive(factory) in the finally block.',
    severity: DiagnosticSeverity.ERROR,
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

  final MissingReleaseInEngine rule;

  @override
  void visitClassDeclaration(final ClassDeclaration node) {
    final element = node.declaredFragment?.element;
    if (element == null || !logEngineChecker.isSuperOf(element)) {
      return;
    }

    final body = node.body;
    if (body is! BlockClassBody) {
      return;
    }

    for (final member in body.members) {
      if (member is MethodDeclaration && member.name.lexeme == 'execute') {
        final methodBody = member.body;
        if (methodBody is BlockFunctionBody) {
          final hasRelease = hasTryFinallyWithAnyCall(methodBody.block, const {
            'releaseRecursive',
            'release',
          });
          if (!hasRelease) {
            rule.reportAtToken(member.name);
          }
        }
      }
    }
  }
}

/// Quick-fix wrapping a `LogEngine.execute` body in `try-finally` with a
/// `releaseRecursive(factory)` call.
final class WrapInTryFinallyFix extends ResolvedCorrectionProducer {
  /// Creates a [WrapInTryFinallyFix] correction producer.
  WrapInTryFinallyFix({required super.context});

  static const _fixKind = FixKind(
    'logd.fix.wrapInTryFinally',
    DartFixKindPriority.standard,
    'Wrap execute body in try-finally',
  );

  @override
  CorrectionApplicability get applicability =>
      CorrectionApplicability.singleLocation;

  @override
  FixKind get fixKind => _fixKind;

  @override
  Future<void> compute(final ChangeBuilder builder) async {
    final member = node.thisOrAncestorOfType<MethodDeclaration>();
    if (member == null || member.name.lexeme != 'execute') {
      return;
    }

    final body = member.body;
    if (body is! BlockFunctionBody) {
      return;
    }

    final block = body.block;

    // 1. Identify checkout statement and doc variable name.
    VariableDeclaration? checkoutVar;
    Statement? checkoutStmt;
    for (final stmt in block.statements) {
      if (stmt is VariableDeclarationStatement) {
        for (final variable in stmt.variables.variables) {
          final init = variable.initializer;
          if (init is MethodInvocation &&
              init.methodName.name == 'checkoutDocument') {
            checkoutVar = variable;
            checkoutStmt = stmt;
            break;
          }
        }
      }
      if (checkoutVar != null) {
        break;
      }
    }

    final docName = checkoutVar?.name.lexeme ?? 'doc';

    // 2. Partition statements around the checkout and drop loose release calls.
    final beforeOrIncludingCheckout = <Statement>[];
    final targetStatements = <Statement>[];
    var seenCheckout = false;

    for (final stmt in block.statements) {
      if (checkoutStmt != null) {
        if (!seenCheckout) {
          beforeOrIncludingCheckout.add(stmt);
          if (stmt == checkoutStmt) {
            seenCheckout = true;
          }
        } else if (!_isReleaseCall(stmt, docName)) {
          targetStatements.add(stmt);
        }
      } else if (!_isReleaseCall(stmt, docName)) {
        targetStatements.add(stmt);
      }
    }

    final buffer = StringBuffer()..writeln('{');
    for (final stmt in beforeOrIncludingCheckout) {
      buffer.writeln('  ${stmt.toSource()}');
    }
    buffer.writeln('  try {');
    for (final stmt in targetStatements) {
      buffer.writeln('    ${stmt.toSource()}');
    }
    buffer
      ..writeln('  } finally {')
      ..writeln('    $docName.releaseRecursive(factory);')
      ..writeln('  }')
      ..write('}');

    await builder.addDartFileEdit(file, (final fileBuilder) {
      fileBuilder.addSimpleReplacement(
        SourceRange(body.offset, body.length),
        buffer.toString(),
      );
    });
  }

  bool _isReleaseCall(final Statement stmt, final String docName) {
    if (stmt is ExpressionStatement) {
      var expr = stmt.expression;
      if (expr is AwaitExpression) {
        expr = expr.expression;
      }
      if (expr is MethodInvocation &&
          expr.methodName.name == 'releaseRecursive') {
        final target = expr.target;
        if (target is SimpleIdentifier && target.name == docName) {
          return true;
        }
      }
    }
    return false;
  }
}
