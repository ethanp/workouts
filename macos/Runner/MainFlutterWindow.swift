import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)

    registerAgentApiHome(messenger: flutterViewController.engine.binaryMessenger)

    super.awakeFromNib()
  }

  /// The account's real home directory; a sandboxed app's own HOME is its container.
  private func registerAgentApiHome(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "me.ethanp.workouts/agent_api", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      guard call.method == "homeDirectory" else {
        result(FlutterMethodNotImplemented)
        return
      }
      guard let home = getpwuid(getuid())?.pointee.pw_dir else {
        result(FlutterError(code: "HOME_UNAVAILABLE", message: nil, details: nil))
        return
      }
      result(String(cString: home))
    }
  }
}
