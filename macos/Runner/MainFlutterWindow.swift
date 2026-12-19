import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)
    registerWorkoutInbox(messenger: flutterViewController.engine.binaryMessenger)

    super.awakeFromNib()
  }

  private func registerWorkoutInbox(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "me.ethanp.workouts/today", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      guard call.method == "inboxPath" else {
        result(FlutterMethodNotImplemented)
        return
      }
      guard let home = getpwuid(getuid())?.pointee.pw_dir else {
        result(FlutterError(code: "HOME_UNAVAILABLE", message: nil, details: nil))
        return
      }
      result(URL(fileURLWithPath: String(cString: home))
        .appendingPathComponent("Library/Application Support/me.ethanp.workouts/agent-workouts/today.json")
        .path)
    }
  }
}
