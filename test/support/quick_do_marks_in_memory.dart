import 'package:flutter_test/flutter_test.dart';
import 'package:workouts/models/quick_do_mark.dart';
import 'package:workouts/services/repositories/quick_do_marks_repository.dart';

class QuickDoMarksInMemory() extends Fake implements QuickDoMarksRepository {
  final List<QuickDoMark> marks = [];

  @override
  Stream<List<QuickDoMark>> watchAll() => Stream.value(marks);
}
