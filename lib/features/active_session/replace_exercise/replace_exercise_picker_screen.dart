import 'package:ethan_ui/ethan_ui.dart';
import 'package:ethan_utils/ethan_utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:workouts/features/goals/goals_provider.dart';
import 'package:workouts/features/library/templates_provider.dart';
import 'package:workouts/models/exercise_replacement_suggestion.dart';
import 'package:workouts/models/muscle_group.dart';
import 'package:workouts/models/workout_exercise.dart';
import 'package:workouts/services/llm/llm_service.dart';
import 'package:workouts/widgets/connection_gated_widget.dart';

import 'replace_exercise_library_list.dart';
import 'replace_exercise_suggestions.dart';

/// Modal selector used during a session to swap an exercise. Surfaces an AI
/// "Suggest similar exercises" affordance above the library exercises for the
/// same muscle group, which typing narrows further. Returns the chosen [WorkoutExercise] via `Navigator.pop`. The caller
/// cannot tell whether the result came from the library or was an AI-proposed
/// new movement — that detail belongs to the picker.
class const ReplaceExercisePickerScreen({
  required final WorkoutExercise originalExercise,
  required final Set<String> excludeIds,
}) extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final exercisesAsync = ref.watch(allExercisesProvider);

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: _appHeader(context),
      body: exercisesAsync.when(
        // A reload must not unmount the body: that drops the scroll position
        // and any loaded suggestions.
        skipLoadingOnReload: true,
        data: (exercises) => ReplaceExercisePickerBody(
          originalExercise: originalExercise,
          excludeIds: excludeIds,
          libraryExercises: exercises,
        ),
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(
          child: Text(
            'Error: $error',
            style: EText.body.medium.copyWith(color: EColors.textTertiary),
          ),
        ),
      ),
    );
  }

  EAppHeader _appHeader(BuildContext context) {
    return EAppHeader(
      title: 'Replace ${originalExercise.name}',
      automaticallyImplyLeading: false,
      leading: IconButton(
        tooltip: 'Close',
        onPressed: () => Navigator.of(context).pop(),
        icon: const Icon(Icons.close),
      ),
    );
  }
}

class const ReplaceExercisePickerBody({
  required final WorkoutExercise originalExercise,
  required final Set<String> excludeIds,
  required final List<WorkoutExercise> libraryExercises,
}) extends ConsumerStatefulWidget {
  @override
  ConsumerState<ReplaceExercisePickerBody> createState() =>
      _ReplaceExercisePickerBodyState();
}

class _ReplaceExercisePickerBodyState()
    extends ConsumerState<ReplaceExercisePickerBody> {
  final _searchController = TextEditingController();

  /// Null shows every muscle group, which is also where an exercise with no
  /// stored group opens.
  late MuscleGroup? _selectedMuscleGroup = widget.originalExercise.muscleGroup;
  List<ExerciseReplacementSuggestion>? _suggestions;
  bool _isLoadingSuggestions = false;
  Object? _suggestionsError;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final List<WorkoutExercise> replacements = widget.libraryExercises.whereL(
      (exercise) =>
          exercise.id != widget.originalExercise.id &&
          !widget.excludeIds.contains(exercise.id),
    );
    return SafeArea(
      child: Column(
        children: [
          _searchField(),
          ReplaceExerciseMuscleGroupFilters(
            originalMuscleGroup: widget.originalExercise.muscleGroup,
            libraryMuscleGroups: replacements
                .map((exercise) => exercise.muscleGroup)
                .nonNulls
                .toSet(),
            selectedMuscleGroup: _selectedMuscleGroup,
            onMuscleGroupSelected: _showMuscleGroup,
          ),
          Expanded(child: _suggestionsAndLibrary(replacements)),
        ],
      ),
    );
  }

  void _showMuscleGroup(MuscleGroup? muscleGroup) =>
      setState(() => _selectedMuscleGroup = muscleGroup);

  Widget _searchField() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        ELayout.spaceLg,
        ELayout.spaceMd,
        ELayout.spaceLg,
        0,
      ),
      child: TextField(
        controller: _searchController,
        onChanged: (_) => setState(() {}),
        autocorrect: false,
        textInputAction: TextInputAction.search,
        style: EText.body.medium.copyWith(color: EColors.textPrimary),
        decoration: InputDecoration(
          hintText: 'Search exercises',
          hintStyle: EText.body.medium.copyWith(color: EColors.textMuted),
          isDense: true,
          prefixIcon: const Icon(Icons.search, size: 18),
          suffixIcon: _searchController.text.isEmpty
              ? null
              : IconButton(
                  tooltip: 'Clear search',
                  onPressed: () => setState(_searchController.clear),
                  icon: const Icon(Icons.close, size: 18),
                ),
        ),
      ),
    );
  }

  Widget _suggestionsAndLibrary(List<WorkoutExercise> replacements) {
    final String searchText = _searchController.text.trim();
    final List<WorkoutExercise> matchesInAllGroups = replacements.whereL(
      (exercise) => exercise.matchesSearch(searchText),
    );
    return EPageList(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.only(bottom: 32),
      children: [
        // Someone typing is looking for a known exercise, so the matches take
        // the space above the keyboard.
        if (searchText.isEmpty)
          ConnectionGatedWidget(
            child: ReplaceExerciseSuggestions(
              suggestions: _suggestions,
              isLoading: _isLoadingSuggestions,
              error: _suggestionsError,
              onLoadSuggestions: _loadSuggestions,
              onSuggestionSelected: (suggestion) {
                Navigator.of(context).pop(suggestion.exercise);
              },
            ),
          ),
        ReplaceExerciseLibraryList(
          exercises: matchesInAllGroups.whereL(
            (exercise) =>
                _selectedMuscleGroup == null ||
                exercise.muscleGroup == _selectedMuscleGroup,
          ),
          emptyState: ReplaceExerciseNoMatches(
            selectedMuscleGroup: _selectedMuscleGroup,
            searchText: searchText,
            matchCountInAllGroups: matchesInAllGroups.length,
            onShowAllGroups: () => _showMuscleGroup(null),
          ),
          onExerciseSelected: (exercise) {
            Navigator.of(context).pop(exercise);
          },
        ),
      ],
    );
  }

  Future<void> _loadSuggestions() async {
    setState(() {
      _isLoadingSuggestions = true;
      _suggestionsError = null;
    });

    final llmService = ref.read(llmServiceProvider);
    final activeGoals = ref.read(activeGoalsStreamProvider).value ?? const [];

    try {
      final suggestions = await llmService.suggestExerciseReplacements(
        originalExercise: widget.originalExercise,
        activeGoals: activeGoals,
        libraryExercises: widget.libraryExercises,
        excludeIds: widget.excludeIds,
      );
      if (!mounted) return;
      setState(() {
        _suggestions = suggestions;
        _isLoadingSuggestions = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _suggestionsError = error;
        _isLoadingSuggestions = false;
      });
    }
  }
}
