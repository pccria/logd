// Copyright (c) 2026, Pooria Askari Moqaddam. All rights reserved.
// Use of this source code is governed by a BSD-3-Clause license that can be
// found in the LICENSE file.

// ignore_for_file: comment_references

/// Rule B1 — `logd_formatter_performs_string_rendering`.
library;

import 'package:analyzer/analysis_rule/analysis_rule.dart';
import 'package:analyzer/analysis_rule/rule_context.dart';
import 'package:analyzer/analysis_rule/rule_visitor_registry.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/error/error.dart';

import '../../utils/ast_helpers.dart';
import '../../utils/type_checkers.dart';

/// **B1** — Fires when a `dart:io` terminal API (`stdout.terminalColumns`,
/// `stderr`, `stdout.write*`) is accessed inside a `LogFormatter` or
/// `LogDecorator` implementation.
///
/// Formatters and decorators operate on the **Semantic IR** (`LogDocument`).
/// Terminal width calculations and direct I/O are the exclusive domain of
/// `TerminalLayout` (Physical Layer). Mixing them breaks the architectural
/// boundary defined in `architectural-integrity.md` §1.
///
/// ### Bad
/// ```dart
/// class BadFormatter implements LogFormatter {
///   @override
///   void format(LogEntry e, LogDocument doc, LogPipelineFactory f) {
///     final width = io.stdout.terminalColumns; // ← B1
///     doc.text(e.message.substring(0, width));
///   }
/// }
/// ```
///
/// ### Good
/// ```dart
/// void format(LogEntry e, LogDocument doc, LogPipelineFactory f) {
///   doc.text(e.message); // TerminalLayout handles wrapping
/// }
/// ```
final class FormatterPerformsStringRendering extends AnalysisRule {
  /// Creates a [FormatterPerformsStringRendering] rule.
  FormatterPerformsStringRendering()
    : super(
        name: code.lowerCaseName,
        description:
            'Disallow terminal I/O and physical width inspection inside '
            'LogFormatter and LogDecorator classes.',
      );

  /// Diagnostic code reported by [FormatterPerformsStringRendering].
  static const LintCode code = LintCode(
    'logd_formatter_performs_string_rendering',
    'LogFormatter and LogDecorator must not access terminal I/O or '
        'perform physical layout (e.g. terminalColumns). '
        'Delegate wrapping to TerminalLayout.',
    correctionMessage:
        'Remove the terminal API access. Write semantic content to the '
        'LogDocument; TerminalLayout will handle physical rendering.',
    severity: DiagnosticSeverity.WARNING,
  );

  /// Property / method names that represent physical rendering concerns.
  static const _terminalApis = {
    'terminalColumns',
    'terminalLines',
    'hasTerminal',
    'supportsAnsiEscapes',
  };

  /// `dart:io` member names that indicate direct console output.
  static const _ioOutputMethods = {'write', 'writeln', 'writeAll', 'add'};

  @override
  DiagnosticCode get diagnosticCode => code;

  @override
  void registerNodeProcessors(
    final RuleVisitorRegistry registry,
    final RuleContext context,
  ) {
    final visitor = _Visitor(this);
    registry
      ..addPropertyAccess(this, visitor)
      ..addPrefixedIdentifier(this, visitor)
      ..addMethodInvocation(this, visitor);
  }
}

final class _Visitor extends SimpleAstVisitor<void> {
  _Visitor(this.rule);

  final FormatterPerformsStringRendering rule;

  @override
  void visitPropertyAccess(final PropertyAccess node) {
    if (!FormatterPerformsStringRendering._terminalApis.contains(
      node.propertyName.name,
    )) {
      return;
    }
    final targetType = node.realTarget.staticType;
    if (targetType != null && !_isDartIoTerminalType(targetType.element)) {
      return;
    }
    if (_isInsideFormatterOrDecorator(node)) {
      rule.reportAtNode(node);
    }
  }

  @override
  void visitPrefixedIdentifier(final PrefixedIdentifier node) {
    if (!FormatterPerformsStringRendering._terminalApis.contains(
      node.identifier.name,
    )) {
      return;
    }
    final prefixType = node.prefix.staticType;
    if (prefixType == null || !_isDartIoTerminalType(prefixType.element)) {
      return;
    }
    if (_isInsideFormatterOrDecorator(node)) {
      rule.reportAtNode(node);
    }
  }

  @override
  void visitMethodInvocation(final MethodInvocation node) {
    if (node.methodName.name == 'print' && node.realTarget == null) {
      final element = node.methodName.element;
      if (element?.library?.uri.toString() == 'dart:core' &&
          _isInsideFormatterOrDecorator(node)) {
        rule.reportAtNode(node);
      }
      return;
    }

    if (!FormatterPerformsStringRendering._ioOutputMethods.contains(
      node.methodName.name,
    )) {
      return;
    }
    final targetType = node.realTarget?.staticType;
    if (targetType == null || !_isDartIoTerminalType(targetType.element)) {
      return;
    }
    if (_isInsideFormatterOrDecorator(node)) {
      rule.reportAtNode(node);
    }
  }

  bool _isDartIoTerminalType(final Element? element) {
    if (element == null || element.library?.uri.toString() != 'dart:io') {
      return false;
    }
    final name = element.name;
    return name == 'Stdout' || name == 'IOSink';
  }

  bool _isInsideFormatterOrDecorator(final AstNode node) {
    final enclosing = enclosingClass(node);
    final element = enclosing?.declaredFragment?.element;
    if (element == null) {
      return false;
    }
    return _isFormatterOrDecorator(element);
  }

  bool _isFormatterOrDecorator(final ClassElement classElement) =>
      logFormatterChecker.isAssignableFrom(classElement) ||
      logDecoratorChecker.isSuperOf(classElement);
}
