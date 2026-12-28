import Flutter
import UIKit

public class NitroCameraPlugin: NSObject, FlutterPlugin {
  public static func register(with registrar: FlutterPluginRegistrar) {
        NitroCameraRegistry.register(factory: { NitroCameraImpl() })
  }
}
