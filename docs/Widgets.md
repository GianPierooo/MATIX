# Widgets de pantalla de inicio de Matix

Investigación (16-dic-2026), decisiones y cómo están hechos. Bocetos en
`docs/bocetos/widgets.html` (claro y oscuro, varios tamaños).

## 1. Qué hacen las mejores apps

### Productividad y calendario

- **Todoist.** En iOS tiene Tasks en tamaño chico, mediano y grande; desde
  iOS 17 se completan tareas en el mediano y el grande sin abrir la app.
  Además: Productivity, Add Task (chico, abre la captura rápida) y widgets de
  pantalla de bloqueo. En Android: lista con círculo para completar, "+" para
  crear, cambio de filtro y el atajo Añadir tarea. El widget tiene tema propio
  (auto, claro u oscuro, con opacidad). La ayuda oficial reconoce dos cosas:
  puede tardar hasta 15 min en reflejar un cambio hecho en otro equipo, y si
  el widget se congela en Android hay que poner la batería en "Sin
  restricciones".
- **TickTick.** Lista, calendario, hábitos (2x2 y 4x2) y cuenta regresiva.
  Se marca el hábito y hay "+" para la captura rápida.
- **Google Calendar.** Agenda y mes, redimensionables. Usa Material You
  (colores dinámicos) desde 2021 y tiene botón "+" desde 2023.
- **Google Keep.** Nota única, colección y Captura rápida.
- **Things 3 (iOS).** Lista, Hoy, un proyecto o una etiqueta. Desde iOS 17 la
  casilla funciona en el propio widget, y en la pantalla de bloqueo tiene un
  anillo de progreso y Nuevo to-do. Un dato útil: el widget no muestra los
  eventos del calendario porque no se pueden mantener al día de forma
  confiable.
- **Fantastical.** Tiene 16 widgets y Up Next en la pantalla de bloqueo. Sus
  botones crean un evento o una tarea.
- **Notion.** Solo atajos a páginas; no tiene botones que hagan algo.
- **Tiimo / Structured.** Muestran "qué toca ahora" con una cuenta regresiva
  y usan Live Activities.

### Finanzas

- **YNAB.** Categorías (1, 3 o 7 según el tamaño) y "Add Transaction". Tocar
  abre la app con la transacción prellenada: no se registra nada sin abrir.
- **Copilot Money (iOS).** Gasto del día frente al presupuesto, presupuestos,
  tarjetas y transacciones por revisar; desde iOS 17 se marcan como revisadas
  con un toque. Oculta los widgets cuando Face ID es obligatorio. Explica en
  su ayuda por qué el widget no siempre se actualiza (cuota de refrescos de
  Apple, app cerrada a la fuerza, modo de bajo consumo).
- **Money Lover y Bluecoins.** Widget de 1x1 para "añadir transacción", que
  abre la app prellenada.
- **Patrón:** el número grande del día más un botón "+ gasto" que abre la
  captura ya puesta en Gasto.

### Salud, sueño y hábitos

- **Sleep as Android.** Su widget es una cuenta regresiva que se pone roja a
  la hora de dormir, y **un toque inicia el seguimiento sin abrir la app**. Su
  FAQ culpa de los cortes a la optimización de batería y remite a
  DontKillMyApp (que es del mismo equipo).
- **Sleep Cycle.** Control en el Centro de Control y en el botón de Acción
  (iOS 18).
- **Waterllama / WaterMinder.** Progreso del día y vaso rápido. En las reseñas
  hay quejas de que el "vaso rápido" abría la app y de vasos registrados dos
  veces desde el widget.
- **Streaks / Habitify.** Botones de check-in. En Android, Habitify trae
  completar, saltar o fallar. Su ayuda reconoce dos problemas: el widget que
  no cambia de día y el que queda en blanco tras una actualización.
- **Hevy / Strong.** Volumen de la semana y rutina de hoy, que abre la app.
- **Fitbit.** La queja clásica: el widget se queda en 0 pasos hasta que abres
  la app.

### Honor, Huawei y Xiaomi

- **Honor lo reconoce oficialmente.** En MagicOS 7.0 a 8.1 los botones de los
  widgets de terceros pueden dejar de funcionar porque el sistema restringe la
  app en segundo plano. La solución que da Honor: Ajustes > Apps > Gestión de
  inicio de apps, apagar "gestionar automáticamente" y activar inicio
  automático, inicio asociado y actividad en segundo plano.
- **Huawei (EMUI)** es lo peor de la escala de dontkillmyapp.com. PowerGenie
  mata lo que no está en su lista blanca.
- **Xiaomi** pide "inicio automático" y la batería sin restricciones.
- **Conclusión:** no depender de que un proceso viva. El dato tiene que
  quedar guardado ya calculado, el toque tiene que escribirse en local en el
  momento, y la subida tiene que reintentarse sola.

### Patrones que se repiten

1. **Una tarea por widget.** Se separa "ver" de "capturar" (Todoist Tasks y
   Add Task; Things List y New To-Do).
2. **La captura rápida es un widget aparte.** Es lo que más se repite en
   tareas, notas y finanzas.
3. **Completar sin abrir la app** con la casilla o el check-in.
4. **Un número o un anillo grande** en el tamaño chico.
5. **Lista con encabezado.** En grande entran más filas; la letra no crece.
6. **Tema claro y oscuro**, y en Android 12+ el radio de esquina del sistema.
7. **Actualizar al instante tras cada acción.** Google lo pone como criterio
   de baja calidad si no se cumple.
8. **Estados vacío y error dibujados en el propio widget**, nunca en blanco.
9. **No prometer frescura** que el sistema no da.
10. **Evitar:** botones que abren la app sin decir qué hacen, toques de menos
    de 48 dp, depender de `updatePeriodMillis` y vasos dobles por doble toque.

## 2. Técnica en Android

### RemoteViews o Jetpack Glance

- **Glance.** La estable es 1.2.0 (agosto de 2026); la 1.3 alpha exige AGP
  9.2. Glance pide Kotlin 2.x con el plugin de Compose y `buildFeatures
  { compose = true }`. Por dentro sigue generando RemoteViews, con las mismas
  vistas y los mismos límites.
- **Lo que pesa en Matix:**
  - En esta PC no hay Android SDK; todo el Kotlin se compila en el CI.
  - El CI ya corre una matriz con 3.50.x informativa porque Kotlin 2.4 rompe
    otra dependencia.
  - El APK de Shorebird no debe cambiar de toolchain por un widget.
  - Los widgets que ya había (Próximo y Hoy) son RemoteViews y andan.
- **Decisión: RemoteViews + XML.** No suma dependencias ni plugins de Gradle,
  y los layouts responsivos se resuelven con el tamaño del widget
  (`OPTION_APPWIDGET_MIN_WIDTH` / `MAX_HEIGHT` en
  `onAppWidgetOptionsChanged`). Glance queda como mejora futura, cuando el
  proyecto suba a Kotlin 2.x por su cuenta.

### Vistas y tamaños

- **Vistas.** Solo se usan las que admite RemoteViews: LinearLayout,
  FrameLayout, TextView, ImageView y ProgressBar (el anillo de agua es un
  ProgressBar con forma de anillo). Nada de vistas propias ni de descendientes
  de esas clases.
- **Toques** de 36 a 44 dp de alto, con el área de toque de la fila completa.
  El círculo de Hecho mide 40 dp.
- **Tamaños.** Cada widget declara `targetCellWidth/Height` y se adapta así:
  - **Anotar:** 4x1; en angosto oculta los nombres.
  - **Plata:** 2x2 y 4x2; en chico oculta la fila del pago.
  - **Sueño:** 2x2 y 4x1, con un layout propio para el bajo.
  - **Agua:** 2x2 y 4x2; en ancho suma calorías y proteína.
  - **Metas:** 2x2 y 4x2.
  - **Pregúntale:** 4x1.
  - **Próximo:** 2x1 a 4x2; el botón Hecho sale en ancho.
  - **Hoy:** 4x2 a 4x4; filas según el alto, y lo importante solo si caben al
    menos dos filas del día debajo.

### Material You frente a la paleta de Matix

- **Colores.** Se usa la paleta de Matix en claro y oscuro (`values/` y
  `values-night/colors_widgets.xml`, espejo de `matix_colors.dart`) y no los
  colores dinámicos del fondo de pantalla. Los widgets de Matix deben
  reconocerse al vistazo y cada área ya tiene su color (Plata verde, Sueño
  morado, Agua turquesa). Sí se toma del sistema el radio de esquina en
  Android 12+ (`drawable-v31/w_fondo.xml`, `system_app_widget_background_radius`).
- **Tema.** El tema sigue al teléfono, no al ajuste Claro/Oscuro de la app:
  el launcher pinta con la configuración del sistema.

### Botones que actúan sin abrir la app

- **Cómo lo hace `home_widget` 0.7.** `HomeWidgetBackgroundReceiver` despierta
  un motor de Flutter sin pantalla, que corre el callback registrado con
  `registerInteractivityCallback`.
- **Lo que suma Matix encima** (por la robustez que pide Honor):
  1. **Cola local primero.** El botón es un broadcast a nuestro
     `AccionWidgetReceiver` (Kotlin, `WidgetsMatix.kt`).
     - Escribe la acción en la cola del almacenamiento del widget, con su
       hora real.
     - Anota `ultimo_toque_ms` y **repinta al instante con la acción ya
       aplicada**: el vaso sumado, la tarea fuera de la lista, "Durmiendo
       desde…", el botón Listo.
     - Ignora un doble toque del mismo botón dentro de 1,5 s.
  2. **Subida en segundo plano.** Despierta el callback de Dart
     (`widgetsEnSegundoPlano`), que sube la cola con la lógica de cada área
     y vuelve a publicar.
  3. **Si no se pudo** (sin red, o MagicOS mató el proceso):
     - La acción sigue en la cola.
     - Se registra una tarea única de WorkManager con red obligatoria.
     - Al abrir o volver a la app se sube igual (`_alVolverWidgets` en
       `main.dart`).
     - Cada acción tiene un id: las ya subidas se recuerdan
       (`cola_hechos`) para no repetirlas, y tras 8 fallos seguidos se
       sueltan para no trabar la cola.
     - Un candado de 90 s evita que la app y el segundo plano suban a la vez.
- **Acciones y quién las ejecuta.** En Dart, `ejecutarAccionWidget` reusa la
  lógica de cada área:

  | Acción | Lógica que reusa |
  |---|---|
  | Hecho de una tarea | `tareasRepositoryProvider.marcarCompletada` |
  | Ya pagué, Hoy lo hice, +1 vaso del aviso de agua | el `alAccionar` del mismo aviso de `avisosHoyProvider`, igual que el botón en Hoy |
  | +1 vaso | `nutricionRepoProvider.agregarAgua` con el vaso del perfil |
  | Me voy a dormir / Ya estoy despierto | `accionesSuenoProvider`, con la hora del toque |

- **Lo que necesita UI abre la app con un deep link** (`matixwidget://abrir?
  payload=...`):
  - `anotar:tarea|gasto|agua|voz` abre la hoja de anotar ya puesta en su
    área (`abrirCaptura(tipo:, dictar:)`).
  - `asistente` y `asistente:voz` abren el asistente si el flag
    `asistenteLocal` está prendido; si no, la hoja de anotar (escuchando, si
    fue el micrófono).
  - `finanzas`, `pagos`, `sueno`, `nutricion`, `meta:<id>`, `tarea:<id>` y
    `evento:<id>` abren su pantalla.

### Refresco

- **La app empuja.** `publicarWidgets` arma la foto de cada widget con los
  providers de cada área y repinta.
  - Corre 3 s después de que cambian tareas, eventos, lo importante de hoy,
    el horario y las noches de sueño, el agua de hoy, la meta más atrasada o
    el disponible de Plata.
  - Corre también al abrir y al volver a la app, y tras cada acción de un
    widget.
- **WorkManager.** La tarea periódica de 90 min (con red) sube la cola y
  publica todo con un `ProviderContainer` propio (`trabajoSegundoPlano`).
- **Repintado nativo.** `updatePeriodMillis` de 30 min solo repinta lo
  guardado. Sirve para lo que depende de la hora, como el botón de Sueño, que
  el nativo decide con el reloj.
- **Solo pinta en Kotlin:** "Hoy puedes gastar" sale de `disponible_hoy`, los
  pagos de los avisos de Plata, la meta de `metaMasAtrasadaProvider`, el agua
  de `resumenDiaProvider` y `metasDeHoyProvider`, y Sueño de
  `horarioSuenoProvider` y `nochesSuenoProvider`. Kotlin no calcula nada de
  negocio.

### Honor (MagicOS)

- **Lo que ya cubre el diseño:**
  - El toque se guarda antes de cualquier trabajo y se pinta al instante.
  - La subida se reintenta en tres caminos: segundo plano, WorkManager y al
    abrir la app.
  - El receiver no hace red (límite de 10 s de los broadcasts).
- **Lo que el usuario puede hacer:** si un día los botones no responden con
  la app cerrada, aplicar la guía de Honor (Gestión de inicio de apps >
  Matix > manual, con los tres interruptores activos). Lo tocado no se
  pierde: se sube al abrir Matix.

## 3. iPhone (WidgetKit)

### Requisitos

- **Botones interactivos.** iOS 17+ con App Intents (`Button(intent:)`). Al
  volver de `perform()` el sistema recarga el timeline, y esas recargas no
  gastan el presupuesto de 40 a 70 al día.
- **Datos compartidos.** Un App Group (`group.dev.matix.matix`) que comparten
  el Runner y la extensión; la app llama `HomeWidget.setAppGroupId`.
- **Extensión.** Un target nuevo con bundle id descendiente,
  `dev.matix.matix.MatixWidgets`, su propio perfil App Store y el entitlement
  de App Groups (también en el Runner).

### Cómo firma hoy el CI

- Corre `app-store-connect fetch-signing-files dev.matix.matix --create`. Ese
  comando también encuentra los bundle ids que empiezan con el de la app, así
  que con la extensión registrada en el portal crearía su perfil en el mismo
  paso.
- `xcode-project use-profiles` asigna cada perfil a su target.
- Lo que no hace solo: crear el App Group ni asociarlo a los dos bundle ids.

### Estado en el repo

- **El código está, la extensión apagada.** El código Swift vive en
  `app/ios/MatixWidgets/`, fuera del proyecto de Xcode, así que el Runner que
  firma TestFlight no cambia.
- **Qué trae.** Cinco widgets en `MatixWidgets.swift`: Hoy (mediano y
  grande, con Hecho), Plata (chico y mediano, con "Ya pagué" y "+ gasto"),
  Sueño (chico, el botón cambia con la hora igual que en Android), Agua
  (chico, "+1 vaso") y Anotar (mediano). Metas y Pregúntale quedan para
  después. Los botones son App Intents que escriben en la misma cola que
  Android (mismo JSON en la clave `cola` del App Group) y la app la sube al
  abrir o volver (en el iPhone no hay WorkManager). La extensión no usa el pod
  de home_widget: lee el App Group con `UserDefaults` directamente.
- **Verificación sin firma.** El job `ios-build-check`, en el checkout del
  runner, corre `app/ios/MatixWidgets/agregar_extension.rb` (la gema
  xcodeproj de CocoaPods), compila la app con la extensión sin firmar y
  comprueba que `Runner.app/PlugIns/MatixWidgets.appex` exista. El proyecto
  del repo no cambia.
- **Bandera.** Del lado Dart, `kWidgetsIos = false` en
  `features/widgets_inicio/application/widgets_matix.dart` (`hayWidgetsNativos`
  la combina con la plataforma). Con ella apagada, en el iPhone la app no llama
  `setAppGroupId`, no publica fotos ni sube la cola.

### Pasos exactos para encender los widgets en el iPhone

Los hace Gian, o un agente con su OK. Publicar es a propósito.

1. **Portal de Apple, App Group.** developer.apple.com > Certificates,
   Identifiers & Profiles > Identifiers > "+" > App Groups. Descripción
   "Matix", identificador `group.dev.matix.matix`.
2. **Portal, App ID de la app.** Identifiers > `dev.matix.matix`: marcar App
   Groups, Configure, elegir `group.dev.matix.matix` y guardar. Se puede
   automatizar la parte de habilitar la capacidad en
   `.github/workflows/release.yml`, paso "Bundle id y Push":
   `app-store-connect bundle-ids enable-capabilities "$ID" --capability "App Groups"`.
   Ojo: recibe el resource id, que el paso ya calcula. La asociación al grupo
   se hace en el portal.
3. **Portal, App ID de la extensión.** Identifiers > "+" > App IDs > App:
   descripción "Matix Widgets", bundle id explícito
   `dev.matix.matix.MatixWidgets`. Marcar App Groups con el mismo grupo y
   guardar.
4. **Perfiles.** En Profiles, borrar el perfil App Store de `dev.matix.matix`:
   cambió su App ID y el perfil viejo queda inválido. El paso "Certificado y
   perfil App Store" (`fetch-signing-files --create`) creará los dos perfiles
   nuevos, el de la app y el de la extensión.
5. **Repo, proyecto, entitlements y esquema.** Desde `app/ios`, después de
   `flutter pub get`, en una Mac (o en un paso del CI antes del build):
   `ruby MatixWidgets/agregar_extension.rb --activar`, y commitear lo que
   cambie. El script crea el target `MatixWidgets` (iOS 17, bundle id
   `dev.matix.matix.MatixWidgets`, la versión sale de
   `Flutter/Generated.xcconfig`), lo incrusta en el Runner ("Embed Foundation
   Extensions", antes de "Thin Binary" para evitar el ciclo de Xcode), y con
   `--activar` además agrega a `Runner/Runner.entitlements`:

   ```xml
   <key>com.apple.security.application-groups</key>
   <array><string>group.dev.matix.matix</string></array>
   ```

   y el esquema `matixwidget` a `CFBundleURLTypes` en `Runner/Info.plist`. La
   extensión ya trae su entitlement en `MatixWidgets/MatixWidgets.entitlements`.
6. **CI.** Quitar del job `ios-build-check` el paso "Compilar también los
   widgets del iPhone": con el target ya commiteado, el script no hace nada y
   el build normal la incluye.
7. **Repo, Dart.** `kWidgetsIos = true` en `widgets_matix.dart`. Como cambia
   lo nativo, hace falta un release completo, no un patch de Shorebird.
8. **Publicar.** Correr el workflow a mano (modo release) y verificar que
   `ios-testflight` queda en verde. Luego, en el iPhone: mantener presionada
   la pantalla de inicio > "+" > Matix.

## 4. Recomendaciones para Matix (y lo que se hizo)

1. **Set aprobado, sin cambios de fondo.** La investigación lo respalda. Los
   ajustes de detalle:
   - **Anotar** va aparte de **Pregúntale a Matix**: se separan "capturar" y
     "consultar", el patrón de Todoist y Things.
   - **Plata** no registra el gasto sin abrir la app: "+ gasto" abre la hoja
     ya puesta en Gasto (como YNAB, Money Lover y Bluecoins). Un gasto
     necesita monto y categoría.
   - **"Ya pagué"** sí corre sin abrir la app, porque reusa el pago directo
     del aviso de Plata.
   - **Sueño:** el botón "Me voy a dormir" aparece desde 3 h antes de la hora
     de dormir. Antes de eso el widget solo informa: un toque a media mañana
     anotaría la noche anterior, por cómo se asigna la noche.
2. **RemoteViews, no Glance** (ver la sección 2).
3. **Cola local primero** en todas las acciones: es lo único que sobrevive a
   MagicOS.
4. **La paleta de Matix en claro y oscuro**, no Material You.
5. **Próximo paso cuando haga falta:** subir `home_widget` de 0.7 a 0.11. Trae
   callbacks con clave y arregla el lanzamiento con la app cerrada, pero
   rompe la API; conviene hacerlo junto con el encendido de iOS.
6. **Matix en los widgets** (aprobado por el DIRECTOR, 16-dic-2026): solo en
   Hoy, Sueño y Pregúntale. Hoy usa feliz por defecto, sorpresa si hay algo
   atrasado, celebra si ya no queda nada de hoy, duerme dentro de la noche
   del horario de sueño y visor-vacio sin datos. Sueño usa duerme y
   Pregúntale usa feliz. Dart manda `hoy_pose` y las dos noches del horario
   (`noche_0_*`, `noche_1_*`); el nativo solo decide la noche y el "todo
   hecho" que sale de la cola. Las imágenes son PNG de 144 px (unos 7 KB
   cada una) sacadas de `app/assets/mascota/`: en Android en
   `res/drawable-nodpi/w_matix_*.png` y en el iPhone en
   `MatixWidgets/Assets.xcassets`. Si las poses cambian, se vuelven a
   exportar.
7. **Pantalla de bloqueo (iOS) y Controles (iOS 18):** "Me voy a dormir" y
   "Anotar" son los candidatos naturales. Quedan para después de encender
   iOS. En Honor, MagicOS 10 aún no abre los widgets de bloqueo a terceros.

## 5. Archivos

- **Dart**
  - `app/lib/features/widgets_inicio/domain/foto_widgets.dart`: la foto de
    cada widget. Pura, con tests.
  - `app/lib/features/widgets_inicio/domain/cola_widgets.dart`: la cola.
    Pura, con tests.
  - `app/lib/features/widgets_inicio/application/widgets_matix.dart`: subir
    la cola, publicar, segundo plano.
  - `app/lib/features/widgets_inicio/data/widget_service.dart`: Hoy y
    Próximo, más el dispatcher de WorkManager.
- **Android**
  - `app/android/app/src/main/kotlin/dev/matix/matix/WidgetsMatix.kt`: lo
    común, el receptor de acciones y la base de los widgets.
  - Un `*WidgetProvider.kt` por widget, cada uno con su layout
    `res/layout/widget_*.xml` y su ficha `res/xml/*_widget_info.xml`.
- **iPhone:** `app/ios/MatixWidgets/`.
