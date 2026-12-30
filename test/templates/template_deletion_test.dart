import 'package:ethan_ui/ethan_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:workouts/models/workout_template.dart';
import 'package:workouts/features/library/templates_provider.dart';
import 'package:workouts/services/repositories/templates/template_repository_powersync.dart';
import 'package:workouts/features/library/templates_tab.dart';

class _MockTemplateRepository()
    extends Mock
    implements TemplateRepositoryPowerSync;

const _fakeTemplate = WorkoutTemplate(
  id: 'test-template-id',
  name: 'Test Routine',
  goal: 'Testing',
  blocks: [],
);

Widget _buildFullContext({required _MockTemplateRepository mockRepository}) {
  return ProviderScope(
    overrides: [
      workoutTemplatesProvider.overrideWith(
        (_) => Stream.value([_fakeTemplate]),
      ),
      templateRepositoryPowerSyncProvider.overrideWith((_) => mockRepository),
    ],
    child: MaterialApp(
      theme: ETheme.material3Dark,
      home: EScaffoldShell(
        contentMaxWidth: double.infinity,
        bottomBar: ETabBar(
          selectedIndex: 1,
          tabs: const [
            ETab(icon: Icons.home_outlined, label: 'Home'),
            ETab(icon: Icons.menu_book_outlined, label: 'Library'),
          ],
          onSelected: (_) {},
        ),
        body: const TemplatesTab(
          key: ValueKey('templates'),
          onTemplateAddRequested: _noop,
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('swiping a template away deletes it only once confirmed', (
    tester,
  ) async {
    final repository = _MockTemplateRepository();
    when(() => repository.deleteTemplate(any())).thenAnswer((_) async {});
    await tester.pumpWidget(_buildFullContext(mockRepository: repository));
    await tester.pumpAndSettle();

    Future<void> swipeAndChoose(String choice) async {
      await tester.fling(find.text('Test Routine'), const Offset(-300, 0), 800);
      await tester.pumpAndSettle();
      await tester.tap(find.text(choice));
      await tester.pumpAndSettle();
    }

    await swipeAndChoose('Cancel');
    verifyNever(() => repository.deleteTemplate(any()));

    await swipeAndChoose('Delete');
    verify(() => repository.deleteTemplate('test-template-id')).called(1);
  });
}

void _noop() {}
