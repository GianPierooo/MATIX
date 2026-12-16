// Sueño fuera de la pantalla de inicio (sesión SUEÑO), en la extensión
// MatixWidgets (APAGADA hasta activar el App Group; ver docs/Widgets.md §3):
//
//  - SuenoBloqueoWidget: pantalla de bloqueo (circular, rectangular y en
//    línea). Mismo estado y mismos botones que el widget Sueño de inicio
//    (`SuenoVista.modo()`), con la cola del App Group.
//  - SuenoDormirControl / SuenoDespiertoControl: botones del Centro de
//    control y del botón de Acción (iOS 18).
//  - SuenoActividadWidget: la actividad en vivo "Durmiendo" en la pantalla de
//    bloqueo y la Isla dinámica, con "Ya estoy despierto". La inicia la app
//    (SuenoActividadApp.swift).

import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

private func horaCorta(_ d: Date) -> String {
  let f = DateFormatter()
  f.timeZone = TimeZone(identifier: "America/Lima")
  f.dateFormat = "HH:mm"
  return f.string(from: d)
}

// MARK: - Pantalla de bloqueo

struct SuenoBloqueoVista: View {
  @Environment(\.widgetFamily) var familia
  let fecha: Date

  var body: some View {
    let m = SuenoVista(fecha: fecha).modo()
    Group {
      switch familia {
      case .accessoryInline:
        Text(m.eti == "Durmiendo" ? "Durmiendo \(m.med)" : "\(m.eti): \(m.med)")
      case .accessoryCircular:
        circular(m.boton)
      default:
        rectangular(m)
      }
    }
    .widgetURL(enlace("sueno"))
    .containerBackground(for: .widget) { Color.clear }
  }

  @ViewBuilder
  func circular(_ b: SuenoVista.Boton?) -> some View {
    if let b = b {
      Button(intent: AccionMatixIntent(tipo: b.accion, arg: "")) {
        ZStack {
          AccessoryWidgetBackground()
          Image(systemName: b.accion == "dormir" ? "moon.zzz.fill" : "sun.max.fill")
            .font(.system(size: 22, weight: .semibold))
        }
      }
      .buttonStyle(.plain)
      .accessibilityLabel(b.texto)
    } else {
      ZStack {
        AccessoryWidgetBackground()
        Image(systemName: "bed.double.fill").font(.system(size: 20))
      }
      .accessibilityLabel("Sueño")
    }
  }

  @ViewBuilder
  func rectangular(_ m: (eti: String, med: String, sub: String, boton: SuenoVista.Boton?)) -> some View {
    VStack(alignment: .leading, spacing: 2) {
      Text(m.eti).font(.headline).widgetAccentable()
      Text(m.med).font(.caption).lineLimit(1)
      if let b = m.boton {
        Button(intent: AccionMatixIntent(tipo: b.accion, arg: "")) {
          Text(b.texto).font(.caption.weight(.semibold))
        }
        .buttonStyle(.plain)
      } else if !m.sub.isEmpty {
        Text(m.sub).font(.caption2).lineLimit(1)
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }
}

struct SuenoBloqueoWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "SuenoBloqueoWidget", provider: Proveedor()) { e in
      SuenoBloqueoVista(fecha: e.date)
    }
    .configurationDisplayName("Sueño")
    .description("Me voy a dormir y Ya estoy despierto desde la pantalla de bloqueo.")
    .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline])
  }
}

// MARK: - Centro de control (iOS 18)

@available(iOS 18.0, *)
struct SuenoDormirControl: ControlWidget {
  var body: some ControlWidgetConfiguration {
    StaticControlConfiguration(kind: "dev.matix.matix.sueno.dormir") {
      ControlWidgetButton(action: SuenoTocarIntent(tipo: "dormir")) {
        Label("Me voy a dormir", systemImage: "moon.zzz.fill")
      }
    }
    .displayName("Me voy a dormir")
    .description("Anota en Matix la hora en que te acuestas.")
  }
}

@available(iOS 18.0, *)
struct SuenoDespiertoControl: ControlWidget {
  var body: some ControlWidgetConfiguration {
    StaticControlConfiguration(kind: "dev.matix.matix.sueno.despierto") {
      ControlWidgetButton(action: SuenoTocarIntent(tipo: "despierto")) {
        Label("Ya estoy despierto", systemImage: "sun.max.fill")
      }
    }
    .displayName("Ya estoy despierto")
    .description("Anota en Matix la hora en que te despertaste.")
  }
}

// MARK: - Actividad en vivo

struct SuenoActividadVista: View {
  let estado: SuenoActividadAtributos.ContentState

  var body: some View {
    HStack(spacing: 12) {
      Image(systemName: "moon.zzz.fill")
        .font(.system(size: 26))
        .foregroundStyle(Paleta.morado)
      VStack(alignment: .leading, spacing: 2) {
        Text("Durmiendo desde las \(horaCorta(estado.acostado))")
          .font(.headline)
        if let a = estado.alarma {
          Text("Alarma \(horaCorta(a))").font(.subheadline).foregroundStyle(.secondary)
        }
      }
      Spacer(minLength: 0)
      Button(intent: SuenoTocarIntent(tipo: "despierto")) {
        Text("Ya estoy despierto")
          .font(.caption.weight(.semibold))
          .padding(.horizontal, 10)
          .padding(.vertical, 6)
          .background(Capsule().fill(Paleta.ambar))
          .foregroundStyle(Color.black)
      }
      .buttonStyle(.plain)
    }
    .padding(14)
  }
}

struct SuenoActividadWidget: Widget {
  var body: some WidgetConfiguration {
    ActivityConfiguration(for: SuenoActividadAtributos.self) { ctx in
      SuenoActividadVista(estado: ctx.state)
        .activityBackgroundTint(Color.black.opacity(0.55))
        .activitySystemActionForegroundColor(Color.white)
        .widgetURL(enlace("sueno"))
    } dynamicIsland: { ctx in
      DynamicIsland {
        DynamicIslandExpandedRegion(.leading) {
          Label("Durmiendo", systemImage: "moon.zzz.fill")
        }
        DynamicIslandExpandedRegion(.trailing) {
          Text(ctx.state.acostado, style: .timer)
            .monospacedDigit()
            .frame(maxWidth: 70)
        }
        DynamicIslandExpandedRegion(.bottom) {
          HStack {
            if let a = ctx.state.alarma {
              Text("Alarma \(horaCorta(a))").font(.caption)
            }
            Spacer(minLength: 0)
            Button(intent: SuenoTocarIntent(tipo: "despierto")) {
              Text("Ya estoy despierto").font(.caption.weight(.semibold))
            }
          }
        }
      } compactLeading: {
        Image(systemName: "moon.zzz.fill")
      } compactTrailing: {
        Text(horaCorta(ctx.state.acostado)).font(.caption2).monospacedDigit()
      } minimal: {
        Image(systemName: "moon.zzz.fill")
      }
      .widgetURL(enlace("sueno"))
    }
  }
}
