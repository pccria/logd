// Copyright (c) 2026, Pooria Askari Moqaddam. All rights reserved.
// Use of this source code is governed by a BSD-3-Clause license that can be
// found in the LICENSE file.

import 'dart:io';

import 'package:analyzer/dart/analysis/analysis_context_collection.dart';
import 'package:analyzer/dart/analysis/results.dart';
import 'package:analyzer/file_system/physical_file_system.dart';
import 'package:custom_lint_builder/custom_lint_builder.dart';
import 'package:logd_linters/logd_linters.dart';
import 'package:test/test.dart';

Uri _resolvePackageRoot() {
  if (File('lib/logd_linters.dart').existsSync()) {
    return Directory.current.uri;
  }
  return Directory.current.uri.resolve('packages/logd_linters/');
}

String _applySourceChanges(final String original, final List<dynamic> changes) {
  if (changes.isEmpty) {
    return original;
  }
  final edits = <dynamic>[
    for (final fileEdit in (changes.first.change.edits as Iterable))
      ...(fileEdit.edits as Iterable),
  ]..sort((final a, final b) => (b.offset as int).compareTo(a.offset as int));

  var result = original;
  for (final edit in edits) {
    final offset = edit.offset as int;
    final length = edit.length as int;
    final replacement = edit.replacement as String;
    result = result.replaceRange(offset, offset + length, replacement);
  }
  return result;
}

void main() {
  late Uri packageRoot;
  late AnalysisContextCollection collection;
  late List<LintRule> registeredRules;

  setUpAll(() {
    packageRoot = _resolvePackageRoot();
    final testRulesPath = Directory.fromUri(
      packageRoot.resolve('test/rules'),
    ).path;
    collection = AnalysisContextCollection(
      includedPaths: [testRulesPath],
      resourceProvider: PhysicalResourceProvider.INSTANCE,
    );
    // ignore: invalid_use_of_internal_member
    registeredRules = createPlugin().getLintRules(
      // ignore: invalid_use_of_internal_member
      const CustomLintConfigs(
        enableAllLintRules: null,
        verbose: false,
        debug: false,
        rules: {},
      ),
    );
  });

  tearDownAll(() async {
    await collection.dispose();
  });

  Future<ResolvedUnitResult> resolveFixture(final String relativePath) async {
    final filePath = File.fromUri(packageRoot.resolve(relativePath)).path;
    final context = collection.contextFor(filePath);
    final result = await context.currentSession.getResolvedUnit(filePath);
    return result as ResolvedUnitResult;
  }

  DartLintRule ruleByName(final String name) => registeredRules
      .whereType<DartLintRule>()
      .firstWhere((final r) => r.code.name == name);

  test('plugin registers all 18 rules with unique lint codes', () {
    expect(registeredRules.length, 18);
    final names = registeredRules.map((final r) => r.code.name).toSet();
    expect(names.length, 18);
    expect(
      names,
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

  group('Rule & Quick-Fix Integration Tests', () {
    test(
      'HandlerMissingDispose detects core, satellite, and tail-function leaks + fixes cleanly',
      () async {
        final unit = await resolveFixture(
          'test/rules/usage/handler_missing_dispose_test.dart',
        );
        final rule = ruleByName('logd_handler_missing_dispose');
        final diagnostics = await rule.testRun(unit);

        // 2 badUsage/Typed + 4 badSatelliteUsage + 1 leakedInMain = 7 diagnostics
        expect(diagnostics.length, 7);

        // Verify quick-fix inserts dispose() cleanly before closing brace, never before ';'
        final fix = rule.getFixes().single as DartFix;
        final firstChanges = await fix.testRun(
          unit,
          diagnostics.first,
          diagnostics,
        );
        expect(firstChanges, isNotEmpty);
        final patched = _applySourceChanges(unit.content, firstChanges);
        expect(patched, isNot(contains(');;\n')));
        expect(patched, contains('handler.dispose();'));
      },
    );

    test(
      'LogBufferNotSunk detects un-sunk buffers and inserts valid sink() fix',
      () async {
        final unit = await resolveFixture(
          'test/rules/usage/log_buffer_not_sunk_test.dart',
        );
        final rule = ruleByName('logd_log_buffer_not_sunk');
        final diagnostics = await rule.testRun(unit);

        expect(diagnostics.length, 1);

        final fix = rule.getFixes().single as DartFix;
        final changes = await fix.testRun(unit, diagnostics.first, diagnostics);
        expect(changes, isNotEmpty);
        final patched = _applySourceChanges(unit.content, changes);
        expect(patched, contains('buf.sink();'));
      },
    );

    test(
      'UnawaitedLogContext flags discarded Future and prepends await fix',
      () async {
        final unit = await resolveFixture(
          'test/rules/usage/unawaited_log_context_test.dart',
        );
        final rule = ruleByName('logd_unawaited_log_context');
        final diagnostics = await rule.testRun(unit);

        expect(diagnostics.length, 1);

        final fix = rule.getFixes().single as DartFix;
        final changes = await fix.testRun(unit, diagnostics.first, diagnostics);
        expect(changes, isNotEmpty);
        final patched = _applySourceChanges(unit.content, changes);
        expect(patched, contains("await LogContext.run({'traceId': 't-1'}"));
      },
    );

    test(
      'MissingSerializerRegistration detects unregistered satellite exportConfig calls',
      () async {
        final unit = await resolveFixture(
          'test/rules/usage/missing_serializer_registration_test.dart',
        );
        final rule = ruleByName('logd_missing_serializer_registration');
        final diagnostics = await rule.testRun(unit);

        expect(diagnostics.length, 1);
      },
    );

    test(
      'DioEmptyRedaction detects empty redaction set and restores defaults',
      () async {
        final unit = await resolveFixture(
          'test/rules/satellite/dio_empty_redaction_test.dart',
        );
        final rule = ruleByName('logd_dio_empty_redaction');
        final diagnostics = await rule.testRun(unit);

        expect(diagnostics.length, 1);

        final fix = rule.getFixes().single as DartFix;
        final changes = await fix.testRun(unit, diagnostics.first, diagnostics);
        expect(changes, isNotEmpty);
        final patched = _applySourceChanges(unit.content, changes);
        expect(
          patched,
          contains('sensitiveHeaders: LogdDioOptions.defaultSensitiveHeaders'),
        );
      },
    );

    test(
      'ToonInvalidConfig detects empty/newline delimiter and maxDepth < 1',
      () async {
        final unit = await resolveFixture(
          'test/rules/satellite/toon_invalid_config_test.dart',
        );
        final rule = ruleByName('logd_toon_invalid_config');
        final diagnostics = await rule.testRun(unit);

        expect(diagnostics.length, 3);
      },
    );

    test(
      'AvoidDeprecatedSatelliteApi flags deprecated APIs and rewrites extractPreamble',
      () async {
        final unit = await resolveFixture(
          'test/rules/satellite/avoid_deprecated_satellite_api_test.dart',
        );
        final rule = ruleByName('logd_avoid_deprecated_satellite_api');
        final diagnostics = await rule.testRun(unit);

        expect(diagnostics.length, 2);

        final fix = rule.getFixes().single as DartFix;
        final toonDiag = diagnostics.firstWhere(
          (final d) => unit.content
              .substring(d.offset, d.offset + d.length)
              .contains('extractPreamble'),
        );
        final changes = await fix.testRun(unit, toonDiag, diagnostics);
        expect(changes, isNotEmpty);
        final patched = _applySourceChanges(unit.content, changes);
        expect(patched, contains('ToonSchema.parseBytes(bytes)?.toPreamble()'));
      },
    );
  });
}
