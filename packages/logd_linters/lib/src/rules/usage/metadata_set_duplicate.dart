// Copyright (c) 2026, Pooria Askari Moqaddam. All rights reserved.
// Use of this source code is governed by a BSD-3-Clause license that can be
// found in the LICENSE file.

// ignore_for_file: comment_references

/// Rule C6 — `logd_metadata_set_duplicate`.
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

/// **C6** — Fires when a `Set` literal passed as the `metadata:` argument to
/// a formatter constructor contains duplicate `LogMetadata` values.
///
/// `LogMetadata` is an enum used as a `Set<LogMetadata>`. Duplicate values in
/// a set literal are silently deduplicated by Dart, which may mislead the
/// developer into thinking a field is included twice with different effects.
///
/// ### Bad
/// ```dart
/// StructuredFormatter(
///   metadata: {
///     LogMetadata.timestamp,
///     LogMetadata.timestamp, // ← C6: duplicate
///   },
/// )
/// ```
///
/// ### Good
/// ```dart
/// StructuredFormatter(
///   metadata: {
///     LogMetadata.timestamp,
///     LogMetadata.logger,
///   },
/// )
/// ```
final class MetadataSetDuplicate extends AnalysisRule {
  /// Creates a [MetadataSetDuplicate] rule.
  MetadataSetDuplicate()
    : super(
        name: code.lowerCaseName,
        description:
            'Flag duplicate LogMetadata entries inside metadata set literals.',
      );

  /// Diagnostic code reported by [MetadataSetDuplicate].
  static const LintCode code = LintCode(
    'logd_metadata_set_duplicate',
    "Duplicate LogMetadata value in the 'metadata' set. "
        'Duplicates are silently ignored at runtime.',
    correctionMessage: 'Remove the duplicate LogMetadata entry.',
    severity: DiagnosticSeverity.INFO,
  );

  @override
  DiagnosticCode get diagnosticCode => code;

  @override
  void registerNodeProcessors(
    final RuleVisitorRegistry registry,
    final RuleContext context,
  ) {
    registry.addArgumentList(this, _Visitor(this));
  }

  /// Returns the `LogMetadata` enum constant name for [expr], or `null` if
  /// [expr] is not a `LogMetadata` reference.
  static String? logMetadataName(final Expression expr) {
    if (expr is PrefixedIdentifier && expr.prefix.name == 'LogMetadata') {
      return expr.identifier.name;
    }
    if (expr is PropertyAccess) {
      final target = expr.target;
      final isMetadataTarget = switch (target) {
        SimpleIdentifier() => target.name == 'LogMetadata',
        PrefixedIdentifier() => target.identifier.name == 'LogMetadata',
        _ => false,
      };
      if (isMetadataTarget) {
        return expr.propertyName.name;
      }
    }
    if (expr is SimpleIdentifier) {
      final type = expr.staticType;
      if (type != null && logMetadataChecker.isExactlyType(type)) {
        return expr.name;
      }
    }
    return null;
  }
}

final class _Visitor extends SimpleAstVisitor<void> {
  _Visitor(this.rule);

  final MetadataSetDuplicate rule;

  @override
  void visitArgumentList(final ArgumentList node) {
    final arg = namedArg(node, 'metadata');
    if (arg == null) {
      return;
    }

    final value = arg.value;
    if (value is! SetOrMapLiteral) {
      return;
    }

    final seen = <String>{};
    for (final element in value.elements) {
      if (element is! Expression) {
        continue;
      }
      final name = MetadataSetDuplicate.logMetadataName(element);
      if (name != null && !seen.add(name)) {
        rule.reportAtNode(element);
      }
    }
  }
}

/// Quick-fix removing a duplicate `LogMetadata` element from a set literal.
final class RemoveDuplicateMetadataFix extends ResolvedCorrectionProducer {
  /// Creates a [RemoveDuplicateMetadataFix] correction producer.
  RemoveDuplicateMetadataFix({required super.context});

  static const _fixKind = FixKind(
    'logd.fix.removeDuplicateMetadata',
    DartFixKindPriority.standard,
    'Remove duplicate LogMetadata entry',
  );

  @override
  CorrectionApplicability get applicability =>
      CorrectionApplicability.singleLocation;

  @override
  FixKind get fixKind => _fixKind;

  @override
  Future<void> compute(final ChangeBuilder builder) async {
    final setLiteral = node.thisOrAncestorOfType<SetOrMapLiteral>();
    if (setLiteral == null) {
      return;
    }

    final elements = setLiteral.elements;
    final offset = diagnostic?.offset ?? node.offset;
    final seen = <String>{};
    int? dupIndex;

    for (var i = 0; i < elements.length; i++) {
      final element = elements[i];
      if (element is! Expression) {
        continue;
      }
      final name = MetadataSetDuplicate.logMetadataName(element);
      if (name == null) {
        continue;
      }
      if (!seen.add(name) &&
          offset >= element.offset &&
          offset <= element.end) {
        dupIndex = i;
        break;
      }
    }

    if (dupIndex == null) {
      return;
    }

    final dup = elements[dupIndex];
    final nextToken = dup.endToken.next;
    final hasPrecedingComments = dup.beginToken.precedingComments != null;

    if (hasPrecedingComments && nextToken != null && nextToken.lexeme == ',') {
      await builder.addDartFileEdit(file, (final fileBuilder) {
        fileBuilder.addDeletion(
          SourceRange(dup.offset, nextToken.end - dup.offset),
        );
      });
      return;
    }

    if (dupIndex > 0) {
      final prev = elements[dupIndex - 1];
      await builder.addDartFileEdit(file, (final fileBuilder) {
        fileBuilder.addDeletion(SourceRange(prev.end, dup.end - prev.end));
      });
    } else if (elements.length > 1) {
      final next = elements[1];
      await builder.addDartFileEdit(file, (final fileBuilder) {
        fileBuilder.addDeletion(
          SourceRange(dup.offset, next.offset - dup.offset),
        );
      });
    }
  }
}
