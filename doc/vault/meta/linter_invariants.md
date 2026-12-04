# Meta: Linter Rules & Static Invariant Enforcement (`logd_linters`)

`package:logd_linters` enforces `logd` architectural boundaries, LIFO arena memory safety, and satellite best practices directly in the IDE and CI via Dart's native `analysis_server_plugin`.

---

## 1. Rule Taxonomy (Groups A–E)

| Group | Focus | Representative Rules |
|---|---|---|
| **A — Arena / Lifecycle** | Pool exhaustion & use-after-free prevention | `logd_document_retained_across_cycles`, `logd_missing_release_in_engine`, `logd_checkout_without_release` |
| **B — Purity** | Semantic IR vs physical layout separation | `logd_formatter_performs_string_rendering`, `logd_formatter_not_immutable`, `logd_decorator_not_immutable` |
| **C — Consumer Usage** | Resource disposal, bitmasks, `LogContext`, serializers | `logd_handler_missing_dispose`, `logd_log_buffer_not_sunk`, `logd_unawaited_log_context`, `logd_missing_serializer_registration`, `logd_logtag_use_bitmask` |
| **D — Config** | Inheritance & ghost-node safety | `logd_freeze_on_unconfigured_logger` |
| **E — Satellites & Security** | Satellite configuration & redaction hygiene | `logd_dio_empty_redaction`, `logd_toon_invalid_config`, `logd_avoid_deprecated_satellite_api` |

---

## 2. AST Scoping & Zero-Coupling Architecture

1. **Shared Scope Stack (`UnconsumedVariableVisitor`)**: Resource-tracking rules (`HandlerMissingDispose`, `LogBufferNotSunk`) share a `RecursiveAstVisitor` stack across `BlockFunctionBody` and `ExpressionFunctionBody`, tracking local allocations and exempting ownership transfers (`return`) and cascades (`..dispose()`).
2. **Zero Runtime Satellite Dependencies**: All `PackageTypeChecker` definitions (`SqliteHandler`, `LogdDioOptions`, `ToonFormatter`, `MarkdownFileHandler`, `HttpSink`, `HtmlFileHandler`) resolve symbolically via package URI without adding runtime dependencies to `packages/logd_linters/pubspec.yaml`.
3. **Native IDE & CI Verification**: Every push validates all 18 `AnalysisRule`s and all 12 `ResolvedCorrectionProducer` quick-fixes via `AnalysisContextCollection` + `computeFixes` in `dart test packages/logd_linters`, alongside live `dart analyze` plugin diagnostics in `packages/logd_linters/example`.
