// Copyright (c) 2026, Pooria Askari Moqaddam. All rights reserved.
// Use of this source code is governed by a BSD-3-Clause license that can be
// found in the LICENSE file.

/// Shared [TypeChecker] constants for `logd` and satellite package types.
///
/// All rules resolve `logd` ecosystem types through these checkers to avoid
/// repeated reflection lookups during AST visits.
library;

import 'package:analyzer/dart/element/type.dart';
import 'package:custom_lint_builder/custom_lint_builder.dart';

// ---------------------------------------------------------------------------
// Core Abstractions (`package:logd`)
// ---------------------------------------------------------------------------

/// Matches `Logger` from `package:logd`.
const loggerChecker = TypeChecker.fromName('Logger', packageName: 'logd');

/// Matches `LogContext` from `package:logd`.
const logContextChecker = TypeChecker.fromName(
  'LogContext',
  packageName: 'logd',
);

/// Matches `LogLevel` from `package:logd`.
const logLevelChecker = TypeChecker.fromName('LogLevel', packageName: 'logd');

/// Matches `LogTag` from `package:logd`.
const logTagChecker = TypeChecker.fromName('LogTag', packageName: 'logd');

/// Matches `LogMetadata` from `package:logd`.
const logMetadataChecker = TypeChecker.fromName(
  'LogMetadata',
  packageName: 'logd',
);

/// Matches `LogEntry` from `package:logd`.
const logEntryChecker = TypeChecker.fromName('LogEntry', packageName: 'logd');

/// Matches `LogBuffer` from `package:logd`.
const logBufferChecker = TypeChecker.fromName('LogBuffer', packageName: 'logd');

/// Matches `LoggerConfig` from `package:logd`.
const loggerConfigChecker = TypeChecker.fromName(
  'LoggerConfig',
  packageName: 'logd',
);

/// Matches `LoggerCache` from `package:logd`.
const loggerCacheChecker = TypeChecker.fromName(
  'LoggerCache',
  packageName: 'logd',
);

/// Matches `FileRotation` from `package:logd`.
const fileRotationChecker = TypeChecker.fromName(
  'FileRotation',
  packageName: 'logd',
);

// ---------------------------------------------------------------------------
// Handler Layer (`package:logd`)
// ---------------------------------------------------------------------------

/// Matches `Handler` from `package:logd`.
const handlerChecker = TypeChecker.fromName('Handler', packageName: 'logd');

/// Matches `AsyncHandler` from `package:logd`.
const asyncHandlerChecker = TypeChecker.fromName(
  'AsyncHandler',
  packageName: 'logd',
);

/// Matches `LogFormatter` from `package:logd`.
const logFormatterChecker = TypeChecker.fromName(
  'LogFormatter',
  packageName: 'logd',
);

/// Matches `LogDecorator` from `package:logd`.
const logDecoratorChecker = TypeChecker.fromName(
  'LogDecorator',
  packageName: 'logd',
);

/// Matches `LogSink` from `package:logd`.
const logSinkChecker = TypeChecker.fromName('LogSink', packageName: 'logd');

/// Matches `LogEngine` from `package:logd`.
const logEngineChecker = TypeChecker.fromName('LogEngine', packageName: 'logd');

// ---------------------------------------------------------------------------
// Decorators (`package:logd`)
// ---------------------------------------------------------------------------

/// Matches `ContentDecorator` from `package:logd`.
const contentDecoratorChecker = TypeChecker.fromName(
  'ContentDecorator',
  packageName: 'logd',
);

/// Matches `StructuralDecorator` from `package:logd`.
const structuralDecoratorChecker = TypeChecker.fromName(
  'StructuralDecorator',
  packageName: 'logd',
);

/// Matches `VisualDecorator` from `package:logd`.
const visualDecoratorChecker = TypeChecker.fromName(
  'VisualDecorator',
  packageName: 'logd',
);

// ---------------------------------------------------------------------------
// Core Sinks (`package:logd`)
// ---------------------------------------------------------------------------

/// Matches `PrintSink` from `package:logd`.
const printSinkChecker = TypeChecker.fromName('PrintSink', packageName: 'logd');

/// Matches `ConsoleSink` from `package:logd`.
const consoleSinkChecker = TypeChecker.fromName(
  'ConsoleSink',
  packageName: 'logd',
);

/// Matches `FileSink` from `package:logd`.
const fileSinkChecker = TypeChecker.fromName('FileSink', packageName: 'logd');

/// Matches `IsolateSink` from `package:logd`.
const isolateSinkChecker = TypeChecker.fromName(
  'IsolateSink',
  packageName: 'logd',
);

/// Matches `NativeIsolateSink` from `package:logd`.
const nativeIsolateSinkChecker = TypeChecker.fromName(
  'NativeIsolateSink',
  packageName: 'logd',
);

// ---------------------------------------------------------------------------
// Semantic IR / Pipeline (`package:logd`)
// ---------------------------------------------------------------------------

/// Matches `LogPipelineFactory` from `package:logd`.
const logPipelineFactoryChecker = TypeChecker.fromName(
  'LogPipelineFactory',
  packageName: 'logd',
);

/// Matches `LogDocument` from `package:logd`.
const logDocumentChecker = TypeChecker.fromName(
  'LogDocument',
  packageName: 'logd',
);

/// Matches `LogNode` from `package:logd`.
const logNodeChecker = TypeChecker.fromName('LogNode', packageName: 'logd');

// ---------------------------------------------------------------------------
// Satellite Packages
// ---------------------------------------------------------------------------

/// Matches `SqliteHandler` from `package:logd_sqlite`.
const sqliteHandlerChecker = TypeChecker.fromName(
  'SqliteHandler',
  packageName: 'logd_sqlite',
);

/// Matches `SqliteSink` from `package:logd_sqlite`.
const sqliteSinkChecker = TypeChecker.fromName(
  'SqliteSink',
  packageName: 'logd_sqlite',
);

/// Matches `HttpSink` from `package:logd_network`.
const httpSinkChecker = TypeChecker.fromName(
  'HttpSink',
  packageName: 'logd_network',
);

/// Matches `SocketSink` from `package:logd_network`.
const socketSinkChecker = TypeChecker.fromName(
  'SocketSink',
  packageName: 'logd_network',
);

/// Matches `HttpServerSink` from `package:logd_network`.
const httpServerSinkChecker = TypeChecker.fromName(
  'HttpServerSink',
  packageName: 'logd_network',
);

/// Matches `HttpDashboardHandler` from `package:logd_network`.
const httpDashboardHandlerChecker = TypeChecker.fromName(
  'HttpDashboardHandler',
  packageName: 'logd_network',
);

/// Matches `LogdDioInterceptor` from `package:logd_dio`.
const logdDioInterceptorChecker = TypeChecker.fromName(
  'LogdDioInterceptor',
  packageName: 'logd_dio',
);

/// Matches `LogdDioOptions` from `package:logd_dio`.
const logdDioOptionsChecker = TypeChecker.fromName(
  'LogdDioOptions',
  packageName: 'logd_dio',
);

/// Matches `ToonFormatter` from `package:logd_toon`.
const toonFormatterChecker = TypeChecker.fromName(
  'ToonFormatter',
  packageName: 'logd_toon',
);

/// Matches `ToonFileHandler` from `package:logd_toon`.
const toonFileHandlerChecker = TypeChecker.fromName(
  'ToonFileHandler',
  packageName: 'logd_toon',
);

/// Matches `ToonEncoder` from `package:logd_toon`.
const toonEncoderChecker = TypeChecker.fromName(
  'ToonEncoder',
  packageName: 'logd_toon',
);

/// Matches `MarkdownFormatter` from `package:logd_markdown`.
const markdownFormatterChecker = TypeChecker.fromName(
  'MarkdownFormatter',
  packageName: 'logd_markdown',
);

/// Matches `MarkdownTableFormatter` from `package:logd_markdown`.
const markdownTableFormatterChecker = TypeChecker.fromName(
  'MarkdownTableFormatter',
  packageName: 'logd_markdown',
);

/// Matches `MarkdownFileHandler` from `package:logd_markdown`.
const markdownFileHandlerChecker = TypeChecker.fromName(
  'MarkdownFileHandler',
  packageName: 'logd_markdown',
);

/// Matches `GitHubStepSummaryHandler` from `package:logd_markdown`.
const githubStepSummaryHandlerChecker = TypeChecker.fromName(
  'GitHubStepSummaryHandler',
  packageName: 'logd_markdown',
);

/// Matches `HtmlFormatter` from `package:logd_html`.
const htmlFormatterChecker = TypeChecker.fromName(
  'HtmlFormatter',
  packageName: 'logd_html',
);

/// Matches `HtmlFileHandler` from `package:logd_html`.
const htmlFileHandlerChecker = TypeChecker.fromName(
  'HtmlFileHandler',
  packageName: 'logd_html',
);

/// Type checkers for handlers and sinks that hold stateful resources
/// (isolates, files, sockets, databases, HTTP servers, or summary buffers)
/// and require an explicit `dispose()` call.
const statefulDisposeCheckers = <TypeChecker>[
  asyncHandlerChecker,
  fileSinkChecker,
  isolateSinkChecker,
  nativeIsolateSinkChecker,
  sqliteHandlerChecker,
  sqliteSinkChecker,
  httpSinkChecker,
  socketSinkChecker,
  httpServerSinkChecker,
  httpDashboardHandlerChecker,
  toonFileHandlerChecker,
  markdownFileHandlerChecker,
  githubStepSummaryHandlerChecker,
  htmlFileHandlerChecker,
];

/// Returns `true` if [type] represents a stateful `logd` handler or sink that
/// must be disposed when created in a local function scope.
bool isStatefulDisposableType(final DartType type) =>
    statefulDisposeCheckers.any((final c) => c.isAssignableFromType(type));
