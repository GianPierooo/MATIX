# Sueño: marcar sin abrir Matix en el iPhone

Matix trae dos acciones propias, **Me voy a dormir** y **Ya estoy despierto**
(App Intents en el target Runner, `ios/Runner/SuenoAtajos.swift`). No usan
extensión ni capacidades nuevas, así que no cambian la firma de TestFlight.

Cada toque guarda la hora real en el teléfono. Matix la sube a Supabase la
próxima vez que lo abres. "Me voy a dormir" además quita al instante los
avisos de rutina de esa noche.

## 1. Siri (sin configurar nada)

Después de instalar la versión con esto y abrir Matix una vez:

- "Oye Siri, me voy a dormir en Matix"
- "Oye Siri, ya estoy despierto en Matix"

También sirven "Hora de dormir en Matix" y "Ya me desperté en Matix".

## 2. Botón de Acción (iPhone 15 Pro o más)

Ajustes > Botón de Acción > Atajo > Matix > Me voy a dormir.

## 3. Tocar atrás (cualquier iPhone 8 o más)

Ajustes > Accesibilidad > Tocar > Tocar atrás > Doble toque > baja hasta
Atajos y elige Me voy a dormir de Matix. Puedes poner Ya estoy despierto en
el triple toque.

## 4. Que se marque solo con el modo Dormir (lo recomendado)

Primero, en la app Salud > Explorar > Sueño, deja configurado tu horario
y el modo Dormir. Luego, en la app Atajos:

1. Pestaña Automatización > botón + (Nueva automatización).
2. Elige **Modo Dormir** (o "Concentración" > Dormir, según tu versión).
3. Marca **Al activarse**. En "Ejecutar" elige **Inmediatamente** (iOS 17 o
   más) y desactiva "Notificar al ejecutar" si no quieres el aviso.
4. Siguiente > agregar acción > busca **Matix** > **Me voy a dormir**. Listo.
5. Repite con **Al desactivarse** y la acción **Ya estoy despierto**.

Desde ese momento, cuando el iPhone entra al modo Dormir, Matix anota la
hora sin que toques nada. Cuando lo apagas al despertar, anota la hora en
que te levantaste.

Nota: el modo Dormir marca la hora en que te acuestas, no la hora en que te
quedas dormido. Si te pasas de tu hora, el modo Dormir se activa a tu hora
programada aunque sigas despierto; en ese caso usa Siri o el botón de Acción
cuando de verdad te acuestes, porque el último toque de la noche es el que
manda.

## 5. Si no aparece Matix en Atajos

- Abre Matix una vez después de actualizar: el iPhone registra los atajos
  al abrir la app.
- Si Siri no entiende la frase, di primero "Oye Siri, atajos de Matix" para
  ver la lista.

## Pantalla de bloqueo, Centro de control y actividad en vivo (APAGADO)

Ya están hechos, pero viven en la extensión de widgets (`ios/MatixWidgets`),
que sigue apagada hasta activar su firma y el App Group (pasos en
`docs/Widgets.md` §3, sesión WIDGETS). Al encenderla llegan solos:

- **Pantalla de bloqueo**: el widget Sueño en círculo (un toque marca
  dormir o despierto), rectángulo (estado y botón) o en línea.
- **Centro de control** (iOS 18): botones Me voy a dormir y Ya estoy
  despierto. También se pueden poner en el botón de Acción.
- **Actividad en vivo**: al marcar Me voy a dormir, en la pantalla de
  bloqueo y en la Isla dinámica sale "Durmiendo desde las 23:10 · Alarma
  6:00" con el botón Ya estoy despierto; se cierra sola al despertar.
  `agregar_extension.rb --activar` agrega `NSSupportsLiveActivities` a
  Info.plist; sin eso la app no la abre (no falla).

Archivos: `MatixWidgets/SuenoExtras.swift` (vistas), `MatixWidgets/
SuenoActividad.swift` (compartido con Runner) y `Runner/
SuenoActividadApp.swift` (la app la prende y la cierra).
