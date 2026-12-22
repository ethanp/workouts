import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:workouts/models/workout_block.dart';

part 'workout_template.freezed.dart';
part 'workout_template.g.dart';

@freezed
abstract class WorkoutTemplate with _$WorkoutTemplate {
  const factory WorkoutTemplate({
    required String id,
    required String name,
    required String goal,
    required List<WorkoutBlock> blocks,
    DateTime? createdAt,
    DateTime? updatedAt,
    String? notes,

    /// The words this session was built for; null for a library template.
    String? request,
  }) = _WorkoutTemplate;

  const WorkoutTemplate._();

  factory WorkoutTemplate.fromJson(Map<String, dynamic> json) =>
      _$WorkoutTemplateFromJson(json);

  /// Built for one request, so the library does not list it.
  bool get isFromRequest => request != null;

  int get minutes =>
      (blocks.fold<int>(
                0,
                (seconds, block) => seconds + block.targetDuration.inSeconds,
              ) /
              60)
          .ceil();
}
