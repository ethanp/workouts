import 'package:workouts/features/today/session_draft.dart';

/// How far the coach is with a change said in words.
enum DraftUpdateStep() {
  /// Nothing of the answer has arrived.
  reading,
  changing,

  /// The whole answer is here and is being applied to today's plan.
  checking,
}

/// A change said in words while the coach is working on it.
class const DraftUpdate({
  /// What was asked, for showing back to the person.
  required final String words,
  required final DateTime startedAt,
  final DraftUpdateStep step = DraftUpdateStep.reading,

  /// The first answer could not be used, so the coach was asked once more.
  final bool isSecondTry = false,

  /// The plan with the changes that have arrived; null before the first.
  /// Nothing of it is saved.
  final SessionDraft? preview,

  /// The exercise being changed right now, by its place in the plan shown.
  final DraftPosition? positionUnderway,
}) {
  int get _changeCount =>
      preview == null ? 0 : preview!.marks.length + preview!.removed.length;

  String get caption => switch (step) {
    DraftUpdateStep.reading =>
      isSecondTry ? 'Asking the coach again' : 'Reading your request',
    DraftUpdateStep.changing => switch (_changeCount) {
      0 => 'Making changes',
      1 => '1 change so far',
      final count => '$count changes so far',
    },
    DraftUpdateStep.checking => 'Checking the new plan',
  };
}

/// A change said in words that was not made.
class const DraftUpdateFailure({
  /// What was asked, for trying again.
  required final String words,

  /// One line on what went wrong.
  required final String message,
});
