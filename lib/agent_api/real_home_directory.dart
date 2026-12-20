import 'dart:io';

import 'package:flutter/services.dart';

/// The user's real home directory. A sandboxed macOS app sees a container as
/// its home, so this asks native code, which can read the account's home.
abstract final class RealHomeDirectory() {
  static const _channel = MethodChannel('me.ethanp.workouts/agent_api');

  /// `~/Library/Application Support/me.ethanp.workouts`, the one folder
  /// outside the container the sandbox lets the app write (see the
  /// `home-relative-path.read-write` entitlement). The MCP proxy reads the
  /// agent API's port file from here.
  static Future<Directory> agentApiPortDirectory() async {
    final String? home = await _channel.invokeMethod<String>('homeDirectory');
    if (home == null) throw StateError('Couldn’t resolve the home directory');
    return Directory('$home/Library/Application Support/me.ethanp.workouts');
  }
}
