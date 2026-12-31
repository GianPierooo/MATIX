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
- **Qué trae.** Los mismos diez de Android, con el diseño de la §7: Hoy,
  Siguiente, Calendario, Sueño, Anotar, Plata, Agua y comida, Meta, Entreno y
  Pregúntale, además de Sueño en la pantalla de bloqueo y en el Centro de
  control. Los botones son App Intents que escriben en la misma cola que
  Android (mismo JSON en la clave `cola` del App Group) y la app la sube al
  abrir o volver (en el iPhone no hay WorkManager). La extensión no usa el pod
  de home_widget: lee el App Group con `UserDefaults` directamente. En el
  tamaño chico iOS no admite enlaces: el toque abre su área.
- **Verificación sin firma.** El job `ios-build-check`, en el checkout del
  runner, corre `app/ios/MatixWidgets/agregar_extension.rb` (la gema
  xcodeproj de CocoaPods), compila la app con la extensión sin firmar y
  comprueba que `Runner.app/PlugIns/MatixWidgets.appex` exista. El proyecto
  del repo no cambia.
- **Bandera.** Del lado Dart, `kWidgetsIos = false` en
  `features/widgets_inicio/application/widgets_matix.dart` (`hayWidgetsNativos`
  la combina con la plataforma). Con ella apagada, en el iPhone la app no llama
  `setAppGroupId`, no publica fotos ni sube la cola.

### Lo que tiene que hacer Gian (una vez, unos minutos)

Se hace el mismo día en que se van a encender los widgets, porque cambiar esto
invalida el perfil de firma actual (el siguiente release lo rehace solo).
Entra a developer.apple.com > Account > Certificates, Identifiers & Profiles >
Identifiers. Antes, el DIRECTOR corre el workflow "iPhone · preparar App IDs
de los widgets", que deja creado el segundo App ID.

1. **Crear el grupo.** Botón "+", elige App Groups, Continue. Descripción:
   `Matix`. Identificador: `group.dev.matix.matix`. Continue y Register.
2. **Elegirlo en la app.** En la lista (filtro App IDs) abre `dev.matix.matix`.
   En App Groups toca Configure o Edit, marca `Matix`, Continue y Save. Si
   avisa que se invalidan perfiles, acepta.
3. **Elegirlo en los widgets.** Lo mismo en
   `dev.matix.matix.MatixWidgets`.

Nada más: ni certificados, ni perfiles, ni Xcode.

**Qué se automatiza y qué no.** La API de App Store Connect registra App IDs y
activa la capacidad App Groups; eso lo hace
`.github/workflows/ios-widgets-portal.yml` (manual, no se ha corrido). No
encontramos en la documentación de Apple una forma de crear el grupo ni de
asociarlo por la API, y en los foros de Apple se reporta que no existe; por eso
quedan esos tres pasos. Fuentes:
[registrar un App Group](https://developer.apple.com/help/account/manage-identifiers/register-an-app-group/),
[activar capacidades](https://developer.apple.com/help/account/manage-identifiers/enable-app-capabilities/),
[fetch-signing-files](https://github.com/codemagic-ci-cd/cli-tools/blob/master/docs/app-store-connect/fetch-signing-files.md).

### Lo que hace el agente después (con el OK de Gian)

1. En `ios-testflight`, paso "Certificado y perfil App Store", agregar
   `--delete-stale-profiles` a `fetch-signing-files`: descarta los perfiles
   invalidados y `--create` hace los nuevos, el de la app y el de la extensión
   (el comando también toma los bundle ids que empiezan con el de la app).
2. En una Mac o en un paso del CI, desde `app/ios` y después de
   `flutter pub get`: `ruby MatixWidgets/agregar_extension.rb --activar`, y
   commitear lo que cambie. Crea el target, lo incrusta en el Runner y agrega
   el App Group a `Runner.entitlements` y el esquema `matixwidget` a
   `Info.plist`.
3. Quitar de `ios-build-check` el paso "Compilar también los widgets del
   iPhone": el build normal ya la incluye.
4. `kWidgetsIos = true` en `widgets_matix.dart`.
5. Publicar en modo release (Shorebird no lleva cambios nativos) y confirmar
   `ios-testflight` en verde. En el iPhone: mantener presionada la pantalla de
   inicio > Editar > Añadir widget > Matix.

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
   hecho" que sale de la cola. Las imágenes son de 216 px
   (WebP de unos 12 KB en Android) sacadas de `app/assets/mascota/`: en
   `res/drawable-nodpi/w_matix_*.webp` y en el iPhone en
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
  - `PintorWidgets.kt`: el hilo donde se pinta, los datos y las piezas
    comunes. `FilasWidget.kt`: filas de listas. `VistaPreviaWidgets.kt`: las
    vistas previas y los datos inventados.
  - `app/android/app/src/debug/.../GaleriaWidgetsActivity.kt`: solo debug,
    fotografía y mide todos los widgets.
- **iPhone:** `app/ios/MatixWidgets/` (`MatixWidgets.swift`
  tiene los datos, los colores y las piezas; `MatixWidgetsDinamicos.swift`,
  Hoy, Siguiente y Calendario; `MatixWidgetsMas.swift`, Meta, Entreno,
  Pregúntale y los datos inventados).
- **Poner desde la app:**
  `app/lib/features/widgets_inicio/presentation/widgets_inicio_screen.dart`
  (Ajustes > Widgets de inicio).

## 6. Qué widgets sí o sí (análisis del 23-dic-2026)

Uso real hoy: calendario y sueño todos los días, muchos eventos y unas 27
tareas abiertas; plata, agua y metas casi nada todavía. El problema de fondo
es olvidar cosas, así que lo imprescindible es lo que trae de vuelta lo que
toca y deja cerrarlo sin abrir Matix.

| Widget | Momento del día | Sin abrir la app | Veredicto | Qué le faltaba |
|---|---|---|---|---|
| Siguiente (antes Próximo) | Todo el día | Ve lo que toca ahora con cuenta regresiva; Hecho, Posponer y pasar al siguiente | Imprescindible | Solo mostraba una cosa sin botones; ahora trae la lista del día, cuenta regresiva y entra solo el que sigue |
| Calendario + urgentes | Mañana y al planear | Ve el mes con puntos por día, lo atrasado, lo de hoy y lo próximo con Hecho; toca un día para verlo | Imprescindible | No existía |
| Sueño | Noche y al despertar | Me voy a dormir o Ya estoy despierto según la hora; ¿a qué hora te dormiste? con horas de un toque | Imprescindible | La pregunta de la hora de dormir |
| Hoy | Mañana | La lista del día con Hecho | Imprescindible si no pones Calendario; si no, útil | Deshacer después de un Hecho |
| Anotar | Cuando se te ocurre algo | Abre la hoja ya puesta en tarea, gasto, agua o voz | Útil | Nada |
| Pregúntale a Matix | Cuando quieres consultar | Abre el asistente o la voz | Útil | Nada (sin versión de iPhone) |
| Plata | Al gastar | Cuánto puedes gastar hoy, Ya pagué | Útil cuando uses Plata | Nada por ahora |
| Agua y comida | Comidas | +1 vaso | Sobra por ahora | Nada |
| Meta | Mañana | Hoy sí en la meta más atrasada | Sobra por ahora | Nada |

### Qué se hizo

- **Siguiente.** Dart publica hasta 8 cosas del día en orden (`sig_json`):
  lo que está en curso, lo que tiene hora y luego lo que no tiene. El widget
  descarta lo que terminó, lo marcado o pospuesto que sigue en la cola y lo
  que pasaste con "Siguiente" hoy. Tiene cuenta regresiva nativa
  (`Chronometer` en Android, `Text(_, style: .timer)` en iPhone) cuando
  faltan 3 h o menos: "Empieza en 12:04" o "Ahora · termina en 40:10".
  Al marcar Hecho o Posponer el siguiente entra al instante, y "1 de 5"
  dice cuántas quedan. Vacío: Matix, "Nada más por hoy", lo primero de
  mañana y un botón Anotar.
- **Calendario + urgentes.** El mes en 6 semanas (desde el lunes de la
  semana del día 1) con un punto por día: rojo si hay algo atrasado, azul si
  hay tareas y verde si solo hay eventos. Debajo va "Lo urgente": atrasado
  de la semana, lo de hoy y los próximos 3 días, con Hecho en cada tarea. Al
  tocar un día se ve ese día con sus horas; "Volver a hoy" o tocarlo otra vez
  regresa. Es solo local, no sube nada. Con poco alto se ve solo la semana de
  hoy. Tocar el mes abre el Calendario de la app.
- **Sueño.** Ya despierto, si a la noche de anoche le falta la hora de
  acostarte (lo normal cuando tocas "Ya estoy despierto" sin "Me voy a
  dormir"), el widget pregunta "¿A qué hora te dormiste?" con las horas de la
  regla de Sueño (`opcionesHoraDormir`: tu horario y lo de costumbre; la del
  teléfono necesita la app abierta). El toque va a la cola
  (`completar_dormir`) y Dart llama a `completarDormir`. Si la noche tiene
  hora de acostarse y una hora estimada por confirmar, ofrece la estimada y
  acostado +0/15/30/45 (`dormido`, que llama a `confirmarDormido`). Deja de
  preguntar a las 14 h de levantarte (`kVentanaCompletar`) y no pregunta por
  las noches que dijiste que no recuerdas. En el tamaño 4x1 el botón abre
  Sueño.
- **Deshacer.** Tras un Hecho en Hoy, Siguiente o Calendario aparece
  "Hecho: X · Deshacer" durante 6 segundos. Deshacer saca el Hecho de la
  cola si aún no subió y encola `descompletar`, así que el orden de la cola
  deja la tarea bien aunque ya hubiera subido.
- **Poner con un toque.** Ajustes > Widgets de inicio lista los widgets en
  el orden recomendado. En Android, "Poner" le pide al launcher que lo
  agregue (el teléfono muestra su propia ventana). Si el launcher no lo
  permite, se explica cómo hacerlo a mano. En el iPhone se explica, porque
  iOS no deja ponerlos desde la app.

### Qué tan dinámico es (y qué no)

- **Tras cada toque:** cambia al instante, porque se pinta desde la cola
  local antes de subir nada.
- **Según la hora:** un reloj propio (`RelojWidgetsReceiver`) programa una
  alarma inexacta que no despierta el teléfono para el próximo borde: cuando
  empieza o termina algo de Siguiente, el cambio de modo de Sueño, la noche
  del horario y la medianoche de Lima. A medianoche también despierta a Dart
  para rehacer la foto del día nuevo. En el iPhone la línea de tiempo trae
  una entrada por cada inicio y fin de las próximas 12 h, más una cada 30 min.
- **La cuenta regresiva** corre sola, sin gastar batería en repintar.
- **Transiciones:** RemoteViews no tiene animaciones entre estados. Los
  cambios son instantáneos y no se pueden animar sin Glance. En el iPhone,
  WidgetKit anima solo los cambios de texto.
- **Lo que Android no garantiza:** la alarma inexacta puede llegar unos
  minutos tarde, sobre todo en ahorro de batería. En MagicOS puede llegar
  más tarde si Matix no tiene permiso para correr en segundo plano. Lo que
  pasa fuera del widget (una tarea nueva creada en la PC) se ve cuando abres
  Matix o cuando corre el refresco de 30 min, no al instante.

### Lo que no se pudo ver en un teléfono real

No hay emulador ni Xcode en esta máquina. El CI compila el Kotlin, los
layouts y el Swift, y los tests de Dart cubren qué se publica. Falta mirar en
el teléfono:

- cómo queda el calendario de 6 semanas en el 4x4 de tu launcher;
- que la cuenta regresiva arranque a la hora correcta;
- que la ventana de "Poner" aparezca en MagicOS;
- que el repintado de medianoche llegue con el teléfono quieto.

En el iPhone falta todo lo anterior y además el paso manual de la sección 3:
crear el App Group y el bundle id de la extensión en el portal de Apple,
poner `kWidgetsIos = true` y sacar una TestFlight.

### Orden recomendado en tu pantalla de inicio

1. **Siguiente** (4x2), arriba y a mano: lo que toca ahora.
2. **Calendario + urgentes** (4x4): el mes y lo atrasado.
3. **Sueño** (2x2): dormir, despertar y la hora en que te dormiste.
4. **Hoy** (4x3), en la segunda pantalla si ya tienes Calendario.
5. **Anotar** (4x1): capturar en dos toques.

Plata, Agua, Meta y Pregúntale son opcionales, para cuando los uses.

## 7. Rediseño, vista previa y lag (31-dic-2026)

Gian probó la 563 y reportó tres cosas: lag al poner un widget, sin vista
previa en Android y un aspecto poco cuidado. En el iPhone no salen porque la
extensión sigue apagada (§3).

### Sistema visual

- **Un dato grande por widget** (la cuenta regresiva, la plata, la hora, el
  porcentaje), un título y dos tonos de texto. La unidad va a la mitad del
  tamaño del número.
- **Fondo** blanco o azul noche con una luz suave del color del área en una
  esquina. Sueño tiene su cielo de noche y su amanecer.
- **Color por área:** azul para el día, verde plata, teal agua y comida, morado
  metas y sueño, naranja entreno, rojo solo para lo atrasado.
- **Medidas:** 16 dp de margen, 13 sp los rótulos, 15 a 18 sp los títulos, 34 a
  38 dp el dato, botones de 36 a 44 dp y píldora.
- **Tamaños:** chico (2 celdas), ancho y tira de una fila (4x1). Lo que no
  entra se esconde entero; los textos tuyos muy largos terminan en puntos.
- **Vacío y sin datos:** Matix, qué pasa y un botón. Matix sale además en Hoy,
  Sueño y Pregúntale.
- **Iguales en el iPhone**, y con los modos teñido y transparente de iOS 18 en
  adelante los botones pasan a translúcidos para que el texto no se pierda.
- **Entreno** es nuevo: lo que toca hoy, la racha y la semana, con los mismos
  datos de la tarjeta de Hoy. Entrenar abre la app.

### Vista previa

- **Causa.** Las fichas solo tenían `previewLayout`. En el código de Launcher3,
  un selector que no usa `previewLayout` y no encuentra `previewImage` dibuja
  el ícono de la app, que es lo que se veía en Honor. Honor no publica cómo
  funciona el suyo: es una deducción.
- **Arreglo.** Cada ficha trae `previewImage` (`w_previa_*.webp`, el widget de
  verdad pintado con datos inventados, en claro y oscuro) y `previewLayout` con
  la misma imagen. En Android 15+ la app entrega además el widget vivo con
  `setWidgetPreview`, una vez por versión.
- **Cambiar un diseño** pide volver a sacar las imágenes: correr "Galería de
  widgets" (o empujar a una rama `galeria/...`), bajar el artifact y correr
  `python tools/previas_widgets.py <carpeta>`.

### Lag

**Qué lo causaba** (leído en el código; falta confirmarlo en el Honor):

1. Cada refresco hacía unas 90 escrituras seguidas a disco en el hilo
   principal. Ahora es una sola clave (`foto`).
2. Los widgets se armaban en el hilo principal, y el Calendario además buscaba
   más de 160 recursos por nombre. Ahora se arman en un hilo aparte con los
   ids fijos.
3. El lanzador avisa el tamaño varias veces al soltar y cada aviso repintaba
   todo. Ahora solo repinta si el tamaño cambió.
4. Cada refresco mandaba nueve avisos del sistema. Ahora es uno, y no repinta si
   los datos son los mismos.
5. La vista inicial del Calendario tenía cerca de 190 piezas. Ahora todos salen
   con `widget_cargando`, que es casi vacía.

**Medido en el emulador del CI**, con el mismo medidor en el código de antes y
en el nuevo (dos corridas de cada uno):

| | Antes | Ahora |
|---|---|---|
| Publicar los datos (hilo principal) | 797 y 340 ms | 3 y 4 ms |
| Veces que se pinta al soltar uno | 4 (una vez 5) | 1 |
| Último repintado, suma de los nueve | 6.2 s | 3.8 s |

La suma es de la segunda corrida; en la primera falló la medida de un widget.
El primer pintado y el tiempo total del hilo principal no muestran una mejora
clara: varían mucho entre corridas y ahí también cuenta el lanzador de prueba.

**Qué puede seguir demorando:** el primer toque después de un rato arranca el
proceso de la app (en el emulador, cerca de un segundo), y cada botón que sube
datos arranca Flutter en segundo plano. **Qué mirar en el Honor:** si el widget
aparece al soltarlo y si arrastrarlo va fluido, primero con Matix recién
abierta y luego con Matix cerrada. Si sigue lento, `adb logcat -s WidgetsMatix`
muestra cuánto tardó cada pintada.
