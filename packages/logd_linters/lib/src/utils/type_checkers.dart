// Copyright (c) 2026, Pooria Askari Moqaddam. All rights reserved.
// Use of this source code is governed by a BSD-3-Clause license that can be
// found in the LICENSE file.

/// Shared type checker constants for `logd` and satellite package types.
///
/// All rules resolve `logd` ecosystem types through [PackageTypeChecker] to
/// avoid repeated reflection lookups during AST visits.
library;

import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:meta/meta.dart';

/// Returns `true` if [element] is declared in [packageName].
bool isFromPackage(final Element? element, final String packageName) {
  final uri = element?.library?.uri;
  if (uri == null) {
    return false;
  }
  if (uri.isScheme('package') &&
      uri.pathSegments.isNotEmpty &&
      uri.pathSegments.first == packageName) {
    return true;
  }
  // Support relative library URIs when analyzing inside the owning package.
  return uri.isScheme('file') &&
      uri.path.contains('/packages/$packageName/lib/');
}

/// Matches Dart types and elements declared with a given class [name] inside a
/// specific [packageName].
@immutable
final class PackageTypeChecker {
  /// Creates a [PackageTypeChecker] for [name] in [packageName].
  const PackageTypeChecker(this.name, {required this.packageName});

  /// Exact class, mixin, enum, or interface name to match.
  final String name;

  /// Name of the owning Dart package (for example `'logd'`).
  final String packageName;

  /// Returns `true` if [element] is declared in [packageName] with [name].
  bool isExactly(final Element? element) {
    if (element is! InterfaceElement || element.name != name) {
      return false;
    }
    return isFromPackage(element, packageName);
  }

  /// Returns `true` if [type] directly matches [name] from [packageName].
  bool isExactlyType(final DartType? type) =>
      type is InterfaceType && isExactly(type.element);

  /// Returns `true` if [element] is or implements [name] from [packageName].
  bool isAssignableFrom(final Element? element) {
    if (element is! InterfaceElement) {
      return false;
    }
    if (isExactly(element)) {
      return true;
    }
    for (final supertype in element.allSupertypes) {
      if (isExactly(supertype.element)) {
        return true;
      }
    }
    return false;
  }

  /// Returns `true` if [element] strictly subclasses or implements [name] from
  /// [packageName] (excluding the base declaration [name] itself).
  bool isSuperOf(final Element? element) =>
      !isExactly(element) && isAssignableFrom(element);

  /// Returns `true` if [type] is or implements [name] from [packageName].
  bool isAssignableFromType(final DartType? type) =>
      type is InterfaceType && isAssignableFrom(type.element);
}

// ---------------------------------------------------------------------------
// Core Abstractions (`package:logd`)
// ---------------------------------------------------------------------------

/// Matches `Logger` from `package:logd`.
const loggerChecker = PackageTypeChecker('Logger', packageName: 'logd');

/// Matches `LogContext` from `package:logd`.
const logContextChecker = PackageTypeChecker('LogContext', packageName: 'logd');

/// Matches `LogLevel` from `package:logd`.
const logLevelChecker = PackageTypeChecker('LogLevel', packageName: 'logd');

/// Matches `LogTag` from `package:logd`.
const logTagChecker = PackageTypeChecker('LogTag', packageName: 'logd');

/// Matches `LogMetadata` from `package:logd`.
const logMetadataChecker = PackageTypeChecker(
  'LogMetadata',
  packageName: 'logd',
);

/// Matches `LogEntry` from `package:logd`.
const logEntryChecker = PackageTypeChecker('LogEntry', packageName: 'logd');

/// Matches `LogBuffer` from `package:logd`.
const logBufferChecker = PackageTypeChecker('LogBuffer', packageName: 'logd');

/// Matches `LoggerConfig` from `package:logd`.
const loggerConfigChecker = PackageTypeChecker(
  'LoggerConfig',
  packageName: 'logd',
);

/// Matches `LoggerCache` from `package:logd`.
const loggerCacheChecker = PackageTypeChecker(
  'LoggerCache',
  packageName: 'logd',
);

/// Matches `FileRotation` from `package:logd`.
const fileRotationChecker = PackageTypeChecker(
  'FileRotation',
  packageName: 'logd',
);

// ---------------------------------------------------------------------------
// Handler Layer (`package:logd`)
// ---------------------------------------------------------------------------

/// Matches `Handler` from `package:logd`.
const handlerChecker = PackageTypeChecker('Handler', packageName: 'logd');

/// Matches `AsyncHandler` from `package:logd`.
const asyncHandlerChecker = PackageTypeChecker(
  'AsyncHandler',
  packageName: 'logd',
);

/// Matches `LogFormatter` from `package:logd`.
const logFormatterChecker = PackageTypeChecker(
  'LogFormatter',
  packageName: 'logd',
);

/// Matches `LogDecorator` from `package:logd`.
const logDecoratorChecker = PackageTypeChecker(
  'LogDecorator',
  packageName: 'logd',
);

/// Matches `LogSink` from `package:logd`.
const logSinkChecker = PackageTypeChecker('LogSink', packageName: 'logd');

/// Matches `LogEngine` from `package:logd`.
const logEngineChecker = PackageTypeChecker('LogEngine', packageName: 'logd');

// ---------------------------------------------------------------------------
// Decorators (`package:logd`)
// ---------------------------------------------------------------------------

/// Matches `ContentDecorator` from `package:logd`.
const contentDecoratorChecker = PackageTypeChecker(
  'ContentDecorator',
  packageName: 'logd',
);

/// Matches `StructuralDecorator` from `package:logd`.
const structuralDecoratorChecker = PackageTypeChecker(
  'StructuralDecorator',
  packageName: 'logd',
);

/// Matches `VisualDecorator` from `package:logd`.
const visualDecoratorChecker = PackageTypeChecker(
  'VisualDecorator',
  packageName: 'logd',
);

// ---------------------------------------------------------------------------
// Core Sinks (`package:logd`)
// ---------------------------------------------------------------------------

/// Matches `PrintSink` from `package:logd`.
const printSinkChecker = PackageTypeChecker('PrintSink', packageName: 'logd');

/// Matches `ConsoleSink` from `package:logd`.
const consoleSinkChecker = PackageTypeChecker(
  'ConsoleSink',
  packageName: 'logd',
);

/// Matches `FileSink` from `package:logd`.
const fileSinkChecker = PackageTypeChecker('FileSink', packageName: 'logd');

/// Matches `IsolateSink` from `package:logd`.
const isolateSinkChecker = PackageTypeChecker(
  'IsolateSink',
  packageName: 'logd',
);

/// Matches `NativeIsolateSink` from `package:logd`.
const nativeIsolateSinkChecker = PackageTypeChecker(
  'NativeIsolateSink',
  packageName: 'logd',
);

// ---------------------------------------------------------------------------
// Semantic IR / Pipeline (`package:logd`)
// ---------------------------------------------------------------------------

/// Matches `LogPipelineFactory` from `package:logd`.
const logPipelineFactoryChecker = PackageTypeChecker(
  'LogPipelineFactory',
  packageName: 'logd',
);

/// Matches `StandardPipelineFactory` from `package:logd`.
const standardPipelineFactoryChecker = PackageTypeChecker(
  'StandardPipelineFactory',
  packageName: 'logd',
);

/// Matches `LogDocument` from `package:logd`.
const logDocumentChecker = PackageTypeChecker(
  'LogDocument',
  packageName: 'logd',
);

/// Matches `LogNode` from `package:logd`.
const logNodeChecker = PackageTypeChecker('LogNode', packageName: 'logd');

// ---------------------------------------------------------------------------
// Satellite Packages
// ---------------------------------------------------------------------------

/// Matches `SqliteHandler` from `package:logd_sqlite`.
const sqliteHandlerChecker = PackageTypeChecker(
  'SqliteHandler',
  packageName: 'logd_sqlite',
);

/// Matches `SqliteSink` from `package:logd_sqlite`.
const sqliteSinkChecker = PackageTypeChecker(
  'SqliteSink',
  packageName: 'logd_sqlite',
);

/// Matches `HttpSink` from `package:logd_network`.
const httpSinkChecker = PackageTypeChecker(
  'HttpSink',
  packageName: 'logd_network',
);

/// Matches `SocketSink` from `package:logd_network`.
const socketSinkChecker = PackageTypeChecker(
  'SocketSink',
  packageName: 'logd_network',
);

/// Matches `HttpServerSink` from `package:logd_network`.
const httpServerSinkChecker = PackageTypeChecker(
  'HttpServerSink',
  packageName: 'logd_network',
);

/// Matches `HttpDashboardHandler` from `package:logd_network`.
const httpDashboardHandlerChecker = PackageTypeChecker(
  'HttpDashboardHandler',
  packageName: 'logd_network',
);

/// Matches `LogdDioInterceptor` from `package:logd_dio`.
const logdDioInterceptorChecker = PackageTypeChecker(
  'LogdDioInterceptor',
  packageName: 'logd_dio',
);

/// Matches `LogdDioOptions` from `package:logd_dio`.
const logdDioOptionsChecker = PackageTypeChecker(
  'LogdDioOptions',
  packageName: 'logd_dio',
);

/// Matches `ToonFormatter` from `package:logd_toon`.
const toonFormatterChecker = PackageTypeChecker(
  'ToonFormatter',
  packageName: 'logd_toon',
);

/// Matches `ToonFileHandler` from `package:logd_toon`.
const toonFileHandlerChecker = PackageTypeChecker(
  'ToonFileHandler',
  packageName: 'logd_toon',
);

/// Matches `ToonEncoder` from `package:logd_toon`.
const toonEncoderChecker = PackageTypeChecker(
  'ToonEncoder',
  packageName: 'logd_toon',
);

/// Matches `MarkdownFormatter` from `package:logd_markdown`.
const markdownFormatterChecker = PackageTypeChecker(
  'MarkdownFormatter',
  packageName: 'logd_markdown',
);

/// Matches `MarkdownTableFormatter` from `package:logd_markdown`.
const markdownTableFormatterChecker = PackageTypeChecker(
  'MarkdownTableFormatter',
  packageName: 'logd_markdown',
);

/// Matches `MarkdownFileHandler` from `package:logd_markdown`.
const markdownFileHandlerChecker = PackageTypeChecker(
  'MarkdownFileHandler',
  packageName: 'logd_markdown',
);

/// Matches `GitHubStepSummaryHandler` from `package:logd_markdown`.
const githubStepSummaryHandlerChecker = PackageTypeChecker(
  'GitHubStepSummaryHandler',
  packageName: 'logd_markdown',
);

/// Matches `HtmlFormatter` from `package:logd_html`.
const htmlFormatterChecker = PackageTypeChecker(
  'HtmlFormatter',
  packageName: 'logd_html',
);

/// Matches `HtmlFileHandler` from `package:logd_html`.
const htmlFileHandlerChecker = PackageTypeChecker(
  'HtmlFileHandler',
  packageName: 'logd_html',
);

/// Matches `HtmlFileSink` from `package:logd_html`.
const htmlFileSinkChecker = PackageTypeChecker(
  'HtmlFileSink',
  packageName: 'logd_html',
);

/// Type checkers for handlers and sinks that hold stateful resources
/// (isolates, files, sockets, databases, HTTP servers, or summary buffers)
/// and require an explicit `dispose()` call.
const statefulDisposeCheckers = <PackageTypeChecker>[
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
  htmlFileSinkChecker,
];

/// Returns `true` if [type] represents a stateful `logd` handler or sink that
/// must be disposed when created in a local function scope.
bool isStatefulDisposableType(final DartType type) =>
    statefulDisposeCheckers.any((final c) => c.isAssignableFromType(type));
