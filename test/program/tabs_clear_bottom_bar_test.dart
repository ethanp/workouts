import 'package:ethan_ui/testing.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workouts/app/workouts_home.dart';

import '../support/made_up_people.dart';
import '../support/rendered_screen.dart';
import 'program_test_app.dart';

void main() {
  testWidgets('every tab scrolls its end clear of the tab bar', (tester) async {
    final MadeUpPerson improver = MadeUpPerson.a();
    await RenderedScreen.show(
      tester,
      screen: EScreenFixture.ethansIphone,
      home: const WorkoutsHome(),
      overrides: appRecordsOf(improver, ready: true),
      body: (rendered) async {
        for (final tab in ['Today', 'Progress', 'Program']) {
          await tester.tap(find.text(tab).last);
          await rendered.settle();
          await expectPageEndClearsBottomBar(tester);
        }
      },
    );
  });
}
