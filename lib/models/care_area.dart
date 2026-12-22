import 'dart:convert';

import 'package:ethan_utils/ethan_utils.dart';

/// What an exercise looks after in the body. Answers "why am I doing this?".
enum CareArea() {
  legStrength,
  pushStrength,
  pullStrength,
  core,
  balance,
  agility,
  rotation,
  shoulders,
  spine,
  posture,
  hips,
  ankles,
  calm;

  String get label => nameAsCapitalizedWords;

  /// Unknown names are dropped, so an older build can read a newer row.
  static List<CareArea> listFromJsonString(String? json) {
    if (json == null || json.isEmpty) return const [];
    final Object? decoded = jsonDecode(json);
    if (decoded is! List) return const [];
    return [
      for (final area in values)
        if (decoded.contains(area.name)) area,
    ];
  }

  static String listToJsonString(List<CareArea> areas) =>
      jsonEncode([for (final area in areas) area.name]);
}
