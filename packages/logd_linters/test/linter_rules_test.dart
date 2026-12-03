// Copyright (c) 2026, Pooria Askari Moqaddam. All rights reserved.
// Use of this source code is governed by a BSD-3-Clause license that can be
// found in the LICENSE file.

// ignore_for_file: implementation_imports

import 'dart:io';

import 'package:analysis_server_plugin/edit/fix/dart_fix_context.dart';
import 'package:analysis_server_plugin/edit/fix/fix.dart';
import 'package:analysis_server_plugin/src/correction/dart_change_workspace.dart';
import 'package:analysis_server_plugin/src/correction/fix_generators.dart';
import 'package:analysis_server_plugin/src/correction/fix_processor.dart';
import 'package:analysis_server_plugin/src/registry.dart';
import 'package:analyzer/analysis_rule/rule_context.dart';
import 'package:analyzer/dart/analysis/analysis_context_collection.dart';
import 'package:analyzer/dart/analysis/results.dart';
import 'package:analyzer/diagnostic/diagnostic.dart';
import 'package:analyzer/error/listener.dart';
import 'package:analyzer/file_system/physical_file_system.dart';
import 'package:analyzer/instrumentation/service.dart';
import 'package:analyzer/src/analysis_rule/rule_context.dart';
import 'package:analyzer/src/dart/analysis/analysis_context_collection.dart';
import 'package:analyzer/src/dart/element/type_system.dart';
import 'package:analyzer/src/lint/linter_visitor.dart';
import 'package:logd_linters/logd_linters.dart';
import 'package:test/test.dart';

Uri _resolvePackageRoot() {
  if (File('lib/logd_linters.dart').existsSync()) {
    return Directory.current.uri;
  }
  return Directory.current.uri.resolve('packages/logd_linters/');
}

String _applySourceChanges(final String original, final Fix fix) {
  final edits = [for (final fileEdit in fix.change.edits) ...fileEdit.edits]
    ..sort((final a, final b) => b.offset.compareTo(a.offset));

  var result = original;
  for (final edit in edits) {
    result = result.replaceRange(
      edit.offset,
      edit.offset + edit.length,
      edit.replacement,
    );
  }
  return result;
}

void main() {
  late Uri packageRoot;
  late AnalysisContextCollection collection;
  late PluginRegistryImpl registry;

  setUpAll(() {
    packageRoot = _resolvePackageRoot();
    final testRulesPath = Directory.fromUri(
      packageRoot.resolve('test/rules'),
    ).path;
    final exampleLibPath = Directory.fromUri(
      packageRoot.resolve('example/lib'),
    ).path;
    collection = AnalysisContextCollection(
      includedPaths: [testRulesPath, exampleLibPath],
      resourceProvider: PhysicalResourceProvider.INSTANCE,
    );

    registeredFixGenerators
      ..clearLintProducers()
      ..clearWarningProducers();
    registry = PluginRegistryImpl('logd_linters');
    plugin.register(registry);
  });

  tearDownAll(() async {
    registeredFixGenerators
      ..clearLintProducers()
      ..clearWarningProducers();
    await collection.dispose();
  });

  Future<ResolvedLibraryResult> resolveLibrary(
    final String relativePath,
  ) async {
    final filePath = File.fromUri(packageRoot.resolve(relativePath)).path;
    final context = collection.contextFor(filePath);
    final result = await context.currentSession.getResolvedLibrary(filePath);
    return result as ResolvedLibraryResult;
  }

  AnalysisRule ruleByName(final String name) =>
      registry.warningRules[name]! as AnalysisRule;

  List<Diagnostic> runRule(
    final AnalysisRule rule,
    final ResolvedLibraryResult libraryResult,
    final ResolvedUnitResult targetUnit,
  ) {
    final filePath = targetUnit.path;
    final listener = RecordingDiagnosticListener();
    final contextUnit = RuleContextUnit(
      file: targetUnit.file,
      content: targetUnit.content,
      diagnosticReporter: DiagnosticReporter(
        listener,
        targetUnit.libraryElement.firstFragment.source,
      ),
      unit: targetUnit.unit,
    );
    final allUnits = [contextUnit];
    final contextImpl = collection as AnalysisContextCollectionImpl;
    final analysisContext = contextImpl.contextFor(filePath);
    final workspacePackage = analysisContext.contextRoot.workspace
        .findPackageFor(filePath);

    final ruleContext = RuleContextWithResolvedResults(
      allUnits,
      contextUnit,
      libraryResult.element.typeProvider,
      libraryResult.element.typeSystem as TypeSystemImpl,
      workspacePackage,
    );

    final visitorRegistry = RuleVisitorRegistryImpl(enableTiming: false);
    rule
      ..registerNodeProcessors(visitorRegistry, ruleContext)
      ..reporter = contextUnit.diagnosticReporter;
    ruleContext.currentUnit = contextUnit;
    targetUnit.unit.accept(
      AnalysisRuleVisitor(visitorRegistry, shouldPropagateExceptions: true),
    );
    AnalysisRuleVisitor(visitorRegistry).afterLibrary();

    return listener.diagnostics
        .where(
          (final d) =>
              d.diagnosticCode.lowerCaseName ==
              rule.diagnosticCode.lowerCaseName,
        )
        .toList();
  }

  Future<List<Fix>> computePluginFixes(
    final ResolvedLibraryResult libraryResult,
    final ResolvedUnitResult unitResult,
    final Diagnostic diagnostic,
  ) {
    final context = DartFixContext(
      instrumentationService: InstrumentationService.NULL_SERVICE,
      workspace: DartChangeWorkspace([unitResult.session]),
      libraryResult: libraryResult,
      unitResult: unitResult,
      error: diagnostic,
    );
    return computeFixes(context);
  }

  test('plugin registers all 18 warning rules enabled by default', () {
    expect(registry.warningRules.length, 18);
    expect(registry.lintRules, isEmpty);
    expect(
      registry.warningRules.keys,
      containsAll([
        'logd_document_retained_across_cycles',
        'logd_missing_release_in_engine',
        'logd_checkout_without_release',
        'logd_formatter_performs_string_rendering',
        'logd_decorator_not_immutable',
        'logd_formatter_not_immutable',
        'logd_avoid_print_sink_in_production',
        'logd_logtag_use_bitmask',
        'logd_log_buffer_not_sunk',
        'logd_handler_missing_dispose',
        'logd_handler_missing_engine',
        'logd_metadata_set_duplicate',
        'logd_unawaited_log_context',
        'logd_missing_serializer_registration',
        'logd_freeze_on_unconfigured_logger',
        'logd_dio_empty_redaction',
        'logd_toon_invalid_config',
        'logd_avoid_deprecated_satellite_api',
      ]),
    );
  });

  group('Group A — Arena & Lifecycle Rules', () {
    test('DocumentRetainedAcrossCycles flags field retention', () async {
      final lib = await resolveLibrary(
        'test/rules/arena/document_retained_across_cycles_test.dart',
      );
      final diagnostics = runRule(
        ruleByName('logd_document_retained_across_cycles'),
        lib,
        lib.units.first,
      );
      expect(diagnostics.length, 1);
    });

    test(
      'MissingReleaseInEngine flags missing finally release and wraps body',
      () async {
        final lib = await resolveLibrary(
          'test/rules/arena/missing_release_in_engine_test.dart',
        );
        final unit = lib.units.first;
        final diagnostics = runRule(
          ruleByName('logd_missing_release_in_engine'),
          lib,
          unit,
        );
        expect(diagnostics.length, 1);

        final fixes = await computePluginFixes(lib, unit, diagnostics.first);
        final wrapFix = fixes.firstWhere(
          (final f) => f.kind.id == 'logd.fix.wrapInTryFinally',
        );
        final patched = _applySourceChanges(unit.content, wrapFix);
        expect(
          patched,
          contains('finally {\n    doc.releaseRecursive(factory);'),
        );
      },
    );

    test('CheckoutWithoutRelease flags unreleased checkout calls', () async {
      final lib = await resolveLibrary(
        'test/rules/arena/checkout_without_release_test.dart',
      );
      final diagnostics = runRule(
        ruleByName('logd_checkout_without_release'),
        lib,
        lib.units.first,
      );
      expect(diagnostics.length, 1);
    });
  });

  group('Group B — Purity Rules', () {
    test('FormatterPerformsStringRendering flags terminalColumns and IOSink '
        'writes', () async {
      final lib = await resolveLibrary(
        'test/rules/purity/formatter_performs_string_rendering_test.dart',
      );
      final diagnostics = runRule(
        ruleByName('logd_formatter_performs_string_rendering'),
        lib,
        lib.units.first,
      );
      expect(diagnostics.length, 2);
    });

    test(
      'DecoratorNotImmutable flags mutable/unannotated decorators and fixes',
      () async {
        final lib = await resolveLibrary(
          'test/rules/purity/decorator_not_immutable_test.dart',
        );
        final unit = lib.units.first;
        final diagnostics = runRule(
          ruleByName('logd_decorator_not_immutable'),
          lib,
          unit,
        );
        expect(diagnostics.length, 2);

        final fixes = await computePluginFixes(lib, unit, diagnostics.first);
        final fix = fixes.firstWhere(
          (final f) => f.kind.id == 'logd.fix.makeDecoratorImmutable',
        );
        final patched = _applySourceChanges(unit.content, fix);
        expect(patched, contains('@immutable\nclass MutableDecorator'));
        expect(patched, contains('final String prefix;'));
      },
    );

    test(
      'FormatterNotImmutable flags mutable/unannotated formatters and fixes',
      () async {
        final lib = await resolveLibrary(
          'test/rules/purity/formatter_not_immutable_test.dart',
        );
        final unit = lib.units.first;
        final diagnostics = runRule(
          ruleByName('logd_formatter_not_immutable'),
          lib,
          unit,
        );
        expect(diagnostics.length, 2);

        final fixes = await computePluginFixes(lib, unit, diagnostics.first);
        final fix = fixes.firstWhere(
          (final f) => f.kind.id == 'logd.fix.makeFormatterImmutable',
        );
        final patched = _applySourceChanges(unit.content, fix);
        expect(patched, contains('@immutable\nclass MutableFormatter'));
        expect(patched, contains('final int callCount = 0;'));
      },
    );
  });

  group('Group C — Consumer Usage Rules', () {
    test('AvoidPrintSinkInProduction skips tests, flags example, and replaces '
        'sink', () async {
      final testLib = await resolveLibrary(
        'test/rules/usage/avoid_print_sink_in_production_test.dart',
      );
      expect(
        runRule(
          ruleByName('logd_avoid_print_sink_in_production'),
          testLib,
          testLib.units.first,
        ),
        isEmpty,
      );

      final exampleLib = await resolveLibrary(
        'example/lib/usage/avoid_print_sink_in_production.dart',
      );
      final unit = exampleLib.units.first;
      final diagnostics = runRule(
        ruleByName('logd_avoid_print_sink_in_production'),
        exampleLib,
        unit,
      );
      expect(diagnostics.length, 1);

      final fixes = await computePluginFixes(
        exampleLib,
        unit,
        diagnostics.first,
      );
      final fix = fixes.firstWhere(
        (final f) => f.kind.id == 'logd.fix.replacePrintSink',
      );
      final patched = _applySourceChanges(unit.content, fix);
      expect(patched, contains('sink: ConsoleSink()'));
    });

    test(
      'LogtagUseBitmask flags ==/!= comparisons and rewrites to &',
      () async {
        final lib = await resolveLibrary(
          'test/rules/usage/logtag_use_bitmask_test.dart',
        );
        final unit = lib.units.first;
        final diagnostics = runRule(
          ruleByName('logd_logtag_use_bitmask'),
          lib,
          unit,
        );
        expect(diagnostics.length, 2);

        final fixes = await computePluginFixes(lib, unit, diagnostics.first);
        final fix = fixes.firstWhere(
          (final f) => f.kind.id == 'logd.fix.useBitmaskCheck',
        );
        final patched = _applySourceChanges(unit.content, fix);
        expect(patched, contains('tags & LogTag.error != 0'));
      },
    );

    test(
      'LogBufferNotSunk detects un-sunk buffers and inserts sink() fix',
      () async {
        final lib = await resolveLibrary(
          'test/rules/usage/log_buffer_not_sunk_test.dart',
        );
        final unit = lib.units.first;
        final diagnostics = runRule(
          ruleByName('logd_log_buffer_not_sunk'),
          lib,
          unit,
        );
        expect(diagnostics.length, 1);

        final fixes = await computePluginFixes(lib, unit, diagnostics.first);
        final fix = fixes.firstWhere(
          (final f) => f.kind.id == 'logd.fix.sinkBuffer',
        );
        final patched = _applySourceChanges(unit.content, fix);
        expect(patched, contains('buf.sink();'));
      },
    );

    test(
      'HandlerMissingDispose detects leaks and inserts dispose() cleanly',
      () async {
        final lib = await resolveLibrary(
          'test/rules/usage/handler_missing_dispose_test.dart',
        );
        final unit = lib.units.first;
        final diagnostics = runRule(
          ruleByName('logd_handler_missing_dispose'),
          lib,
          unit,
        );
        expect(diagnostics.length, 7);

        final fixes = await computePluginFixes(lib, unit, diagnostics.first);
        final fix = fixes.firstWhere(
          (final f) => f.kind.id == 'logd.fix.disposeHandler',
        );
        final patched = _applySourceChanges(unit.content, fix);
        expect(patched, isNot(contains(');;\n')));
        expect(patched, contains('handler.dispose();'));
      },
    );

    test(
      'HandlerMissingEngine flags IsolateSink Handler and adds ArenaEngine()',
      () async {
        final lib = await resolveLibrary(
          'test/rules/usage/handler_missing_engine_test.dart',
        );
        final unit = lib.units.first;
        final diagnostics = runRule(
          ruleByName('logd_handler_missing_engine'),
          lib,
          unit,
        );
        expect(diagnostics.length, 1);

        final fixes = await computePluginFixes(lib, unit, diagnostics.first);
        final fix = fixes.firstWhere(
          (final f) => f.kind.id == 'logd.fix.addArenaEngine',
        );
        final patched = _applySourceChanges(unit.content, fix);
        expect(patched, contains('engine: ArenaEngine()'));
      },
    );

    test(
      'MetadataSetDuplicate flags duplicates and removes extra entry',
      () async {
        final lib = await resolveLibrary(
          'test/rules/usage/metadata_set_duplicate_test.dart',
        );
        final unit = lib.units.first;
        final diagnostics = runRule(
          ruleByName('logd_metadata_set_duplicate'),
          lib,
          unit,
        );
        expect(diagnostics.length, 1);

        final fixes = await computePluginFixes(lib, unit, diagnostics.first);
        final fix = fixes.firstWhere(
          (final f) => f.kind.id == 'logd.fix.removeDuplicateMetadata',
        );
        final patched = _applySourceChanges(unit.content, fix);
        expect(patched, contains('metadata: {LogMetadata.timestamp}'));
      },
    );

    test(
      'UnawaitedLogContext flags discarded Future and prepends await fix',
      () async {
        final lib = await resolveLibrary(
          'test/rules/usage/unawaited_log_context_test.dart',
        );
        final unit = lib.units.first;
        final diagnostics = runRule(
          ruleByName('logd_unawaited_log_context'),
          lib,
          unit,
        );
        expect(diagnostics.length, 1);

        final fixes = await computePluginFixes(lib, unit, diagnostics.first);
        final fix = fixes.firstWhere(
          (final f) => f.kind.id == 'logd.fix.awaitLogContext',
        );
        final patched = _applySourceChanges(unit.content, fix);
        expect(patched, contains("await LogContext.run({'traceId': 't-1'}"));
      },
    );

    test(
      'MissingSerializerRegistration detects unregistered satellite calls',
      () async {
        final lib = await resolveLibrary(
          'test/rules/usage/missing_serializer_registration_test.dart',
        );
        final diagnostics = runRule(
          ruleByName('logd_missing_serializer_registration'),
          lib,
          lib.units.first,
        );
        expect(diagnostics.length, 1);
      },
    );
  });

  group('Group D — Configuration Rules', () {
    test(
      'FreezeOnUnconfiguredLogger flags ghost Logger.get().freezeInheritance()',
      () async {
        final lib = await resolveLibrary(
          'test/rules/config/freeze_on_unconfigured_logger_test.dart',
        );
        final diagnostics = runRule(
          ruleByName('logd_freeze_on_unconfigured_logger'),
          lib,
          lib.units.first,
        );
        expect(diagnostics.length, 1);
      },
    );
  });

  group('Group E — Satellite & Security Rules', () {
    test(
      'DioEmptyRedaction detects empty redaction set and restores defaults',
      () async {
        final lib = await resolveLibrary(
          'test/rules/satellite/dio_empty_redaction_test.dart',
        );
        final unit = lib.units.first;
        final diagnostics = runRule(
          ruleByName('logd_dio_empty_redaction'),
          lib,
          unit,
        );
        expect(diagnostics.length, 1);

        final fixes = await computePluginFixes(lib, unit, diagnostics.first);
        final fix = fixes.firstWhere(
          (final f) => f.kind.id == 'logd.fix.restoreSensitiveDefaults',
        );
        final patched = _applySourceChanges(unit.content, fix);
        expect(
          patched,
          contains('sensitiveHeaders: LogdDioOptions.defaultSensitiveHeaders'),
        );
      },
    );

    test(
      'ToonInvalidConfig detects empty/newline delimiter and maxDepth < 1',
      () async {
        final lib = await resolveLibrary(
          'test/rules/satellite/toon_invalid_config_test.dart',
        );
        final diagnostics = runRule(
          ruleByName('logd_toon_invalid_config'),
          lib,
          lib.units.first,
        );
        expect(diagnostics.length, 3);
      },
    );

    test('AvoidDeprecatedSatelliteApi flags deprecated APIs and rewrites '
        'extractPreamble', () async {
      final lib = await resolveLibrary(
        'test/rules/satellite/avoid_deprecated_satellite_api_test.dart',
      );
      final unit = lib.units.first;
      final diagnostics = runRule(
        ruleByName('logd_avoid_deprecated_satellite_api'),
        lib,
        unit,
      );
      expect(diagnostics.length, 2);

      final toonDiag = diagnostics.firstWhere(
        (final d) => unit.content
            .substring(d.offset, d.offset + d.length)
            .contains('extractPreamble'),
      );
      final fixes = await computePluginFixes(lib, unit, toonDiag);
      final fix = fixes.firstWhere(
        (final f) => f.kind.id == 'logd.fix.replaceExtractPreamble',
      );
      final patched = _applySourceChanges(unit.content, fix);
      expect(patched, contains('ToonSchema.parseBytes(bytes)?.toPreamble()'));
    });
  });
}
