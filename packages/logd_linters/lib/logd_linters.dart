// Copyright (c) 2026, Pooria Askari Moqaddam. All rights reserved.
// Use of this source code is governed by a BSD-3-Clause license that can be
// found in the LICENSE file.

/// Native Dart Analysis Server rules and quick-fixes for the `logd` logging
/// ecosystem.
///
/// ## Setup
///
/// Enable in `analysis_options.yaml` (Dart 3.10 / Flutter 3.38+):
/// ```yaml
/// plugins:
///   logd_linters: ^0.2.0
/// ```
///
/// For local development inside a workspace or from a path:
/// ```yaml
/// plugins:
///   logd_linters:
///     path: ../logd_linters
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

export 'main.dart' show plugin;
export 'src/logd_linters_plugin.dart' show LogdLintersPlugin;
export 'src/rules/arena/checkout_without_release.dart';
export 'src/rules/arena/document_retained_across_cycles.dart';
export 'src/rules/arena/missing_release_in_engine.dart';
export 'src/rules/config/freeze_on_unconfigured_logger.dart';
export 'src/rules/purity/decorator_not_immutable.dart';
export 'src/rules/purity/formatter_not_immutable.dart';
export 'src/rules/purity/formatter_performs_string_rendering.dart';
export 'src/rules/satellite/avoid_deprecated_satellite_api.dart';
export 'src/rules/satellite/dio_empty_redaction.dart';
export 'src/rules/satellite/toon_invalid_config.dart';
export 'src/rules/usage/avoid_print_sink_in_production.dart';
export 'src/rules/usage/handler_missing_dispose.dart';
export 'src/rules/usage/handler_missing_engine.dart';
export 'src/rules/usage/log_buffer_not_sunk.dart';
export 'src/rules/usage/logtag_use_bitmask.dart';
export 'src/rules/usage/metadata_set_duplicate.dart';
export 'src/rules/usage/missing_serializer_registration.dart';
export 'src/rules/usage/unawaited_log_context.dart';
