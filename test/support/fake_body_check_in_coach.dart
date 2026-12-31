import 'package:flutter_test/flutter_test.dart';
import 'package:workouts/balance/quick_do_day.dart';
import 'package:workouts/models/quick_do_mark.dart';
import 'package:workouts/services/llm/llm_body_check_in_prompt.dart';
import 'package:workouts/services/llm/llm_service.dart';
import 'package:workouts/services/repositories/quick_do_marks_repository.dart';

/// Answers every check-in with [reading].
class FakeBodyCheckInCoach(var BodyCheckInReading reading)
    extends Fake
    implements LlmService {
  final List<String> heard = [];

  @override
  Future<BodyCheckInReading> readBodyCheckIn({
    required String words,
    required List<PlannedQuickDo> quickDosToCome,
  }) async {
    heard.add(words);
    return reading;
  }
}

class QuickDoMarksInMemory() extends Fake implements QuickDoMarksRepository {
  final List<QuickDoMark> marks = [];

  @override
  Stream<List<QuickDoMark>> watchAll() => Stream.value(marks);
}
