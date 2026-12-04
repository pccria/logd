# logd Linters — Session Log
> Append-only. Each entry records what was attempted, what broke, and what was learned.
> Never edit past entries. Add new entries at the top.

---

## 2026-12-04 | v0.2.0 | Native `analysis_server_plugin` Migration, Rule Hardening & Complete 18-Rule Showcase

### What We Did
- Migrated all 18 rules (`AnalysisRule`) and 12 quick-fixes (`ResolvedCorrectionProducer`) from `custom_lint_builder` to native `analysis_server_plugin` (`lib/main.dart` exporting `final plugin = LogdLintersPlugin();`), wired root `analysis_options.yaml`, and documented ADR-014 & ADR-015.
- Expanded `logd_handler_missing_dispose` to cover all 15 stateful core/satellite handlers and sinks (including `HtmlFileSink`), and added Group C/E rules (`logd_unawaited_log_context`, `logd_missing_serializer_registration`, `logd_dio_empty_redaction`, `logd_toon_invalid_config`, `logd_avoid_deprecated_satellite_api`).
- Built an `OverlayResourceProvider` re-analysis test suite in `packages/logd_linters/test/linter_rules_test.dart` (`31/31` tests passing) validating zero unexpected compile errors and diagnostic resolution across patched fix outputs.
- Removed `exclude: [example/**]` from `packages/logd_linters/analysis_options.yaml`, wired `example/lib/` to showcase all 18 rules natively in IDEs and CI, and added CI `Native Analyzer Plugin Check` + `dart analyze lib test`.

### Bugs Hit
1. **Dart 3.10.0 (`analyzer 12.x`) vs `analyzer 13+` AST Break**: Using `NamedArgument` / `.argumentExpression` failed on CI's `packages/logd (min SDK 3.10.0)` job.
   - **Fix**: Widened `analyzer: '>=12.0.0 <15.0.0'` and introduced token/entity helpers `namedArg` and `argumentExpression` in `ast_helpers.dart`.
2. **IDE `example/` Silence & `lib/src/` Blind Spot**: `exclude: [example/**]` suppressed Android Studio diagnostics locally, and `isLibrarySrcFile` skipped consumer `lib/src/` directories.
   - **Fix**: Removed `example/**` exclusion (scoping CI static analysis for `logd_linters` to `lib test`) and replaced consumer-skipping checks with `isInternalLogdSrcFile` (`/logd/lib/src/`).
3. **False Positives on IR Node Cascades & Test Fixtures**: Broadening `DocumentRetainedAcrossCycles` initially flagged `SectionNode..summary = header` in `json_formatter.dart` / `html_encoder_enhanced_test.dart` and `setUp(() { doc = ...; })` in tests.
   - **Fix**: Exempted field assignments whose field owner is `LogNode`/`LogDocument` and `setUp`/`test` lifecycle callbacks in `_test.dart` files.
4. **Rule/Fix Edge Cases & Cross-SDK Test Errors**: Fixed unprefixed `stdout.terminalColumns` (`PrefixedIdentifier`), `PrintSinkFix` `const`/prefix preservation, `applyImmutableClassFix` `library;` directive ordering, `RemoveDuplicateMetadataFix` sibling preservation, `WrapInTryFinallyFix` comment/factory preservation, `AwaitLogContextFix` sync-to-`async` support, and Dart 3.14.2 wording differences for `callCount++` after `final`.

### Decisions Explicitly Deferred (`v0.3.0`)
- Quick-fixes for `logd_missing_serializer_registration`, `logd_checkout_without_release`, `logd_toon_invalid_config`, and `SqliteHandler.queryLogs`.
- Core `v0.10.x` rules (`FileRotation.needsRotation`, `ColorDecorator`, `allowSgr` / `LogTag.raw` security warnings, deep collection mutability, missing `Logger.flush()` in CLI `main()`).

---

## 2026-07-09 | v0.1.2 | Implemented 4 Quick-Fixes and Version Bump

### What We Did
- Implemented and verified the 4 remaining quick-fixes on the `v0.1.2` roadmap:
  - `logd_metadata_set_duplicate` quick-fix (removes duplicate entries from metadata sets).
  - `logd_missing_release_in_engine` quick-fix (wraps execute blocks in `try-finally` and releases document).
  - `logd_decorator_not_immutable` & `logd_formatter_not_immutable` quick-fixes (adds `@immutable` and makes fields `final`).
- Bumped package version in `pubspec.yaml` to `0.1.2`.
- Documented changes in `CHANGELOG.md` and updated `STATUS.md`.
- Ran full workspace-wide tests and verified custom_lint runs clean under the example project.

---

## 2026-07-09 | v0.1.1 | Validation and Live Release

### What We Did
- Verified package version `0.1.1` is live.
- Successfully ran and verified package workspace tests (`dart test` in `packages/logd_linters` completed clean).
- Validated AST rule behaviors on the integration test suite in `packages/logd_linters/example` using `dart run custom_lint` (zero unexpected issues/violations found).
- Updated knowledge base `STATUS.md` to mark publishing as completed and pivot targets to the `v0.2.0` roadmap.

---

## 2026-07-03 | v0.1.0-RC | Initial Rules Implementation & Integration Test Harness

### What We Did
- Implemented initial 12 AST rules covering Arena lifecycle, package purity, engine config, and logger inheritance.
- Created `packages/logd_linters/example/` integration package containing target files with annotated expectations (`// expect_lint: rule_name`).
- Added 4 initial `DartFix` quick-fixes.
- Integrated `custom_lint` plugin harness to execute rules during static analysis.

### Bugs Hit
1. **The Scope Stack Bug**: An initial implementation of `CheckoutWithoutRelease` used a simple flat map of declarations within the visitor. This triggered false positives when exiting nested block functions or closures, because the visitor exited helper callbacks and prematurely cleared the main function registry.
   - **Fix**: Replaced the flat map with a structured Lexical Scope Stack (`List<Map<String, MethodInvocation>>`).
2. **Left-Hand-Side Element Resolution Issue**: In analyzer 8.x, simple identifiers on the LHS of assignments (e.g. `_lastDoc = document`) returned `null` for `.element`.
   - **Fix**: Used `node.writeElement ?? left.element` and resolved `PropertyAccessorElement` to its inducing variable to correctly detect document retention.
3. **Ghost vs. Configured Freeze False Positives**: `logd_freeze_on_unconfigured_logger` had no way of knowing if a logger was configured in preceding statements.
   - **Fix**: Walked back the enclosing block statement chain to look for static `Logger.configure(name, ...)` matching the target logger name.

### Decisions Explicitly Deferred
- Implementing the remaining 8 quick-fixes deferred to v0.2.0.
- Deep tracking of checkouts passed as parameters to helper methods (kept scoping simple to minimize false-positives).
