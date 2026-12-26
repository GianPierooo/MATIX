import Flutter
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // Notificaciones locales (flutter_local_notifications) y push (FCM):
    // la app es delegada del centro de notificaciones para que los avisos se
    // muestren también con la app abierta.
    UNUserNotificationCenter.current().delegate = self
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    // Sueño: alarma de despertar (AlarmKit en iOS 26+, avisos en iOS anterior).
    if let r = engineBridge.pluginRegistry.registrar(forPlugin: "AlarmaSuenoPlugin") {
      AlarmaSuenoPlugin.register(with: r)
    }
    // Sueño: lectura de Salud (apagada salvo MATIX_HEALTHKIT).
    if let r = engineBridge.pluginRegistry.registrar(forPlugin: "SaludSuenoPlugin") {
      SaludSuenoPlugin.register(with: r)
    }
    // PDF: leerlo en el teléfono (PDFKit) y recibir los que se abren con Matix.
    if let r = engineBridge.pluginRegistry.registrar(forPlugin: "LectorPdfPlugin") {
      LectorPdfPlugin.register(with: r)
    }
  }
}
