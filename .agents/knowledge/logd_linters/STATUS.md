# logd Linters — Status
> Current as of: `logd_linters` v0.2.0 (`analysis_server_plugin`, 18 rules, 12 quick-fixes) | Updated: 2026-12-04

---

## Release State

| Milestone | Status |
|---|---|
| v0.1.0/v0.1.1 — 12 rules, 4 quick-fixes, `custom_lint` harness | ✅ Released |
| v0.1.2 — 4 additional quick-fixes (8/12 total) | ✅ Released |
| v0.2.0 — Native `analysis_server_plugin`, 18 rules, 12 fixes, `analyzer` 12–14 compat, live 18-rule `example/`, re-analysis tests, ADR-014 & ADR-015 | ✅ Ready for release (PR `#113`, 24/24 CI checks green) |
| Workspace-wide native plugin enforcement | ✅ Enabled via root `analysis_options.yaml` (`plugins: logd_linters:`) |
| v0.3.0 — Remaining 4 quick-fixes, core `v0.10.x` deprecations & ANSI rules, deeper satellite checks | 🔲 Planned (`packages/logd_linters/doc/roadmap.md`) |

---

## Next Steps (Ordered)

### 1. Merge PR `#113` & Publish `v0.2.0`
Merge PR `#113` (`dev` → `master`), tag `logd_linters-v0.2.0`, publish `logd_linters` `v0.2.0` to pub.dev, and align `example/pubspec.yaml` when consumed externally.

### 2. Begin `v0.3.0` Milestones
Execute `P0`–`P2` items in [`packages/logd_linters/doc/roadmap.md`](../../../packages/logd_linters/doc/roadmap.md).

---

## Rules Inventory (18 Rules · 12 Quick-Fixes)

| # | Rule | Group | Severity | Quick-Fix |
|---|---|---|---|---|
| 1 | `logd_document_retained_across_cycles` | A — Arena Lifecycle | Error | 🔲 |
| 2 | `logd_missing_release_in_engine` | A — Arena Lifecycle | Error | ✅ `WrapInTryFinallyFix` |
| 3 | `logd_checkout_without_release` | A — Arena Lifecycle | Warning | 🔲 |
| 4 | `logd_formatter_performs_string_rendering` | B — Purity & Boundaries | Warning | 🔲 |
| 5 | `logd_decorator_not_immutable` | B — Purity & Boundaries | Warning | ✅ `MakeDecoratorImmutableFix` |
| 6 | `logd_formatter_not_immutable` | B — Purity & Boundaries | Warning | ✅ `MakeFormatterImmutableFix` |
| 7 | `logd_avoid_print_sink_in_production` | C — Consumer Usage | Info | ✅ `PrintSinkFix` |
| 8 | `logd_logtag_use_bitmask` | C — Consumer Usage | Warning | ✅ `BitmaskFix` |
| 9 | `logd_log_buffer_not_sunk` | C — Consumer Usage | Warning | ✅ `SinkBufferFix` |
| 10 | `logd_handler_missing_dispose` | C — Consumer Usage | Warning | ✅ `DisposeHandlerFix` |
| 11 | `logd_handler_missing_engine` | C — Consumer Usage | Info | ✅ `AddArenaEngineFix` |
| 12 | `logd_metadata_set_duplicate` | C — Consumer Usage | Info | ✅ `RemoveDuplicateMetadataFix` |
| 13 | `logd_unawaited_log_context` | C — Consumer Usage | Warning | ✅ `AwaitLogContextFix` |
| 14 | `logd_missing_serializer_registration` | C — Consumer Usage | Info | 🔲 |
| 15 | `logd_freeze_on_unconfigured_logger` | D — Inheritance Config | Warning | 🔲 |
| 16 | `logd_dio_empty_redaction` | E — Satellites & Security | Warning | ✅ `RestoreSensitiveDefaultsFix` |
| 17 | `logd_toon_invalid_config` | E — Satellites & Security | Error | 🔲 |
| 18 | `logd_avoid_deprecated_satellite_api` | E — Satellites & Security | Info | ✅ `ReplaceExtractPreambleFix` |

---

## Known Traps

- **Native plugin registration**: `analysis_server_plugin` requires `lib/main.dart` exporting top-level `final plugin = LogdLintersPlugin();` and top-level `plugins:` in root `analysis_options.yaml` (not nested package configs inside a pub workspace).
- **`analyzer` 12 vs 13+ compatibility**: `packages/logd_linters` supports `analyzer: '>=12.0.0 <15.0.0'` (Dart 3.10.0 floor). Never import `NamedArgument`, `.argumentExpression`, or `addNamedArgument` directly; use `namedArg` / `argumentExpression` from `ast_helpers.dart`.
- **Unprefixed `stdout.terminalColumns`**: Without an import prefix (`import 'dart:io';`), `stdout.terminalColumns` parses as `PrefixedIdentifier`, not `PropertyAccess` — rules checking properties on `dart:io` globals must register both `addPropertyAccess` and `addPrefixedIdentifier`.
- **IR field cascades vs cross-cycle retention**: `SectionNode..summary = header` is a `FieldElement` write on a `LogNode` building the current cycle's document tree; `DocumentRetainedAcrossCycles` must exempt writes whose field owner implements `LogNode` / `LogDocument` and test lifecycle callbacks (`setUp`, `test`, etc.).
- **Consumer vs internal `lib/src/`**: Use `isInternalLogdSrcFile` (`/logd/lib/src/`) instead of generic `isLibrarySrcFile` (`/lib/src/`) so consumer `lib/src/` files are not silently skipped.
- **Standalone `example/` pub resolution**: Because `packages/logd_linters/example/` is outside the root `workspace:`, depending on sibling path satellites (`logd_dio`, `logd_sqlite`, `logd_toon`) requires `dependency_overrides: logd: path: ../../logd` in `example/pubspec.yaml`.
- **Cross-SDK error messages in tests**: Diagnostic text varies between Dart SDK releases (e.g., `assignment_to_final` wording in Dart 3.12 vs 3.14.2); match error predicates flexibly rather than exact English phrasing.
- **Inline suppressions**: Native plugins require the plugin prefix: `// ignore: logd_linters/<rule_name>`.
- **Pub.dev constraint**: Replace local `path:` `dev_dependencies` before publishing `logd_linters`, and keep `example/` unexcluded in `analysis_options.yaml` while CI runs `dart analyze lib test`.
