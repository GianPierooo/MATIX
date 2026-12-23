// Widgets dinámicos del iPhone: Siguiente (cuenta regresiva, Hecho, Posponer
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

func leerJSON(_ clave: String) -> Any? {
  guard let t = UserDefaults(suiteName: kGrupoMatix)?.string(forKey: clave),
    let data = t.data(using: .utf8)
  else { return nil }
  return try? JSONSerialization.jsonObject(with: data)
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
    guard let o = leerJSON("deshacer") as? [String: Any] else { return nil }
    let en: Int64 = (o["en"] as? NSNumber)?.int64Value ?? 0
    let tarea: String = o["a"] as? String ?? ""
    let ahora = ahoraMs()
    if en <= 0 || tarea.isEmpty || ahora - en >= kVentanaDeshacer || ahora < en { return nil }
    return (tarea, o["n"] as? String ?? "", en + kVentanaDeshacer)
  }

  /// Lo que se pasó con "Siguiente" hoy.
  func saltados() -> Set<String> {
    guard let o = leerJSON("sig_saltados") as? [String: Any],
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
          Pildora(t: "Deshacer", color: Paleta.azul, suave: true)
        }.buttonStyle(.plain)
      }
      .padding(.leading, 8)
      .background(Paleta.fondoHi, in: RoundedRectangle(cornerRadius: 12))
    }
  }
}

// MARK: - Línea de tiempo con las horas de la lista

/// Además del repintado cada 30 min, una entrada cuando empieza o termina
/// algo de Siguiente y cuando se cierra la ventana de Deshacer.
struct ProveedorDinamico: TimelineProvider {
  func placeholder(in context: Context) -> Entrada { Entrada(date: Date()) }

  func getSnapshot(in context: Context, completion: @escaping (Entrada) -> Void) {
    completion(Entrada(date: Date()))
  }

  func getTimeline(in context: Context, completion: @escaping (Timeline<Entrada>) -> Void) {
    let ahora = Date()
    let ahoraM = ahoraMs()
    let limite: Int64 = ahoraM + 12 * 3_600_000
    var marcas: [Int64] = []
    for k in 0..<24 { marcas.append(ahoraM + Int64(k) * 1_800_000) }
    for x in itemsCrudos() {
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

func itemsCrudos() -> [ItemSig] {
  guard let a = leerJSON("sig_json") as? [[String: Any]] else { return [] }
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
  for x in itemsCrudos() {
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
  @Environment(\.widgetFamily) var familia
  let fecha: Date
  let d = DatosMatix()

  var body: some View {
    let ahora: Int64 = Int64(fecha.timeIntervalSince1970 * 1000)
    let lista: [ItemSig] = itemsSiguiente(d, ahora: ahora)
    let vacio: Bool = d.s("vacio") != "0"
    VStack(alignment: .leading, spacing: 6) {
      if vacio || lista.isEmpty {
        vacia(vacio: vacio)
      } else {
        fila(lista[0], total: lista.count, ahora: ahora)
        Spacer(minLength: 0)
        FranjaDeshacer(d: d)
        if familia != .systemSmall && d.deshacerActivo() == nil {
          botones(lista[0], hayOtro: lista.count > 1)
        }
      }
    }
    .widgetURL(enlace(lista.first?.payload ?? "hoy"))
    .containerBackground(for: .widget) { Paleta.fondo }
  }

  @ViewBuilder
  func vacia(vacio: Bool) -> some View {
    let pose: String = vacio ? "visor-vacio" : (d.esNoche() ? "duerme" : "celebra")
    HStack(spacing: 8) {
      MatixPose(pose: pose, tam: 34)
      VStack(alignment: .leading, spacing: 2) {
        Text(vacio ? "Abre Matix para ver tu día" : "Nada más por hoy.")
          .font(.system(size: 14, weight: .medium)).foregroundStyle(Paleta.texto).lineLimit(2)
        if !d.s("manana_txt").isEmpty { Sub(t: d.s("manana_txt")) }
      }
    }
    Spacer(minLength: 0)
    if !vacio && familia != .systemSmall {
      Link(destination: enlace("anotar:tarea")) { Pildora(t: "Anotar", color: Paleta.azul) }
    }
  }

  @ViewBuilder
  func fila(_ x: ItemSig, total: Int, ahora: Int64) -> some View {
    HStack(spacing: 4) {
      cuando(x, ahora: ahora)
      Spacer(minLength: 0)
      if total > 1 { Sub(t: "1 de \(total)") }
    }
    HStack(spacing: 8) {
      RoundedRectangle(cornerRadius: 2).fill(colorHex(x.color)).frame(width: 3, height: 34)
      VStack(alignment: .leading, spacing: 0) {
        Text(x.titulo).font(.system(size: 16, weight: .bold)).foregroundStyle(Paleta.texto).lineLimit(2)
        Sub(t: [x.hora, x.sub].filter { !$0.isEmpty }.joined(separator: " · "))
      }
    }
  }

  /// Cuenta regresiva nativa (`Text(_, style: .timer)`) cuando falta poco.
  @ViewBuilder
  func cuando(_ x: ItemSig, ahora: Int64) -> some View {
    let tresHoras: Int64 = 3 * 3_600_000
    if x.inicio > ahora {
      if x.inicio - ahora <= tresHoras {
        HStack(spacing: 4) {
          Eti(t: "Empieza en")
          Text(Date(timeIntervalSince1970: Double(x.inicio) / 1000), style: .timer)
            .font(.system(size: 11, weight: .bold)).foregroundStyle(Paleta.azul).monospacedDigit()
        }
      } else {
        Eti(t: "A las \(horaLimaMs(x.inicio))")
      }
    } else if x.inicio > 0 && x.fin > ahora {
      HStack(spacing: 4) {
        Eti(t: "Ahora · termina en")
        Text(Date(timeIntervalSince1970: Double(x.fin) / 1000), style: .timer)
          .font(.system(size: 11, weight: .bold)).foregroundStyle(Paleta.verde).monospacedDigit()
      }
    } else if x.inicio > 0 {
      Eti(t: x.tarea.isEmpty ? "Ahora" : "Desde las \(horaLimaMs(x.inicio))")
    } else {
      Eti(t: "Cuando puedas")
    }
  }

  @ViewBuilder
  func botones(_ x: ItemSig, hayOtro: Bool) -> some View {
    HStack(spacing: 6) {
      if !x.tarea.isEmpty {
        Button(intent: HechoIntent(tarea: x.tarea, nombre: x.titulo)) {
          Pildora(t: "Hecho", color: Paleta.azul).frame(maxWidth: .infinity)
        }.buttonStyle(.plain)
        Button(intent: AccionMatixIntent(tipo: "posponer", arg: x.tarea)) {
          Pildora(t: "Posponer", color: Paleta.azul, suave: true).frame(maxWidth: .infinity)
        }.buttonStyle(.plain)
      }
      if hayOtro {
        Button(intent: LocalMatixIntent(tipo: "saltar", arg: x.payload)) {
          Pildora(t: "Siguiente", color: Paleta.azul, suave: true).frame(maxWidth: .infinity)
        }.buttonStyle(.plain)
      }
    }
  }
}

struct SiguienteWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "SiguienteWidget", provider: ProveedorDinamico()) { e in
      SiguienteVista(fecha: e.date)
    }
    .configurationDisplayName("Siguiente")
    .description("Lo que toca ahora, con cuenta regresiva, Hecho, Posponer y Siguiente.")
    .supportedFamilies([.systemSmall, .systemMedium])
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
  let color: String
  let urgente: Bool

  var tarea: String { payload.hasPrefix("tarea:") ? String(payload.dropFirst(6)) : "" }
}

struct DatosCal {
  let mes: String
  let semanas: [[DiaCal]]
  let foco: Int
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

func diaLargo(_ d: Date) -> String {
  let dias = ["dom", "lun", "mar", "mié", "jue", "vie", "sáb"]
  let meses = ["ene", "feb", "mar", "abr", "may", "jun", "jul", "ago", "sep", "oct", "nov", "dic"]
  let c = limaCal()
  let wd: Int = c.component(.weekday, from: d)
  let dia: Int = c.component(.day, from: d)
  let mes: Int = c.component(.month, from: d)
  return "\(dias[wd - 1]) \(dia) \(meses[mes - 1])"
}

/// Arma lo que pinta el calendario (igual que CalendarioWidgetProvider.kt).
func datosCalendario(_ d: DatosMatix) -> DatosCal? {
  guard let cal = leerJSON("cal_json") as? [String: Any],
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
    semanas.append(fila)
  }
  let focoIso: String = sel.isEmpty ? hoy : sel
  let focoIdx: Int = isos.firstIndex(of: focoIso) ?? 0
  var filas: [FilaCal] = []
  var mas = 0
  var titulo = "Lo urgente"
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
          titulo: x["t"] as? String ?? "", sub: x["h"] as? String ?? "",
          payload: x["p"] as? String ?? "hoy", color: x["c"] as? String ?? "",
          urgente: false))
    }
    mas = (o["mas"] as? NSNumber)?.intValue ?? 0
    titulo = diaLargo(fechaIso(sel) ?? Date())
  }
  let visibles: [FilaCal] = filas.filter { f in f.tarea.isEmpty || !d.tocada(f.tarea) }
  return DatosCal(
    mes: cal["mes"] as? String ?? "Calendario", semanas: semanas, foco: focoIdx / 7,
    elegido: sel, titulo: titulo, filas: visibles, mas: mas)
}

struct CeldaDia: View {
  let dia: DiaCal

  var body: some View {
    Button(intent: LocalMatixIntent(tipo: "cal_dia", arg: dia.iso)) {
      VStack(spacing: 1) {
        Text("\(dia.numero)").font(.system(size: 12, weight: dia.esHoy ? .bold : .regular))
          .foregroundStyle(colorNumero)
        Circle().fill(dia.punto ?? Color.clear).frame(width: 4, height: 4)
      }
      .frame(maxWidth: .infinity, minHeight: 26)
      .background(fondo, in: RoundedRectangle(cornerRadius: 8))
    }.buttonStyle(.plain)
  }

  var colorNumero: Color {
    if dia.esHoy { return Paleta.sobreColor }
    return dia.delMes ? Paleta.texto : Paleta.suave
  }

  var fondo: Color {
    if dia.esHoy { return Paleta.azul }
    return dia.elegido ? Paleta.fondoHi : Color.clear
  }
}

struct CalendarioVista: View {
  @Environment(\.widgetFamily) var familia
  let d = DatosMatix()

  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      if let c = datosCalendario(d) {
        contenido(c)
      } else {
        Eti(t: "Calendario")
        Spacer()
        Sub(t: "Abre Matix para ver tu mes")
        Spacer()
      }
    }
    .widgetURL(enlace("calendario"))
    .containerBackground(for: .widget) { Paleta.fondo }
  }

  @ViewBuilder
  func contenido(_ c: DatosCal) -> some View {
    let grande: Bool = familia == .systemLarge
    let semanas: [[DiaCal]] = grande ? c.semanas : [c.semanas[min(c.foco, 5)]]
    let maxFilas: Int = grande ? 5 : 2
    HStack {
      Eti(t: c.mes)
      Spacer(minLength: 0)
      if !c.elegido.isEmpty {
        Button(intent: LocalMatixIntent(tipo: "cal_dia", arg: c.elegido)) {
          Sub(t: "Volver a hoy")
        }.buttonStyle(.plain)
      }
    }
    ForEach(0..<semanas.count, id: \.self) { w in
      HStack(spacing: 2) {
        ForEach(0..<7, id: \.self) { k in CeldaDia(dia: semanas[w][k]) }
      }
    }
    Eti(t: c.titulo).padding(.top, 2)
    if c.filas.isEmpty {
      Sub(t: c.elegido.isEmpty ? "Nada urgente. Vas al día." : "Nada ese día.")
    }
    ForEach(0..<min(c.filas.count, maxFilas), id: \.self) { i in
      filaLista(c.filas[i])
    }
    let fuera: Int = max(c.filas.count - maxFilas, 0) + c.mas
    if fuera > 0 { Sub(t: "+\(fuera) más") }
    Spacer(minLength: 0)
    FranjaDeshacer(d: d)
  }

  @ViewBuilder
  func filaLista(_ f: FilaCal) -> some View {
    HStack(spacing: 8) {
      if !f.tarea.isEmpty {
        Button(intent: HechoIntent(tarea: f.tarea, nombre: f.titulo)) {
          Circle().stroke(f.urgente ? Paleta.rojo : Paleta.suave, lineWidth: 2).frame(width: 18, height: 18)
        }.buttonStyle(.plain)
      } else {
        RoundedRectangle(cornerRadius: 2).fill(colorHex(f.color)).frame(width: 3, height: 22)
          .padding(.horizontal, 7)
      }
      Link(destination: enlace(f.payload)) {
        VStack(alignment: .leading, spacing: 0) {
          Text(f.titulo).font(.system(size: 13, weight: .medium)).foregroundStyle(Paleta.texto).lineLimit(1)
          Text(f.sub).font(.system(size: 11)).foregroundStyle(f.urgente ? Paleta.rojo : Paleta.suave).lineLimit(1)
        }
      }
      Spacer(minLength: 0)
    }
  }
}

struct CalendarioWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "CalendarioWidget", provider: ProveedorDinamico()) { _ in
      CalendarioVista()
    }
    .configurationDisplayName("Calendario")
    .description("Tu mes con puntos por día y lo urgente con Hecho. Toca un día para verlo.")
    .supportedFamilies([.systemMedium, .systemLarge])
  }
}

// MARK: - ¿A qué hora te dormiste? (widget Sueño)

/// Horas de un toque cuando a la última noche le falta a qué hora se durmió.
/// Solo ya despierto y si no se contestó ya (igual que en Android).
struct PreguntaDormido: View {
  let d: DatosMatix

  var body: some View {
    let cola: [String] = d.cola.map { ($0["t"] as? String) ?? "" }
    let hay: Bool = d.s("dormido_preg") == "1" && !cola.contains("despierto") && !cola.contains("dormido")
      && !cola.contains("completar_dormir")
    let n: Int = min(d.i("dormido_n"), 3)
    let tipo: String = d.s("dormido_tipo").isEmpty ? "dormido" : d.s("dormido_tipo")
    if hay && n > 0 {
      VStack(alignment: .leading, spacing: 4) {
        Text(d.s("dormido_est") == "1" ? "¿Te dormiste a esta hora?" : "¿A qué hora te dormiste?")
          .font(.system(size: 12, weight: .semibold)).foregroundStyle(Paleta.texto).lineLimit(1)
        HStack(spacing: 4) {
          ForEach(0..<n, id: \.self) { i in
            Button(intent: AccionMatixIntent(tipo: tipo, arg: d.s("dormido_arg_\(i)"))) {
              Text(d.s("dormido_hora_\(i)")).font(.system(size: 12, weight: .bold))
                .foregroundStyle(Paleta.texto).frame(maxWidth: .infinity).padding(.vertical, 5)
                .background(Paleta.fondoHi, in: Capsule())
            }.buttonStyle(.plain)
          }
        }
      }
    }
  }
}
