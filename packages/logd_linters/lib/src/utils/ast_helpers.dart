// Copyright (c) 2026, Pooria Askari Moqaddam. All rights reserved.
// Use of this source code is governed by a BSD-3-Clause license that can be
// found in the LICENSE file.

/// AST traversal helpers shared across logd lint rules.
library;

import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:analyzer/source/line_info.dart';
import 'package:analyzer/source/source_range.dart';
import 'package:analyzer_plugin/utilities/change_builder/change_builder_core.dart';

// ---------------------------------------------------------------------------
// Class / method context helpers
// ---------------------------------------------------------------------------

/// Returns the nearest enclosing [ClassDeclaration] for [node], or `null`.
ClassDeclaration? enclosingClass(final AstNode node) {
  AstNode? current = node.parent;
  while (current != null) {
    if (current is ClassDeclaration) {
      return current;
    }
    current = current.parent;
  }
  return null;
}

/// Returns the nearest enclosing [MethodDeclaration] for [node], or `null`.
MethodDeclaration? enclosingMethod(final AstNode node) {
  AstNode? current = node.parent;
  while (current != null) {
    if (current is MethodDeclaration) {
      return current;
    }
    current = current.parent;
  }
  return null;
}

/// Returns the nearest enclosing [FunctionBody] for [node], or `null`.
FunctionBody? enclosingFunctionBody(final AstNode node) {
  AstNode? current = node.parent;
  while (current != null) {
    if (current is FunctionBody) {
      return current;
    }
    current = current.parent;
  }
  return null;
}

// ---------------------------------------------------------------------------
// try-finally helpers
// ---------------------------------------------------------------------------

/// Returns `true` if [block] contains a [TryStatement] whose `finally` block
/// has at least one [MethodInvocation] whose name is in [methodNames].
bool hasTryFinallyWithAnyCall(
  final Block block,
  final Set<String> methodNames,
) {
  for (final stmt in block.statements) {
    if (stmt is! TryStatement) {
      continue;
    }
    final fin = stmt.finallyBlock;
    if (fin == null) {
      continue;
    }
    for (final fStmt in fin.statements) {
      if (_blockContainsAnyCall(fStmt, methodNames)) {
        return true;
      }
    }
  }
  return false;
}

bool _blockContainsAnyCall(final AstNode node, final Set<String> names) {
  if (node is ExpressionStatement) {
    final expr = node.expression;
    if (expr is MethodInvocation && names.contains(expr.methodName.name)) {
      return true;
    }
    if (expr is AwaitExpression) {
      final inner = expr.expression;
      if (inner is MethodInvocation && names.contains(inner.methodName.name)) {
        return true;
      }
    }
  }
  // Recurse one level (handles if/else, nested blocks)
  for (final child in node.childEntities) {
    if (child is AstNode && _blockContainsAnyCall(child, names)) {
      return true;
    }
  }
  return false;
}

// ---------------------------------------------------------------------------
// File path heuristics
// ---------------------------------------------------------------------------

/// Returns `true` when [path] belongs to a test file (`_test.dart` suffix
/// or lives inside a `test/` directory segment).
bool isTestFile(final String path) =>
    path.endsWith('_test.dart') ||
    path.contains('/test/') ||
    path.contains(r'\test\');

/// Returns `true` when [path] is inside a `lib/src/` directory of a package,
/// indicating it is internal library code rather than an app entry point.
bool isLibrarySrcFile(final String path) =>
    path.contains('/lib/src/') || path.contains(r'\lib\src\');

// ---------------------------------------------------------------------------
// Interface / supertype helpers
// ---------------------------------------------------------------------------

/// Returns `true` if [element] implements or extends an interface whose name
/// equals [interfaceName].
bool implementsInterface(
  final ClassElement element,
  final String interfaceName,
) {
  for (final interface in element.allSupertypes) {
    if (interface.element.name == interfaceName) {
      return true;
    }
  }
  return false;
}

/// Returns `true` if [classDecl] has a non-`final` instance field (i.e. it
/// contains mutable state and therefore cannot be `@immutable`).
bool hasMutableFields(final ClassDeclaration classDecl) {
  final body = classDecl.body;
  if (body is! BlockClassBody) {
    return false;
  }
  for (final member in body.members) {
    if (member is FieldDeclaration && !member.isStatic) {
      if (!member.fields.isFinal && !member.fields.isConst) {
        return true;
      }
    }
  }
  return false;
}

/// Returns `true` if [classDecl] carries the `@immutable` annotation from
/// `package:meta`.
bool hasImmutableAnnotation(final ClassDeclaration classDecl) {
  for (final annotation in classDecl.metadata) {
    if (annotation.name.name == 'immutable') {
      return true;
    }
  }
  return false;
}

// ---------------------------------------------------------------------------
// Argument / expression helpers
// ---------------------------------------------------------------------------

/// Returns the named argument node and its value expression with [name] from
/// [argumentList], or `null`.
///
/// Works uniformly across `analyzer` 12 (`NamedExpression`) and `analyzer` 13+
/// (`NamedArgument`) without referencing version-specific AST node types.
({AstNode node, Expression value})? namedArg(
  final ArgumentList argumentList,
  final String name,
) {
  for (final arg in argumentList.arguments) {
    final colon = arg.beginToken.next;
    if (arg.beginToken.lexeme == name && colon != null && colon.lexeme == ':') {
      final value = _namedArgumentValue(arg, colon.offset);
      if (value != null) {
        return (node: arg, value: value);
      }
    }
  }
  return null;
}

/// Extracts the value [Expression] from an [ArgumentList] item (whether named
/// or positional) across `analyzer` 12 (`Expression`) and `analyzer` 13+
/// (`Argument`).
Expression? argumentExpression(final AstNode arg) {
  final colon = arg.beginToken.next;
  if (colon != null && colon.lexeme == ':') {
    return _namedArgumentValue(arg, colon.offset);
  }
  return arg is Expression ? arg : null;
}

Expression? _namedArgumentValue(final AstNode arg, final int colonOffset) {
  for (final entity in arg.childEntities) {
    if (entity is Expression && entity.offset > colonOffset) {
      return entity;
    }
  }
  return null;
}

/// Returns `true` if [invocation] is a call to a static method named
/// [methodName] on a class named [className].
bool isStaticCall(
  final MethodInvocation invocation,
  final String className,
  final String methodName,
) {
  if (invocation.methodName.name != methodName) {
    return false;
  }
  final target = invocation.target;
  if (target is SimpleIdentifier && target.name == className) {
    return true;
  }
  return false;
}

// ---------------------------------------------------------------------------
// Scoped variable lifecycle tracking & statement-level fixes
// ---------------------------------------------------------------------------

/// A [RecursiveAstVisitor] that tracks local variables matching [matchesType]
/// per lexical [FunctionBody] scope and invokes [onUnconsumed] when a variable
/// leaves scope without calling one of [consumedMethods] or being returned.
final class UnconsumedVariableVisitor extends RecursiveAstVisitor<void> {
  /// Creates an [UnconsumedVariableVisitor].
  UnconsumedVariableVisitor({
    required this.matchesType,
    required this.consumedMethods,
    required this.onUnconsumed,
    this.consumesAllOnLoggerShutdown = false,
  });

  /// Predicate returning `true` if a variable's static type should be tracked.
  final bool Function(DartType type) matchesType;

  /// Method names that mark a tracked variable as properly consumed.
  final Set<String> consumedMethods;

  /// Callback invoked for each unconsumed variable when leaving its scope.
  final void Function(VariableDeclaration node) onUnconsumed;

  /// Whether calling `Logger.shutdown()` clears tracked variables in the
  /// enclosing function scope.
  final bool consumesAllOnLoggerShutdown;

  final List<Map<String, VariableDeclaration>> _scopes = [];

  @override
  void visitBlockFunctionBody(final BlockFunctionBody node) {
    _scopes.add({});
    try {
      super.visitBlockFunctionBody(node);
    } finally {
      final unconsumed = _scopes.removeLast();
      for (final variable in unconsumed.values) {
        onUnconsumed(variable);
      }
    }
  }

  @override
  void visitExpressionFunctionBody(final ExpressionFunctionBody node) {
    _scopes.add({});
    try {
      super.visitExpressionFunctionBody(node);
    } finally {
      final unconsumed = _scopes.removeLast();
      for (final variable in unconsumed.values) {
        onUnconsumed(variable);
      }
    }
  }

  @override
  void visitVariableDeclaration(final VariableDeclaration node) {
    final declListParent = node.parent?.parent;
    if (_scopes.isNotEmpty &&
        declListParent is! FieldDeclaration &&
        declListParent is! TopLevelVariableDeclaration) {
      final init = node.initializer;
      final type = init?.staticType ?? node.declaredFragment?.element.type;
      if (init != null && type != null && matchesType(type)) {
        _scopes.last[node.name.lexeme] = node;
      }
    }
    super.visitVariableDeclaration(node);
  }

  @override
  void visitMethodInvocation(final MethodInvocation node) {
    if (consumesAllOnLoggerShutdown &&
        isStaticCall(node, 'Logger', 'shutdown') &&
        _scopes.isNotEmpty) {
      _scopes.last.clear();
    } else if (consumedMethods.contains(node.methodName.name)) {
      final target = node.realTarget;
      if (target is SimpleIdentifier) {
        _removeFromEnclosingScope(target.name);
      } else {
        final cascade = node.parent;
        if (cascade is CascadeExpression &&
            cascade.parent is VariableDeclaration) {
          final decl = cascade.parent! as VariableDeclaration;
          _removeFromEnclosingScope(decl.name.lexeme);
        }
      }
    }
    super.visitMethodInvocation(node);
  }

  @override
  void visitReturnStatement(final ReturnStatement node) {
    final expr = node.expression;
    if (expr is SimpleIdentifier) {
      _removeFromEnclosingScope(expr.name);
    } else if (expr is AwaitExpression && expr.expression is SimpleIdentifier) {
      _removeFromEnclosingScope((expr.expression as SimpleIdentifier).name);
    }
    super.visitReturnStatement(node);
  }

  void _removeFromEnclosingScope(final String name) {
    for (var i = _scopes.length - 1; i >= 0; i--) {
      if (_scopes[i].containsKey(name)) {
        _scopes[i].remove(name);
        return;
      }
    }
  }
}

/// Inserts [statementText] before the closing brace of the enclosing [Block]
/// (or immediately after the enclosing [Statement] if no [Block] exists),
/// computing indentation from [lineInfo].
Future<void> insertConsumeCall({
  required final VariableDeclaration node,
  required final String file,
  required final LineInfo lineInfo,
  required final ChangeBuilder builder,
  required final String statementText,
}) async {
  final block = node.thisOrAncestorOfType<Block>();
  if (block != null) {
    final closeBraceOffset = block.rightBracket.offset;
    final closeCol = lineInfo.getLocation(closeBraceOffset).columnNumber - 1;
    final closeIndent = ' ' * (closeCol > 0 ? closeCol : 0);
    final bodyIndent = '$closeIndent  ';

    await builder.addDartFileEdit(file, (final fileBuilder) {
      fileBuilder.addSimpleInsertion(
        closeBraceOffset,
        '$bodyIndent$statementText\n$closeIndent',
      );
    });
    return;
  }

  final statement = node.thisOrAncestorOfType<Statement>();
  if (statement == null) {
    return;
  }

  final stmtCol = lineInfo.getLocation(statement.offset).columnNumber - 1;
  final indent = ' ' * (stmtCol > 0 ? stmtCol : 0);

  await builder.addDartFileEdit(file, (final fileBuilder) {
    fileBuilder.addSimpleInsertion(statement.end, '\n$indent$statementText');
  });
}

/// Adds `@immutable`, imports `package:meta/meta.dart` if needed, and marks
/// non-static mutable fields on [classDecl] as `final`.
Future<void> applyImmutableClassFix({
  required final ClassDeclaration classDecl,
  required final CompilationUnit unit,
  required final String file,
  required final ChangeBuilder builder,
}) async {
  final missingAnnotation = !hasImmutableAnnotation(classDecl);
  final body = classDecl.body;
  final members = body is BlockClassBody ? body.members : const <ClassMember>[];

  await builder.addDartFileEdit(file, (final fileBuilder) {
    if (missingAnnotation) {
      final hasMeta = unit.directives.whereType<ImportDirective>().any(
        (final dir) => dir.uri.stringValue == 'package:meta/meta.dart',
      );
      if (!hasMeta) {
        final firstDirective = unit.directives.firstOrNull;
        final importOffset = firstDirective?.offset ?? 0;
        final suffix = firstDirective == null ? '\n' : '';
        fileBuilder.addSimpleInsertion(
          importOffset,
          "import 'package:meta/meta.dart';\n$suffix",
        );
      }

      final annotationOffset = classDecl.metadata.isNotEmpty
          ? classDecl.metadata.first.offset
          : classDecl.classKeyword.offset;
      fileBuilder.addSimpleInsertion(annotationOffset, '@immutable\n');
    }

    for (final member in members) {
      if (member is FieldDeclaration && !member.isStatic) {
        final fields = member.fields;
        if (!fields.isFinal && !fields.isConst) {
          final keyword = fields.keyword;
          if (keyword != null && keyword.lexeme == 'var') {
            fileBuilder.addSimpleReplacement(
              SourceRange(keyword.offset, keyword.length),
              'final',
            );
          } else if (keyword == null) {
            final insertOffset =
                fields.type?.offset ?? fields.variables.first.offset;
            fileBuilder.addSimpleInsertion(insertOffset, 'final ');
          }
        }
      }
    }
  });
}
