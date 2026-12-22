import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:workouts/services/sse_content_transformer.dart';

void main() {
  test('cancels the response before completing the content stream', () async {
    final cancellationStarted = Completer<void>();
    final releaseResponse = Completer<void>();
    final response = StreamController<List<int>>(
      onCancel: () {
        cancellationStarted.complete();
        return releaseResponse.future;
      },
    );

    var completed = false;
    final tokens = response.stream.transform(SseContentTransformer()).toList();
    final completion = tokens.then((tokens) {
      completed = true;
      return tokens;
    });
    response.add(utf8.encode('data: {"choices":[{"delta":'));
    response.add(utf8.encode('{"content":"workout"}}]}\n\ndata: [DONE]\n\n'));

    await cancellationStarted.future;
    expect(completed, isFalse);
    releaseResponse.complete();
    expect(await completion, ['workout']);
    await response.close();
  });
}
