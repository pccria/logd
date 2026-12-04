# ADR-014: Satellite Lint Coverage, Scoped AST Lifecycle Analysis, and CI Verification

## Status
Accepted (`packages/logd_linters` v0.2.0)

## Context
During the post-maturation audit of `packages/logd_linters` (`v0.1.7`), three critical gaps limited practical reliability and coverage:
1. **Tail-Function Scoping & Broken Quick-Fix Placement**: `HandlerMissingDispose` and `LogBufferNotSunk` stored tracked variables in a single file-level map flushed upon entering subsequent `FunctionBody` nodes. Any un-disposed handler or un-sunk buffer inside the **final function** in a file (commonly `main()`) was silently skipped, and `DartFix` edits inserted statements at `VariableDeclaration.end` (prior to the semicolon `;`).
2. **CI Coverage & Legacy Protocol Blind Spot**: Running `dart test packages/logd_linters` only ran a trivial `expect(true, isTrue)` placeholder, while legacy `custom_lint` (`^0.8.1`) failed under Dart 3.13+ IDEs with `Unknown request: analysis.setAnalysisRoots` (`RequestErrorCode.PLUGIN_ERROR`).
3. **Zero Satellite Ecosystem Coverage**: After maturing `logd_sqlite`, `logd_network`, `logd_dio`, `logd_toon`, `logd_markdown`, and `logd_html`, common developer pitfalls (`LogContext.run` unawaited futures, empty `LogdDioOptions` redaction sets, invalid `ToonFormatter` configs, unregistered isolate serializers, and un-disposed stateful satellite handlers/sinks) remained unchecked.

---

## Decisions

### 1. Shared Lexical Scope Visitor & Statement-Aware Quick-Fixes
We introduce `UnconsumedVariableVisitor` and `insertConsumeCall(...)` in `packages/logd_linters/lib/src/utils/ast_helpers.dart`:
- Uses a `RecursiveAstVisitor` scope stack (`visitBlockFunctionBody` / `visitExpressionFunctionBody`) so leaks are flagged cleanly regardless of function position in a file, while respecting ownership transfers (`return variable`).
- Inserts quick-fix consumption calls (`dispose()`, `sink()`) before the enclosing block's closing brace (or after the enclosing `Statement`), computing line indentation via `resolver.lineInfo` and emitting `await` only inside `async` function bodies.

### 2. Core + Satellite Expansion (18 Rules Across Groups A–E)
- **Stale Type Cleanup**: Removed `networkSinkChecker` from `packageName: 'logd'` in `type_checkers.dart` and verified `package:logd/` library URIs in `logd_logtag_use_bitmask`.
- **Expanded `logd_handler_missing_dispose`**: Covers `AsyncHandler`, `FileSink`, `IsolateSink`, `NativeIsolateSink`, `SqliteHandler`, `SqliteSink`, `HttpSink`, `SocketSink`, `HttpServerSink`, `HttpDashboardHandler`, `ToonFileHandler`, `MarkdownFileHandler`, `GitHubStepSummaryHandler`, `HtmlFileHandler`, and `HtmlFileSink`.
- **New Group C Rules**: `logd_unawaited_log_context` (with `await` quick-fix) and `logd_missing_serializer_registration` (per-function + `main()` bootstrap awareness).
- **New Group E Satellite & Security Rules**: `logd_dio_empty_redaction` (with default restoration quick-fix), `logd_toon_invalid_config`, and `logd_avoid_deprecated_satellite_api` (with `ToonSchema.parseBytes` quick-fix).

### 3. Native `analysis_server_plugin`, Programmatic Tests, & CI Enforcement
- Migrated `packages/logd_linters` to Dart's native `analysis_server_plugin` (`lib/main.dart` exposing `final plugin = LogdLintersPlugin();`), converting all 18 rules to `AnalysisRule` (registered via `registerWarningRule`) and all 12 quick-fixes to `ResolvedCorrectionProducer`.
- Replaced `custom_lint_builder`'s `TypeChecker` with `PackageTypeChecker` over `InterfaceElement` / `library.uri` (supporting both `package:` imports and local workspace `file:` sources), adopted cross-version AST compatibility helpers (`BlockClassBody`, `ClassNamePart`, `namedArg`, `argumentExpression` — see ADR-015), and enabled native top-level `plugins:` configuration in `analysis_options.yaml`.
- `packages/logd_linters/test/linter_rules_test.dart` exercises `LogdLintersPlugin().register`, all 18 rules via `AnalysisRuleVisitor`, and all 12 quick-fixes via `computeFixes(DartFixContext)` with `OverlayResourceProvider` re-analysis verification in `dart test`.
- `.github/workflows/ci.yml` runs `dart test`, `dart analyze lib test`, and verifies live native plugin diagnostics across `packages/logd_linters/example`.

---

## Consequences
- Every rule and quick-fix works natively in Android Studio, VS Code, `dart analyze`, and `dart test` across Dart 3.10–3.13+ without external `custom_lint` daemons.
- Runtime dependencies remain strictly `analysis_server_plugin`, `analyzer`, `analyzer_plugin`, and `meta`; satellite types are resolved purely via `PackageTypeChecker` metadata and workspace `dev_dependencies`.
