import 'package:ethan_ui/ethan_ui.dart';
import 'package:ethan_utils/ethan_utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workouts/models/muscle_group.dart';
import 'package:workouts/models/workout_exercise.dart';

import 'replace_exercise_badges.dart';

/// [exercises] grouped by modality, or [emptyState] when there are none.
class const ReplaceExerciseLibraryList({
  required final List<WorkoutExercise> exercises,
  required final Widget emptyState,
  required final ValueChanged<WorkoutExercise> onExerciseSelected,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final modalities = exercises
        .map((exercise) => exercise.modality)
        .toSet()
        .toList()
        .sortedOn((modality) => modality.name);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const ReplaceExerciseSectionHeader(label: 'LIBRARY'),
        if (exercises.isEmpty) emptyState,
        for (final modality in modalities)
          ReplaceExerciseModalitySection(
            modality: modality,
            exercises: exercises.whereL(
              (exercise) => exercise.modality == modality,
            ),
            onExerciseSelected: onExerciseSelected,
          ),
      ],
    );
  }
}

/// Says why the library list is empty. When the search text does match
/// exercises outside the selected muscle group, offers to show those.
class const ReplaceExerciseNoMatches({
  required final MuscleGroup? selectedMuscleGroup,
  required final String searchText,
  required final int matchCountInAllGroups,
  required final VoidCallback onShowAllGroups,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final String groupWords = selectedMuscleGroup == null
        ? ''
        : '${selectedMuscleGroup!.label.toLowerCase()} ';
    return Padding(
      padding: const EdgeInsets.all(ELayout.spaceLg),
      child: Column(
        children: [
          Text(
            searchText.isEmpty
                ? 'No other ${groupWords}exercises in your library'
                : 'No ${groupWords}exercises match "$searchText"',
            textAlign: TextAlign.center,
            style: EText.body.medium.copyWith(color: EColors.textTertiary),
          ),
          if (selectedMuscleGroup != null && matchCountInAllGroups > 0)
            TextButton(
              onPressed: onShowAllGroups,
              child: Text('Show $matchCountInAllGroups in all groups'),
            ),
        ],
      ),
    );
  }
}

class const ReplaceExerciseModalitySection({
  required final ExerciseModality modality,
  required final List<WorkoutExercise> exercises,
  required final ValueChanged<WorkoutExercise> onExerciseSelected,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            ELayout.spaceLg,
            ELayout.spaceMd,
            ELayout.spaceLg,
            ELayout.spaceSm,
          ),
          child: Text(
            modality.nameAsCapitalizedWords,
            style: EText.sectionTitle,
          ),
        ),
        ...exercises.map(
          (exercise) => ReplaceExerciseLibraryRow(
            exercise: exercise,
            onSelected: () => onExerciseSelected(exercise),
          ),
        ),
      ],
    );
  }
}

class const ReplaceExerciseLibraryRow({
  required final WorkoutExercise exercise,
  required final VoidCallback onSelected,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: EColors.border)),
      ),
      child: InkWell(
        onTap: onSelected,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: ELayout.spaceLg,
            vertical: ELayout.spaceMd,
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      exercise.name,
                      style: EText.body.medium.copyWith(
                        color: EColors.textPrimary,
                      ),
                    ),
                    ELayout.vSpace.xs,
                    ReplaceExerciseBadges(exercise: exercise),
                  ],
                ),
              ),
              const Icon(
                Icons.add_circle_outline,
                color: EColors.accent,
                size: 22,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One chip per muscle group in the library. The replaced exercise's group,
/// when known, comes first, so the default selection is visible without
/// scrolling.
class const ReplaceExerciseMuscleGroupFilters({
  required final MuscleGroup? originalMuscleGroup,
  required final Set<MuscleGroup> libraryMuscleGroups,
  required final MuscleGroup? selectedMuscleGroup,
  required final ValueChanged<MuscleGroup?> onMuscleGroupSelected,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(
        horizontal: ELayout.spaceLg,
        vertical: ELayout.spaceMd,
      ),
      child: Row(
        children: [
          if (originalMuscleGroup case final MuscleGroup originalGroup)
            _muscleGroupChip(originalGroup),
          ReplaceExerciseFilterChip(
            label: 'All',
            isSelected: selectedMuscleGroup == null,
            onActivated: () => onMuscleGroupSelected(null),
          ),
          ...libraryMuscleGroups
              .whereL((muscleGroup) => muscleGroup != originalMuscleGroup)
              .sortedOn((muscleGroup) => muscleGroup.label)
              .map(_muscleGroupChip),
        ],
      ),
    );
  }

  Widget _muscleGroupChip(MuscleGroup muscleGroup) => ReplaceExerciseFilterChip(
    label: muscleGroup.label,
    isSelected: selectedMuscleGroup == muscleGroup,
    onActivated: () => onMuscleGroupSelected(muscleGroup),
  );
}

class const ReplaceExerciseFilterChip({
  required final String label,
  required final bool isSelected,
  required final VoidCallback onActivated,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: ELayout.spaceSm),
      child: InkWell(
        onTap: onActivated,
        borderRadius: BorderRadius.circular(ELayout.radiusMd),
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: ELayout.spaceMd,
            vertical: ELayout.spaceSm,
          ),
          decoration: BoxDecoration(
            color: isSelected ? EColors.accent : EColors.surface,
            borderRadius: BorderRadius.circular(ELayout.radiusMd),
          ),
          child: Text(
            label,
            style: EText.caption.copyWith(
              color: isSelected ? EColors.textPrimary : EColors.textTertiary,
              fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
            ),
          ),
        ),
      ),
    );
  }
}
