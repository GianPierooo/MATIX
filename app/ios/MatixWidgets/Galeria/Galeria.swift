// SOLO PRUEBAS (.github/workflows/galeria-widgets.yml): pinta las vistas de los
// widgets del iPhone en el simulador, con datos inventados, y guarda un PNG de
// cada una. No entra en la app ni en la extensión.

import SwiftUI
import UIKit
import WidgetKit

@main
final class GaleriaApp: UIResponder, UIApplicationDelegate {
  var window: UIWindow?

  func application(
    _ a: UIApplication, didFinishLaunchingWithOptions o: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    window = UIWindow(frame: UIScreen.main.bounds)
    window?.rootViewController = UIViewController()
    window?.makeKeyAndVisible()
    DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
      self.pintar()
      print("GALERIA LISTA")
      exit(0)
    }
    return true
  }

  @MainActor
  func pintar() {
    let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    let base = datosDemo()
    let ahora: Int64 = ahoraMs()
    let hora: Int64 = 3_600_000
    let lleno = DatosMatix(demo: base)
    let nada = DatosMatix(demo: [:])
    func con(_ x: [String: String]) -> DatosMatix { DatosMatix(demo: base.merging(x) { _, b in b }) }
    let f = Date()
    let s = WidgetFamily.systemSmall
    let m = WidgetFamily.systemMedium
    let l = WidgetFamily.systemLarge
    let despierto: [String: String] = [
      "sueno_acostado_ms": "\(ahora - 7 * hora - 960_000)", "sueno_despertado_ms": "\(ahora)",
    ]
    let pregunta: [String: String] = [
      "sueno_despertado_ms": "\(ahora)", "dormido_preg": "1", "dormido_n": "4",
      "dormido_hora_0": "11:00 pm", "dormido_hora_1": "11:30 pm", "dormido_hora_2": "12:00 am",
      "dormido_hora_3": "12:30 am", "dormido_arg_0": "a", "dormido_arg_1": "b", "dormido_arg_2": "c",
      "dormido_arg_3": "d",
    ]
    let manana = isoDe(f.addingTimeInterval(86_400))
    var casos: [(String, WidgetFamily, AnyView)] = []
    for t in [s, m] {
      casos.append(("siguiente", t, AnyView(SiguienteVista(familia: t, fecha: f, d: lleno))))
      casos.append(("siguiente_vacio", t, AnyView(SiguienteVista(familia: t, fecha: f, d: con(["sig_json": "[]"])))))
      casos.append(("sueno_noche", t, AnyView(SuenoVista(familia: t, fecha: f, d: lleno))))
      casos.append(("sueno_durmiendo", t, AnyView(SuenoVista(familia: t, fecha: f, d: con(["sueno_acostado_ms": "\(ahora - hora)"])))))
      casos.append(("sueno_manana", t, AnyView(SuenoVista(familia: t, fecha: f, d: con(["sueno_acostado_ms": "\(ahora - 7 * hora)", "sueno_desp_hoy_ms": "\(ahora)"])))))
      casos.append(("sueno_despierto", t, AnyView(SuenoVista(familia: t, fecha: f, d: con(despierto)))))
      casos.append(("sueno_pregunta", t, AnyView(SuenoVista(familia: t, fecha: f, d: con(pregunta)))))
      casos.append(("plata", t, AnyView(PlataVista(familia: t, d: lleno))))
      casos.append(("plata_pasado", t, AnyView(PlataVista(familia: t, d: con(["plata_neg": "1", "plata_eti": "Te pasaste", "plata_eti_corta": "Te pasaste", "plata_monto": "S/ 1,215.90", "plata_monto_corto": "S/ 1216", "plata_tc": "Dólar S/ 3.74"])))))
      casos.append(("plata_vacio", t, AnyView(PlataVista(familia: t, d: nada))))
      casos.append(("agua", t, AnyView(AguaVista(familia: t, d: lleno))))
      casos.append(("meta", t, AnyView(MetaVista(familia: t, d: lleno))))
      casos.append(("entreno", t, AnyView(EntrenoVista(familia: t, d: lleno))))
      casos.append(("entreno_descanso", t, AnyView(EntrenoVista(familia: t, d: con(["ent_estado": "descanso"])))))
      casos.append(("pregunta", t, AnyView(PreguntaVista(familia: t, d: lleno))))
    }
    for t in [m, l] {
      casos.append(("hoy", t, AnyView(HoyVista(familia: t, d: lleno))))
      casos.append(("hoy_vacio", t, AnyView(HoyVista(familia: t, d: con(["hoy_count": "0", "imp_count": "0"])))))
      casos.append(("calendario", t, AnyView(CalendarioVista(familia: t, d: lleno))))
      casos.append(("calendario_dia", t, AnyView(CalendarioVista(familia: t, d: con(["cal_sel": manana])))))
    }
    casos.append(("anotar", m, AnyView(AnotarVista())))
    // El iPhone más chico con iOS 17 (SE) y uno de los grandes.
    let tamanos: [(String, [WidgetFamily: CGSize])] = [
      ("se", [s: CGSize(width: 148, height: 148), m: CGSize(width: 321, height: 148), l: CGSize(width: 321, height: 324)]),
      ("pro", [s: CGSize(width: 170, height: 170), m: CGSize(width: 364, height: 170), l: CGSize(width: 364, height: 382)]),
    ]
    for (equipo, t) in tamanos {
      for oscuro in [false, true] {
        for (nombre, fam, vista) in casos {
          let z = t[fam]!
          let r = ImageRenderer(
            content: vista.frame(width: z.width, height: z.height)
              .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
              .environment(\.colorScheme, oscuro ? .dark : .light))
          r.scale = 2
          let archivo = "\(nombre)_\(Int(z.width))x\(Int(z.height))_\(oscuro ? "oscuro" : "claro").png"
          if let png = r.uiImage?.pngData() { try? png.write(to: dir.appendingPathComponent(archivo)) }
        }
      }
      print("listo \(equipo)")
    }
  }
}
