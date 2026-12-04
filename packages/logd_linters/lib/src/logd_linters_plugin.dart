// Copyright (c) 2026, Pooria Askari Moqaddam. All rights reserved.
// Use of this source code is governed by a BSD-3-Clause license that can be
// found in the LICENSE file.

/// Native Dart Analysis Server plugin definition for `logd_linters`.
library;

import 'package:analysis_server_plugin/plugin.dart';
import 'package:analysis_server_plugin/registry.dart';

import 'rules/arena/checkout_without_release.dart';
import 'rules/arena/document_retained_across_cycles.dart';
import 'rules/arena/missing_release_in_engine.dart';
import 'rules/config/freeze_on_unconfigured_logger.dart';
import 'rules/purity/decorator_not_immutable.dart';
import 'rules/purity/formatter_not_immutable.dart';
import 'rules/purity/formatter_performs_string_rendering.dart';
import 'rules/satellite/avoid_deprecated_satellite_api.dart';
import 'rules/satellite/dio_empty_redaction.dart';
import 'rules/satellite/toon_invalid_config.dart';
import 'rules/usage/avoid_print_sink_in_production.dart';
import 'rules/usage/handler_missing_dispose.dart';
import 'rules/usage/handler_missing_engine.dart';
import 'rules/usage/log_buffer_not_sunk.dart';
import 'rules/usage/logtag_use_bitmask.dart';
import 'rules/usage/metadata_set_duplicate.dart';
import 'rules/usage/missing_serializer_registration.dart';
import 'rules/usage/unawaited_log_context.dart';

/// Dart Analysis Server plugin registering all 18 `logd` static analysis
/// rules and their IDE quick-fixes.
final class LogdLintersPlugin extends Plugin {
  /// Creates a [LogdLintersPlugin] instance.
  LogdLintersPlugin();

  @override
  String get name => 'logd_linters';

  @override
  void register(final PluginRegistry registry) {
    // A — Arena / Lifecycle
    registry
      ..registerWarningRule(DocumentRetainedAcrossCycles())
      ..registerWarningRule(MissingReleaseInEngine())
      ..registerWarningRule(CheckoutWithoutRelease())
      // B — Purity
      ..registerWarningRule(FormatterPerformsStringRendering())
      ..registerWarningRule(DecoratorNotImmutable())
      ..registerWarningRule(FormatterNotImmutable())
      // C — Consumer Usage
      ..registerWarningRule(AvoidPrintSinkInProduction())
      ..registerWarningRule(LogtagUseBitmask())
      ..registerWarningRule(LogBufferNotSunk())
      ..registerWarningRule(HandlerMissingDispose())
      ..registerWarningRule(HandlerMissingEngine())
      ..registerWarningRule(MetadataSetDuplicate())
      ..registerWarningRule(UnawaitedLogContext())
      ..registerWarningRule(MissingSerializerRegistration())
      // D — Config
      ..registerWarningRule(FreezeOnUnconfiguredLogger())
      // E — Satellites & Security
      ..registerWarningRule(DioEmptyRedaction())
      ..registerWarningRule(ToonInvalidConfig())
      ..registerWarningRule(AvoidDeprecatedSatelliteApi())
      // Quick-fixes
      ..registerFixForRule(MissingReleaseInEngine.code, WrapInTryFinallyFix.new)
      ..registerFixForRule(
        DecoratorNotImmutable.code,
        MakeDecoratorImmutableFix.new,
      )
      ..registerFixForRule(
        FormatterNotImmutable.code,
        MakeFormatterImmutableFix.new,
      )
      ..registerFixForRule(AvoidPrintSinkInProduction.code, PrintSinkFix.new)
      ..registerFixForRule(LogtagUseBitmask.code, BitmaskFix.new)
      ..registerFixForRule(LogBufferNotSunk.code, SinkBufferFix.new)
      ..registerFixForRule(HandlerMissingDispose.code, DisposeHandlerFix.new)
      ..registerFixForRule(HandlerMissingEngine.code, AddArenaEngineFix.new)
      ..registerFixForRule(
        MetadataSetDuplicate.code,
        RemoveDuplicateMetadataFix.new,
      )
      ..registerFixForRule(UnawaitedLogContext.code, AwaitLogContextFix.new)
      ..registerFixForRule(
        DioEmptyRedaction.code,
        RestoreSensitiveDefaultsFix.new,
      )
      ..registerFixForRule(
        AvoidDeprecatedSatelliteApi.code,
        ReplaceExtractPreambleFix.new,
      );
  }
}
