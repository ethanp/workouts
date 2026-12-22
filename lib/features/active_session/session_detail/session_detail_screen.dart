import 'package:ethan_ui/ethan_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:workouts/features/active_session/session_detail/edit_session_duration_sheet.dart';
import 'package:workouts/features/active_session/session_detail/session_blocks_card.dart';
import 'package:workouts/features/active_session/session_detail/session_heart_rate_card.dart';
import 'package:workouts/features/active_session/session_detail/session_notes_card.dart';
import 'package:workouts/features/active_session/session_detail/session_summary_card.dart';
import 'package:workouts/features/active_session/session_notes_provider.dart';
import 'package:workouts/features/history/history_provider.dart';
import 'package:workouts/features/library/templates_provider.dart';
import 'package:workouts/models/heart_rate_sample.dart';
import 'package:workouts/models/session.dart';
import 'package:workouts/models/session_note.dart';
import 'package:workouts/providers/heart_rate_samples_provider.dart';

class const SessionDetailScreen({required final Session session})
    extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final templatesMapAsync = ref.watch(templatesMapProvider);
    final notesAsync = ref.watch(sessionNotesStreamProvider(session.id));
    final heartRateSamples = ref
        .watch(heartRateSamplesStreamProvider(session.id))
        .value;
    final notes = notesAsync.value ?? const <SessionNote>[];
    final liveSession =
        ref.watch(sessionByIdProvider(session.id)).value ?? session;

    final page = Scaffold(
      backgroundColor: Colors.transparent,
      appBar: EAppHeader(
        title: templatesMapAsync.when(
          data: (templatesMap) {
            final template = templatesMap[liveSession.templateId];
            return template?.name ?? 'Session Details';
          },
          loading: () => 'Loading...',
          error: (_, _) => 'Session Details',
        ),
      ),
      body: SafeArea(
        bottom: false,
        // Not a ListView: under a SelectionArea it keeps a scrolled-away
        // selection alive with no position on screen, and selecting again then
        // asserts.
        child: SingleChildScrollView(
          padding: ELayout.pagePadding.plusBottomInset(context),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SessionSummaryCard(
                session: liveSession,
                onEditDuration: () => showModalBottomSheet<void>(
                  context: context,
                  builder: (_) =>
                      EditSessionDurationSheet(session: liveSession),
                ),
              ),
              ELayout.vSpace.lg,
              ..._heartRateSlot(
                liveSession,
                heartRateSamples ?? const <HeartRateSample>[],
              ),
              ..._notesSlot(notes),
              for (
                var blockIndex = 0;
                blockIndex < liveSession.blocks.length;
                blockIndex++
              ) ...[
                SessionDetailBlockCard(
                  block: liveSession.blocks[blockIndex],
                  index: blockIndex,
                  sessionDate: liveSession.completedAt ?? liveSession.startedAt,
                ),
                if (blockIndex < liveSession.blocks.length - 1)
                  ELayout.vSpace.md,
              ],
            ],
          ),
        ),
      ),
    );
    return SelectionArea(child: page);
  }

  List<Widget> _heartRateSlot(Session session, List<HeartRateSample> samples) {
    final hasHeartRate =
        samples.isNotEmpty ||
        session.averageHeartRate != null ||
        session.maxHeartRate != null;
    if (!hasHeartRate) return const [];
    return [
      SessionHeartRateCard(
        samples: samples,
        averageHeartRate: session.averageHeartRate,
        maxHeartRate: session.maxHeartRate,
      ),
      ELayout.vSpace.lg,
    ];
  }

  List<Widget> _notesSlot(List<SessionNote> notes) {
    if (notes.isEmpty) return const [];
    return [SessionNotesCard(notes: notes), ELayout.vSpace.lg];
  }
}
