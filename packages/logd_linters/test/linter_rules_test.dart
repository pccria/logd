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
import 'package:analyzer/file_system/overlay_file_system.dart';
import 'package:analyzer/file_system/physical_file_system.dart';
import 'package:analyzer/instrumentation/service.dart';
import 'package:analyzer/src/analysis_rule/rule_context.dart';
import 'package:analyzer/src/dart/analysis/analysis_context_collection.dart';
import 'package:analyzer/src/dart/element/type_system.dart';
import 'package:analyzer/src/lint/linter_visitor.dart';
import 'package:logd_linters/logd_linters.dart';
import 'package:logd_linters/src/utils/ast_helpers.dart';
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
  late OverlayResourceProvider overlayProvider;
  late AnalysisContextCollection collection;
  late PluginRegistryImpl registry;
  var overlayStamp = 1;

  setUpAll(() {
    packageRoot = _resolvePackageRoot();
    overlayProvider = OverlayResourceProvider(
      PhysicalResourceProvider.INSTANCE,
    );
    final testRulesPath = Directory.fromUri(
      packageRoot.resolve('test/rules'),
    ).path;
    final exampleLibPath = Directory.fromUri(
      packageRoot.resolve('example/lib'),
    ).path;
    collection = AnalysisContextCollection(
      includedPaths: [testRulesPath, exampleLibPath],
      resourceProvider: overlayProvider,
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

  Future<T> withOverlay<T>(
    final String relativePath,
    final String content,
    final Future<T> Function(ResolvedLibraryResult lib, ResolvedUnitResult unit)
    action,
  ) async {
    final filePath = File.fromUri(packageRoot.resolve(relativePath)).path;
    final context = collection.contextFor(filePath);
    overlayProvider.setOverlay(
      filePath,
      content: content,
      modificationStamp: ++overlayStamp,
    );
    context.changeFile(filePath);
    await context.applyPendingFileChanges();
    try {
      final lib =
          await context.currentSession.getResolvedLibrary(filePath)
              as ResolvedLibraryResult;
      return await action(lib, lib.units.first);
    } finally {
      overlayProvider.removeOverlay(filePath);
      context.changeFile(filePath);
      await context.applyPendingFileChanges();
    }
  }

  Future<void> verifyPatchedUnit({
    required final String relativePath,
    required final String patchedContent,
    required final AnalysisRule rule,
    required final int expectedRemainingDiagnostics,
  }) async {
    await withOverlay(relativePath, patchedContent, (
      final newLib,
      final newUnit,
    ) async {
      final compileErrors = newUnit.diagnostics
          .where((final d) => d.severity == Severity.error)
          .toList();
      expect(
        compileErrors,
        isEmpty,
        reason: 'Patched code has analyzer errors: $compileErrors',
      );
      final remaining = runRule(rule, newLib, newUnit);
      expect(remaining.length, expectedRemainingDiagnostics);
    });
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
        const path = 'test/rules/arena/missing_release_in_engine_test.dart';
        final lib = await resolveLibrary(path);
        final unit = lib.units.first;
        final rule = ruleByName('logd_missing_release_in_engine');
        final diagnostics = runRule(rule, lib, unit);
        expect(diagnostics.length, 1);

        final fixes = await computePluginFixes(lib, unit, diagnostics.first);
        final wrapFix = fixes.firstWhere(
          (final f) => f.kind.id == 'logd.fix.wrapInTryFinally',
        );
        final patched = _applySourceChanges(unit.content, wrapFix);
        expect(
          patched,
          contains('    } finally {\n      doc.releaseRecursive(factory);\n'),
        );
        await verifyPatchedUnit(
          relativePath: path,
          patchedContent: patched,
          rule: rule,
          expectedRemainingDiagnostics: 0,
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
        const path = 'test/rules/purity/decorator_not_immutable_test.dart';
        final lib = await resolveLibrary(path);
        final unit = lib.units.first;
        final rule = ruleByName('logd_decorator_not_immutable');
        final diagnostics = runRule(rule, lib, unit);
        expect(diagnostics.length, 2);

        final fixes = await computePluginFixes(lib, unit, diagnostics.first);
        final fix = fixes.firstWhere(
          (final f) => f.kind.id == 'logd.fix.makeDecoratorImmutable',
        );
        final patched = _applySourceChanges(unit.content, fix);
        expect(patched, contains('@immutable\nclass MutableDecorator'));
        expect(patched, contains('final String prefix;'));
        await verifyPatchedUnit(
          relativePath: path,
          patchedContent: patched,
          rule: rule,
          expectedRemainingDiagnostics: 1,
        );
      },
    );

    test(
      'FormatterNotImmutable flags mutable/unannotated formatters and fixes',
      () async {
        const path = 'test/rules/purity/formatter_not_immutable_test.dart';
        final lib = await resolveLibrary(path);
        final unit = lib.units.first;
        final rule = ruleByName('logd_formatter_not_immutable');
        final diagnostics = runRule(rule, lib, unit);
        expect(diagnostics.length, 2);

        final fixes = await computePluginFixes(lib, unit, diagnostics.first);
        final fix = fixes.firstWhere(
          (final f) => f.kind.id == 'logd.fix.makeFormatterImmutable',
        );
        final patched = _applySourceChanges(unit.content, fix);
        expect(patched, contains('@immutable\nclass MutableFormatter'));
        expect(patched, contains('final int callCount = 0;'));

        final secondFixes = await computePluginFixes(lib, unit, diagnostics[1]);
        final secondFix = secondFixes.firstWhere(
          (final f) => f.kind.id == 'logd.fix.makeFormatterImmutable',
        );
        final secondPatched = _applySourceChanges(unit.content, secondFix);
        expect(
          secondPatched,
          contains('@immutable\nclass MissingAnnotationFormatter'),
        );

        await withOverlay(path, patched, (final newLib, final newUnit) async {
          final compileErrors = newUnit.diagnostics
              .where(
                (final d) =>
                    d.severity == Severity.error &&
                    !(d.message.contains("'callCount'") &&
                        d.message.contains('final')),
              )
              .toList();
          expect(compileErrors, isEmpty);
          expect(runRule(rule, newLib, newUnit).length, 1);
        });
        await verifyPatchedUnit(
          relativePath: path,
          patchedContent: secondPatched,
          rule: rule,
          expectedRemainingDiagnostics: 1,
        );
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

      const examplePath =
          'example/lib/usage/avoid_print_sink_in_production.dart';
      final exampleLib = await resolveLibrary(examplePath);
      final unit = exampleLib.units.first;
      final rule = ruleByName('logd_avoid_print_sink_in_production');
      final diagnostics = runRule(rule, exampleLib, unit);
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
      await verifyPatchedUnit(
        relativePath: examplePath,
        patchedContent: patched,
        rule: rule,
        expectedRemainingDiagnostics: 0,
      );
    });

    test(
      'LogtagUseBitmask flags ==/!= comparisons and rewrites to &',
      () async {
        const path = 'test/rules/usage/logtag_use_bitmask_test.dart';
        final lib = await resolveLibrary(path);
        final unit = lib.units.first;
        final rule = ruleByName('logd_logtag_use_bitmask');
        final diagnostics = runRule(rule, lib, unit);
        expect(diagnostics.length, 2);

        final fixes = await computePluginFixes(lib, unit, diagnostics.first);
        final fix = fixes.firstWhere(
          (final f) => f.kind.id == 'logd.fix.useBitmaskCheck',
        );
        final patched = _applySourceChanges(unit.content, fix);
        expect(patched, contains('tags & LogTag.error != 0'));
        await verifyPatchedUnit(
          relativePath: path,
          patchedContent: patched,
          rule: rule,
          expectedRemainingDiagnostics: 1,
        );
      },
    );

    test(
      'LogBufferNotSunk detects un-sunk buffers and inserts sink() fix',
      () async {
        const path = 'test/rules/usage/log_buffer_not_sunk_test.dart';
        final lib = await resolveLibrary(path);
        final unit = lib.units.first;
        final rule = ruleByName('logd_log_buffer_not_sunk');
        final diagnostics = runRule(rule, lib, unit);
        expect(diagnostics.length, 1);

        final fixes = await computePluginFixes(lib, unit, diagnostics.first);
        final fix = fixes.firstWhere(
          (final f) => f.kind.id == 'logd.fix.sinkBuffer',
        );
        final patched = _applySourceChanges(unit.content, fix);
        expect(patched, contains('buf.sink();'));
        await verifyPatchedUnit(
          relativePath: path,
          patchedContent: patched,
          rule: rule,
          expectedRemainingDiagnostics: 0,
        );
      },
    );

    test(
      'HandlerMissingDispose detects leaks and inserts dispose() cleanly',
      () async {
        const path = 'test/rules/usage/handler_missing_dispose_test.dart';
        final lib = await resolveLibrary(path);
        final unit = lib.units.first;
        final rule = ruleByName('logd_handler_missing_dispose');
        final diagnostics = runRule(rule, lib, unit);
        expect(diagnostics.length, 7);

        final fixes = await computePluginFixes(lib, unit, diagnostics.first);
        final fix = fixes.firstWhere(
          (final f) => f.kind.id == 'logd.fix.disposeHandler',
        );
        final patched = _applySourceChanges(unit.content, fix);
        expect(patched, isNot(contains(');;\n')));
        expect(patched, contains('handler.dispose();'));
        await verifyPatchedUnit(
          relativePath: path,
          patchedContent: patched,
          rule: rule,
          expectedRemainingDiagnostics: 6,
        );
      },
    );

    test(
      'HandlerMissingEngine flags IsolateSink Handler and adds ArenaEngine()',
      () async {
        const path = 'test/rules/usage/handler_missing_engine_test.dart';
        final lib = await resolveLibrary(path);
        final unit = lib.units.first;
        final rule = ruleByName('logd_handler_missing_engine');
        final diagnostics = runRule(rule, lib, unit);
        expect(diagnostics.length, 1);

        final fixes = await computePluginFixes(lib, unit, diagnostics.first);
        final fix = fixes.firstWhere(
          (final f) => f.kind.id == 'logd.fix.addArenaEngine',
        );
        final patched = _applySourceChanges(unit.content, fix);
        expect(patched, contains('engine: ArenaEngine()'));
        await verifyPatchedUnit(
          relativePath: path,
          patchedContent: patched,
          rule: rule,
          expectedRemainingDiagnostics: 0,
        );
      },
    );

    test(
      'MetadataSetDuplicate flags duplicates and removes extra entry',
      () async {
        const path = 'test/rules/usage/metadata_set_duplicate_test.dart';
        final lib = await resolveLibrary(path);
        final unit = lib.units.first;
        final rule = ruleByName('logd_metadata_set_duplicate');
        final diagnostics = runRule(rule, lib, unit);
        expect(diagnostics.length, 1);

        final fixes = await computePluginFixes(lib, unit, diagnostics.first);
        final fix = fixes.firstWhere(
          (final f) => f.kind.id == 'logd.fix.removeDuplicateMetadata',
        );
        final patched = _applySourceChanges(unit.content, fix);
        expect(patched, contains('metadata: {LogMetadata.timestamp}'));
        await verifyPatchedUnit(
          relativePath: path,
          patchedContent: patched,
          rule: rule,
          expectedRemainingDiagnostics: 0,
        );
      },
    );

    test(
      'UnawaitedLogContext flags discarded Future and prepends await fix',
      () async {
        const path = 'test/rules/usage/unawaited_log_context_test.dart';
        final lib = await resolveLibrary(path);
        final unit = lib.units.first;
        final rule = ruleByName('logd_unawaited_log_context');
        final diagnostics = runRule(rule, lib, unit);
        expect(diagnostics.length, 1);

        final fixes = await computePluginFixes(lib, unit, diagnostics.first);
        final fix = fixes.firstWhere(
          (final f) => f.kind.id == 'logd.fix.awaitLogContext',
        );
        final patched = _applySourceChanges(unit.content, fix);
        expect(patched, contains("await LogContext.run({'traceId': 't-1'}"));
        await verifyPatchedUnit(
          relativePath: path,
          patchedContent: patched,
          rule: rule,
          expectedRemainingDiagnostics: 0,
        );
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
        const path = 'test/rules/satellite/dio_empty_redaction_test.dart';
        final lib = await resolveLibrary(path);
        final unit = lib.units.first;
        final rule = ruleByName('logd_dio_empty_redaction');
        final diagnostics = runRule(rule, lib, unit);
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
        await verifyPatchedUnit(
          relativePath: path,
          patchedContent: patched,
          rule: rule,
          expectedRemainingDiagnostics: 0,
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
      const path =
          'test/rules/satellite/avoid_deprecated_satellite_api_test.dart';
      final lib = await resolveLibrary(path);
      final unit = lib.units.first;
      final rule = ruleByName('logd_avoid_deprecated_satellite_api');
      final diagnostics = runRule(rule, lib, unit);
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
      await verifyPatchedUnit(
        relativePath: path,
        patchedContent: patched,
        rule: rule,
        expectedRemainingDiagnostics: 1,
      );
    });
  });

  group('Regression fixes & edge cases', () {
    test(
      'isInternalLogdSrcFile excludes logd/lib/src but not consumer lib/src',
      () {
        expect(
          isInternalLogdSrcFile('packages/logd/lib/src/logger/logger.dart'),
          isTrue,
        );
        expect(
          isInternalLogdSrcFile('my_app/lib/src/logging_setup.dart'),
          isFalse,
        );
      },
    );

    test(
      'AvoidPrintSinkInProduction flags consumer lib/src/ and preserves const',
      () async {
        const consumerSrcPath = 'example/lib/src/consumer_sink_case.dart';
        const source = '''
import 'package:logd/src/handler/handler.dart';

const handler = Handler(
  formatter: PlainFormatter(),
  sink: PrintSink(),
);
const explicitSink = const PrintSink();
''';
        final rule = ruleByName('logd_avoid_print_sink_in_production');
        final patchedFirst = await withOverlay(consumerSrcPath, source, (
          final lib,
          final unit,
        ) async {
          final diagnostics = runRule(rule, lib, unit);
          expect(diagnostics.length, 2);
          final fixes = await computePluginFixes(lib, unit, diagnostics.first);
          final fix = fixes.firstWhere(
            (final f) => f.kind.id == 'logd.fix.replacePrintSink',
          );
          return _applySourceChanges(unit.content, fix);
        });
        expect(patchedFirst, contains('sink: ConsoleSink()'));
        await verifyPatchedUnit(
          relativePath: consumerSrcPath,
          patchedContent: patchedFirst,
          rule: rule,
          expectedRemainingDiagnostics: 1,
        );

        final patchedSecond = await withOverlay(consumerSrcPath, patchedFirst, (
          final lib,
          final unit,
        ) async {
          final diagnostics = runRule(rule, lib, unit);
          expect(diagnostics.length, 1);
          final fixes = await computePluginFixes(lib, unit, diagnostics.first);
          final fix = fixes.firstWhere(
            (final f) => f.kind.id == 'logd.fix.replacePrintSink',
          );
          return _applySourceChanges(unit.content, fix);
        });
        expect(
          patchedSecond,
          contains('const explicitSink = const ConsoleSink();'),
        );
        await verifyPatchedUnit(
          relativePath: consumerSrcPath,
          patchedContent: patchedSecond,
          rule: rule,
          expectedRemainingDiagnostics: 0,
        );
      },
    );

    test('DocumentRetainedAcrossCycles catches this.field and skips closure '
        'locals', () async {
      const path = 'test/rules/arena/document_retained_across_cycles_test.dart';
      const source = '''
import 'package:logd/logd.dart';

class Holder {
  LogDocument? _saved;

  void handle(
    final LogDocument doc,
    final LogPipelineFactory factory,
  ) {
    final header = factory.checkoutHeader();
    factory.checkoutSection()..summary = header;
    this._saved = doc;
    void Function() fn;
    fn = () {
      LogDocument? closureLocal;
      closureLocal = doc;
    };
    fn();
  }
}
''';
      final rule = ruleByName('logd_document_retained_across_cycles');
      await withOverlay(path, source, (final lib, final unit) async {
        final diagnostics = runRule(rule, lib, unit);
        expect(diagnostics.length, 1);
        expect(
          unit.content.substring(
            diagnostics.first.offset,
            diagnostics.first.offset + diagnostics.first.length,
          ),
          'this._saved = doc',
        );
      });
    });

    test('MissingReleaseInEngine skips forwarding engines and preserves custom '
        'factory', () async {
      const path = 'test/rules/arena/missing_release_in_engine_test.dart';
      const source = '''
import 'package:logd/logd.dart';

class ForwardingEngine implements LogEngine {
  ForwardingEngine(this._inner);
  final LogEngine _inner;

  @override
  LogPipelineFactory get factory => _inner.factory;

  @override
  Future<void> execute(
    final LogEntry entry,
    final LogFormatter formatter,
    final List<LogDecorator> decorators,
    final LogSink sink,
  ) async {
    await _inner.execute(entry, formatter, decorators, sink);
  }
}

class CustomFactoryEngine implements LogEngine {
  CustomFactoryEngine(this._factory);
  final LogPipelineFactory _factory;

  @override
  LogPipelineFactory get factory => _factory;

  @override
  Future<void> execute(
    final LogEntry entry,
    final LogFormatter formatter,
    final List<LogDecorator> decorators,
    final LogSink sink,
  ) async {
    final doc = _factory.checkoutDocument();
    formatter.format(entry, doc, _factory);
    doc.releaseRecursive(_factory);
  }
}
''';
      final rule = ruleByName('logd_missing_release_in_engine');
      final patched = await withOverlay(path, source, (
        final lib,
        final unit,
      ) async {
        final diagnostics = runRule(rule, lib, unit);
        expect(diagnostics.length, 1);
        final fixes = await computePluginFixes(lib, unit, diagnostics.first);
        final fix = fixes.firstWhere(
          (final f) => f.kind.id == 'logd.fix.wrapInTryFinally',
        );
        return _applySourceChanges(unit.content, fix);
      });
      expect(patched, contains('doc.releaseRecursive(_factory);'));
      await verifyPatchedUnit(
        relativePath: path,
        patchedContent: patched,
        rule: rule,
        expectedRemainingDiagnostics: 0,
      );
    });

    test(
      'CheckoutWithoutRelease allows returning doc and cascades, flags consumer lib/src/',
      () async {
        const path = 'example/lib/src/consumer_checkout.dart';
        const source = '''
import 'package:logd/logd.dart';

LogDocument buildDoc(final LogPipelineFactory factory) {
  final doc = factory.checkoutDocument();
  return doc;
}

void releaseCascade(final LogPipelineFactory factory) {
  final doc = factory.checkoutDocument()..releaseRecursive(factory);
}

void leakInSrc(final LogPipelineFactory factory) {
  final doc = factory.checkoutDocument();
}
''';
        final rule = ruleByName('logd_checkout_without_release');
        await withOverlay(path, source, (final lib, final unit) async {
          final diagnostics = runRule(rule, lib, unit);
          expect(diagnostics.length, 1);
        });
      },
    );

    test(
      'FormatterPerformsStringRendering catches unprefixed stdout and print()',
      () async {
        const path =
            'test/rules/purity/formatter_performs_string_rendering_test.dart';
        const source = '''
import 'dart:io';
import 'package:logd/logd.dart';

@immutable
class BadIoFormatter implements LogFormatter {
  @override
  void format(
    final LogEntry entry,
    final LogDocument document,
    final LogPipelineFactory factory,
  ) {
    final w = stdout.terminalColumns;
    stdout..writeln(w);
    print(entry.message);
  }
}
''';
        final rule = ruleByName('logd_formatter_performs_string_rendering');
        await withOverlay(path, source, (final lib, final unit) async {
          final diagnostics = runRule(rule, lib, unit);
          expect(diagnostics.length, 3);
        });
      },
    );

    test('DecoratorNotImmutable honors @meta.immutable and respects library '
        'directive', () async {
      const path = 'test/rules/purity/decorator_not_immutable_test.dart';
      const source = '''
library sample_decorators;

import 'package:logd/logd.dart';
import 'package:meta/meta.dart' as meta;

@meta.immutable
class PrefixedGoodDecorator extends ContentDecorator {
  const PrefixedGoodDecorator();

  @override
  void decorate(
    final LogDocument document,
    final LogEntry entry,
    final LogPipelineFactory factory,
  ) {}
}

class MissingAnnotationDecorator extends ContentDecorator {
  MissingAnnotationDecorator(this.label);

  String label;

  @override
  void decorate(
    final LogDocument document,
    final LogEntry entry,
    final LogPipelineFactory factory,
  ) {}
}
''';
      final rule = ruleByName('logd_decorator_not_immutable');
      final patched = await withOverlay(path, source, (
        final lib,
        final unit,
      ) async {
        final diagnostics = runRule(rule, lib, unit);
        expect(diagnostics.length, 1);
        final fixes = await computePluginFixes(lib, unit, diagnostics.first);
        final fix = fixes.firstWhere(
          (final f) => f.kind.id == 'logd.fix.makeDecoratorImmutable',
        );
        return _applySourceChanges(unit.content, fix);
      });
      expect(patched, startsWith('library sample_decorators;'));
      expect(
        patched,
        contains('@meta.immutable\nclass MissingAnnotationDecorator'),
      );
      await verifyPatchedUnit(
        relativePath: path,
        patchedContent: patched,
        rule: rule,
        expectedRemainingDiagnostics: 0,
      );
    });

    test(
      'MetadataSetDuplicate preserves non-LogMetadata siblings in set',
      () async {
        const path = 'test/rules/usage/metadata_set_duplicate_test.dart';
        const source = '''
import 'package:logd/logd.dart';

PlainFormatter buildFormatter(final LogMetadata extra) => PlainFormatter(
  metadata: {LogMetadata.timestamp, extra, LogMetadata.timestamp},
);
''';
        final rule = ruleByName('logd_metadata_set_duplicate');
        final patched = await withOverlay(path, source, (
          final lib,
          final unit,
        ) async {
          final diagnostics = runRule(rule, lib, unit);
          expect(diagnostics.length, 1);
          final fixes = await computePluginFixes(lib, unit, diagnostics.first);
          final fix = fixes.firstWhere(
            (final f) => f.kind.id == 'logd.fix.removeDuplicateMetadata',
          );
          return _applySourceChanges(unit.content, fix);
        });
        expect(patched, contains('metadata: {LogMetadata.timestamp, extra}'));
        await verifyPatchedUnit(
          relativePath: path,
          patchedContent: patched,
          rule: rule,
          expectedRemainingDiagnostics: 0,
        );
      },
    );

    test(
      'LogtagUseBitmask parenthesizes low-precedence expressions and handles '
      'prefix',
      () async {
        const path = 'test/rules/usage/logtag_use_bitmask_test.dart';
        const source = '''
import 'package:logd/logd.dart' as logd;

bool hasTag(final int a, final int b) => a | b == logd.LogTag.error;
bool ignoreNone(final int a) => a == logd.LogTag.none;
''';
        final rule = ruleByName('logd_logtag_use_bitmask');
        final patched = await withOverlay(path, source, (
          final lib,
          final unit,
        ) async {
          final diagnostics = runRule(rule, lib, unit);
          expect(diagnostics.length, 1);
          final fixes = await computePluginFixes(lib, unit, diagnostics.first);
          final fix = fixes.firstWhere(
            (final f) => f.kind.id == 'logd.fix.useBitmaskCheck',
          );
          return _applySourceChanges(unit.content, fix);
        });
        expect(patched, contains('(a | b) & logd.LogTag.error != 0'));
        await verifyPatchedUnit(
          relativePath: path,
          patchedContent: patched,
          rule: rule,
          expectedRemainingDiagnostics: 0,
        );
      },
    );

    test(
      'HandlerMissingDispose inserts dispose before return statement',
      () async {
        const path = 'test/rules/usage/handler_missing_dispose_test.dart';
        const source = '''
import 'package:logd/logd.dart';

bool setup() {
  final handler = AsyncHandler(
    formatter: const PlainFormatter(),
    sink: ConsoleSink(),
  );
  return true;
}
''';
        final rule = ruleByName('logd_handler_missing_dispose');
        final patched = await withOverlay(path, source, (
          final lib,
          final unit,
        ) async {
          final diagnostics = runRule(rule, lib, unit);
          expect(diagnostics.length, 1);
          final fixes = await computePluginFixes(lib, unit, diagnostics.first);
          final fix = fixes.firstWhere(
            (final f) => f.kind.id == 'logd.fix.disposeHandler',
          );
          return _applySourceChanges(unit.content, fix);
        });
        expect(patched, contains('handler.dispose();\n  return true;'));
        await verifyPatchedUnit(
          relativePath: path,
          patchedContent: patched,
          rule: rule,
          expectedRemainingDiagnostics: 0,
        );
      },
    );

    test(
      'HandlerMissingDispose flags HtmlFileSink without dispose() and fixes',
      () async {
        const path = 'test/rules/usage/handler_missing_dispose_test.dart';
        const source = '''
import 'package:logd_html/logd_html.dart';

Future<void> writeHtml() async {
  final sink = HtmlFileSink('logs/app.html');
  sink.enabled;
}
''';
        final rule = ruleByName('logd_handler_missing_dispose');
        final patched = await withOverlay(path, source, (
          final lib,
          final unit,
        ) async {
          final diagnostics = runRule(rule, lib, unit);
          expect(diagnostics.length, 1);
          final fixes = await computePluginFixes(lib, unit, diagnostics.first);
          final fix = fixes.firstWhere(
            (final f) => f.kind.id == 'logd.fix.disposeHandler',
          );
          return _applySourceChanges(unit.content, fix);
        });
        expect(patched, contains('await sink.dispose();'));
        await verifyPatchedUnit(
          relativePath: path,
          patchedContent: patched,
          rule: rule,
          expectedRemainingDiagnostics: 0,
        );
      },
    );

    test(
      'UnawaitedLogContext adds async and await on synchronous function bodies',
      () async {
        const path = 'test/rules/usage/unawaited_log_context_test.dart';
        const source = '''
import 'package:logd/logd.dart';

void runSync() {
  LogContext.run({'id': '1'}, () async {});
}
''';
        final rule = ruleByName('logd_unawaited_log_context');
        final patched = await withOverlay(path, source, (
          final lib,
          final unit,
        ) async {
          final diagnostics = runRule(rule, lib, unit);
          expect(diagnostics.length, 1);
          final fixes = await computePluginFixes(lib, unit, diagnostics.first);
          final fix = fixes.firstWhere(
            (final f) => f.kind.id == 'logd.fix.awaitLogContext',
          );
          return _applySourceChanges(unit.content, fix);
        });
        expect(
          patched,
          contains("void runSync() async {\n  await LogContext.run("),
        );
        await verifyPatchedUnit(
          relativePath: path,
          patchedContent: patched,
          rule: rule,
          expectedRemainingDiagnostics: 0,
        );
      },
    );
  });
}
