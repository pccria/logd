// Copyright (c) 2026, Pooria Askari Moqaddam. All rights reserved.
// Use of this source code is governed by a BSD-3-Clause license that can be
// found in the LICENSE file.

// ignore_for_file: comment_references

/// Rule C5 — `logd_handler_missing_engine`.
library;

import 'package:analysis_server_plugin/edit/dart/correction_producer.dart';
import 'package:analysis_server_plugin/edit/dart/dart_fix_kind_priority.dart';
import 'package:analyzer/analysis_rule/analysis_rule.dart';
import 'package:analyzer/analysis_rule/rule_context.dart';
import 'package:analyzer/analysis_rule/rule_visitor_registry.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/error/error.dart';
import 'package:analyzer/source/line_info.dart';
import 'package:analyzer/source/source_range.dart';
import 'package:analyzer_plugin/utilities/change_builder/change_builder_core.dart';
import 'package:analyzer_plugin/utilities/fixes/fixes.dart';

import '../../utils/ast_helpers.dart';
import '../../utils/type_checkers.dart';

/// **C5** — Fires when a `Handler` is constructed with an `IsolateSink` or
/// `NativeIsolateSink` as its `sink:` argument but the `engine:` parameter
/// is absent (defaulting to `StandardEngine`).
///
/// `IsolateSink` and `NativeIsolateSink` are designed for high-throughput
/// async I/O. Without `ArenaEngine`, every log cycle allocates a fresh
/// `LogDocument` from the heap, defeating the sink's performance benefit.
///
/// ### Bad
/// ```dart
/// final handler = Handler(
///   formatter: StructuredFormatter(metadata: {}),
///   sink: IsolateSink(worker), // ← C5: missing engine: ArenaEngine()
/// );
/// ```
///
/// ### Good
/// ```dart
/// final handler = Handler(
///   formatter: StructuredFormatter(metadata: {}),
///   sink: IsolateSink(worker),
///   engine: ArenaEngine(), // ✓
/// );
/// ```
final class HandlerMissingEngine extends AnalysisRule {
  /// Creates a [HandlerMissingEngine] rule.
  HandlerMissingEngine()
    : super(
        name: code.lowerCaseName,
        description:
            'Recommend pairing IsolateSink or NativeIsolateSink Handlers '
            'with ArenaEngine.',
      );

  /// Diagnostic code reported by [HandlerMissingEngine].
  static const LintCode code = LintCode(
    'logd_handler_missing_engine',
    'IsolateSink / NativeIsolateSink are high-throughput sinks that '
        'work best with ArenaEngine. Add engine: ArenaEngine() to Handler.',
    correctionMessage:
        "Add 'engine: ArenaEngine()' to the Handler constructor.",
    severity: DiagnosticSeverity.INFO,
  );

  @override
  DiagnosticCode get diagnosticCode => code;

  @override
  void registerNodeProcessors(
    final RuleVisitorRegistry registry,
    final RuleContext context,
  ) {
    registry.addInstanceCreationExpression(this, _Visitor(this));
  }
}

final class _Visitor extends SimpleAstVisitor<void> {
  _Visitor(this.rule);

  final HandlerMissingEngine rule;

  @override
  void visitInstanceCreationExpression(final InstanceCreationExpression node) {
    final type = node.staticType;
    if (type == null || !handlerChecker.isExactlyType(type)) {
      return;
    }

    final args = node.argumentList;
    if (namedArg(args, 'engine') != null) {
      return;
    }

    final sinkArg = namedArg(args, 'sink');
    if (sinkArg == null) {
      return;
    }

    final sinkType = sinkArg.value.staticType;
    if (sinkType == null) {
      return;
    }

    final isIsolateSink =
        isolateSinkChecker.isAssignableFromType(sinkType) ||
        nativeIsolateSinkChecker.isAssignableFromType(sinkType);
    if (!isIsolateSink) {
      return;
    }

    rule.reportAtNode(node);
  }
}

/// Quick-fix adding `engine: ArenaEngine()` to a `Handler` constructor call.
final class AddArenaEngineFix extends ResolvedCorrectionProducer {
  /// Creates an [AddArenaEngineFix] correction producer.
  AddArenaEngineFix({required super.context});

  static const _fixKind = FixKind(
    'logd.fix.addArenaEngine',
    DartFixKindPriority.standard,
    "Add 'engine: ArenaEngine()'",
  );

  @override
  CorrectionApplicability get applicability =>
      CorrectionApplicability.acrossSingleFile;

  @override
  FixKind get fixKind => _fixKind;

  @override
  Future<void> compute(final ChangeBuilder builder) async {
    final creation = node.thisOrAncestorOfType<InstanceCreationExpression>();
    if (creation == null) {
      return;
    }
    final type = creation.staticType;
    if (type == null || !handlerChecker.isExactlyType(type)) {
      return;
    }

    final args = creation.argumentList;
    final closingParen = args.rightParenthesis;
    final lineInfo = unitResult.lineInfo;
    final content = unitResult.content;
    final prefix = creation.constructorName.type.importPrefix?.name;
    final ctorPrefix = prefix == null ? '' : '$prefix.';

    final isMultiline =
        args.arguments.isNotEmpty &&
        lineInfo.getLocation(args.leftParenthesis.offset).lineNumber !=
            lineInfo.getLocation(args.arguments.last.offset).lineNumber;

    final String argIndent;
    final String closeIndent;
    if (isMultiline) {
      argIndent = _lineIndent(content, lineInfo, args.arguments.last.offset);
      closeIndent = _lineIndent(content, lineInfo, closingParen.offset);
    } else {
      closeIndent = _lineIndent(content, lineInfo, creation.offset);
      argIndent = '$closeIndent  ';
    }

    final prevToken = closingParen.previous;
    final hasTrailingComma =
        args.arguments.isNotEmpty && prevToken?.lexeme == ',';
    final hasTrailingComments = closingParen.precedingComments != null;

    await builder.addDartFileEdit(file, (final fileBuilder) {
      if (hasTrailingComma && !hasTrailingComments && prevToken != null) {
        fileBuilder.addSimpleReplacement(
          SourceRange(prevToken.end, closingParen.offset - prevToken.end),
          '\n$argIndent'
          'engine: ${ctorPrefix}ArenaEngine(),\n$closeIndent',
        );
      } else {
        final comma = args.arguments.isNotEmpty && !hasTrailingComma ? ',' : '';
        fileBuilder.addSimpleInsertion(
          closingParen.offset,
          '$comma\n$argIndent'
          'engine: ${ctorPrefix}ArenaEngine(),\n$closeIndent',
        );
      }
    });
  }

  String _lineIndent(
    final String content,
    final LineInfo lineInfo,
    final int offset,
  ) {
    final lineNumber = lineInfo.getLocation(offset).lineNumber;
    final lineStart = lineInfo.getOffsetOfLine(lineNumber - 1);
    var end = lineStart;
    while (end < content.length &&
        (content[end] == ' ' || content[end] == '\t')) {
      end++;
    }
    return content.substring(lineStart, end);
  }
}
