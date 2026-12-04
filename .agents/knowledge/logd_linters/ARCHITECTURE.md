# logd Linters — Architecture
> Stable reference. Implementation patterns and invariants for writing and testing native `analysis_server_plugin` lint rules.
> Update only when a structural pattern is permanently resolved.

---

## Rule Groups (Mirrors logd Core & Satellite Boundaries)

```
Group A — Arena & Lifecycle     → Prevents memory leaks and stale document reads
Group B — Purity & Boundaries   → Enforces Semantic vs Physical layer decoupling
Group C — Consumer Usage        → Prevents engine, buffer, dispose, Zone, & metadata bugs
Group D — Inheritance Config    → Prevents ghost logger nodes and config pollution
Group E — Satellites & Security → Enforces Dio redaction, TOON config, & API migrations
```

---

## AST & Fix Patterns (`packages/logd_linters/lib/src/utils/`)

### 1. Cross-Version Argument Extraction (`ast_helpers.dart`)
`analyzer` 12 (Dart 3.10.0) and `analyzer` 13+ represent named arguments differently (`NamedExpression` vs `NamedArgument`).

**Pattern:** Always use `namedArg(argumentList, 'name')` and `argumentExpression(arg)`, which inspect `beginToken` and child entities to work uniformly across `analyzer >=12.0.0 <15.0.0`.

### 2. Shared Package Type Matching (`type_checkers.dart`)
**Pattern:** Use `PackageTypeChecker` (`isExactly`, `isAssignableFrom`, `isSuperOf`) checking `element.library?.uri` for both `package:<name>/...` and local monorepo `file:.../packages/<name>/lib/` URIs without runtime dependencies on `logd` satellites (beyond workspace `dev_dependencies`).

### 3. Lexical Scope Stack (`UnconsumedVariableVisitor` & `CheckoutWithoutRelease`)
Rules like `logd_handler_missing_dispose`, `logd_log_buffer_not_sunk`, and `logd_checkout_without_release` push/pop `Map<String, AstNode>` per `BlockFunctionBody` / `ExpressionFunctionBody` using `try/finally`, clearing variables on consume calls (`dispose()`, `sink()`, `release()`, `releaseRecursive()`), cascade initializers (`..releaseRecursive()`), `Logger.shutdown()`, and `return` ownership transfers.

### 4. Statement & Import-Safe Quick-Fixes
- **`insertConsumeCall`**: Inserts statements before trailing `return`/`throw`/`rethrow` expressions (or before enclosing `}`) using `lineInfo` indentation.
- **`applyImmutableClassFix`**: Uses `fileBuilder.importLibraryElement(Uri.parse('package:meta/meta.dart'))` so `library;` directives and existing import prefixes (`@meta.immutable`) are respected cleanly.
- **`RemoveDuplicateMetadataFix`**: Tracks raw `SetOrMapLiteral.elements` indices so intervening non-`LogMetadata` expressions and comments are never removed.

### 5. LHS Assignment Resolution
**Pattern:** `node.writeElement ?? left.element` across `SimpleIdentifier`, `PropertyAccess` (`this._field`), and `PrefixedIdentifier` (`Cache.field`), unwrapping `PropertyAccessorElement.variable`. Exempt `LogNode`/`LogDocument` field writes (IR tree construction) and `package:test` lifecycle closures (`setUp`/`test`/`group`).

---

## Integration & Re-Analysis Testing Harness

All 18 `AnalysisRule` implementations and 12 `ResolvedCorrectionProducer` quick-fixes are verified programmatically in `packages/logd_linters/test/linter_rules_test.dart`:
- Uses `AnalysisContextCollection` backed by `OverlayResourceProvider(PhysicalResourceProvider.INSTANCE)`.
- `verifyPatchedUnit` applies `Fix.change.edits`, re-parses and re-resolves the patched code in memory, asserts **zero unexpected compile errors**, and verifies target diagnostics clear cleanly.
- Standalone package in `packages/logd_linters/example/` demonstrates live diagnostics across all 18 rules in Android Studio / VS Code and via `dart analyze`.

### Running Verification
```bash
dart analyze --fatal-infos packages/logd_linters/lib packages/logd_linters/test
dart test packages/logd_linters
cd packages/logd_linters/example && dart pub get && dart analyze
```

---

## Publishing Checklist

Packages must be published in dependency order (`logd` + satellites before external references in user `dev_dependencies`).

### Step 1 — Verify
```bash
dart format --output=none --set-exit-if-changed packages/logd_linters/lib packages/logd_linters/test
dart analyze --fatal-infos packages/logd_linters/lib packages/logd_linters/test
dart test packages/logd_linters
cd packages/logd_linters && dart doc --dry-run
cd packages/logd_linters/example && dart analyze
```

### Step 2 — Publish `logd_linters`
```bash
cd packages/logd_linters && dart pub publish
```

### Step 3 — Update `analysis_options.yaml` & `dev` → `master` PR
```yaml
plugins:
  logd_linters: ^0.2.0
```
```bash
git push origin dev
gh pr create --base master
```

---

## Design Principles

1. **Semantic vs Physical Boundary:** Formatters and decorators operate strictly on `LogDocument`. No rule allows direct `stdout`/`stderr` or `print()` calls inside formatters/decorators.
2. **Statelessness & Immutability:** Formatters and decorators must be `@immutable`. Mutable state creates data races when instances are shared across worker isolates.
3. **Compile-Safe Quick-Fixes:** Every `ResolvedCorrectionProducer` fix must preserve enclosing indentation, `const` / import prefixes, trailing expressions, and comments, producing valid Dart on re-analysis.
