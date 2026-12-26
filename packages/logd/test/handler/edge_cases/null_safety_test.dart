// Tests for null safety, empty messages, and corner cases across formatters
// and decorators.
import 'package:logd/logd.dart';
import 'package:logd/src/handler/handler.dart' show TerminalLayout;
import 'package:test/test.dart';
import '../test_helpers.dart';

void main() {
  group('Null Safety & Empty Handling', () {
    test(
      'StructuredFormatter handles null error and stackTrace gracefully',
      () {
        const formatter = StructuredFormatter();
        final entry = LogEntry(
          loggerName: 'test',
          origin: 'test',
          level: LogLevel.error,
          message: 'Error occurred',
          timestamp: '2025-01-01 10:00:00',
          error: null,
          stackTrace: null,
        );

        final doc = formatDoc(formatter, entry);
        try {
          final layout = TerminalLayout(width: 80, factory: Arena.instance);
          final lines = layout.layout(doc, LogLevel.info).lines;
          expect(lines, isNotEmpty);
          expect(
            lines.any((final l) => l.toString().contains('Error:')),
            isFalse,
          );
        } finally {
          doc.releaseRecursive(Arena.instance);
        }
      },
    );

    test(
      'StructuredFormatter handles very long logger name by wrapping header',
      () {
        const formatter = StructuredFormatter();
        final entry = LogEntry(
          loggerName: 'very_long_logger_name_that_exceeds_line_length',
          origin: 'test',
          level: LogLevel.info,
          message: 'test',
          timestamp: '2025-01-01 10:00:00',
        );

        final doc = formatDoc(formatter, entry);
        try {
          final layout = TerminalLayout(width: 40, factory: Arena.instance);
          final lines = layout.layout(doc, LogLevel.info).lines;
          expect(lines, isNotEmpty);
          for (final line in lines) {
            expect(line.visibleLength, lessThanOrEqualTo(60));
          }
          expect(
            lines.any((final l) => l.toString().contains('very_long_logge')),
            isTrue,
          );
        } finally {
          doc.releaseRecursive(Arena.instance);
        }
      },
    );

    test(
      'BoxDecorator handles single-character or empty message gracefully',
      () {
        const handler = Handler(
          formatter: StructuredFormatter(),
          decorators: [BoxDecorator(borderStyle: BorderStyle.rounded)],
          sink: ConsoleSink(),
        );

        final entry = LogEntry(
          loggerName: 'test',
          origin: 'test',
          level: LogLevel.info,
          message: 'x',
          timestamp: '2025-01-01 10:00:00',
        );

        final doc = formatDoc(const StructuredFormatter(), entry);
        try {
          for (final decorator in handler.decorators) {
            decorator.decorate(doc, entry, Arena.instance);
          }
          // Use TerminalLayout
          final layout = TerminalLayout(width: 40, factory: Arena.instance);
          final lines = layout.layout(doc, LogLevel.info).lines;

          final result = resultLines(lines);
          expect(
            result.length,
            greaterThanOrEqualTo(3),
          ); // Box should still form
          expect(result.any((final l) => l.contains('x')), isTrue);
        } finally {
          doc.releaseRecursive(Arena.instance);
        }
      },
    );

    test('JsonPrettyFormatter handles null error by omitting the field', () {
      const formatter = JsonPrettyFormatter();
      final entry = LogEntry(
        loggerName: 'test',
        origin: 'test',
        level: LogLevel.error,
        message: 'Error',
        timestamp: '2025-01-01 10:00:00',
        error: null,
      );

      final doc = formatDoc(formatter, entry);
      try {
        final layout = TerminalLayout(width: 80, factory: Arena.instance);
        final lines = layout.layout(doc, LogLevel.info).lines;
        final json = lines.map((final l) => l.toString()).join('\n');
        expect(json, isNot(contains('"error":')));
      } finally {
        doc.releaseRecursive(Arena.instance);
      }
    });
  });
}

List<String> resultLines(final Iterable<Object> lines) =>
    lines.map((final l) => l.toString()).toList();
