import Flutter
import PDFKit
import UIKit

/// Lector de PDF en el iPhone con PDFKit (del sistema, sin librerías extra).
/// Mismo canal que en Android: `dev.matix.matix/pdf`.
///
///  - `info`: cuántas páginas; avisa si pide clave.
///  - `pagina`: el texto de una página por renglones con su posición y/o la
///    página como imagen JPEG en el temporal, para el OCR de ML Kit.
///  - Lo que se abre con Matix desde otra app (Compartir o Abrir en) se copia
///    al temporal y se le pasa a Flutter (`recibidoInicial` / `onPdfRecibido`).
///
/// El archivo no sale del teléfono, su contenido no va a ningún log y la clave
/// solo vive en memoria mientras dura la llamada.
final class LectorPdfPlugin: NSObject, FlutterPlugin, FlutterSceneLifeCycleDelegate {
  private static var canal: FlutterMethodChannel?
  private static var pendiente: String?
  private static var inicialPedido = false
  private static let maxBytes: Int64 = 50 * 1024 * 1024
  private let cola = DispatchQueue(label: "dev.matix.matix.pdf", qos: .userInitiated)

  static func register(with registrar: FlutterPluginRegistrar) {
    let c = FlutterMethodChannel(name: "dev.matix.matix/pdf", binaryMessenger: registrar.messenger())
    canal = c
    let instancia = LectorPdfPlugin()
    registrar.addMethodCallDelegate(instancia, channel: c)
    // Los PDF que llegan con "Abrir en" / Compartir > Matix entran por la
    // escena (UIScene): el motor nos pasa esos eventos.
    registrar.addSceneDelegate(instancia)
  }

  /// Matix abierto desde cero con un PDF.
  func scene(
    _ scene: UIScene,
    willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions?
  ) -> Bool {
    let pdfs = (connectionOptions?.urlContexts ?? []).map { $0.url }.filter { $0.isFileURL }
    for url in pdfs { LectorPdfPlugin.recibir(url) }
    return !pdfs.isEmpty
  }

  /// Un PDF que llega con Matix ya abierto.
  func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) -> Bool {
    let pdfs = URLContexts.map { $0.url }.filter { $0.isFileURL }
    for url in pdfs { LectorPdfPlugin.recibir(url) }
    return !pdfs.isEmpty
  }

  /// Copia al temporal el PDF que se abrió con Matix y avisa a Flutter.
  static func recibir(_ url: URL) {
    guard url.pathExtension.lowercased() == "pdf" else { return }
    let acceso = url.startAccessingSecurityScopedResource()
    defer { if acceso { url.stopAccessingSecurityScopedResource() } }
    let fm = FileManager.default
    var ruta = ""
    do {
      let atributos = try fm.attributesOfItem(atPath: url.path)
      if let tamano = atributos[.size] as? NSNumber, tamano.int64Value > maxBytes {
        ruta = "MUY_PESADO"
      } else {
        // Una sola copia a la vez: la carpeta se vacía antes de copiar. El
        // nombre original sirve de título del apunte.
        let carpeta = fm.temporaryDirectory.appendingPathComponent("pdf_recibido", isDirectory: true)
        try? fm.removeItem(at: carpeta)
        try fm.createDirectory(at: carpeta, withIntermediateDirectories: true)
        let nombre = url.lastPathComponent.isEmpty ? "Documento.pdf" : url.lastPathComponent
        let destino = carpeta.appendingPathComponent(nombre)
        try fm.copyItem(at: url, to: destino)
        ruta = destino.path
      }
    } catch {
      ruta = ""
    }
    // La copia que iOS deja en Inbox ya no hace falta.
    if url.path.contains("/Inbox/") { try? fm.removeItem(at: url) }
    DispatchQueue.main.async {
      if inicialPedido, let c = canal {
        c.invokeMethod("onPdfRecibido", arguments: ruta)
      } else {
        pendiente = ruta
      }
    }
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any] ?? [:]
    switch call.method {
    case "recibidoInicial":
      LectorPdfPlugin.inicialPedido = true
      result(LectorPdfPlugin.pendiente)
      LectorPdfPlugin.pendiente = nil
    case "info", "pagina":
      let metodo = call.method
      cola.async {
        let r = self.trabajar(metodo, args)
        DispatchQueue.main.async { result(r) }
      }
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func fallo(_ codigo: String) -> FlutterError {
    FlutterError(code: codigo, message: codigo, details: nil)
  }

  private func trabajar(_ metodo: String, _ args: [String: Any]) -> Any? {
    let ruta = args["ruta"] as? String ?? ""
    guard FileManager.default.fileExists(atPath: ruta) else { return fallo("NO_EXISTE") }
    guard let doc = PDFDocument(url: URL(fileURLWithPath: ruta)) else { return fallo("DANADO") }
    if doc.isLocked {
      guard let clave = args["clave"] as? String, !clave.isEmpty else { return fallo("CLAVE") }
      if !doc.unlock(withPassword: clave) { return fallo("CLAVE_MALA") }
    }
    if metodo == "info" { return ["paginas": doc.pageCount] }

    let indice = args["indice"] as? Int ?? 0
    guard let pagina = doc.page(at: indice) else { return fallo("PAGINA") }
    let caja = pagina.bounds(for: .mediaBox)

    var fragmentos: [[Any]] = []
    if (args["texto"] as? Bool) ?? true, let seleccion = pagina.selection(for: caja) {
      for linea in seleccion.selectionsByLine() {
        guard let t = linea.string,
              !t.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { continue }
        let b = linea.bounds(for: pagina)
        // PDF mide desde abajo a la izquierda; Dart espera desde arriba.
        fragmentos.append([
          t, Double(b.minX - caja.minX), Double(caja.maxY - b.maxY),
          Double(b.width), Double(b.height),
        ])
      }
    }

    var imagen: Any = NSNull()
    if (args["imagen"] as? Bool) ?? false {
      // ~200 ppp con tope de 2200 px por lado (memoria y velocidad).
      var escala: CGFloat = 200.0 / 72.0
      let mayor = max(caja.width, caja.height) * escala
      if mayor > 2200 { escala *= 2200 / mayor }
      let tam = CGSize(width: caja.width * escala, height: caja.height * escala)
      let foto = pagina.thumbnail(of: tam, for: .mediaBox)
      if let datos = foto.jpegData(compressionQuality: 0.9) {
        let destino = FileManager.default.temporaryDirectory
          .appendingPathComponent("pdf_pagina_\(UUID().uuidString).jpg")
        if (try? datos.write(to: destino)) != nil { imagen = destino.path }
      }
    }
    return [
      "ancho": Double(caja.width),
      "alto": Double(caja.height),
      "texto": fragmentos,
      "textoDisponible": true,
      "imagen": imagen,
    ]
  }
}
