# ADR 015: Cross-Version Analyzer AST Compatibility, Live IDE Example Analysis, and Re-Analysis Fix Testing

## Context
Following the `analysis_server_plugin` migration recorded in ADR-014 (`packages/logd_linters` v0.2.0), four structural reliability and compatibility gaps surfaced across CI, IDEs, and rule/quick-fix edge cases:

1. **`analyzer` 12 vs 13+ AST Breakage**: Referencing `analyzer` 13-specific symbols (`NamedArgument`, `.argumentExpression`, `addNamedArgument`) broke the `packages/logd (min SDK 3.10.0)` CI job, where Dart 3.10.0 resolves `analyzer 12.x`.
2. **Silent IDE Suppression of `example/`**: Having `exclude: [example/**]` in `packages/logd_linters/analysis_options.yaml` caused Android Studio and `dart analyze` inside the monorepo root to skip `packages/logd_linters/example/` silently, hiding live plugin squiggles and `Alt+Enter` quick-fixes during local verification.
3. **Consumer `lib/src/` Blind Spot & AST Fix Fragility**: Using generic `isLibrarySrcFile` skipped internal `lib/src/` directories of consumer applications as well as `packages/logd`, while several rules/fixes failed on prefixed imports, `const` contexts, `library;` directives, cascaded `LogNode` construction, unprefixed `stdout` (`PrefixedIdentifier`), and non-target sibling elements in `metadata` sets.
4. **Unverified Quick-Fix Outputs**: Quick-fix unit tests previously asserted only substring containment, allowing fixes to introduce syntax errors, invalid placement after `return`, broken precedence, or residual diagnostics.

## The Debate
- **Option A — Lock `analyzer: ^13.0.0` & Bump Minimum SDK to 3.13+**: Simplifies AST access at the cost of breaking Dart 3.10.0 consumers (`packages/logd` minimum SDK floor) and violating workspace resolution invariants.
- **Option B — Cross-Version AST Adapter Helpers (`analyzer: '>=12.0.0 <15.0.0'`)**: Isolate version-varying AST details behind two small helpers (`namedArg` / `argumentExpression`) while preserving full Dart 3.10.0–3.14+ compatibility.
- **IDE `example/` Handling**: Keep `example/**` excluded from `analysis_options.yaml` (breaking IDE squiggles) vs removing the exclusion in `analysis_options.yaml` and scoping CI's package static analysis command for `packages/logd_linters` explicitly to `dart analyze lib test` while running `Native Analyzer Plugin Check` in `packages/logd_linters/example`.

## Decision
1. **Cross-Version `analyzer` 12–14 Compatibility**: `packages/logd_linters` supports `analyzer: '>=12.0.0 <15.0.0'` and `sdk: '^3.10.0'`. All rules inspect named and positional arguments exclusively through `namedArg` and `argumentExpression` in `packages/logd_linters/lib/src/utils/ast_helpers.dart` (token/entity inspection) without importing `analyzer` 13-only AST node types.
2. **Package-Specific Internal Path Guard**: Rules that exempt `package:logd` internals (`AvoidPrintSinkInProduction`, `CheckoutWithoutRelease`) use `isInternalLogdSrcFile(path)` (`/logd/lib/src/`) rather than generic `isLibrarySrcFile(path)` so consumer `lib/src/` directories remain fully checked.
3. **Unexcluded Live `example/` Package**: `packages/logd_linters/analysis_options.yaml` does not exclude `example/**` so Android Studio, VS Code, and `dart analyze` display live plugin diagnostics and quick-fixes across all 18 rules in `packages/logd_linters/example/lib/`. CI enforces zero issues on implementation/test code via `dart analyze lib test`.
4. **In-Memory Quick-Fix Re-Analysis Verification**: `packages/logd_linters/test/linter_rules_test.dart` wraps `PhysicalResourceProvider` in `OverlayResourceProvider` (`verifyPatchedUnit`) so patched quick-fix outputs are re-parsed and resolved to assert zero unexpected compiler errors and clean diagnostic reduction.

## Rationale
- Preserves compatibility across Dart 3.10.0–3.14+ environments without duplicating code or dropping minimum SDK support.
- Makes the showcase `example/` directory a true, self-verifying IDE testbed for plugin contributors and users.
- Prevents regressions where quick-fixes produce broken Dart syntax or delete neighboring code.

## Consequences
- **Positive**: Clean green matrix across Dart 3.10.0 through 3.14.2; live IDE squiggles work out of the box in `packages/logd_linters/example/lib/`; every quick-fix is machine-checked for compile validity after patching.
- **Negative**: Contributors adding future rules that read named arguments must call `namedArg` / `argumentExpression` rather than referencing newer `analyzer`-specific AST subtypes directly; quick-fix tests execute full overlay re-analysis, adding ~1s per fix suite.

---
*Status: Accepted*
*Date: 2026-12-04*
