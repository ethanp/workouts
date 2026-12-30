import 'package:ethan_ui/ethan_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';
import 'package:workouts/balance/quick_do_day.dart';
import 'package:workouts/models/body_check_in.dart';
import 'package:workouts/providers/current_time_provider.dart';
import 'package:workouts/services/llm/llm_body_check_in_prompt.dart';
import 'package:workouts/services/llm/llm_service.dart';
import 'package:workouts/services/repositories/body_check_ins_repository.dart';
import 'package:workouts/services/repositories/quick_do_marks_repository.dart';

const _uuid = Uuid();

/// "Anything bothering you?" on its own, away from a session's ending.
class const BodyCheckInSheet._() {
  /// Returns once the sheet closes. "All good" closes it; after a complaint it
  /// stays, saying what changes, until dismissed. [sessionId] is the session the answer follows.
  static Future<void> show(BuildContext context, {String? sessionId}) =>
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        backgroundColor: EColors.backgroundLift,
        builder: (sheetContext) => SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              ELayout.spaceLg,
              0,
              ELayout.spaceLg,
              ELayout.spaceLg,
            ),
            child: BodyCheckInQuestion(
              sessionId: sessionId,
              onSaved: (checkIn) {
                if (!checkIn.isAllGood) return;
                // A sheet dismissed during the save must not pop the screen
                // underneath it.
                if (ModalRoute.of(sheetContext)?.isCurrent ?? false) {
                  Navigator.of(sheetContext).pop();
                }
              },
            ),
          ),
        ),
      );
}

/// The question, answered in the person's own words. The coach reads them into
/// symptoms and quick-do swaps; an empty answer is "All good", saved in one tap.
/// Saving again after "Change" replaces the same check-in. Never answering
/// writes nothing.
class const BodyCheckInQuestion({
  final String? sessionId,
  final ValueChanged<BodyCheckIn>? onSaved,

  /// An answer already given, shown in place of the field.
  final BodyCheckIn? answered,
  super.key,
}) extends ConsumerStatefulWidget {
  @override
  ConsumerState<BodyCheckInQuestion> createState() =>
      _BodyCheckInQuestionState();
}

class _BodyCheckInQuestionState() extends ConsumerState<BodyCheckInQuestion> {
  final _newCheckInId = _uuid.v4();
  final _wordsController = TextEditingController();
  BodyCheckIn? _savedCheckIn;
  bool _isChanging = false;
  bool _isSaving = false;

  /// The newer of what was saved here and what was passed in.
  BodyCheckIn? get _answer {
    final saved = _savedCheckIn;
    final answered = widget.answered;
    if (saved == null) return answered;
    if (answered == null) return saved;
    return answered.recordedAt.isAfter(saved.recordedAt) ? answered : saved;
  }

  @override
  void dispose() {
    _wordsController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text('Anything bothering you?', style: EText.label.medium),
      ELayout.vSpace.sm,
      if (_answer case final answer? when !_isChanging)
        _savedAnswer(answer)
      else ...[
        _wordsField(),
        ELayout.vSpace.sm,
        _saveButton(),
      ],
    ],
  );

  Widget _wordsField() => TextField(
    controller: _wordsController,
    enabled: !_isSaving,
    minLines: 2,
    maxLines: 5,
    textCapitalization: TextCapitalization.sentences,
    style: EText.body.medium,
    decoration: const InputDecoration(
      hintText: 'Stiff, sore or off? Say it your way',
    ),
  );

  Widget _saveButton() => ListenableBuilder(
    listenable: _wordsController,
    builder: (context, _) {
      final String words = _wordsController.text.trim();
      final VoidCallback? onPressed = _isSaving ? null : () => _save(words);
      // Quiet until there are words, so it does not compete with Build session.
      if (words.isEmpty && !_isSaving) {
        return OutlinedButton(
          onPressed: onPressed,
          child: const Text('All good'),
        );
      }
      return FilledButton(
        onPressed: onPressed,
        child: Text(_isSaving ? 'Reading...' : 'Save'),
      );
    },
  );

  Widget _savedAnswer(BodyCheckIn answer) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (answer.isAllGood)
        Row(
          children: [
            const Icon(Icons.check, size: 18, color: EColors.success),
            ELayout.hSpace.sm,
            Text('All good.', style: EText.body.small),
          ],
        ),
      for (final complaint in answer.complaints) _complaintRow(complaint),
      if (!answer.isAllGood) ...[
        ELayout.vSpace.sm,
        Text(_whatChanges(answer), style: EText.body.small.muted),
      ],
      Align(
        alignment: Alignment.centerRight,
        child: TextButton(
          onPressed: () => setState(() {
            _wordsController.text = answer.words;
            _isChanging = true;
          }),
          child: const Text('Change'),
        ),
      ),
    ],
  );

  Widget _complaintRow(BodyComplaint complaint) => Padding(
    padding: const EdgeInsets.only(bottom: ELayout.spaceXs),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text(complaint.label, style: EText.body.medium)),
            Text(
              '${complaint.severityLevel}/10',
              style: EText.label.medium,
            ),
          ],
        ),
        if (complaint.notes.isNotEmpty)
          Text(complaint.notes, style: EText.body.small.muted),
      ],
    ),
  );

  /// What `WorkoutContext` does with the latest check-in: a sore ankle rules
  /// exercises out, and every complaint is sent with the request.
  String _whatChanges(BodyCheckIn checkIn) {
    final ankles = checkIn.complaints
        .where((complaint) => complaint.isAnkle)
        .length;
    if (ankles == 0) {
      return 'The next session you build will take this into account.';
    }
    final others = ankles < checkIn.complaints.length
        ? ' They take the rest into account too.'
        : '';
    return 'Sessions you build will leave out jumping, running and hard '
        'balance work until a check-in without '
        '${ankles == 1 ? 'the ankle' : 'the ankles'}.$others';
  }

  Future<void> _save(String words) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final DateTime recordedAt = ref.read(currentTimeProvider)();
    final String checkInId = _isChanging ? _answer!.id : _newCheckInId;
    final String? sessionId = _isChanging
        ? _answer!.sessionId
        : widget.sessionId;
    final repository = ref.read(bodyCheckInsRepositoryProvider);
    setState(() => _isSaving = true);
    final BodyCheckIn checkIn;
    try {
      final BodyCheckInReading? reading = words.isEmpty
          ? null
          : await _read(words, recordedAt);
      checkIn = BodyCheckIn(
        id: checkInId,
        recordedAt: recordedAt,
        sessionId: sessionId,
        words: words,
        complaints: reading?.complaints ?? const [],
        quickDoSwaps: reading?.quickDoSwaps ?? const [],
      );
      await repository.save(checkIn);
    } catch (error, stackTrace) {
      errorBus.add(AppError('Save check-in', error, stackTrace));
      if (mounted) setState(() => _isSaving = false);
      return;
    }
    if (!mounted) return;
    setState(() {
      _isSaving = false;
      _isChanging = false;
      _savedCheckIn = checkIn;
    });
    widget.onSaved?.call(checkIn);
  }

  Future<BodyCheckInReading> _read(String words, DateTime now) async {
    final LlmService llmService = ref.read(llmServiceProvider);
    final marks = await ref.read(quickDoMarksProvider.future);
    return llmService.readBodyCheckIn(
      words: words,
      quickDosToCome: QuickDoDay(day: now, marks: marks).quickDos
          .where((quickDo) => !quickDo.isDone && quickDo.at.isAfter(now))
          .toList(),
    );
  }
}
