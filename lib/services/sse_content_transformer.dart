import 'dart:async';
import 'dart:convert';

/// Transforms a raw SSE byte stream into content-token strings.
/// Each emitted string is the content delta from one SSE chunk.
/// Closes when `[DONE]` is received.
class SseContentTransformer() extends StreamTransformerBase<List<int>, String> {
  @override
  Stream<String> bind(Stream<List<int>> byteStream) async* {
    final lines = byteStream
        .transform(utf8.decoder)
        .transform(const LineSplitter());

    await for (final rawLine in lines) {
      final line = rawLine.trim();
      if (!line.startsWith('data: ')) continue;

      final payload = line.substring(6);
      if (payload == '[DONE]') return;

      try {
        final json = jsonDecode(payload) as Map<String, dynamic>;
        final choices = json['choices'] as List<dynamic>?;
        if (choices == null || choices.isEmpty) continue;
        final delta = choices[0]['delta'] as Map<String, dynamic>?;
        final content = delta?['content'] as String?;
        if (content != null && content.isNotEmpty) yield content;
      } catch (_) {
        continue;
      }
    }
  }
}
