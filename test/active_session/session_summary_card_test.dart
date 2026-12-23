import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workouts/features/active_session/session_detail/session_summary_card.dart';
import 'package:workouts/models/session.dart';

import '../support/rendered_screen.dart';

void main() {
  testWidgets('a long feeling wraps instead of running off a narrow card', (
    tester,
  ) async {
    const feeling =
        'Felt steady the whole way through and could have kept going longer';
    await RenderedScreen.show(
      tester,
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: 320,
            child: SessionSummaryCard(
              session: Session(
                id: 'session',
                templateId: 'template',
                startedAt: DateTime(2026, 11, 21, 10),
                completedAt: DateTime(2026, 11, 21, 11, 45),
                duration: const Duration(minutes: 56, seconds: 38),
                feeling: feeling,
                blocks: const [],
              ),
              onEditDuration: () {},
            ),
          ),
        ),
      ),
      overrides: const [],
      body: (rendered) async {
        expect(tester.takeException(), isNull);
        expect(
          tester.getRect(find.text(feeling)).right,
          lessThanOrEqualTo(
            tester.getRect(find.byType(SessionSummaryCard)).right,
          ),
        );
        await rendered.capture('phone_session_summary');
      },
    );
  });
}
