import 'dart:convert';

import 'package:workouts/models/quick_do.dart';

/// One thing bothering the person, in the shape of a Health symptom.
class const BodyComplaint({
  required final String majorComponent,
  final String minorComponent = '',

  /// 1 (barely) to 10 (worst).
  required final int severityLevel,
  final String notes = '',
}) {
  static const lowestSeverity = 1;
  static const highestSeverity = 10;

  factory fromJson(Map<String, dynamic> json) => BodyComplaint(
    majorComponent: json['major_component'] as String,
    minorComponent: json['minor_component'] as String? ?? '',
    severityLevel: (json['severity_level'] as num).round().clamp(
      lowestSeverity,
      highestSeverity,
    ),
    notes: json['additional_notes'] as String? ?? '',
  );

  /// "Neck", "Left outer ankle".
  String get label => minorComponent.isEmpty
      ? majorComponent
      : '$minorComponent ${majorComponent.toLowerCase()}';

  /// A sore ankle rules out jumping, running and hard balance work.
  bool get isAnkle => majorComponent.toLowerCase() == 'ankle';

  Map<String, Object?> toJson() => {
    'major_component': majorComponent,
    'minor_component': minorComponent,
    'severity_level': severityLevel,
    'additional_notes': notes,
  };
}

/// A move that stands in for the one the rotation put in [slot] on the day of
/// the check-in.
class const QuickDoSwap({
  required final int slot,
  required final QuickDo move,

  /// Why, such as "For your neck".
  required final String reason,
}) {
  /// Null when the stored move is from a newer build.
  static QuickDoSwap? tryFromJson(Map<String, dynamic> json) {
    final move = QuickDo.values.asNameMap()[json['move']];
    if (move == null) return null;
    return QuickDoSwap(
      slot: json['slot'] as int,
      move: move,
      reason: json['reason'] as String,
    );
  }

  Map<String, Object?> toJson() => {
    'slot': slot,
    'move': move.name,
    'reason': reason,
  };
}

/// One answer to "How does your body feel?". No complaints means "All good".
/// The latest check-in is how the body feels now, until the next one.
class const BodyCheckIn({
  required final String id,
  required final DateTime recordedAt,

  /// The session it followed; null when logged from Today.
  final String? sessionId,

  /// What the person typed; empty for a one-tap "All good".
  final String words = '',
  required final List<BodyComplaint> complaints,
  final List<QuickDoSwap> quickDoSwaps = const [],
}) {
  factory fromRow(Map<String, Object?> row) => BodyCheckIn(
    id: row['id']! as String,
    recordedAt: DateTime.parse(row['recorded_at']! as String),
    sessionId: row['session_id'] as String?,
    words: row['words'] as String? ?? '',
    complaints: [
      for (final complaint
          in jsonDecode(row['complaints']! as String) as List<dynamic>)
        BodyComplaint.fromJson(complaint as Map<String, dynamic>),
    ],
    quickDoSwaps: [
      for (final swap
          in jsonDecode(row['quick_do_swaps'] as String? ?? '[]')
              as List<dynamic>)
        ?QuickDoSwap.tryFromJson(swap as Map<String, dynamic>),
    ],
  );

  bool get isAllGood => complaints.isEmpty;

  Map<String, Object?> toRow() => {
    'id': id,
    'recorded_at': recordedAt.toUtc().toIso8601String(),
    'session_id': sessionId,
    'words': words,
    'complaints': jsonEncode([
      for (final complaint in complaints) complaint.toJson(),
    ]),
    'quick_do_swaps': jsonEncode([
      for (final swap in quickDoSwaps) swap.toJson(),
    ]),
  };
}
