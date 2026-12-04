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
          if (!_containsCheckoutCall(methodBody.block)) {
            continue;
          }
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

  bool _containsCheckoutCall(final Block block) {
    final detector = _CheckoutDetector();
    block.accept(detector);
    return detector.found;
  }
}

final class _CheckoutDetector extends RecursiveAstVisitor<void> {
  bool found = false;

  @override
  void visitMethodInvocation(final MethodInvocation node) {
    if (found) {
      return;
    }
    if (node.methodName.name.startsWith('checkout')) {
      found = true;
      return;
    }
    super.visitMethodInvocation(node);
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
    final lineInfo = unitResult.lineInfo;
    final methodCol = lineInfo.getLocation(member.offset).columnNumber - 1;
    final methodIndent = ' ' * (methodCol > 0 ? methodCol : 0);
    final bodyIndent = '$methodIndent  ';

    // 1. Identify checkout statement, doc variable name, and factory receiver.
    VariableDeclaration? checkoutVar;
    Statement? checkoutStmt;
    String factoryExpr = 'factory';
    for (final stmt in block.statements) {
      if (stmt is VariableDeclarationStatement) {
        for (final variable in stmt.variables.variables) {
          final init = variable.initializer;
          if (init is MethodInvocation &&
              init.methodName.name.startsWith('checkout')) {
            checkoutVar = variable;
            checkoutStmt = stmt;
            factoryExpr = init.target?.toSource() ?? 'factory';
            break;
          }
        }
      }
      if (checkoutVar != null) {
        break;
      }
    }

    final docName = checkoutVar?.name.lexeme ?? 'doc';

    // 2. Collect source slice to wrap inside `try { ... }`, removing any
    // loose release calls and preserving comments and formatting.
    final content = unitResult.content;
    final wrapStart = checkoutStmt?.end ?? block.leftBracket.end;
    final wrapEnd = block.rightBracket.offset;

    final removedRanges = <SourceRange>[];
    var seenCheckout = checkoutStmt == null;
    for (final stmt in block.statements) {
      if (!seenCheckout) {
        if (stmt == checkoutStmt) {
          seenCheckout = true;
        }
        continue;
      }
      if (_isReleaseCall(stmt, docName) && stmt.offset >= wrapStart) {
        removedRanges.add(SourceRange(stmt.offset, stmt.length));
      }
    }

    var rawMiddle = content.substring(wrapStart, wrapEnd);
    for (final range in removedRanges.reversed) {
      final relStart = range.offset - wrapStart;
      final relEnd = relStart + range.length;
      if (relStart >= 0 && relEnd <= rawMiddle.length) {
        rawMiddle = rawMiddle.replaceRange(relStart, relEnd, '');
      }
    }

    final rawLines = rawMiddle.split('\n');
    while (rawLines.isNotEmpty && rawLines.first.trim().isEmpty) {
      rawLines.removeAt(0);
    }
    while (rawLines.isNotEmpty && rawLines.last.trim().isEmpty) {
      rawLines.removeLast();
    }
    final indentedMiddle = rawLines
        .map((final line) => line.trim().isEmpty ? '' : '  $line')
        .join('\n');

    final prefix = checkoutStmt != null
        ? content.substring(block.leftBracket.offset, checkoutStmt.end)
        : '{';

    final buffer = StringBuffer(prefix)
      ..writeln()
      ..writeln('${bodyIndent}try {');
    if (indentedMiddle.isNotEmpty) {
      buffer.writeln(indentedMiddle);
    }
    buffer
      ..writeln('$bodyIndent} finally {')
      ..writeln('$bodyIndent  $docName.releaseRecursive($factoryExpr);')
      ..writeln('$bodyIndent}')
      ..write('$methodIndent}');

    await builder.addDartFileEdit(file, (final fileBuilder) {
      fileBuilder.addSimpleReplacement(
        SourceRange(block.leftBracket.offset, block.length),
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
          (expr.methodName.name == 'releaseRecursive' ||
              expr.methodName.name == 'release')) {
        final target = expr.realTarget;
        if (target is SimpleIdentifier && target.name == docName) {
          return true;
        }
        final args = expr.argumentList.arguments;
        if (args.isNotEmpty) {
          final first = argumentExpression(args.first);
          if (first is SimpleIdentifier && first.name == docName) {
            return true;
          }
        }
      }
    }
    return false;
  }
}
