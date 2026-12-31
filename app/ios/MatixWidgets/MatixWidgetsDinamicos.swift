// Widgets dinámicos del iPhone: Hoy, Siguiente (cuenta regresiva, Hecho, Posponer
// y Siguiente), Calendario + urgentes (tocar un día lo muestra) y Deshacer
// después de un Hecho. Misma foto y misma cola que Android (docs/Widgets.md);
// aquí no se calcula nada de negocio, solo qué mostrar según la hora.
//
// APAGADO con el resto de la extensión (kWidgetsIos en Dart).

import AppIntents
import SwiftUI
import WidgetKit

let kVentanaDeshacer: Int64 = 6000

func ahoraMs() -> Int64 { Int64(Date().timeIntervalSince1970 * 1000) }

func guardarJSON(_ obj: Any, _ clave: String) {
  guard let d = UserDefaults(suiteName: kGrupoMatix),
    let data = try? JSONSerialization.data(withJSONObject: obj),
    let t = String(data: data, encoding: .utf8)
  else { return }
  d.set(t, forKey: clave)
}

/// "yyyy-MM-dd" de hoy en Lima.
func hoyIsoLima() -> String {
  let f = DateFormatter()
  f.timeZone = TimeZone(identifier: "America/Lima")
  f.dateFormat = "yyyy-MM-dd"
  return f.string(from: Date())
}

func horaLimaMs(_ ms: Int64) -> String {
  let f = DateFormatter()
  f.timeZone = TimeZone(identifier: "America/Lima")
  f.dateFormat = "HH:mm"
  return f.string(from: Date(timeIntervalSince1970: Double(ms) / 1000))
}

func colorHex(_ hex: String) -> Color {
  switch hex.uppercased() {
  case "#FF4D5E", "#D42A3C": return Paleta.rojo
  case "#21D07A", "#0B7A43": return Paleta.verde
  case "#E0A33A", "#9A5B00": return Paleta.ambar
  default: return Paleta.azul
  }
}

// MARK: - Intents

/// Hecho de una tarea: a la cola, y deja "Deshacer" unos segundos.
struct HechoIntent: AppIntent {
  static let title: LocalizedStringResource = "Marcar hecho"
  static let openAppWhenRun: Bool = false

  @Parameter(title: "Tarea") var tarea: String
  @Parameter(title: "Nombre") var nombre: String

  init() {}

  init(tarea: String, nombre: String) {
    self.tarea = tarea
    self.nombre = nombre
  }

  func perform() async throws -> some IntentResult {
    encolarAccion("completar", tarea)
    let x: [String: Any] = ["a": tarea, "n": nombre, "en": NSNumber(value: ahoraMs())]
    guardarJSON(x, "deshacer")
    return .result()
  }
}

/// Deshacer: saca el Hecho de la cola si no subió y encola el contrario.
struct DeshacerIntent: AppIntent {
  static let title: LocalizedStringResource = "Deshacer"
  static let openAppWhenRun: Bool = false

  @Parameter(title: "Tarea") var tarea: String

  init() {}

  init(tarea: String) {
    self.tarea = tarea
  }

  func perform() async throws -> some IntentResult {
    var quedan: [[String: Any]] = []
    for x in DatosMatix().cola {
      let esEse: Bool = (x["t"] as? String) == "completar" && (x["a"] as? String) == tarea
      if !esEse { quedan.append(x) }
    }
    guardarJSON(quedan, "cola")
    encolarAccion("descompletar", tarea)
    UserDefaults(suiteName: kGrupoMatix)?.set("", forKey: "deshacer")
    return .result()
  }
}

/// Toques que solo cambian lo que se ve: "Siguiente" y un día del calendario.
struct LocalMatixIntent: AppIntent {
  static let title: LocalizedStringResource = "Cambiar vista"
  static let openAppWhenRun: Bool = false

  @Parameter(title: "Tipo") var tipo: String
  @Parameter(title: "Dato") var arg: String

  init() {}

  init(tipo: String, arg: String) {
    self.tipo = tipo
    self.arg = arg
  }

  func perform() async throws -> some IntentResult {
    let d = UserDefaults(suiteName: kGrupoMatix)
    if tipo == "saltar" {
      var l: [String] = Array(DatosMatix().saltados())
      l.append(arg)
      let x: [String: Any] = ["d": hoyIsoLima(), "l": l]
      guardarJSON(x, "sig_saltados")
    } else if tipo == "cal_dia" {
      let sel: String = d?.string(forKey: "cal_sel") ?? ""
      d?.set(sel == arg ? "" : arg, forKey: "cal_sel")
    }
    return .result()
  }
}

extension DatosMatix {
  /// El Hecho recién marcado, si todavía se puede deshacer.
  func deshacerActivo() -> (tarea: String, nombre: String, hasta: Int64)? {
    guard let o = json("deshacer") as? [String: Any] else { return nil }
    let en: Int64 = (o["en"] as? NSNumber)?.int64Value ?? 0
    let tarea: String = o["a"] as? String ?? ""
    let ahora = ahoraMs()
    if en <= 0 || tarea.isEmpty || ahora - en >= kVentanaDeshacer || ahora < en { return nil }
    return (tarea, o["n"] as? String ?? "", en + kVentanaDeshacer)
  }

  /// Lo que se pasó con "Siguiente" hoy.
  func saltados() -> Set<String> {
    guard let o = json("sig_saltados") as? [String: Any],
      (o["d"] as? String) == hoyIsoLima(),
      let l = o["l"] as? [String]
    else { return [] }
    return Set(l)
  }

  /// Tarea marcada o pospuesta que sigue en la cola.
  func tocada(_ tarea: String) -> Bool {
    pendiente("completar", tarea) || pendiente("posponer", tarea)
  }
}

struct FranjaDeshacer: View {
  let d: DatosMatix

  var body: some View {
    if let x = d.deshacerActivo() {
      HStack(spacing: 6) {
        Sub(t: x.nombre.isEmpty ? "Listo, marcada." : "Hecho: \(x.nombre)")
        Spacer(minLength: 0)
        Button(intent: DeshacerIntent(tarea: x.tarea)) {
          Pildora(t: "Deshacer", alto: 28)
        }.buttonStyle(.plain)
      }
      .padding(.leading, 10)
      .background(Paleta.panel, in: Capsule())
    }
  }
}

// MARK: - Línea de tiempo con las horas de la lista

/// Además del repintado cada 30 min, una entrada cuando empieza o termina
/// algo de Siguiente y cuando se cierra la ventana de Deshacer.
struct ProveedorDinamico: TimelineProvider {
  func placeholder(in context: Context) -> Entrada { Entrada(date: Date(), demo: true) }

  func getSnapshot(in context: Context, completion: @escaping (Entrada) -> Void) {
    completion(Entrada(date: Date(), demo: context.isPreview))
  }

  func getTimeline(in context: Context, completion: @escaping (Timeline<Entrada>) -> Void) {
    let ahora = Date()
    let ahoraM = ahoraMs()
    let limite: Int64 = ahoraM + 12 * 3_600_000
    var marcas: [Int64] = []
    for k in 0..<24 { marcas.append(ahoraM + Int64(k) * 1_800_000) }
    for x in itemsCrudos(DatosMatix()) {
      if x.inicio > ahoraM && x.inicio < limite { marcas.append(x.inicio) }
      if x.fin > ahoraM && x.fin < limite { marcas.append(x.fin) }
    }
    if let x = DatosMatix().deshacerActivo() { marcas.append(x.hasta + 500) }
    let unicas: [Int64] = Array(Set(marcas)).sorted()
    let entradas: [Entrada] = unicas.map { Entrada(date: Date(timeIntervalSince1970: Double($0) / 1000)) }
    completion(Timeline(entries: entradas, policy: .after(ahora.addingTimeInterval(7200))))
  }
}

// MARK: - Siguiente

struct ItemSig {
  let titulo: String
  let sub: String
  let hora: String
  let color: String
  let payload: String
  let inicio: Int64
  let fin: Int64

  var tarea: String { payload.hasPrefix("tarea:") ? String(payload.dropFirst(6)) : "" }
}

func itemsCrudos(_ d: DatosMatix) -> [ItemSig] {
  guard let a = d.json("sig_json") as? [[String: Any]] else { return [] }
  var out: [ItemSig] = []
  for o in a {
    let p: String = o["p"] as? String ?? "hoy"
    out.append(
      ItemSig(
        titulo: o["t"] as? String ?? "",
        sub: o["s"] as? String ?? "",
        hora: o["h"] as? String ?? "",
        color: o["c"] as? String ?? "",
        payload: p.isEmpty ? "hoy" : p,
        inicio: (o["i"] as? NSNumber)?.int64Value ?? 0,
        fin: (o["f"] as? NSNumber)?.int64Value ?? 0))
  }
  return out
}

/// Lo que queda por mostrar: sin lo marcado en cola, lo pasado con
/// "Siguiente" ni lo que ya terminó. Igual que ProximoWidgetProvider.kt.
func itemsSiguiente(_ d: DatosMatix, ahora: Int64) -> [ItemSig] {
  let saltados = d.saltados()
  let mediaHora: Int64 = 30 * 60_000
  var out: [ItemSig] = []
  for x in itemsCrudos(d) {
    let t = x.tarea
    if !t.isEmpty && d.tocada(t) { continue }
    if saltados.contains(x.payload) { continue }
    if x.fin > 0 && x.fin <= ahora { continue }
    let eventoViejo: Bool = x.fin == 0 && x.inicio > 0 && t.isEmpty && ahora - x.inicio > mediaHora
    if eventoViejo { continue }
    out.append(x)
  }
  return out
}

struct SiguienteVista: View {
  let familia: WidgetFamily
  let fecha: Date
  let d: DatosMatix

  var body: some View {
    let ahora: Int64 = Int64(fecha.timeIntervalSince1970 * 1000)
    let lista: [ItemSig] = itemsSiguiente(d, ahora: ahora)
    let vacio: Bool = d.s("vacio") != "0"
    Group {
      if vacio || lista.isEmpty {
        Vacio(
          familia: familia,
          pose: vacio ? "visor-vacio" : (d.esNoche() ? "duerme" : "celebra"),
          titulo: vacio ? "Tu día aparece aquí" : "Nada más por hoy",
          sub: vacio ? "Abre Matix una vez" : d.s("manana_txt"),
          boton: vacio ? nil : ("Anotar", "anotar:tarea", Paleta.azul))
      } else if familia == .systemSmall {
        chico(lista[0], ahora)
      } else {
        mediano(lista[0], lista.count, ahora)
      }
    }
    .tarjeta(vacio ? "hoy" : (lista.first?.payload ?? "hoy"), .azul)
  }

  /// Rótulo, hasta cuándo cuenta (0 = no cuenta) y hora fija si falta mucho.
  func cuando(_ x: ItemSig, _ ahora: Int64) -> (eti: String, cuenta: Int64, hora: String) {
    let tresHoras: Int64 = 3 * 3_600_000
    if x.inicio > ahora {
      return x.inicio - ahora <= tresHoras
        ? ("Empieza en", x.inicio, "") : ("Empieza a las", 0, horaLimaMs(x.inicio))
    }
    if x.inicio > 0 && x.fin > ahora {
      return x.fin - ahora <= tresHoras
        ? ("Ahora, termina en", x.fin, "") : ("Ahora, hasta las", 0, horaLimaMs(x.fin))
    }
    if x.inicio > 0 {
      return (x.tarea.isEmpty ? "Ahora" : "Desde las \(horaLimaMs(x.inicio))", 0, "")
    }
    return ("Cuando puedas", 0, "")
  }

  /// Cuenta regresiva nativa: la mueve el sistema.
  @ViewBuilder
  func dato(_ c: (eti: String, cuenta: Int64, hora: String), _ tam: CGFloat) -> some View {
    if c.cuenta > 0 {
      let hasta = Date(timeIntervalSince1970: Double(c.cuenta) / 1000)
      Text(timerInterval: fecha...max(hasta, fecha), countsDown: true)
        .font(.system(size: tam, weight: .bold, design: .rounded)).monospacedDigit()
        .foregroundStyle(Paleta.azul).lineLimit(1).minimumScaleFactor(0.5).widgetAccentable()
    } else if !c.hora.isEmpty {
      Hero(t: c.hora, tam: tam, color: Paleta.azul)
    }
  }

  func sub(_ x: ItemSig, _ hora: String) -> String {
    [x.hora == hora ? "" : x.hora, x.sub].filter { !$0.isEmpty }.joined(separator: " · ")
  }

  func chico(_ x: ItemSig, _ ahora: Int64) -> some View {
    let c = cuando(x, ahora)
    let grande: Bool = c.cuenta == 0 && c.hora.isEmpty
    return VStack(alignment: .leading, spacing: 2) {
      HStack(alignment: .top) {
        Eti(t: c.eti)
        Spacer(minLength: 0)
        if !x.tarea.isEmpty { BotonHecho(tarea: x.tarea, nombre: x.titulo, urgente: false) }
      }
      dato(c, 32)
      Spacer(minLength: 0)
      Titulo(t: x.titulo, tam: grande ? 20 : 16, lineas: grande ? 3 : 2)
      if !sub(x, c.hora).isEmpty { Sub(t: sub(x, c.hora)) }
    }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
  }

  func mediano(_ x: ItemSig, _ total: Int, _ ahora: Int64) -> some View {
    let c = cuando(x, ahora)
    let hayDato: Bool = c.cuenta > 0 || !c.hora.isEmpty
    return VStack(alignment: .leading, spacing: 4) {
      HStack {
        Eti(t: c.eti)
        Spacer(minLength: 0)
        if total > 1 { Sub(t: "1 de \(total)") }
      }
      HStack(spacing: 14) {
        if hayDato { dato(c, 38).frame(width: 116, alignment: .leading) }
        VStack(alignment: .leading, spacing: 1) {
          Titulo(t: x.titulo, tam: hayDato ? 17 : 21, lineas: hayDato ? 2 : 1)
          if !sub(x, c.hora).isEmpty { Sub(t: sub(x, c.hora)) }
        }
        Spacer(minLength: 0)
      }
      Spacer(minLength: 0)
      if d.deshacerActivo() != nil {
        FranjaDeshacer(d: d)
      } else {
        botones(x, hayOtro: total > 1)
      }
    }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
  }

  func botones(_ x: ItemSig, hayOtro: Bool) -> some View {
    HStack(spacing: 6) {
      if !x.tarea.isEmpty {
        Button(intent: HechoIntent(tarea: x.tarea, nombre: x.titulo)) {
          Pildora(t: "Hecho", fondo: Paleta.azul, ancha: true)
        }.buttonStyle(.plain)
        BotonAccion(t: "Posponer", tipo: "posponer", arg: x.tarea, ancha: true)
      }
      if hayOtro {
        Button(intent: LocalMatixIntent(tipo: "saltar", arg: x.payload)) {
          Pildora(t: "Siguiente", ancha: true)
        }.buttonStyle(.plain)
      }
    }
  }
}

struct SiguienteWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "SiguienteWidget", provider: ProveedorDinamico()) { e in
      ConTamano { SiguienteVista(familia: $0, fecha: e.date, d: e.d) }
    }
    .configurationDisplayName("Siguiente")
    .description("Lo que toca ahora, con cuenta regresiva, Hecho, Posponer y Siguiente.")
    .supportedFamilies([.systemSmall, .systemMedium])
  }
}

// MARK: - Filas (Hoy y Calendario)

struct BotonHecho: View {
  let tarea: String
  let nombre: String
  let urgente: Bool

  var body: some View {
    Button(intent: HechoIntent(tarea: tarea, nombre: nombre)) {
      Circle().strokeBorder(urgente ? Paleta.rojo : Paleta.suave.opacity(0.7), lineWidth: 2)
        .frame(width: 22, height: 22)
    }
    .buttonStyle(.plain)
    .accessibilityLabel("Hecho, \(nombre)")
  }
}

/// Lo que se ve de una tarea o un evento en una lista.
struct FilaVista: View {
  let titulo: String
  let sub: String
  let hora: String
  let payload: String
  let color: String
  let urgente: Bool

  var body: some View {
    HStack(spacing: 10) {
      if payload.hasPrefix("tarea:") {
        BotonHecho(tarea: String(payload.dropFirst(6)), nombre: titulo, urgente: urgente)
      } else {
        Capsule().fill(colorHex(color)).frame(width: 4, height: 26).frame(width: 22)
      }
      Link(destination: enlace(payload)) {
        HStack(spacing: 6) {
          VStack(alignment: .leading, spacing: 0) {
            Text(titulo).font(.system(size: 14, weight: .semibold)).foregroundStyle(Paleta.texto).lineLimit(1)
            if !sub.isEmpty {
              Text(sub).font(.system(size: 12)).foregroundStyle(urgente ? Paleta.rojo : Paleta.suave).lineLimit(1)
            }
          }
          Spacer(minLength: 0)
          if !hora.isEmpty { Sub(t: hora) }
        }
      }
    }.frame(height: 34)
  }
}

// MARK: - Hoy

struct HoyVista: View {
  let familia: WidgetFamily
  let d: DatosMatix

  var body: some View {
    let sinDatos: Bool = d.s("vacio") != "0"
    let filas: [Int] = (0..<max(d.i("hoy_count"), 0)).filter { i in
      let pl = d.s("hoy_\(i)_payload")
      return !(pl.hasPrefix("tarea:") && d.pendiente("completar", String(pl.dropFirst(6))))
    }
    let imps: [Int] = (0..<min(max(d.i("imp_count"), 0), 2)).filter { !d.pendiente("aviso", d.s("imp_\($0)_id")) }
    let nada: Bool = filas.isEmpty && imps.isEmpty
    let pose: String = d.poseHoy(todoHecho: nada)
    Group {
      if sinDatos || (nada && d.deshacerActivo() == nil) {
        Vacio(
          familia: familia, pose: pose,
          titulo: sinDatos ? "Tu día aparece aquí" : "Todo hecho por hoy",
          sub: sinDatos ? "Abre Matix una vez" : d.s("manana_txt"),
          boton: sinDatos ? nil : ("Anotar", "anotar:tarea", Paleta.azul))
      } else {
        lista(filas, imps, pose)
      }
    }
    .tarjeta("hoy", .azul)
  }

  func lista(_ filas: [Int], _ imps: [Int], _ pose: String) -> some View {
    // Lo importante solo en el grande: en el mediano manda la lista del día.
    let grande: Bool = familia == .systemLarge
    let arriba: [Int] = grande || filas.isEmpty ? imps : []
    return ViewThatFits(in: .vertical) {
      ForEach([7, 6, 5, 4, 3, 2, 1], id: \.self) { k in
        cuerpo(Array(filas.prefix(k)), arriba, filas.count + imps.count, pose)
      }
    }
  }

  func cuerpo(_ filas: [Int], _ imps: [Int], _ total: Int, _ pose: String) -> some View {
    let mas: Int = total - filas.count - imps.count + d.i("hoy_overflow_n")
    return VStack(alignment: .leading, spacing: 6) {
      HStack(spacing: 8) {
        MatixPose(pose: pose, tam: 26)
        Titulo(t: "Hoy", tam: 18)
        Spacer(minLength: 0)
        Sub(t: [d.s("fecha"), mas > 0 ? "+\(mas) más" : ""].filter { !$0.isEmpty }.joined(separator: " · "))
      }
      ForEach(imps, id: \.self) { importante($0) }
      ForEach(filas, id: \.self) { i in
        FilaVista(
          titulo: d.s("hoy_\(i)_titulo"),
          sub: d.s("hoy_\(i)_rel").isEmpty ? d.s("hoy_\(i)_sub") : d.s("hoy_\(i)_rel"),
          hora: d.s("hoy_\(i)_hora"), payload: d.s("hoy_\(i)_payload"), color: d.s("hoy_\(i)_color"),
          urgente: d.s("hoy_\(i)_sub") == "Atrasada")
      }
      Spacer(minLength: 0)
      FranjaDeshacer(d: d)
    }.frame(maxWidth: .infinity, alignment: .leading)
  }

  func importante(_ i: Int) -> some View {
    HStack(spacing: 8) {
      Link(destination: enlace(d.s("imp_\(i)_ruta").isEmpty ? "hoy" : d.s("imp_\(i)_ruta"))) {
        VStack(alignment: .leading, spacing: 0) {
          Text(d.s("imp_\(i)_titulo")).font(.system(size: 14, weight: .semibold))
            .foregroundStyle(Paleta.texto).lineLimit(1)
          Text(d.s("imp_\(i)_detalle")).font(.system(size: 12)).foregroundStyle(Paleta.suave).lineLimit(1)
        }
      }
      Spacer(minLength: 0)
      let accion: String = d.s("imp_\(i)_accion")
      if !accion.isEmpty {
        BotonAccion(t: accion, tipo: "aviso", arg: d.s("imp_\(i)_id"), fondo: colorArea(d.s("imp_\(i)_area")))
      }
    }
    .padding(.leading, 12).padding(.trailing, 8).padding(.vertical, 8)
    .background(Paleta.panel, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
  }

  func colorArea(_ a: String) -> Color {
    switch a {
    case "plata": return Paleta.verde
    case "comida": return Paleta.teal
    case "sueno", "metas": return Paleta.morado
    case "entreno": return Paleta.naranja
    case "tareas": return Paleta.rojo
    default: return Paleta.azul
    }
  }
}

struct HoyWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "HoyWidget", provider: ProveedorDinamico()) { e in
      ConTamano { HoyVista(familia: $0, d: e.d) }
    }
    .configurationDisplayName("Hoy")
    .description("Tu día de un vistazo, con Hecho de un toque.")
    .supportedFamilies([.systemMedium, .systemLarge])
  }
}

// MARK: - Calendario + urgentes

struct DiaCal {
  let iso: String
  let numero: Int
  let delMes: Bool
  let esHoy: Bool
  let elegido: Bool
  let punto: Color?
}

struct FilaCal {
  let titulo: String
  let sub: String
  let payload: String
  var hora = ""
  let color: String
  let urgente: Bool

  var tarea: String { payload.hasPrefix("tarea:") ? String(payload.dropFirst(6)) : "" }
}

struct DatosCal {
  let mes: String
  let semanas: [[DiaCal]]
  let elegido: String
  let titulo: String
  let filas: [FilaCal]
  let mas: Int
}

func limaCal() -> Calendar {
  var c = Calendar(identifier: .gregorian)
  c.timeZone = TimeZone(identifier: "America/Lima")!
  return c
}

func fechaIso(_ s: String) -> Date? {
  let f = DateFormatter()
  f.timeZone = TimeZone(identifier: "America/Lima")
  f.dateFormat = "yyyy-MM-dd"
  return f.date(from: s)
}

func isoDe(_ d: Date) -> String {
  let f = DateFormatter()
  f.timeZone = TimeZone(identifier: "America/Lima")
  f.dateFormat = "yyyy-MM-dd"
  return f.string(from: d)
}

/// "viernes" y "12" de una fecha, en Lima.
func diaYNumero(_ d: Date) -> (dia: String, numero: Int) {
  let dias = ["domingo", "lunes", "martes", "miércoles", "jueves", "viernes", "sábado"]
  let c = limaCal()
  return (dias[c.component(.weekday, from: d) - 1], c.component(.day, from: d))
}

/// Arma lo que pinta el calendario (igual que CalendarioWidgetProvider.kt).
func datosCalendario(_ d: DatosMatix) -> DatosCal? {
  guard let cal = d.json("cal_json") as? [String: Any],
    let iniS = cal["ini"] as? String,
    let ini = fechaIso(iniS)
  else { return nil }
  let dias: [[String: Any]] = cal["d"] as? [[String: Any]] ?? []
  let mesN: Int = (cal["mesn"] as? NSNumber)?.intValue ?? 0
  let hoy: String = hoyIsoLima()
  let c = limaCal()
  var isos: [String] = []
  for i in 0..<42 {
    let f: Date = c.date(byAdding: .day, value: i, to: ini) ?? ini
    isos.append(isoDe(f))
  }
  var sel: String = d.s("cal_sel")
  if sel == hoy || !isos.contains(sel) { sel = "" }
  var semanas: [[DiaCal]] = []
  for w in 0..<6 {
    var fila: [DiaCal] = []
    for k in 0..<7 {
      let i: Int = w * 7 + k
      let f: Date = c.date(byAdding: .day, value: i, to: ini) ?? ini
      let o: [String: Any] = i < dias.count ? dias[i] : [:]
      let v: Int = (o["v"] as? NSNumber)?.intValue ?? 0
      let n: Int = (o["n"] as? NSNumber)?.intValue ?? 0
      let e: Int = (o["e"] as? NSNumber)?.intValue ?? 0
      var punto: Color? = nil
      if v > 0 { punto = Paleta.rojo } else if n > 0 { punto = Paleta.azul } else if e > 0 { punto = Paleta.verde }
      fila.append(
        DiaCal(
          iso: isos[i], numero: c.component(.day, from: f),
          delMes: c.component(.month, from: f) == mesN,
          esHoy: isos[i] == hoy, elegido: isos[i] == sel, punto: punto))
    }
    // Solo las semanas que tocan el mes (4 a 6).
    if fila.contains(where: { $0.delMes }) { semanas.append(fila) }
  }
  var filas: [FilaCal] = []
  var mas = 0
  var titulo = ""
  if sel.isEmpty {
    for o in cal["u"] as? [[String: Any]] ?? [] {
      filas.append(
        FilaCal(
          titulo: o["t"] as? String ?? "", sub: o["s"] as? String ?? "",
          payload: o["p"] as? String ?? "hoy", color: "",
          urgente: (o["k"] as? String) == "v"))
    }
    mas = (cal["um"] as? NSNumber)?.intValue ?? 0
  } else {
    let idx: Int = isos.firstIndex(of: sel) ?? 0
    let o: [String: Any] = idx < dias.count ? dias[idx] : [:]
    for x in o["it"] as? [[String: Any]] ?? [] {
      filas.append(
        FilaCal(
          titulo: x["t"] as? String ?? "", sub: "",
          payload: x["p"] as? String ?? "hoy", hora: x["h"] as? String ?? "", color: x["c"] as? String ?? "",
          urgente: false))
    }
    mas = (o["mas"] as? NSNumber)?.intValue ?? 0
    let x = diaYNumero(fechaIso(sel) ?? Date())
    titulo = "\(x.dia) \(x.numero)"
  }
  let visibles: [FilaCal] = filas.filter { f in f.tarea.isEmpty || !d.tocada(f.tarea) }
  return DatosCal(
    mes: cal["mes"] as? String ?? "Calendario", semanas: semanas,
    elegido: sel, titulo: titulo, filas: visibles, mas: mas)
}

struct CeldaDia: View {
  @Environment(\.widgetRenderingMode) var modo
  let dia: DiaCal
  let compacta: Bool

  var body: some View {
    let lleno: Bool = modo == .fullColor
    Button(intent: LocalMatixIntent(tipo: "cal_dia", arg: dia.iso)) {
      VStack(spacing: compacta ? 0 : 1) {
        Text("\(dia.numero)")
          .font(.system(size: compacta ? 11 : 13, weight: dia.esHoy ? .bold : .medium)).monospacedDigit()
          .foregroundStyle(
            dia.esHoy && lleno
              ? Paleta.sobreColor : (dia.delMes ? Paleta.texto : Paleta.suave.opacity(0.6)))
        Circle().fill(dia.esHoy ? Color.clear : (dia.punto ?? Color.clear))
          .frame(width: compacta ? 3 : 4, height: compacta ? 3 : 4)
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .background(
        dia.esHoy ? (lleno ? Paleta.azul : Color.white.opacity(0.25)) : (dia.elegido ? Paleta.pista : Color.clear),
        in: RoundedRectangle(cornerRadius: compacta ? 6 : 9, style: .continuous))
    }.buttonStyle(.plain)
  }
}

struct CalendarioVista: View {
  let familia: WidgetFamily
  let d: DatosMatix

  var body: some View {
    Group {
      if let c = datosCalendario(d) {
        if familia == .systemLarge { grande(c) } else { mediano(c) }
      } else {
        Vacio(familia: familia, pose: "visor-vacio", titulo: "Tu mes aparece aquí", sub: "Abre Matix una vez")
      }
    }
    .tarjeta("calendario", .azul)
  }

  /// La fecha y lo urgente a la izquierda; el mes entero a la derecha.
  func mediano(_ c: DatosCal) -> some View {
    HStack(spacing: 14) {
      VStack(alignment: .leading, spacing: 4) {
        cabeza(c, 32)
        listaAjustada(c)
      }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
      mes(c, compacta: true).frame(width: 146)
    }
  }

  func grande(_ c: DatosCal) -> some View {
    VStack(alignment: .leading, spacing: 6) {
      cabeza(c, 40)
      mes(c, compacta: false).frame(height: CGFloat(c.semanas.count) * 28 + 16)
      listaAjustada(c)
      FranjaDeshacer(d: d)
    }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
  }

  func cabeza(_ c: DatosCal, _ tam: CGFloat) -> some View {
    let hoy = diaYNumero(Date())
    return HStack(spacing: 8) {
      Hero(t: "\(hoy.numero)", tam: tam, color: Paleta.azul)
      VStack(alignment: .leading, spacing: 0) {
        Text(hoy.dia).font(.system(size: 14, weight: .bold)).foregroundStyle(Paleta.texto).lineLimit(1)
        Text(c.mes).font(.system(size: 12)).foregroundStyle(Paleta.suave).lineLimit(1)
      }.layoutPriority(1)
      Spacer(minLength: 0)
    }
  }

  func mes(_ c: DatosCal, compacta: Bool) -> some View {
    VStack(spacing: 1) {
      // Con 6 semanas en el mediano no entran las iniciales.
      if !compacta || c.semanas.count < 6 {
        HStack(spacing: 2) {
          ForEach(Array(["L", "M", "M", "J", "V", "S", "D"].enumerated()), id: \.offset) { x in
            Text(x.element).font(.system(size: compacta ? 10 : 11, weight: .semibold))
              .foregroundStyle(Paleta.suave).frame(maxWidth: .infinity)
          }
        }
      }
      ForEach(0..<c.semanas.count, id: \.self) { w in
        HStack(spacing: 2) {
          ForEach(0..<7, id: \.self) { k in CeldaDia(dia: c.semanas[w][k], compacta: compacta) }
        }
      }
    }
  }

  /// Tantas filas como entren enteras.
  func listaAjustada(_ c: DatosCal) -> some View {
    ViewThatFits(in: .vertical) {
      ForEach([5, 4, 3, 2, 1, 0], id: \.self) { k in lista(c, k) }
    }
  }

  @ViewBuilder
  func lista(_ c: DatosCal, _ k: Int) -> some View {
    let fuera: Int = max(c.filas.count - k, 0) + c.mas
    VStack(alignment: .leading, spacing: 4) {
      if !c.elegido.isEmpty {
        HStack {
          Text(c.titulo).font(.system(size: 13, weight: .bold)).foregroundStyle(Paleta.texto).lineLimit(1)
          Spacer(minLength: 0)
          Button(intent: LocalMatixIntent(tipo: "cal_dia", arg: c.elegido)) {
            Text(familia == .systemLarge ? "Volver a hoy" : "Hoy").font(.system(size: 13, weight: .semibold))
              .foregroundStyle(Paleta.azul)
          }.buttonStyle(.plain)
        }
      }
      if c.filas.isEmpty {
        Sub(t: c.elegido.isEmpty ? "Nada urgente. Vas al día." : "Nada ese día.")
      }
      ForEach(0..<min(c.filas.count, k), id: \.self) { i in
        let f = c.filas[i]
        FilaVista(
          titulo: f.titulo, sub: f.sub, hora: f.hora, payload: f.payload, color: f.color, urgente: f.urgente)
      }
      if fuera > 0 && familia == .systemLarge { Sub(t: "+\(fuera) más") }
    }.frame(maxWidth: .infinity, alignment: .leading)
  }
}

struct CalendarioWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "CalendarioWidget", provider: ProveedorDinamico()) { e in
      ConTamano { CalendarioVista(familia: $0, d: e.d) }
    }
    .configurationDisplayName("Calendario")
    .description("Tu mes con puntos por día y lo urgente con Hecho. Toca un día para verlo.")
    .supportedFamilies([.systemMedium, .systemLarge])
  }
}
