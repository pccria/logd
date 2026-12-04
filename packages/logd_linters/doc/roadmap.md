# logd_linters Roadmap

Package version at time of writing: **0.2.0**

---

## Versioning Strategy

`logd_linters` follows the semver contract defined in
[`doc/semver_contract.md`](../../../doc/semver_contract.md):

| Increment | Triggers |
|---|---|
| **Patch** (`0.2.x`) | False-positive reductions, quick-fix AST edge-case fixes, and `analyzer` version compatibility shims. |
| **Minor** (`0.x.0`) | New lint rules (`AnalysisRule`), new IDE quick-fixes (`ResolvedCorrectionProducer`), or expanded core/satellite API checks. |
| **Major** (`x.0.0`) | Raising default rule severities in breaking ways, removing/renaming public rule codes, or dropping supported Dart SDK / `analyzer` floors. |

---

## Next Milestones

### 🔲 v0.3.0: Missing Quick-Fixes, Core v0.10.x Guardrails & Deeper Satellite Checks
**Goal**: Close the remaining quick-fix gaps across existing rules and add static enforcement for `logd` v0.10.x runtime contracts and satellite security invariants.

#### P0 — Quick-Fix Completeness
- [ ] **Auto-Register Satellite Serializers (`logd_missing_serializer_registration`)**:
  - Implement a `ResolvedCorrectionProducer` that inserts the missing `registerLogd*Serializers();` invocation inside `main()` or the enclosing configuration function (plus adds the missing package import if needed).
- [ ] **Safe Checkout Wrapping (`logd_checkout_without_release`)**:
  - Offer a quick-fix that wraps post-checkout statements in `try { ... } finally { doc.releaseRecursive(factory); }` using the receiver factory resolved from the `checkout*()` call.
- [ ] **TOON & SQLite Migration Fixes**:
  - Add quick-fixes for `logd_toon_invalid_config` (replace invalid empty/newline `delimiter` with `'\t'` or `maxDepth < 1` with `5`) and `SqliteHandler.queryLogs(...)` / `SqliteSink.queryLogs(...)` in `logd_avoid_deprecated_satellite_api` (rewrite simple `limit:` queries to `.query().limit(...).execute()`).

#### P1 — Core v0.10.x Invariants & Purity Depth
- [ ] **Deprecated Core APIs**:
  - Flag soft-deprecated `logd 0.10.x` APIs scheduled for `0.11.0`/`1.0.0` removal (`FileRotation.needsRotation`, `FileRotation.checkNeedsRotation`, `ColorDecorator`, `DarkTheme` / `LightTheme` deprecated members) with migration quick-fixes (`shouldRotate`, `StyleDecorator`).
- [ ] **Unsafe Terminal Raw Output Opt-Outs**:
  - Add an advisory (`INFO`/`WARNING`) rule flagging `allowSgr: true` on `ConsoleSink` / `ConsoleHandler` and `LogTag.raw` outside trusted/internal code, surfacing `logd 0.10.6` ANSI neutralization security defaults.
- [ ] **CLI Shutdown / Flush Verification**:
  - Warn when short-lived `main()` entry points configure `AsyncHandler`, `IsolateSink`, `NativeIsolateSink`, or buffered network/SQLite handlers without calling `Logger.flush()` or `Logger.shutdown()` before exit.
- [ ] **Deep Mutable Collection Detection**:
  - Extend `logd_decorator_not_immutable` and `logd_formatter_not_immutable` to catch `final` collection fields (`List`, `Map`, `Set`) mutated inside `format()` / `decorate()` methods (e.g., `.add`, `.clear`, `[]=`).

#### P2 — Satellite Ecosystem Hardening
- [ ] **`logd_network` Backpressure & Transport Safety**:
  - Flag deprecated `DropPolicy.block` (`v1.0.0` removal candidate due to deadlock risk) and non-localhost plaintext `http://` / `ws://` endpoints in `HttpSink` / `SocketSink`.
- [ ] **`logd_sqlite` Unbounded Query & Pool Checks**:
  - Warn on `SqliteHandler` / `SqliteSink` queries missing `.limit(...)` or unbounded cursor loops on production stores.
- [ ] **`logd_dio` Telemetry Safeguards**:
  - Flag `LogdDioOptions` enabling body/header logging alongside unguarded custom serializers or high-volume streams without size bounds.

---

### 🔲 v1.0.0: Rule Stabilization & IDE Integration Lock
**Goal**: Freeze diagnostic rule names (`lint_code`), severities, and suppressions alongside `logd` v1.0.0.

- [ ] Audit every rule code, diagnostic message, and severity against [`doc/CONTRIBUTING_DOCS.md`](../../../doc/CONTRIBUTING_DOCS.md).
- [ ] Document rule suppression recipes and CI exit-code profiles for team/monorepo presets.
- [ ] Verify end-to-end IDE fix compatibility across supported Dart SDK & `analyzer` matrix floors.

---

## Completed

### ✅ v0.2.0: Native `analysis_server_plugin`, Cross-Version AST Compatibility & 18-Rule Suite
- Migrated all 18 rules (`AnalysisRule`) and 12 quick-fixes (`ResolvedCorrectionProducer`) from `custom_lint_builder` to native `analysis_server_plugin` (`lib/main.dart`) with `analyzer >=12.0.0 <15.0.0` (`sdk: '^3.10.0'`) compatibility (ADR-014, ADR-015).
- Expanded `logd_handler_missing_dispose` to cover all 15 stateful core/satellite handlers and sinks (`AsyncHandler`, `FileSink`, `IsolateSink`, `NativeIsolateSink`, `SqliteHandler`, `SqliteSink`, `HttpSink`, `SocketSink`, `HttpServerSink`, `HttpDashboardHandler`, `ToonFileHandler`, `MarkdownFileHandler`, `GitHubStepSummaryHandler`, `HtmlFileHandler`, `HtmlFileSink`).
- Added Group C (`logd_unawaited_log_context`, `logd_missing_serializer_registration`) and Group E (`logd_dio_empty_redaction`, `logd_toon_invalid_config`, `logd_avoid_deprecated_satellite_api`) rules and quick-fixes.
- Hardened rule/fix precision (scoped `UnconsumedVariableVisitor`, `isInternalLogdSrcFile`, `PrefixedIdentifier` `stdout`, `const`/prefix preservation, `library;` import placement, `WrapInTryFinallyFix` comment/factory preservation, `RemoveDuplicateMetadataFix` sibling preservation).
- Built an `OverlayResourceProvider` quick-fix re-analysis test suite (`31/31` tests), an 18-rule live showcase in `packages/logd_linters/example/`, and automated CI enforcement.

### ✅ v0.1.2: Quick-Fix Automation Expansion
- Added IDE quick-fixes for `logd_metadata_set_duplicate`, `logd_missing_release_in_engine`, `logd_decorator_not_immutable`, and `logd_formatter_not_immutable` (`8/12` quick-fix coverage).

### ✅ v0.1.0 / v0.1.1: Initial Core Rule Suite & License Release
- Launched the initial 12 custom lint rules (Groups A–D), first 4 quick-fixes, example showcase harness, and BSD-3-Clause `LICENSE` compliance.
