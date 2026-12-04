# Changelog

## 0.2.0

- **Native Dart Analysis Server Plugin (`analysis_server_plugin`) Migration**:
  - Migrated all 18 rules and 12 IDE quick-fixes from legacy `custom_lint_builder` / `custom_lint` to Dart's official `analysis_server_plugin` (`lib/main.dart` exposing `final plugin = LogdLintersPlugin();`) for Dart 3.10+ / 3.13+ (`analyzer` 13.x).
  - Resolves `Unknown request: analysis.setAnalysisRoots` plugin isolate failures in Android Studio and VS Code and integrates directly into native `dart analyze` and IDE quick-fix bulbs (`plugins: logd_linters: ^0.2.0` in `analysis_options.yaml`).
  - Migrated AST helpers (`PackageTypeChecker`, `BlockClassBody`, `ClassNamePart`, `NamedArgument`, shared `applyImmutableClassFix`) and fixed `LogTag.none` bitmask exemptions, `StandardEngine` `release()` recognition, `StandardPipelineFactory` / `Logger.shutdown()` exemptions, and `LogFormatter` interface exclusion.
- **AST Scoping & Quick-Fix Fixes**:
  - Refactored `logd_handler_missing_dispose` and `logd_log_buffer_not_sunk` to use a shared lexical `UnconsumedVariableVisitor` scope stack (`RecursiveAstVisitor`), fixing a bug where unconsumed variables in the final function of a file were missed.
  - Fixed `DisposeHandlerFix` and `SinkBufferFix` insertion offsets to insert cleanly before the enclosing block's closing brace (or after the enclosing statement `;`) with proper indentation and `async` awareness, preventing syntax errors before semicolons.
  - Added ownership-transfer (`return`) and `Logger.shutdown()` detection so factory helper functions and managed `Logger.configure` handlers do not produce false positives.
- **Expanded Disposal, Purity & Rule Accuracy**:
  - Extended `logd_handler_missing_dispose` beyond `AsyncHandler` to cover stateful core and satellite handlers/sinks (`FileSink`, `IsolateSink`, `NativeIsolateSink`, `SqliteHandler`, `SqliteSink`, `HttpSink`, `SocketSink`, `HttpServerSink`, `HttpDashboardHandler`, `ToonFileHandler`, `MarkdownFileHandler`, `GitHubStepSummaryHandler`, `HtmlFileHandler`, `HtmlFileSink`).
  - Verified `package:logd/` library origin in `logd_logtag_use_bitmask` and removed stale `v0.9.x` `networkSinkChecker` from `type_checkers.dart`.
  - Hardened rule & quick-fix edge cases: consumer `lib/src/` scanning via `isInternalLogdSrcFile`, `this.` field & closure-capture precision in `logd_document_retained_across_cycles` (with IR cascade & test lifecycle exemptions), unprefixed `stdout` / `print()` detection in `logd_formatter_performs_string_rendering`, `@meta.immutable` + `library;` directive + `const`/prefix preservation across fixes, and sibling preservation in `RemoveDuplicateMetadataFix`.
- **New Usage Rules (Group C)**:
  - `logd_unawaited_log_context` (`WARNING` + quick-fix): Flags discarded `Future` returns from `LogContext.run(..., () async { ... })` and prepends `await`.
  - `logd_missing_serializer_registration` (`INFO`): Detects `Logger.exportConfig` / `Logger.importConfig` calls paired with satellite components when `registerLogd*Serializers()` is missing from the function or `main()`.
- **New Satellite & Security Rules (Group E)**:
  - `logd_dio_empty_redaction` (`WARNING` + quick-fix): Flags empty `sensitiveHeaders`, `sensitiveQueryParams`, or `sensitiveBodyKeys` sets in `LogdDioOptions` and restores defaults.
  - `logd_toon_invalid_config` (`ERROR`): Flags invalid compile-time `delimiter` (`''`, `\n`, `\r`) or `maxDepth < 1` in `ToonFormatter`, `ToonFileHandler`, and `.async()`.
  - `logd_avoid_deprecated_satellite_api` (`INFO` + quick-fix): Flags `ToonEncoder.extractPreamble` (auto-rewrites to `ToonSchema.parseBytes(bytes)?.toPreamble()`) and `SqliteHandler.queryLogs` (suggests `.query()`).
- **Programmatic Testing & CI Enforcement**:
  - Rewrote `test/linter_rules_test.dart` to test all 18 `AnalysisRule`s and re-analyze all 12 `ResolvedCorrectionProducer` quick-fix outputs via `AnalysisContextCollection` + `OverlayResourceProvider`, updated `example/lib/` to showcase all 18 rules, and wired native example plugin verification into `.github/workflows/ci.yml`.
- **Documentation**:
  - Updated `README.md` with native `plugins:` configuration, `diagnostics:` profile toggles, inline `// ignore: logd_linters/...` syntax, and full 18-rule documentation.

## 0.1.7

- Minimum Dart SDK is now 3.10.0 (the previous 3.6.0 floor could not be resolved because of dependency requirements)
- **Maintenance**: Update repository, issue tracker, documentation, and raw asset URLs to reflect account migration to `pccria`.

## 0.1.5

- **Documentation**: Use absolute raw asset URLs for README visual diagrams to ensure proper rendering on pub.dev.

## 0.1.4

- **Documentation**: Added official high-DPI hero branding.

## 0.1.3: Handler Missing Dispose Rule & Quick-Fix

This release introduces static analysis rule C6 (`logd_handler_missing_dispose`) with an automated IDE quick-fix to detect un-disposed `AsyncHandler` instances.

- ### New Lint Rule (Group C)
  - **Handler Missing Dispose (`logd_handler_missing_dispose`)**: Fires when an `AsyncHandler` is instantiated in a scope without a corresponding call to `dispose()`, preventing abandoned worker isolates and open IPC control ports.
  - **Automated Quick-Fix**: Added IDE quick-fix to automatically insert `await handler.dispose();` before the instance goes out of scope.

## 0.1.2: Automation of Code-Style & Arena Lifecycle Rules (Quick-Fixes)

This release focuses on improving the developer experience by introducing automated IDE quick-fixes for core validation warnings.

- ### Automated Quick-Fixes (DartFix)
  - **Metadata Set Deduplication**: Added a fix for `logd_metadata_set_duplicate` that automatically removes duplicate entries from `metadata` set literals.
  - **LogEngine Lifecycle Safety**: Added a fix for `logd_missing_release_in_engine` that automatically wraps `execute` method bodies in `try-finally` and invokes `releaseRecursive` in the `finally` block to protect the object pool.
  - **Purity Enforcers (Immutability)**: Added fixes for `logd_decorator_not_immutable` and `logd_formatter_not_immutable` to automatically prepend the `@immutable` annotation (inserting the required `package:meta/meta.dart` import if missing) and convert mutable fields to `final`.

## 0.1.1: Licensing Cleanup

This patch release completes the package packaging requirements.

- ### Package Quality
  - **License File**: Populated the package `LICENSE` file.

## 0.1.0: Initial Custom Lint Release

Initial release of `logd_linters`, establishing the AST-based validation suite for `logd`.

- ### Rules Library (12 Rules, 4 Quick-Fixes)
  - **Arena Lifecycle (Group A)**: Introduced rules preventing pool-leak and use-after-free bugs (`logd_document_retained_across_cycles`, `logd_missing_release_in_engine`, `logd_checkout_without_release`).
  - **Formatter/Decorator Purity (Group B)**: Enforces physical-vs-semantic rendering boundaries (`logd_formatter_performs_string_rendering`, `logd_decorator_not_immutable`, `logd_formatter_not_immutable`).
  - **Consumer Usage (Group C)**: Prevents engine misconfiguration, duplicate metadata arguments, and print sinks in production (`logd_avoid_print_sink_in_production`, `logd_logtag_use_bitmask`, `logd_log_buffer_not_sunk`, `logd_handler_missing_engine`, `logd_metadata_set_duplicate`).
  - **Logger Config (Group D)**: Guards the logger inheritance system against unconfigured freeze attempts (`logd_freeze_on_unconfigured_logger`).
