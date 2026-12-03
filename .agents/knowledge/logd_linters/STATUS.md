# logd Linters — Status
> Current as of: logd_linters v0.2.0 (`analysis_server_plugin`) | Updated: 2026-12-04

---

## Release State

| Milestone | Status |
|---|---|
| v0.1.0/v0.1.1 — 12 rules, 4 quick-fixes, full integration harness | ✅ Feature-complete, verified clean on core package |
| v0.1.1 — Published to pub.dev | ✅ Published |
| v0.1.2 — 4 additional quick-fixes (8/12 total) | ✅ Complete |
| v0.2.0 — 18 rules, 12 quick-fixes, native `analysis_server_plugin` migration | ✅ Implemented & verified |
| Workspace-wide native plugin enforcement | ✅ Enabled via root `analysis_options.yaml` |

---

## Next Steps (Ordered)

### 1. v0.2.0 — Publish & Verify Satellite Showcase
Review PR #113, tag/publish `logd_linters` `v0.2.0`, and switch root workspace/package configs when targeting released versions.

---

## Rules Inventory

| Rule | Group | Quick-Fix? |
|---|---|---|
| `logd_checkout_without_release` | A — Arena Lifecycle | 🔲 |
| `logd_missing_release_in_engine` | A — Arena Lifecycle | ✅ |
| `logd_metadata_set_duplicate` | C — Consumer Usage | ✅ |
| `logd_decorator_not_immutable` | B — Purity & Boundaries | ✅ |
| `logd_formatter_not_immutable` | B — Purity & Boundaries | ✅ |
| `logd_freeze_on_unconfigured_logger` | D — Inheritance Config | 🔲 |
| *(+ 6 more)* | various | 8 of 12 have quick-fixes |

---

## Known Traps

- Native plugins (`analysis_server_plugin`) expose top-level `final plugin = LogdLintersPlugin();` in `lib/main.dart` and require top-level `plugins:` in the root `analysis_options.yaml` (not nested files inside a pub workspace).
- Inline suppression for native plugins uses `// ignore: logd_linters/<rule_name>` (the plugin name prefix is required by `IgnoreInfo`).
- Pub.dev forbids publishing packages with local path dependencies. Publish `logd_linters` before referencing hosted versions externally.
