// Meta, Entreno y Pregúntale en el iPhone, y los datos inventados que se ven
// en la galería de widgets. Misma foto y misma cola que Android.
//
// APAGADO con el resto de la extensión (kWidgetsIos en Dart).

import SwiftUI
import WidgetKit

// MARK: - Meta (misma regla que MetaWidgetProvider.kt)

struct MetaVista: View {
  let familia: WidgetFamily
  let d: DatosMatix

  var body: some View {
    let hay: String = d.s("meta_hay")
    Group {
      if hay != "1" {
        Vacio(
          familia: familia, pose: hay.isEmpty ? "visor-vacio" : "celebra",
          titulo: hay.isEmpty ? "Tu meta aparece aquí" : "Vas al día con tus metas",
          sub: hay.isEmpty ? "Abre Matix una vez" : "Sigue así")
      } else {
        contenido
      }
    }
    .tarjeta(hay == "1" ? "meta:\(d.s("meta_id"))" : "metas", .morado)
  }

  @ViewBuilder
  var contenido: some View {
    let atrasada: Bool = d.s("meta_atrasada") == "1"
    let color: Color = atrasada ? Paleta.ambar : Paleta.morado
    let racha: String = d.s("meta_racha")
    let eti: String = racha.isEmpty ? (atrasada ? "Meta atrasada" : "Tu meta") : racha
    let pct: Int = d.i("meta_progreso")
    if familia == .systemSmall {
      VStack(alignment: .leading, spacing: 2) {
        Eti(t: eti)
        Hero(t: "\(pct)%", tam: 34, color: color)
        Titulo(t: d.s("meta_titulo"), tam: 14, lineas: 2)
        Spacer(minLength: 0)
        boton
      }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    } else {
      HStack(spacing: 16) {
        ZStack {
          Anillo(avance: Double(pct) / 100, color: color, grosor: 11)
          Hero(t: "\(pct)%", tam: 28).padding(18)
        }.aspectRatio(1, contentMode: .fit)
        VStack(alignment: .leading, spacing: 2) {
          Eti(t: eti)
          Titulo(t: d.s("meta_titulo"), lineas: 2)
          Sub(t: d.s("meta_detalle"))
          Spacer(minLength: 0)
          boton
        }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
      }
    }
  }

  /// "Hoy sí" corre el aviso de Metas sin abrir la app.
  @ViewBuilder
  var boton: some View {
    let aviso: String = d.s("meta_aviso_id")
    if !aviso.isEmpty {
      if d.pendiente("aviso", aviso) {
        Pildora(t: "Listo por hoy", ancha: true)
      } else {
        BotonAccion(t: "Hoy sí", tipo: "aviso", arg: aviso, fondo: Paleta.morado, ancha: true)
      }
    }
  }
}

struct MetaWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "MetaWidget", provider: Proveedor()) { e in
      ConTamano { MetaVista(familia: $0, d: e.d) }
    }
    .configurationDisplayName("Meta")
    .description("Tu meta más atrasada, su racha y Hoy sí en un toque.")
    .supportedFamilies([.systemSmall, .systemMedium])
  }
}

// MARK: - Entreno (misma regla que EntrenoWidgetProvider.kt)

struct EntrenoVista: View {
  let familia: WidgetFamily
  let d: DatosMatix

  var body: some View {
    let estado: String = d.s("ent_estado")
    Group {
      if estado.isEmpty || estado == "sinplan" {
        Vacio(
          familia: familia, pose: "feliz",
          titulo: estado.isEmpty ? "Tu entreno aparece aquí" : "Tu entreno de hoy",
          sub: estado.isEmpty ? "Abre Matix una vez" : "Matix te propone uno")
      } else {
        contenido(estado)
      }
    }
    .tarjeta("ejercicio", .naranja)
  }

  func contenido(_ estado: String) -> some View {
    let chico: Bool = familia == .systemSmall
    let descanso: Bool = estado == "descanso"
    let racha: String = d.s("ent_racha")
    let sub: String = descanso ? "Recupera para mañana" : d.s("ent_sub")
    return VStack(alignment: .leading, spacing: 2) {
      HStack {
        Eti(
          t: estado == "hecho" ? "Hecho hoy" : (estado == "toca" ? "Hoy toca" : "Hoy"),
          icono: "dumbbell.fill", tinte: Paleta.naranja)
        Spacer(minLength: 0)
        if !chico && !racha.isEmpty { Sub(t: racha) }
      }
      Text(descanso ? "Descanso" : d.s("ent_titulo"))
        .font(.system(size: chico ? 24 : 28, weight: .bold)).foregroundStyle(Paleta.texto)
        .lineLimit(chico ? 2 : 1).minimumScaleFactor(0.7)
      Sub(t: chico && estado != "toca" && !racha.isEmpty ? racha : sub)
      Spacer(minLength: 0)
      HStack {
        if !chico { semana }
        if estado == "toca" { Pildora(t: "Entrenar", fondo: Paleta.naranja, ancha: chico) }
      }
    }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
  }

  var semana: some View {
    let dias: [Character] = Array(d.s("ent_semana"))
    let hoy: Int = (limaCal().component(.weekday, from: Date()) + 5) % 7
    let letras = ["L", "M", "M", "J", "V", "S", "D"]
    return HStack(spacing: 8) {
      ForEach(0..<7, id: \.self) { k in
        VStack(spacing: 3) {
          Text(letras[k]).font(.system(size: 11, weight: .medium)).foregroundStyle(Paleta.suave)
          if k < dias.count && dias[k] == "x" {
            Circle().fill(Paleta.naranja).frame(width: 14, height: 14).widgetAccentable()
          } else if k == hoy {
            Circle().strokeBorder(Paleta.naranja, lineWidth: 2).frame(width: 14, height: 14)
          } else {
            Circle().fill(Paleta.pista).frame(width: 14, height: 14)
          }
        }
      }
      Spacer(minLength: 0)
    }
  }
}

struct EntrenoWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "EntrenoWidget", provider: Proveedor()) { e in
      ConTamano { EntrenoVista(familia: $0, d: e.d) }
    }
    .configurationDisplayName("Entreno")
    .description("Lo que toca entrenar hoy, tu racha y tu semana.")
    .supportedFamilies([.systemSmall, .systemMedium])
  }
}

// MARK: - Pregúntale a Matix

struct PreguntaVista: View {
  let familia: WidgetFamily
  let d: DatosMatix

  var body: some View {
    let asistente: Bool = d.s("preg_asistente") == "1"
    let pose: String = d.esNoche() ? "duerme" : "feliz"
    let titulo: String = asistente ? "Pregúntale a Matix" : "Anota con Matix"
    let sub: String = asistente ? "o anota algo" : "Escribe o habla"
    Group {
      if familia == .systemSmall {
        VStack(alignment: .leading, spacing: 2) {
          MatixPose(pose: pose, tam: 46)
          Spacer(minLength: 0)
          Titulo(t: titulo, tam: 16, lineas: 2)
          Sub(t: sub)
        }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
      } else {
        HStack(spacing: 14) {
          MatixPose(pose: pose, tam: 72)
          VStack(alignment: .leading, spacing: 2) {
            Titulo(t: titulo, tam: 18, lineas: 2)
            Sub(t: sub)
          }
          Spacer(minLength: 0)
          Link(destination: enlace("asistente:voz")) { Microfono() }
        }.frame(maxHeight: .infinity)
      }
    }
    .tarjeta("asistente", .neutro)
  }
}

struct Microfono: View {
  @Environment(\.widgetRenderingMode) var modo

  var body: some View {
    let lleno: Bool = modo == .fullColor
    Image(systemName: "mic.fill").font(.system(size: 22, weight: .semibold))
      .foregroundStyle(lleno ? Paleta.sobreColor : Color.white)
      .frame(width: 56, height: 56)
      .background(lleno ? Paleta.morado : Color.white.opacity(0.25), in: Circle())
      .accessibilityLabel("Hablar con Matix")
  }
}

struct PreguntaWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "PreguntaWidget", provider: Proveedor()) { e in
      ConTamano { PreguntaVista(familia: $0, d: e.d) }
    }
    .configurationDisplayName("Pregúntale a Matix")
    .description("Abre Matix para escribir o hablar.")
    .supportedFamilies([.systemSmall, .systemMedium])
  }
}

/// Un WidgetBundle admite hasta 10 en su lista: estos van juntos aparte.
struct MasWidgets: WidgetBundle {
  var body: some Widget {
    MetaWidget()
    EntrenoWidget()
    PreguntaWidget()
  }
}

// MARK: - Datos inventados (galería del iPhone y pruebas)

/// Los mismos que `DatosDemo` de Android. Nada de aquí es de verdad.
func datosDemo() -> [String: String] {
  let min: Int64 = 60_000
  let ahora: Int64 = ahoraMs()
  let inicio: Int64 = ahora + 24 * min + 10_000
  let c = limaCal()
  let hoy = Date()
  let numero: Int = c.component(.day, from: hoy)
  let mes: Int = c.component(.month, from: hoy)
  let dia: Int = (c.component(.weekday, from: hoy) + 5) % 7
  let meses = [
    "Enero", "Febrero", "Marzo", "Abril", "Mayo", "Junio", "Julio", "Agosto", "Setiembre", "Octubre",
    "Noviembre", "Diciembre",
  ]
  func item(_ t: String, _ s: String, _ i: Int64, _ f: Int64, _ p: String) -> [String: Any] {
    ["t": t, "s": s, "h": horaLimaMs(i), "i": NSNumber(value: i), "f": NSNumber(value: f), "p": p]
  }
  func texto(_ o: Any) -> String {
    guard let data = try? JSONSerialization.data(withJSONObject: o) else { return "" }
    return String(data: data, encoding: .utf8) ?? ""
  }
  let sig: [[String: Any]] = [
    item("Taller de diseño", "Aula 302", inicio, inicio + 90 * min, "tarea:demo1"),
    item("Comprar pan", "Casa", inicio + 150 * min, 0, "tarea:demo2"),
    item("Llamar a Ana", "", inicio + 200 * min, 0, "tarea:demo3"),
  ]
  let primero: Date = c.date(byAdding: .day, value: 1 - numero, to: hoy) ?? hoy
  let atras: Int = (c.component(.weekday, from: primero) + 5) % 7
  let ini: Date = c.date(byAdding: .day, value: -atras, to: primero) ?? hoy
  var dias: [[String: Any]] = []
  for k in 0..<42 {
    switch k % 11 {
    case 2: dias.append(["e": 1])
    case 5, 8: dias.append(["n": 1])
    default: dias.append([:])
    }
  }
  let cal: [String: Any] = [
    "mes": "\(meses[mes - 1]) \(c.component(.year, from: hoy))", "mesn": mes, "ini": isoDe(ini), "d": dias,
    "u": [
      ["t": "Entregar el informe", "s": "Atrasada · Ayer", "k": "v", "p": "tarea:demo4"],
      ["t": "Comprar pan", "s": "Hoy 18:00", "k": "h", "p": "tarea:demo2"],
    ],
  ]
  var m: [String: String] = [
    "vacio": "0", "hoy_pose": "feliz", "manana_txt": "Mañana: 09:00 Reunión",
    "sig_json": texto(sig), "cal_json": texto(cal),
  ]
  m["fecha"] = "\(["lun", "mar", "mié", "jue", "vie", "sáb", "dom"][dia]) \(numero) \(meses[mes - 1].prefix(3).lowercased())"
  let partes: [[String: String]] = [
    [
      "hoy_count": "3",
      "hoy_0_titulo": "Taller de diseño", "hoy_0_sub": "Evento", "hoy_0_rel": "En 24 min",
      "hoy_0_hora": horaLimaMs(inicio), "hoy_0_color": "#21D07A", "hoy_0_payload": "evento:demo",
      "hoy_1_titulo": "Comprar pan", "hoy_1_sub": "Tarea",
      "hoy_1_hora": horaLimaMs(inicio + 150 * min), "hoy_1_payload": "tarea:demo2",
      "hoy_2_titulo": "Entregar el informe", "hoy_2_sub": "Atrasada", "hoy_2_hora": "Ayer",
      "hoy_2_payload": "tarea:demo4",
      "imp_count": "1", "imp_0_titulo": "Pagar el internet", "imp_0_detalle": "Vence hoy · S/ 60",
      "imp_0_id": "demo", "imp_0_accion": "Ya pagué", "imp_0_area": "plata",
    ],
    [
      "plata_hay": "1", "plata_neg": "0", "plata_eti": "Hoy puedes gastar", "plata_eti_corta": "Hoy puedes",
      "plata_monto": "S/ 48.50", "plata_monto_corto": "S/ 48", "plata_sub": "12 días al cobro",
      "plata_pago_hay": "1", "plata_pago_titulo": "Internet", "plata_pago_sub": "Vence mañana · S/ 60",
      "plata_pago_id": "demo", "plata_pago_accion": "Ya pagué",
    ],
    [
      "sueno_hay": "1", "sueno_hora_dormir": "23:10", "sueno_alarma": "06:40",
      "sueno_dormir_ms": "\(ahora + 60 * min)", "sueno_despertar_ms": "\(ahora + 510 * min)",
      "sueno_anoche": "Anoche 7 h 20 min",
    ],
    [
      "agua_ml": "1250", "agua_meta_ml": "2000", "agua_vaso_ml": "250",
      "kcal": "1240", "kcal_meta": "2200", "prot": "68", "prot_meta": "120",
    ],
    [
      "meta_hay": "1", "meta_id": "demo", "meta_titulo": "Leer 12 libros este año",
      "meta_detalle": "Van 5 de 8", "meta_progreso": "62", "meta_racha": "Racha 3 semanas",
      "meta_aviso_id": "demo", "preg_asistente": "1",
      "ent_estado": "toca", "ent_titulo": "Empuje", "ent_sub": "7:00 am · 45 min", "ent_racha": "Racha 6",
      "ent_semana": String(repeating: "x", count: dia) + String(repeating: ".", count: 7 - dia),
    ],
  ]
  for p in partes { m.merge(p) { _, b in b } }
  return m
}
