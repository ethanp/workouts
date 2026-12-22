import 'package:ethan_ui/ethan_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workouts/features/goals/background_notes_provider.dart';
import 'package:workouts/features/goals/background_tab.dart';
import 'package:workouts/features/goals/goal_form_sheet.dart';
import 'package:workouts/features/goals/goals_provider.dart';
import 'package:workouts/features/goals/goals_tab.dart';
import 'package:workouts/features/goals/note_form_sheet.dart';
import 'package:workouts/features/library/exercises_tab.dart';
import 'package:workouts/features/library/influences/influence_form_sheet.dart';
import 'package:workouts/features/library/influences_tab.dart';
import 'package:workouts/features/library/locations_tab.dart';
import 'package:workouts/features/library/new_template_sheet.dart';
import 'package:workouts/features/library/templates_tab.dart';
import 'package:workouts/features/program/program_section.dart';

/// One part of the program: its list, and adding to it.
class const ProgramSectionScreen({required final ProgramSection section})
    extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: EAppHeader(
        title: section.label,
        actions: [
          if (section.canAdd)
            IconButton(
              tooltip: 'Add',
              onPressed: () => _showAddSheet(context, ref),
              icon: const Icon(Icons.add),
            ),
        ],
      ),
      body: SafeArea(bottom: false, child: _sectionList(context, ref)),
    );
  }

  Widget _sectionList(BuildContext context, WidgetRef ref) {
    return switch (section) {
      ProgramSection.goals => const GoalsTab(),
      ProgramSection.background => const BackgroundTab(),
      ProgramSection.exercises => const ExercisesTab(),
      ProgramSection.templates => TemplatesTab(
        onTemplateAddRequested: () => _showAddSheet(context, ref),
      ),
      ProgramSection.influences => const InfluencesTab(),
      ProgramSection.locations => const LocationsTab(),
    };
  }

  void _showAddSheet(BuildContext context, WidgetRef ref) {
    final Widget? addSheet = switch (section) {
      ProgramSection.goals => _newGoalSheet(ref),
      ProgramSection.background => _newNoteSheet(context, ref),
      ProgramSection.templates => const NewTemplateSheet(),
      ProgramSection.influences => const InfluenceFormSheet(),
      ProgramSection.locations => const LocationFormSheet(),
      ProgramSection.exercises => null,
    };
    if (addSheet == null) return;
    showModalBottomSheet<void>(context: context, builder: (_) => addSheet);
  }

  Widget _newGoalSheet(WidgetRef ref) {
    final goalsNotifier = ref.read(goalsControllerProvider.notifier);
    return GoalFormSheet(
      onSave: (title, category, description, priority) async {
        await goalsNotifier.addGoal(
          title: title,
          category: category,
          description: description,
          priority: priority,
        );
      },
    );
  }

  Widget _newNoteSheet(BuildContext context, WidgetRef ref) {
    final goals = ref.read(goalsStreamProvider).value ?? [];
    final notesNotifier = ref.read(backgroundNotesControllerProvider.notifier);
    final NavigatorState navigator = Navigator.of(context);
    return NoteFormSheet(
      availableGoals: goals,
      onSave: (content, category, goalId) {
        notesNotifier.addNote(
          content: content,
          category: category,
          goalId: goalId,
        );
        navigator.pop();
      },
    );
  }
}
