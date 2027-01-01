import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// The coach's last answer about running and the question it answered, kept on
/// this device.
class const RunAnswerStore() {
  static const _prefsKey = 'coach_run_answer';

  /// Null unless the saved answer was given to exactly [prompt].
  Future<String?> replyTo(String prompt) async {
    final preferences = await SharedPreferences.getInstance();
    final saved = preferences.getString(_prefsKey);
    if (saved == null) return null;
    final answer = jsonDecode(saved) as Map<String, dynamic>;
    return answer['prompt'] == prompt ? answer['reply'] as String : null;
  }

  Future<void> save({required String prompt, required String reply}) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(
      _prefsKey,
      jsonEncode({'prompt': prompt, 'reply': reply}),
    );
  }
}
