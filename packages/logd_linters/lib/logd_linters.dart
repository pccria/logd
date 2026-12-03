// Copyright (c) 2026, Pooria Askari Moqaddam. All rights reserved.
// Use of this source code is governed by a BSD-3-Clause license that can be
// found in the LICENSE file.

/// Custom lint rules and IDE quick-fixes for the `logd` logging ecosystem.
///
/// ## Setup
///
/// Add to your package's `pubspec.yaml`:
/// ```yaml
/// dev_dependencies:
///   custom_lint: ^latest_version
///   logd_linters: ^latest_version
/// ```
///
/// Enable in `analysis_options.yaml`:
/// ```yaml
/// analyzer:
///   plugins:
///     - custom_lint
/// ```
///
/// ## Rule groups
///
/// - **Arena/Lifecycle (A)**: Protects the LIFO object pool from leaks and
///   use-after-free.
/// - **Purity (B)**: Enforces the semantic vs. physical rendering boundary.
/// - **Consumer Usage (C)**: Guards idiomatic `logd` usage, handler disposal,
///   `LogContext.run` awaiting, and isolate serializer registration.
/// - **Config (D)**: Guards the logger inheritance configuration system.
/// - **Satellites & Security (E)**: Catches Dio redaction gaps, invalid TOON
///   configs, and deprecated satellite APIs.
library;

import 'package:custom_lint_builder/custom_lint_builder.dart';

import 'src/rules/arena/checkout_without_release.dart';
import 'src/rules/arena/document_retained_across_cycles.dart';
import 'src/rules/arena/missing_release_in_engine.dart';
import 'src/rules/config/freeze_on_unconfigured_logger.dart';
import 'src/rules/purity/decorator_not_immutable.dart';
import 'src/rules/purity/formatter_not_immutable.dart';
import 'src/rules/purity/formatter_performs_string_rendering.dart';
import 'src/rules/satellite/avoid_deprecated_satellite_api.dart';
import 'src/rules/satellite/dio_empty_redaction.dart';
import 'src/rules/satellite/toon_invalid_config.dart';
import 'src/rules/usage/avoid_print_sink_in_production.dart';
import 'src/rules/usage/handler_missing_dispose.dart';
import 'src/rules/usage/handler_missing_engine.dart';
import 'src/rules/usage/log_buffer_not_sunk.dart';
import 'src/rules/usage/logtag_use_bitmask.dart';
import 'src/rules/usage/metadata_set_duplicate.dart';
import 'src/rules/usage/missing_serializer_registration.dart';
import 'src/rules/usage/unawaited_log_context.dart';

/// The plugin entry point required by `custom_lint_builder`.
PluginBase createPlugin() => _LogdLintersPlugin();

class _LogdLintersPlugin extends PluginBase {
  @override
  List<LintRule> getLintRules(final CustomLintConfigs configs) => [
    // A — Arena / Lifecycle
    const DocumentRetainedAcrossCycles(),
    const MissingReleaseInEngine(),
    const CheckoutWithoutRelease(),

    // B — Purity
    const FormatterPerformsStringRendering(),
    const DecoratorNotImmutable(),
    const FormatterNotImmutable(),

    // C — Consumer Usage
    const AvoidPrintSinkInProduction(),
    const LogtagUseBitmask(),
    const LogBufferNotSunk(),
    const HandlerMissingDispose(),
    const HandlerMissingEngine(),
    const MetadataSetDuplicate(),
    const UnawaitedLogContext(),
    const MissingSerializerRegistration(),

    // D — Config
    const FreezeOnUnconfiguredLogger(),

    // E — Satellites & Security
    const DioEmptyRedaction(),
    const ToonInvalidConfig(),
    const AvoidDeprecatedSatelliteApi(),
  ];
}
