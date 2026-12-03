// Copyright (c) 2026, Pooria Askari Moqaddam. All rights reserved.
// Use of this source code is governed by a BSD-3-Clause license that can be
// found in the LICENSE file.

// ignore_for_file: deprecated_member_use

/// Rule C8 — `logd_missing_serializer_registration`.
library;

import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/error/error.dart' hide LintCode;
import 'package:analyzer/error/listener.dart';
import 'package:custom_lint_builder/custom_lint_builder.dart';

import '../../utils/ast_helpers.dart';
import '../../utils/type_checkers.dart';

/// **C8** — Fires when `Logger.exportConfig` or `Logger.importConfig` is used
/// in a function that configures satellite formatters or sinks without a
/// corresponding `registerLogd*Serializers()` call in that function or `main()`.
///
/// Without serializer registration, cross-isolate configuration exports fail to
/// deserialize satellite components.
class MissingSerializerRegistration extends DartLintRule {
  /// Creates a [MissingSerializerRegistration] rule.
  const MissingSerializerRegistration() : super(code: _code);

  static const LintCode _code = LintCode(
    name: 'logd_missing_serializer_registration',
    problemMessage:
        'Logger.exportConfig/importConfig used with satellite components '
        'without a visible registerLogd*Serializers() call.',
    correctionMessage:
        'Call the matching registerLogd*Serializers() during isolate setup.',
    errorSeverity: ErrorSeverity.INFO,
  );

  static const _satelliteCheckers = <String, List<TypeChecker>>{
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
  void run(
    final CustomLintResolver resolver,
    final ErrorReporter reporter,
    final CustomLintContext context,
  ) {
    context.registry.addCompilationUnit((final unit) {
      final scanner = _UnitScanner(_satelliteCheckers);
      unit.accept(scanner);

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
          reporter.atNode(call, _code);
        }
      }
    });
  }
}

final class _FunctionFindings {
  final List<MethodInvocation> exportCalls = [];
  final Set<String> neededRegistrations = {};
  final Set<String> registeredCalls = {};
}

final class _UnitScanner extends RecursiveAstVisitor<void> {
  _UnitScanner(this.satelliteCheckers);

  final Map<String, List<TypeChecker>> satelliteCheckers;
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
