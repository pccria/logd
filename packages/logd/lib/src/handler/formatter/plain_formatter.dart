part of 'formatter.dart';

/// A lightweight formatter that outputs log entries as simple, readable text.
///
/// It strictly includes crucial log content (level, message, error, stackTrace)
/// and allows customization of contextual [metadata] (timestamp, logger,
/// origin).
@immutable
final class PlainFormatter implements LogFormatter {
  /// Creates a [PlainFormatter].
  ///
  /// - [metadata]: Contextual metadata to include.
  ///   Crucial fields (level, message, etc.) are always included.
  const PlainFormatter({
    this.metadata = const {LogMetadata.timestamp, LogMetadata.logger},
  });

  /// The contextual metadata to include in the output.
  @override
  final Set<LogMetadata> metadata;

  @override
  void format(
    final LogEntry entry,
    final LogDocument document,
    final LogPipelineFactory factory,
  ) {
    // 1. Header Flow (Level + Metadata)
    final headerSegments = factory.checkoutDataList<StyledText>()
      ..add(
        StyledText('[${entry.level.name.toUpperCase()}]', tags: LogTag.level),
      );

    for (final meta in metadata) {
      final value = meta.getValue(entry);
      if (value.isNotEmpty) {
        final text = meta != LogMetadata.timestamp ? ' [$value]' : ' $value';
        headerSegments.add(StyledText(text, tags: meta.tag));
      }
    }

    // Add spacer between header and message
    headerSegments.add(const StyledText(' ', tags: LogTag.none));

    final headerWidth = headerSegments.fold<int>(
      0,
      (final p, final s) => p + s.text.characters.length,
    );

    final msgNode = factory.checkoutMessage()
      ..segments.add(StyledText(entry.message, tags: LogTag.message));
    if (entry.context != null && entry.context!.isNotEmpty) {
      msgNode.segments.add(StyledText(' ${entry.context}', tags: LogTag.none));
    }
    final msgPara = factory.checkoutParagraph()..children.add(msgNode);
    final decorated = factory.checkoutDecorated()
      ..leading = headerSegments
      ..leadingWidth = headerWidth
      ..repeatLeading = false
      ..alignTrailing = false
      ..children.add(msgPara);
    document.writeNode(decorated);

    // 2. Handle Error if present
    if (entry.error != null) {
      final errNode = factory.checkoutError()
        ..segments.add(StyledText('Error: ${entry.error}'));
      final para = factory.checkoutParagraph()..children.add(errNode);
      document.writeNode(para);
    }

    // 3. Handle Stack Trace if present
    if (entry.stackFrames != null && entry.stackFrames!.isNotEmpty) {
      for (final frame in entry.stackFrames!) {
        final text =
            'at ${frame.fullMethod} (${frame.filePath}:${frame.lineNumber})';
        final foot = factory.checkoutFooter()
          ..segments.add(StyledText(text, tags: LogTag.stackFrame));
        final para = factory.checkoutParagraph()..children.add(foot);
        document.writeNode(para);
      }
    } else if (entry.stackTrace != null) {
      final traceLines = entry.stackTrace.toString().split('\n');
      for (final line in traceLines) {
        if (line.trim().isNotEmpty) {
          final foot = factory.checkoutFooter()
            ..segments.add(StyledText(line, tags: LogTag.stackFrame));
          final para = factory.checkoutParagraph()..children.add(foot);
          document.writeNode(para);
        }
      }
    }
  }

  @override
  bool operator ==(final Object other) =>
      identical(this, other) ||
      other is PlainFormatter &&
          runtimeType == other.runtimeType &&
          setEquals(metadata, other.metadata);

  @override
  int get hashCode => runtimeType.hashCode;
}
