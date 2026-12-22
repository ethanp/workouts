import 'dart:convert';

import 'package:ethan_utils/ethan_utils.dart';

enum ComplaintSeverity() {
  mild,
  moderate,
  bad;

  String get label => nameAsCapitalizedWords;
}

enum AnkleSide() {
  left,
  right;

  String get label => nameAsCapitalizedWords;
}

enum AnklePart() {
  front,
  inner,
  outer,
  back;

  String get label => nameAsCapitalizedWords;
}

/// One body part that is bothering the person. Only an ankle has a side and
/// a part, so those live on [AnkleComplaint] alone.
sealed class const BodyComplaint({required final ComplaintSeverity severity}) {
  String get areaName;

  /// "Back", "Neck", "Left ankle, outer".
  String get label;

  Map<String, Object?> toJson() => {
    'area': areaName,
    'severity': severity.name,
  };

  /// Null when the stored complaint is from a newer build.
  static BodyComplaint? tryFromJson(Map<String, dynamic> json) {
    final severity = ComplaintSeverity.values.asNameMap()[json['severity']];
    if (severity == null) return null;
    switch (json['area']) {
      case 'back':
        return BackComplaint(severity: severity);
      case 'neck':
        return NeckComplaint(severity: severity);
      case 'ankle':
        final side = AnkleSide.values.asNameMap()[json['side']];
        final part = AnklePart.values.asNameMap()[json['part']];
        if (side == null || part == null) return null;
        return AnkleComplaint(severity: severity, side: side, part: part);
      default:
        return null;
    }
  }
}

class const BackComplaint({required super.severity}) extends BodyComplaint {
  @override
  String get areaName => 'back';

  @override
  String get label => 'Back';
}

class const NeckComplaint({required super.severity}) extends BodyComplaint {
  @override
  String get areaName => 'neck';

  @override
  String get label => 'Neck';
}

class const AnkleComplaint({
  required super.severity,
  required final AnkleSide side,
  required final AnklePart part,
}) extends BodyComplaint {
  @override
  String get areaName => 'ankle';

  @override
  String get label => '${side.label} ankle, ${part.name}';

  @override
  Map<String, Object?> toJson() => {
    ...super.toJson(),
    'side': side.name,
    'part': part.name,
  };
}

/// One answer to "Anything bothering you?". No complaints means "All good".
/// The latest check-in is how the body feels now, until the next one.
class const BodyCheckIn({
  required final String id,
  required final DateTime recordedAt,

  /// The session it followed; null when logged from Today.
  final String? sessionId,
  required final List<BodyComplaint> complaints,
}) {
  factory fromRow(Map<String, Object?> row) => BodyCheckIn(
    id: row['id']! as String,
    recordedAt: DateTime.parse(row['recorded_at']! as String),
    sessionId: row['session_id'] as String?,
    complaints: [
      for (final complaint
          in jsonDecode(row['complaints']! as String) as List<dynamic>)
        ?BodyComplaint.tryFromJson(complaint as Map<String, dynamic>),
    ],
  );

  bool get isAllGood => complaints.isEmpty;

  Map<String, Object?> toRow() => {
    'id': id,
    'recorded_at': recordedAt.toUtc().toIso8601String(),
    'session_id': sessionId,
    'complaints': jsonEncode([
      for (final complaint in complaints) complaint.toJson(),
    ]),
  };
}
