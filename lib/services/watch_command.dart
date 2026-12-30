/// What the user just did on the Watch. Two of the same in a row are never
/// equal, so a provider passes on both.
sealed class WatchCommand() {
  /// Reads a message sent by `PhoneConnectivity.swift`; null when it is not a
  /// command this app knows.
  static WatchCommand? tryFromMessage(Map<Object?, Object?> message) =>
      switch (message) {
        {'command': 'workoutStopped'} => WorkoutStoppedOnWatch(),
        {'command': 'workoutPaused'} => WorkoutPausedOnWatch(),
        {'command': 'workoutResumed'} => WorkoutResumedOnWatch(),
        {
          'command': 'markSet',
          'sessionId': final String sessionId,
          'blockId': final String blockId,
          'exerciseId': final String exerciseId,
          'setIndex': final int setIndex,
          'isDone': final bool isDone,
          'markedAt': final num markedAt,
        } =>
          SetMarkedOnWatch(
            sessionId: sessionId,
            blockId: blockId,
            exerciseId: exerciseId,
            setIndex: setIndex,
            isDone: isDone,
            markedAt: DateTime.fromMillisecondsSinceEpoch(
              (markedAt * 1000).round(),
            ),
          ),
        _ => null,
      };
}

class WorkoutStoppedOnWatch() extends WatchCommand;

class WorkoutPausedOnWatch() extends WatchCommand;

class WorkoutResumedOnWatch() extends WatchCommand;

/// A set completed on the Watch, or one whose completion was undone there. It
/// can arrive late, or twice.
class SetMarkedOnWatch({
  required final String sessionId,
  required final String blockId,
  required final String exerciseId,

  /// Counts the exercise's logged sets from 0, sides separately.
  required final int setIndex,

  /// False when the set was undone.
  required final bool isDone,
  required final DateTime markedAt,
}) extends WatchCommand;
