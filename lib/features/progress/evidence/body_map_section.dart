import 'dart:math' as math;

import 'package:ethan_ui/ethan_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workouts/balance/muscle_work.dart';
import 'package:workouts/balance/training_history.dart';
import 'package:workouts/features/progress/evidence/evidence_section.dart';
import 'package:workouts/models/muscle_group.dart';

/// A front and back figure lit where the sets of the last 4 weeks landed.
/// Tapping a lit spot, or its row below, lists the exercises behind it.
class const BodyMapSection({required final TrainingHistory history})
    extends StatefulWidget {
  @override
  State<BodyMapSection> createState() => _BodyMapSectionState();
}

class _BodyMapSectionState() extends State<BodyMapSection> {
  MuscleGroup? _openGroup;

  @override
  Widget build(BuildContext context) {
    final work = MuscleWork.fromHistory(widget.history);
    return EvidenceSection(
      title: 'Where your work went',
      explanation: work.groups.isEmpty
          ? 'Last 4 weeks.'
          : 'Last 4 weeks. Brighter means more sets. Tap a spot.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (work.groups.isEmpty)
            Text(
              'Sets you log show here on the part of the body they train.',
              style: EText.body.small,
            )
          else ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                _figure(work, _BodyFace.front),
                _figure(work, _BodyFace.back),
              ],
            ),
            ELayout.vSpace.sm,
            for (final group in work.groups) _groupRow(work, group),
          ],
          if (work.unclassifiedSets > 0)
            Text(
              '${work.unclassifiedSets} more sets are on exercises with no '
              'muscle group.',
              style: EText.caption.copyWith(color: EColors.textMuted),
            ),
        ],
      ),
    );
  }

  Widget _figure(MuscleWork work, _BodyFace face) {
    final painter = _BodyPainter(
      face: face,
      glowByGroup: {
        for (final group in work.groups)
          group.muscleGroup: _glow(group.sets, work.mostSets),
      },
    );
    return Column(
      children: [
        GestureDetector(
          onTapUp: (tap) {
            final muscleGroup = painter.litGroupAt(tap.localPosition);
            if (muscleGroup != null) setState(() => _openGroup = muscleGroup);
          },
          child: CustomPaint(size: _BodyPainter.figureSize, painter: painter),
        ),
        Text(
          face.label,
          style: EText.caption.copyWith(color: EColors.textMuted),
        ),
      ],
    );
  }

  /// Faint enough to tell apart, never so faint that a set looks like none.
  static Color _glow(int sets, int mostSets) =>
      EColors.accent.withValues(alpha: 0.3 + 0.7 * sets / mostSets);

  Widget _groupRow(MuscleWork work, MuscleGroupWork group) {
    final bool isOpen = _openGroup == group.muscleGroup;
    return InkWell(
      onTap: () =>
          setState(() => _openGroup = isOpen ? null : group.muscleGroup),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: ELayout.spaceXs),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: _glow(group.sets, work.mostSets),
                  ),
                  child: const SizedBox.square(dimension: 8),
                ),
                ELayout.hSpace.sm,
                Expanded(
                  child: Text(group.muscleGroup.label, style: EText.body.small),
                ),
                Text(_setsLabel(group.sets), style: EText.label.large),
              ],
            ),
            if (isOpen)
              for (final exercise in group.exercises)
                Padding(
                  padding: const EdgeInsets.only(left: ELayout.spaceMd),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          exercise.exerciseName,
                          style: EText.caption.copyWith(
                            color: EColors.textMuted,
                          ),
                        ),
                      ),
                      Text(
                        _setsLabel(exercise.sets),
                        style: EText.caption.copyWith(color: EColors.textMuted),
                      ),
                    ],
                  ),
                ),
          ],
        ),
      ),
    );
  }

  static String _setsLabel(int sets) => sets == 1 ? '1 set' : '$sets sets';
}

enum _BodyFace() {
  front,
  back;

  String get label => this == front ? 'Front' : 'Back';

  /// Where a muscle group shows on this side, in the figure's 100 x 220 box.
  /// Empty when it cannot be seen from here.
  List<Rect> spotsOf(MuscleGroup muscleGroup) => switch (muscleGroup) {
    MuscleGroup.neck => [const Rect.fromLTWH(43, 28, 14, 10)],
    MuscleGroup.shoulders => _pair(left: 24, top: 40, width: 15, height: 14),
    MuscleGroup.chest =>
      this == front ? _pair(left: 34, top: 46, width: 15, height: 18) : [],
    MuscleGroup.back =>
      this == back ? [const Rect.fromLTWH(35, 46, 30, 42)] : [],
    MuscleGroup.core =>
      this == front ? [const Rect.fromLTWH(38, 68, 24, 36)] : [],
    MuscleGroup.arms => _pair(left: 17, top: 56, width: 12, height: 44),
    MuscleGroup.legs => _pair(left: 33, top: 110, width: 15, height: 48),
    MuscleGroup.calvesAndFeet => _pair(
      left: 34,
      top: 164,
      width: 12,
      height: 46,
    ),
    MuscleGroup.other => [],
  };

  /// The spot and its mirror image on the other half of the body.
  static List<Rect> _pair({
    required double left,
    required double top,
    required double width,
    required double height,
  }) => [
    Rect.fromLTWH(left, top, width, height),
    Rect.fromLTWH(100 - left - width, top, width, height),
  ];
}

class _BodyPainter({
  required final _BodyFace face,

  /// Only the groups with sets; the rest stay dark.
  required final Map<MuscleGroup, Color> glowByGroup,
}) extends CustomPainter {
  static const figureSize = Size(110, 242);
  static const _scale = 1.1;

  MuscleGroup? litGroupAt(Offset position) {
    final inFigure = position / _scale;
    for (final muscleGroup in glowByGroup.keys) {
      // A finger is wider than a neck.
      if (face
          .spotsOf(muscleGroup)
          .any((spot) => spot.inflate(3).contains(inFigure))) {
        return muscleGroup;
      }
    }
    return null;
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(_scale);
    final silhouette = Paint()..color = EColors.surfaceRaised;
    canvas.drawOval(const Rect.fromLTWH(39, 2, 22, 28), silhouette);
    for (final part in const [
      Rect.fromLTWH(43, 26, 14, 14),
      Rect.fromLTWH(24, 37, 52, 30),
      Rect.fromLTWH(32, 50, 36, 68),
    ]) {
      canvas.drawRRect(_rounded(part), silhouette);
    }
    final limb = Paint()
      ..color = EColors.surfaceRaised
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 13;
    canvas
      ..drawLine(const Offset(29, 48), const Offset(19, 114), limb)
      ..drawLine(const Offset(71, 48), const Offset(81, 114), limb);
    limb.strokeWidth = 16;
    canvas
      ..drawLine(const Offset(41, 112), const Offset(40, 208), limb)
      ..drawLine(const Offset(59, 112), const Offset(60, 208), limb);
    for (final MapEntry(key: muscleGroup, value: glow) in glowByGroup.entries) {
      for (final spot in face.spotsOf(muscleGroup)) {
        canvas.drawRRect(_rounded(spot), Paint()..color = glow);
      }
    }
  }

  static RRect _rounded(Rect rect) => RRect.fromRectAndRadius(
    rect,
    Radius.circular(math.min(rect.width, rect.height) / 2),
  );

  @override
  bool shouldRepaint(_BodyPainter previous) => true;
}
