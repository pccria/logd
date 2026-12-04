// Copyright (c) 2026, Pooria Askari Moqaddam. All rights reserved.
// Use of this source code is governed by a BSD-3-Clause license that can be
// found in the LICENSE file.

// ignore_for_file: comment_references

/// Rule C8 — `logd_missing_serializer_registration`.
library;

import 'package:analyzer/analysis_rule/analysis_rule.dart';
import 'package:analyzer/analysis_rule/rule_context.dart';
import 'package:analyzer/analysis_rule/rule_visitor_registry.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/error/error.dart';

import '../../utils/ast_helpers.dart';
import '../../utils/type_checkers.dart';

/// **C8** — Fires when `Logger.exportConfig` or `Logger.importConfig` is used
/// in a function that configures satellite formatters or sinks without a
/// corresponding `registerLogd*Serializers()` call in that function or
/// `main()`.
///
/// Without serializer registration, cross-isolate configuration exports fail to
/// deserialize satellite components.
final class MissingSerializerRegistration extends AnalysisRule {
  /// Creates a [MissingSerializerRegistration] rule.
  MissingSerializerRegistration()
    : super(
        name: code.lowerCaseName,
        description:
            'Warn when Logger.exportConfig or importConfig is called alongside '
            'satellite components without serializer registration.',
      );

  /// Diagnostic code reported by [MissingSerializerRegistration].
  static const LintCode code = LintCode(
    'logd_missing_serializer_registration',
    'Logger.exportConfig/importConfig used with satellite components '
        'without a visible registerLogd*Serializers() call.',
    correctionMessage:
        'Call the matching registerLogd*Serializers() during isolate setup.',
    severity: DiagnosticSeverity.INFO,
  );

  static const _satelliteCheckers = <String, List<PackageTypeChecker>>{
    'registerLogdToonSerializers': [
      toonFormatterChecker,
      toonFileHandlerChecker,
    ],
    'registerLogdMarkdownSerializers': [
      markdownFormatterChecker,
      markdownTableFormatterChecker,
      markdownFileHandlerChecker,
    ],
    'registerLogdSqliteSerializers': [sqliteHandlerChecker, sqliteSinkChecker],
    'registerLogdNetworkSerializers': [
      httpSinkChecker,
      socketSinkChecker,
      httpServerSinkChecker,
      httpDashboardHandlerChecker,
    ],
    'registerLogdHtmlSerializers': [
      htmlFormatterChecker,
      htmlFileHandlerChecker,
    ],
  };

  @override
  DiagnosticCode get diagnosticCode => code;

  @override
  void registerNodeProcessors(
    final RuleVisitorRegistry registry,
    final RuleContext context,
  ) {
    registry.addCompilationUnit(this, _UnitVisitor(this, _satelliteCheckers));
  }
}

final class _UnitVisitor extends RecursiveAstVisitor<void> {
  _UnitVisitor(this.rule, this.satelliteCheckers);

  final MissingSerializerRegistration rule;
  final Map<String, List<PackageTypeChecker>> satelliteCheckers;

  @override
  void visitCompilationUnit(final CompilationUnit node) {
    final scanner = _UnitScanner(satelliteCheckers);
    node.accept(scanner);

    for (final fn in scanner.functionReports) {
      if (fn.exportCalls.isEmpty || fn.neededRegistrations.isEmpty) {
        continue;
      }
      final available = {
        ...scanner.bootstrapRegistrations,
        ...fn.registeredCalls,
      };
      final missing = fn.neededRegistrations.difference(available);
      if (missing.isEmpty) {
        continue;
      }
      for (final call in fn.exportCalls) {
        rule.reportAtNode(call);
      }
    }
  }
}

final class _FunctionFindings {
  final List<MethodInvocation> exportCalls = [];
  final Set<String> neededRegistrations = {};
  final Set<String> registeredCalls = {};
}

final class _UnitScanner extends RecursiveAstVisitor<void> {
  _UnitScanner(this.satelliteCheckers);

  final Map<String, List<PackageTypeChecker>> satelliteCheckers;
  final Set<String> bootstrapRegistrations = {};
  final List<_FunctionFindings> functionReports = [];

  final List<_FunctionFindings> _activeStack = [];
  bool _inMain = false;

  @override
  void visitFunctionDeclaration(final FunctionDeclaration node) {
    final wasInMain = _inMain;
    _inMain = node.name.lexeme == 'main';
    super.visitFunctionDeclaration(node);
    _inMain = wasInMain;
  }

  @override
  void visitBlockFunctionBody(final BlockFunctionBody node) {
    final findings = _FunctionFindings();
    _activeStack.add(findings);
    try {
      super.visitBlockFunctionBody(node);
    } finally {
      _activeStack.removeLast();
      functionReports.add(findings);
    }
  }

  @override
  void visitMethodInvocation(final MethodInvocation node) {
    final name = node.methodName.name;
    final current = _activeStack.isNotEmpty ? _activeStack.last : null;

    if (current != null) {
      if (isStaticCall(node, 'Logger', 'exportConfig') ||
          isStaticCall(node, 'Logger', 'importConfig')) {
        current.exportCalls.add(node);
      } else if (satelliteCheckers.containsKey(name)) {
        current.registeredCalls.add(name);
      }
    }

    if (_inMain && satelliteCheckers.containsKey(name)) {
      bootstrapRegistrations.add(name);
    }

    final type = node.staticType;
    if (type != null && current != null) {
      for (final entry in satelliteCheckers.entries) {
        if (entry.value.any((final c) => c.isAssignableFromType(type))) {
          current.neededRegistrations.add(entry.key);
        }
      }
    }
    super.visitMethodInvocation(node);
  }

  @override
  void visitInstanceCreationExpression(final InstanceCreationExpression node) {
    final type = node.staticType;
    final current = _activeStack.isNotEmpty ? _activeStack.last : null;
    if (type != null && current != null) {
      for (final entry in satelliteCheckers.entries) {
        if (entry.value.any((final c) => c.isAssignableFromType(type))) {
          current.neededRegistrations.add(entry.key);
        }
      }
    }
    super.visitInstanceCreationExpression(node);
  }
}
