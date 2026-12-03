# logd_linters

[![pub version](https://img.shields.io/pub/v/logd_linters.svg)](https://pub.dev/packages/logd_linters)
[![License: BSD 3-Clause](https://img.shields.io/badge/License-BSD%203--Clause-blue.svg)](https://opensource.org/licenses/BSD-3-Clause)

![logd_linters Hero](https://raw.githubusercontent.com/pccria/logd/master/assets/img/logd_linters_hero.webp)

Custom lint rules and quick-fixes for the `logd` logging library.

Surfaces `logd` API contracts, arena lifecycle constraints, and formatting purity constraints as compile-time analyzer squiggles directly in your IDE.

---

## Installation

Add `logd_linters` to your `analysis_options.yaml` under the top-level `plugins:` key (Dart 3.10 / Flutter 3.38+):

```yaml
plugins:
  logd_linters: ^0.2.0
```

> All 18 rules are registered as native warning rules (`registerWarningRule`) and are **enabled by default** in your IDE, `dart analyze`, and `flutter analyze` without needing legacy `custom_lint`.

### Recommended Profiles (`analysis_options.yaml`)

All 18 rules across core `logd` and satellite packages are enabled by default. If you are building an application rather than custom `LogFormatter`, `LogDecorator`, or `LogEngine` extensions, you can optionally silence engine-author rules under `diagnostics:`:

```yaml
plugins:
  logd_linters: ^0.2.0
    # Or during local path development:
    # path: ../logd_linters
  # Disable specific diagnostics if not writing custom engines/formatters:
```

To configure individual rule toggles in `analysis_options.yaml`:

```yaml
plugins:
  logd_linters:
    version: ^0.2.0
    diagnostics:
      logd_checkout_without_release: false
      logd_missing_release_in_engine: false
      logd_handler_missing_engine: false
```

To suppress a single occurrence inline in Dart code, include the plugin prefix:

```dart
// ignore: logd_linters/logd_avoid_print_sink_in_production
```

---

## Rule Index

### Arena / Lifecycle Rules (Group A)

#### 1. `logd_document_retained_across_cycles` (Error)
Fires when a `LogDocument` or `LogNode` is stored in an instance field or captured in a closure that outlives the current log execution frame. Reusing pooled objects after they have been returned to the arena leads to undefined behavior.

*   **Bad:**
    ```dart
    class LeakyFormatter implements LogFormatter {
      @override
      Set<LogMetadata> get metadata => const {};

      LogDocument? _cachedDoc;

      @override
      void format(LogEntry entry, LogDocument doc, LogPipelineFactory f) {
        _cachedDoc = doc; // Violation
      }
    }
    ```
*   **Good:**
    ```dart
    void format(LogEntry entry, LogDocument doc, LogPipelineFactory f) {
      doc.text(entry.message); // Only use inside format frame
    }
    ```

#### 2. `logd_missing_release_in_engine` (Error)
Ensures that custom `LogEngine` implementations wrap the pipeline execution in `try-finally` and call `document.releaseRecursive(factory)` in the `finally` block to prevent pool exhaustion.

*   **Bad:**
    <!-- readme-check: skip -->
    ```dart
    Future<void> execute(...) async {
      final doc = factory.checkoutDocument();
      formatter.format(entry, doc, factory);
      await sink.output(doc, entry, entry.level, factory);
      doc.releaseRecursive(factory); // Leaks pool if sink throws
    }
    ```
*   **Good:**
    <!-- readme-check: skip -->
    ```dart
    Future<void> execute(...) async {
      final doc = factory.checkoutDocument();
      try {
        formatter.format(entry, doc, factory);
        await sink.output(doc, entry, entry.level, factory);
      } finally {
        doc.releaseRecursive(factory);
      }
    }
    ```

#### 3. `logd_checkout_without_release` (Warning)
Fires when a pooled node or document checked out from `LogPipelineFactory` has no visible `release` or `releaseRecursive` invocation in the enclosing block.

---

### Formatter & Decorator Purity Rules (Group B)

#### 4. `logd_formatter_performs_string_rendering` (Warning)
Formatters and decorators must operate strictly on the Semantic IR (`LogDocument`). Accessing direct terminal outputs (like `stdout.terminalColumns` or `print()`) breaks architectural boundaries.

*   **Bad:**
    ```dart
    void format(LogEntry entry, LogDocument doc, LogPipelineFactory f) {
      final width = io.stdout.terminalColumns; // Layout concern in formatter
      doc.text(entry.message.substring(0, width));
    }
    ```
*   **Good:**
    ```dart
    void format(LogEntry entry, LogDocument doc, LogPipelineFactory f) {
      doc.text(entry.message); // TerminalLayout handles wrap width
    }
    ```

#### 5. `logd_decorator_not_immutable` (Warning)
`LogDecorator` implementations must be annotated with `@immutable` and contain only `final` fields.

#### 6. `logd_formatter_not_immutable` (Warning)
`LogFormatter` implementations must be annotated with `@immutable` and contain only `final` fields (excluding internal pool-managed standard types).

---

### Consumer Usage Rules (Group C)

#### 7. `logd_avoid_print_sink_in_production` (Info)
`PrintSink` is meant for tests and fast local debugging. Production code should route logs through `ConsoleSink` or `FileSink`.

#### 8. `logd_logtag_use_bitmask` (Warning)
`LogTag` constants are integers representing bitmasks. Direct equality comparisons (`==`, `!=`) will not match compound tags. Use bitwise `&`.

*   **Bad:**
    <!-- readme-check: skip -->
    ```dart
    if (entry.tags == LogTag.error) { ... }
    ```
*   **Good:**
    <!-- readme-check: skip -->
    ```dart
    if (entry.tags & LogTag.error != 0) { ... }
    ```

#### 9. `logd_log_buffer_not_sunk` (Warning · Experimental)
Fires when a `LogBuffer` is obtained but `sink()` is never called in the visible scope.

#### 10. `logd_handler_missing_engine` (Info)
High-throughput isolate sinks require `engine: ArenaEngine()` to bypass GC pressure.

*   **Bad:**
    ```dart
    final handler = Handler(formatter: const PlainFormatter(), sink: IsolateSink(worker)); // Missing engine
    ```
*   **Good:**
    ```dart
    final handler = Handler(formatter: const PlainFormatter(), sink: IsolateSink(worker), engine: ArenaEngine());
    ```

#### 11. `logd_metadata_set_duplicate` (Info · Quick-Fix)
Sets passed to metadata arguments should not contain duplicate items, which are silently discarded.

#### 12. `logd_handler_missing_dispose` (Warning · Quick-Fix)
Fires when `AsyncHandler` or any stateful core/satellite handler or sink (`FileSink`, `IsolateSink`, `NativeIsolateSink`, `SqliteHandler`, `SqliteSink`, `HttpSink`, `SocketSink`, `HttpServerSink`, `HttpDashboardHandler`, `ToonFileHandler`, `MarkdownFileHandler`, `GitHubStepSummaryHandler`, `HtmlFileHandler`) is instantiated in a local scope without calling `dispose()` or returning ownership.

#### 13. `logd_unawaited_log_context` (Warning · Quick-Fix)
Fires when `LogContext.run(ctx, () async { ... })` returns a `Future` that is discarded without `await` or `return`, risking lost or interleaved ambient zone context.

#### 14. `logd_missing_serializer_registration` (Info)
Fires when `Logger.exportConfig` / `Logger.importConfig` is used in a function alongside satellite formatters/sinks without a corresponding `registerLogd*Serializers()` call in that function or `main()`.

---

### Inheritance Configuration Rules (Group D)

#### 15. `logd_freeze_on_unconfigured_logger` (Warning)
`freezeInheritance()` called on a logger obtained via `Logger.get()` before `Logger.configure()` creates a ghost node that populates the hierarchy with unconfigured default properties.

---

### Satellite & Security Rules (Group E)

#### 16. `logd_dio_empty_redaction` (Warning · Quick-Fix)
Fires when `LogdDioOptions` specifies an empty `sensitiveHeaders`, `sensitiveQueryParams`, or `sensitiveBodyKeys` collection literal while header/body logging is active, disabling credential masking. Quick-fix restores `LogdDioOptions.defaultSensitiveHeaders` / defaults.

#### 17. `logd_toon_invalid_config` (Error)
Fires at edit time when `ToonFormatter`, `ToonFileHandler`, or `ToonFileHandler.async` is passed an empty/newline `delimiter` or `maxDepth < 1`.

#### 18. `logd_avoid_deprecated_satellite_api` (Info · Quick-Fix)
Fires on calls to deprecated `v0.2.0` satellite APIs (`ToonEncoder.extractPreamble` and `SqliteHandler.queryLogs`). Includes an automated quick-fix rewriting `ToonEncoder.extractPreamble(bytes)` to `ToonSchema.parseBytes(bytes)?.toPreamble()`.
