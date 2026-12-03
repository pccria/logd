import 'dart:convert';
import 'package:logd/logd.dart';

/// A utility to capture snapshots of log output for verification.
class LogSnap {
  const LogSnap._();

  /// Captures the output of a [LogDocument] rendered at a specific [width].
  ///
  /// Uses [AnsiEncoder] by default to capture styles and layout.
  static String capture(
    final LogDocument document,
    final LogLevel level, {
    final int width = 80,
    final bool useAnsi = true,
  }) {
    final LogEncoder encoder =
        document.metadata.containsKey(AutoEncoder.encoderKey)
            ? (document.metadata[AutoEncoder.encoderKey]! as LogEncoder)
            : (useAnsi ? const AnsiEncoder() : const PlainTextEncoder());

    // Dummy entry for capture
    final entry = LogEntry(
      level: level,
      message: 'capture',
      timestamp: DateTime.now().toIso8601String(),
      loggerName: 'test',
      origin: 'LogSnap.capture',
    );

    final context = HandlerContext();
    const factory = StandardPipelineFactory();
    encoder.encode(entry, document, level, context, factory, width: width);
    return const Utf8Decoder().convert(context.takeBytes());
  }

  /// Captures the output of a full [Handler] pipeline for a given [entry].
  ///
  /// This simulates the exact visual result a user would see.
  static Future<String> captureHandler(
    final Handler handler,
    final LogEntry entry, {
    final int width = 80,
    final bool useAnsi = true,
  }) async {
    final sink = _CaptureSink(width: width);

    // We create a temporary handler with our capture sink
    final captureHandler = Handler(
      formatter: handler.formatter,
      sink: sink,
      filters: handler.filters,
      decorators: handler.decorators,
    );

    await captureHandler.log(entry);

    if (sink.lastDocument == null) {
      return '';
    }

    final LogEncoder encoder = sink.lastDocument!.metadata
            .containsKey(AutoEncoder.encoderKey)
        ? (sink.lastDocument!.metadata[AutoEncoder.encoderKey]! as LogEncoder)
        : (useAnsi ? const AnsiEncoder() : const PlainTextEncoder());
    final context = HandlerContext();
    const factory = StandardPipelineFactory();
    encoder.encode(
      entry,
      sink.lastDocument!,
      entry.level,
      context,
      factory,
      width: width,
    );
    return const Utf8Decoder().convert(context.takeBytes());
  }
}

base class _CaptureSink extends LogSink<LogDocument> {
  _CaptureSink({required this.width});

  final int width;
  LogDocument? lastDocument;

  @override
  Future<void> output(
    final LogDocument document,
    final LogEntry entry,
    final LogLevel level,
    final LogPipelineFactory factory,
  ) async {
    // ignore: logd_linters/logd_document_retained_across_cycles
    lastDocument = document;
  }
}
