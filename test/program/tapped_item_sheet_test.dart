import 'package:ethan_ui/ethan_ui.dart';
import 'package:ethan_ui/testing.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workouts/features/goals/background_notes_provider.dart';
import 'package:workouts/features/goals/goals_provider.dart';
import 'package:workouts/features/goals/note_form_sheet.dart';
import 'package:workouts/features/program/program_section.dart';
import 'package:workouts/features/program/program_section_screen.dart';
import 'package:workouts/models/background_note.dart';
import 'package:workouts/models/fitness_goal.dart';

import '../support/rendered_screen.dart';

const _swimmingNote =
    'Swimming is my favourite easy day. Keep one pool session most weeks, '
    'about 30 minutes, and never stack it right after heavy pulling.';

final _longNote = List.filled(12, _swimmingNote).join(' ');

final _goal = FitnessGoal(
  id: 'made-up-goal',
  title: 'Carry a week of shopping up four flights',
  category: GoalCategory.values.first,
  description:
      'Build up grip, legs and lungs so the stairs feel ordinary. Two '
      'carries a week, adding weight only when the last one felt easy.',
  createdAt: DateTime(2026),
  updatedAt: DateTime(2026),
);

Future<void> _showSection(
  WidgetTester tester,
  ProgramSection section, {
  required String noteContent,
  required Future<void> Function(ERenderedScreen rendered) body,
  EScreenFixture screen = EScreenFixture.ethansIphone,
}) => showWorkoutsScreen(
  tester,
  home: ProgramSectionScreen(section: section),
  screen: screen,
  overrides: [
    goalsStreamProvider.overrideWith((ref) => Stream.value([_goal])),
    backgroundNotesStreamProvider.overrideWith(
      (ref) => Stream.value([
        BackgroundNote(
          id: 'made-up-note',
          content: noteContent,
          category: NoteCategory.preference,
        ),
      ]),
    ),
  ],
  body: body,
);

/// The action is on the sheet's own surface and within reach on screen.
void _expectOnSheet(WidgetTester tester, String action) {
  final Finder onPanel = find.descendant(
    of: find.byType(ESheetPanel),
    matching: find.text(action),
  );
  expect(onPanel.hitTestable(), findsOneWidget);
}

void main() {
  testWidgets('a tapped note shows all of its text and its actions', (
    tester,
  ) async {
    await _showSection(
      tester,
      ProgramSection.background,
      noteContent: _swimmingNote,
      body: (rendered) async {
        await tester.tap(find.text(_swimmingNote));
        await rendered.settle();
        for (final action in ['Edit', 'Archive', 'Delete']) {
          _expectOnSheet(tester, action);
        }
        await rendered.capture('note_sheet');

        await tester.tap(find.text('Edit'));
        await rendered.settle();
        expect(find.byType(NoteFormSheet), findsOneWidget);
        expect(find.byType(ESheetPanel), findsNothing);
      },
    );
  });

  testWidgets('a very long note scrolls and leaves the actions in reach', (
    tester,
  ) async {
    await _showSection(
      tester,
      ProgramSection.background,
      noteContent: _longNote,
      screen: EScreenFixture.macWindow(width: 900, height: 600),
      body: (rendered) async {
        await tester.tap(find.text(_longNote));
        await rendered.settle();
        for (final action in ['Edit', 'Archive', 'Delete']) {
          _expectOnSheet(tester, action);
        }
        await rendered.capture('long_note_sheet_mac');
      },
    );
  });

  testWidgets('a tapped goal gets the same sheet', (tester) async {
    await _showSection(
      tester,
      ProgramSection.goals,
      noteContent: _swimmingNote,
      body: (rendered) async {
        await tester.tap(find.text(_goal.title));
        await rendered.settle();
        for (final action in [
          'Edit',
          'Mark as Achieved',
          'Archive',
          'Delete',
        ]) {
          _expectOnSheet(tester, action);
        }
        await rendered.capture('goal_sheet');
      },
    );
  });
}
