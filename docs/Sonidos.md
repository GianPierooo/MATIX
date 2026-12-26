# Sonidos y música de Matix

Estado: **etapas A, B y C hechas**. La app suena con audioplayers. El estilo
por defecto es **Mixto**: Cálido para el día a día y Cristal (nivelado) para
"aparece Matix" y la meta cumplida. Gian todavía no lo confirma de oído, así
que se cambia en Ajustes > Sonidos > Estilo.

## Cómo escucharlas

```
python tools/sonido/sintetizar.py   # crea tools/sonido/salida/ (no va a git)
python tools/sonido/pagina.py       # crea tools/sonido/salida/escuchar.html
```

`escuchar.html` es un solo archivo, sin internet, con los audios dentro. Se
abre en Chrome o Edge. Safari solo abre los ambientes .ogg desde iOS/macOS 17.4.

## De dónde sale el audio

Todo sale de `tools/sonido/sintetizar.py`, por síntesis propia con numpy y
scipy, con semilla fija (repetible). No usa bancos de sonido, ni IA, ni
licencias ajenas, y no descarga nada.

## La familia

- **Tonalidad:** Re mayor pentatónica (Re, Mi, Fa#, La, Si), entre La4 y Re7.
- **Dos estilos con la misma partitura.** Cambia el timbre, no la idea:
  - **Cristal:** copa de vidrio. Parciales inarmónicos (1, 2.32, 4.25,
    6.63) con un "tic" de uña.
  - **Cálido:** marimba con mazo de fieltro, una octava abajo. Parciales
    1, 2, 3.99 y 9.9.
- **Efectos:**
  - aparece Matix, guardado, completado, meta cumplida, error amable y
    borrar;
  - empieza y termina el dictado;
  - conteo y fin del descanso.
- **Variantes:** guardado y completado tienen 3 cada uno (±9 cents y otra
  nota), para que no cansen.
- **Ambientes:**
  - lluvia, mar y pad lento: bucles de 30 s, estéreo;
  - despertar (opcional): una frase de 8 s que se repite.

### Reglas que el script cumple

- **Graves:** paso alto a 250 Hz en efectos y a 90 Hz en ambientes. El
  parlante del celular no da esos graves y solo suman pico.
- **Sin clics:** ataque de 2 a 5 ms y fundido de coseno al final.
- **Volumen parejo por grupo:**
  - efectos frecuentes a -27 LUFS;
  - especiales (meta y fin del descanso) a -23 LUFS;
  - ambientes a -26 LUFS;
  - despertar a -20 LUFS.
- **Pico real:** a lo más -3 dBTP, medido con sobremuestreo x4.
- **Bucles:** se renderizan 3 s de más y la cola se funde sobre la cabeza
  con potencia constante. En el mar, las olas usan ciclos que dividen 30 s
  (7.5, 10 y 15 s).

## Medidas (de `salida/medidas.json`)

"Se oye" es el tiempo hasta que el sonido cae 20 dB bajo su pico. El archivo
es más largo porque trae la cola de sala.

| Efecto | Cristal: se oye / archivo | Cálido: se oye / archivo | Pico real |
|---|---|---|---|
| Aparece Matix | 285 / 515 ms | 257 / 463 ms | -11 a -12 dBTP |
| Guardado (3) | 204–222 / ~470 ms | 110–182 / ~370 ms | -10 a -14 |
| Completado (3) | 213–248 / ~530 ms | 164–223 / ~440 ms | -10 a -12 |
| Meta cumplida | 1122 / 1919 ms | 923 / 1689 ms | -9.5 / -11.3 |
| Error amable | 285 / 536 ms | 241 / 448 ms | -11 a -12 |
| Borrar | 187 / 479 ms | 139 / 375 ms | -10 a -12 |
| Dictado empieza | 214 / 475 ms | 164 / 353 ms | -11 |
| Dictado termina | 234 / 484 ms | 179 / 400 ms | -12 |
| Conteo | 140 / 451 ms | 61 / 329 ms | -8.8 / -7.5 |
| Fin del descanso | 691 / 1477 ms | 520 / 1348 ms | -6 a -7 |

Los sonidos de dos notas (completado, error, dictado) incluyen 45 a 95 ms
entre una nota y otra. Cada nota sola dura de 110 a 200 ms.

**Peso de los efectos:** Cristal 877 KB y Cálido 733 KB, en WAV de 48 kHz
mono. Se dejan en WAV porque se decodifican al instante.

| Ambiente | Sonoridad | Pico real | OGG | Unión: salto / cambio de sonido |
|---|---|---|---|---|
| Lluvia | -26 LUFS | -16.2 dBTP | 437 KB | 0.93x / 1.02x |
| Mar | -26 LUFS | -11.8 dBTP | 409 KB | 0.06x / 0.56x |
| Pad lento | -26 LUFS | -16.8 dBTP | 408 KB | 0.15x / 0.89x |
| Despertar | -20 LUFS | -8.0 dBTP | 66 KB | 0.01x / 3.95x |

Cómo leer la unión:

- **Salto:** el salto de muestra en la unión comparado con el percentil 99
  de los saltos del bucle.
- **Cambio de sonido:** el flujo espectral en la unión comparado con el
  percentil 95 del bucle.
- **Lectura:** un valor de 1 o menos quiere decir que en la unión no pasa
  nada que no pase en cualquier otro momento.
- **Despertar:** marca 3.95x porque la frase vuelve a empezar justo en la
  unión. Es el ataque de la primera nota, no un corte.

**Peso total estimado en la app** (un estilo, los tres ambientes y el
despertar): unos 2.2 MB. El tope orientativo era 4 MB.

## Qué está medido y qué solo se juzga escuchando

- **Medido:**
  - duración, pico real y sonoridad de cada archivo;
  - que no haya graves bajo 250 Hz en los efectos;
  - la unión de cada bucle;
  - que los 31 audios se decodifican en Chrome;
  - que los .ogg dan 30.000 s exactos, o sea que no meten relleno.
- **Solo se juzga escuchando en el teléfono:**
  - si el timbre se siente premium;
  - si los frecuentes cansan después de muchas veces;
  - si "error" suena amable;
  - cómo suenan en el parlante del celular frente a audífonos;
  - si la lluvia y el mar suenan naturales o "sintéticos";
  - si el pad ayuda a dormir.

## Avisos con sonido propio (propuesta, no se tocó nada)

- **Problema en Android:** el sonido de una notificación va atado a su
  canal, y un canal ya creado no cambia de sonido. Hay que crear un canal
  nuevo, por ejemplo `recordatorios_v2` con el sonido en `res/raw`, y borrar
  el viejo. Al hacerlo se pierden los ajustes que Gian le haya dado al canal
  viejo (silencio, importancia).
- **Propuesta:**
  1. Usar el sonido "guardado" del estilo elegido, alargado a unos 400 ms
     para que se distinga en el bolsillo, solo para recordatorios. La alarma
     y los urgentes se quedan como están.
  2. Hacer la migración del canal una sola vez, con aviso dentro de la app.
- **iOS:** el .caf va en el bundle y se nombra en el payload. No tiene
  canales.
- Lo hace la sesión de avisos, con su visto bueno.

## Despertar (recurso para SUEÑO)

- **Archivo:** `salida/ambientes/despertar.ogg`. Es una frase de 8 s que se
  repite sin corte.
- **Volumen:** que el reproductor de la alarma lo suba de a poco (de 0 al
  volumen de alarma en unos 30 a 60 s). No viene horneado en el archivo.
- **Respaldo:** si el archivo falla, suena el tono del sistema, como hoy.
- **Promesa:** no se promete que despierte mejor. La evidencia es poca
  (McFarlane 2020, PLoS ONE: 50 personas, autorreporte).
- **Pendiente:** no se tocaron `sueno/` ni `AlarmaSueno.*`.

## Motor de audio: comparación

Datos de pub.dev, de los repositorios y del código fuente de los paquetes
bajados (`flutter_soloud 5.6.1` y `audioplayers 6.8.1`).

**No medido:** el peso real en el APK. En esta PC no hay Android SDK, así que
no se pudo compilar el APK con cada motor. Hay que medirlo en el CI cuando se
integre.

| | flutter_soloud 5.6.1 (19 dic 2026) | audioplayers 6.8.1 |
|---|---|---|
| Flutter 3.44.1 | Pide Dart >= 3.11 y Flutter >= 3.41: OK | OK |
| Mínimos | Android 21, iOS 13: OK | minSdk 19 en Android, iOS 13: OK |
| Código nativo | C++ compilado con *build hooks*; descarga los códecs Xiph prebuilt en la primera compilación (el CI necesita red) | Kotlin y Swift; en Android usa MediaPlayer y SoundPool |
| OGG en iOS | Sí (trae sus propios códecs) | No (AVPlayer): para iOS habría que dar m4a o wav |
| Bucle sin corte | Sí, con fundido opcional en la vuelta | Su propia guía advierte cortes según formato y plataforma |
| Baja latencia | Sí, en las dos plataformas | Solo Android (SoundPool) |
| Sesión de audio iOS | **No se puede configurar.** Lo verifiqué en el código: `player.cpp` no fija la categoría, así que miniaudio usa la de fábrica, *PlayAndRecord* con *DefaultToSpeaker*. Eso corta el Spotify, no respeta el modo silencio y choca con speech_to_text | `AudioContext` global: *ambient* para efectos (respeta silencio y no corta música), *playback* para música; foco de audio y bajar volumen en Android |
| Pantalla bloqueada | No trae | No trae: con `audio_service` |
| Shorebird | Código nativo: entra solo con una versión completa, no con un patch. No hay documentación de que Shorebird soporte *build hooks*; habría que probarlo | Código nativo: entra con una versión completa |
| Ritmo de cambios | 5.0 en septiembre, cambios de comportamiento en 5.4 y 5.6: hay que fijar la versión exacta | Estable; 7.0 en desarrollo |

**Recomendación**

- **Efectos: audioplayers**, con la sesión *ambient* y SoundPool en Android.
  Respeta el silencio y no corta el Spotify de Gian, que eran requisitos.
  Con soloud, cumplir eso exigiría código nativo propio para cambiar la
  categoría.
- **Ambientes:** antes de decidir, probar en el teléfono si el bucle se corta.
  Si se nota en iOS, la salida natural es `just_audio`, que hace bucles sin
  corte (LoopingAudioSource) y se lleva con `audio_service` para la pantalla
  bloqueada. Eso queda como propuesta, sin medir.
- **Etapa B:** la capa de sonido (reglas, prioridades, límite de frecuencia y
  preferencias) va independiente del motor, detrás de una interfaz. Se puede
  hacer y probar sin agregar dependencias. Entonces ni `pubspec.lock` ni la
  próxima versión cambian hasta que Gian elija.

## Capa de sonido (etapa B)

Está en `app/lib/core/sonido/` y funciona con cualquier motor. Hoy el motor es
`MotorMudo` y no hay dependencias nuevas.

- **`efectos.dart`:** los 10 efectos, con su grupo, lo que ocupan al oído
  (medido), su prioridad y sus variantes. También
  `rutaEfecto(estilo, efecto, variante)`, que da algo como
  `assets/sonido/cristal/completado_2.wav`.
- **`reglas_sonido.dart`:** las reglas, puras.
  - No suena nada apagado ni mientras dictas o Matix habla.
  - Nunca suenan dos encima: lo más importante corta y lo demás calla.
  - La meta cumplida suena sola.
  - Tope de 4 en 4 s para guardar, completar, borrar y aparecer. El conteo
    y el dictado no tienen tope.
  - Las variantes se turnan.
- **`motor_sonido.dart`:** la interfaz `MotorSonido` (preparar, tocar,
  detener) y `MotorMudo`.
- **`sonido_matix.dart`:**
  - `AjustesSonido`: interruptor general, efectos y volumen; viene encendido
    con volumen 0.35 y se guarda en el teléfono.
  - `SonidoMatix`: `tocar`, `escuchar` para Ajustes, `cambiarVoz` y
    `preparar`. Si el motor falla tres veces seguidas, se da por caído y la
    app sigue en silencio.
  - Los proveedores `ajustesSonidoProvider` y `sonidoMatixProvider`.
- **Pruebas:** `test/core/sonido_test.dart` (14). Una de ellas impide que
  algo fuera de `core/sonido/` use el motor directo.

## Integración (etapa C)

### Estilo y nivelación
- Hay tres estilos: **Mixto** (por defecto), **Cálido** y **Cristal**. Están en
  `EstiloSonido` (`efectos.dart`); `carpeta(efecto)` elige la carpeta de assets.
- En Mixto, "aparece" y "meta" de Cristal se nivelan para convivir con Cálido.
  Lo hace `exportar_app()` en `tools/sonido/sintetizar.py`:
  - **Brillo** (centroide espectral) con paso bajo a 5.2 kHz:
    - aparece: de 2753 a 2233 Hz;
    - meta: de 3394 a 2493 Hz;
    - las mismas piezas en Cálido rondan 2045 Hz.
  - **Volumen:** aparece baja 1 LU (-28 LUFS) porque suena a menudo. Meta se
    queda en -23 LUFS: es especial y debe destacar.
- Peso en la app:

  | Carpeta | Peso |
  |---|---|
  | `calido/` (24 kHz) | 367 KB |
  | `cristal/` (32 kHz) | 585 KB |
  | `mixto/` | 152 KB |
  | `ambientes/` (3 m4a de 96 kbps) | 1.07 MB |

- Mixto solo agrega 152 KB a Cálido. Ofrecer los tres estilos para elegir
  suma unos 1.1 MB de efectos más 1.07 MB de ambientes, es decir, **unos
  2.2 MB de assets**. El peso real del APK se mide en el CI (ver abajo).
- Los WAV de la app se remuestrean: Cálido no pasa de 7 kHz y Cristal no pasa
  de 11 kHz, así que no se pierde nada audible.

### Motor (`motor_audioplayers.dart`), audioplayers 6.8.1 con versión exacta
- **Sesión de los efectos:**
  - iOS: categoría *ambient*. Ya se mezcla con otras apps, así que no corta
    Spotify, y respeta el modo silencio. Hasta el 26-dic también pedía
    *mixWithOthers*, que iOS no acepta con *ambient*, y se arregló.
  - Android: uso *assistanceSonification*, sin pedir foco.
- **Reproducción:**
  - Android usa baja latencia (SoundPool).
  - iOS usa un reproductor precargado por archivo.
  - Todo se precarga 2 s después del arranque, sin demorar la app.
- **Voz:** con la voz activa no se toca la sesión. Al volver a `libre` se
  reafirma la sesión de efectos.
- **Si el motor falla tres veces seguidas,** la capa se da por caída y la app
  sigue en silencio.

### Enganches
- `Tacto.exito([efecto])` suena "guardado" por defecto. Pasan
  `EfectoMatix.completado`:
  - el check de tareas (`check_matix.dart`);
  - registrar una serie en el entreno;
  - sumar un vaso de agua.
- `Tacto.fuerte` suena "borrar". `Tacto.ligero` no suena.
- `celebrar()` toca la meta, y la regla de la capa calla el éxito que coincide.
- En entreno y box, los avisos de fin de descanso y de cambio de fase suenan
  con `avisoSonoro(finDescanso)`; los "últimos segundos" del box, con
  `avisoSonoro(conteo)`. Si la capa no está o se cayó, suena el sonido del
  sistema de antes.
- `SonidoMatix.global` se pone en `main.dart`. Así Tacto y celebrar no
  necesitan `ref`.
- **Micrófono:** `main.dart` escucha `DictadoNativoService.microfonoAbierto`
  y llama a `SonidoMatix.marcarMicrofono`. Mientras esté abierto nada suena y
  el ambiente se pausa. Dictando gana sobre hablando, así que un "libre"
  tardío no lo pisa. Al soltarlo se reafirma la sesión y hay 300 ms de margen
  antes del primer efecto (estimado de VOZ, sin medir).
- **Voz de Matix:** también escucha `VozDispositivoFlutterTts.hablando`
  (vale para todas las voces de la app) y llama a `marcarHabla`. Mientras
  Matix habla, los efectos callan.
- **Dictado sin sonidos de empezar ni terminar:** basta la vibración
  (pedido de VOZ: no se pierde la primera palabra).

### Pendiente de otras zonas (no se tocaron)
- **asistente/ y captura/:**
  - "aparece Matix" al abrir el chat;
  - "error amable" en los fallos que se le muestran a Gian;
  - "dictado inicio/fin" junto al micrófono.
- **VOZ:** llamar a `SonidoMatix.global?.cambiarVoz(...)` desde el dictado y
  el TTS.
- **hoy/, sueno/, avisos/ y agenda** usan `Tacto.exito/fuerte` y ya suenan
  sin cambios. Si alguna no debe sonar, que esa sesión use `Tacto.ligero`.

### Ambientes v2 (vuelta 2, en la rama `claude/matix-app-ac7897`; entra después de la próxima versión)
Se sintetizan con `tools/sonido/ambientes_v2.py` y el motor está en
`ambientes.dart`.

**Cómo se evita que se note el bucle.**
- Cada ambiente tiene 1 a 3 capas de largos distintos.
- Cada vuelta de cada capa arranca en un punto al azar de su archivo. Cada
  capa es un ciclo: lo que se pasa del final entra por el principio, así que
  sirve cualquier punto.
- Cada vuelta se funde 1.5 s con la anterior, en potencia constante y con
  dos reproductores.
- El volumen de cada capa se mueve despacio entre -4 y 0 dB, cada 15 a 40 s.

**Cómo se hizo más natural.**
- **Lluvia:** miles de impactos chicos por segundo en vez de ruido filtrado.
  Las gotas son burbujas que suben de tono (Minnaert) o golpes en hojas,
  cerca y lejos.
- **Mar:** olas sueltas de 7 a 12 s. Cada una sube, rompe (el filtro se
  abre) y se lava, con espuma que llega después. Debajo hay resaca y un rumor
  de fondo.
- **Noche:** grillos con su propio ritmo y pausas, tres cerca y 18 lejos,
  más una brisa que se mueve despacio.
- **Ruido marrón:** grave y parejo, en dos capas, con un aire leve.
- **Concentración:** pocas notas cálidas por capa, en capas de 19, 23 y
  29 s que se desfasan (como los bucles de música ambiental), así que no
  coinciden igual en horas.
- **Fondo suave:** el pad de acordes, más voces altas lentas de la
  pentatónica y aire.
- **Estéreo** en todo: canales decorrelacionados y paneo por evento.

**Medido** (`salida/ambientes_v2.json`). Mezcla de 60 s armada como la app.
Repetición en 8 h con el mismo programador: cuántos tramos de 10 s seguidos
ya habían sonado igual, contando todas las capas a la vez.

| Ambiente | Capas | LUFS | Pico dBTP | Peso | Tramos de 10 s repetidos (v2) | Igual en v1 |
|---|---|---|---|---|---|---|
| Lluvia | 19 s, 31 s, 43 s | -27.2 | -3.0 | 715 KB | 22 de 28791 | 28736 |
| Mar | 37 s, 23 s, 41 s | -26.0 | -9.8 | 780 KB | 32 de 28791 | 28736 |
| Ruido marrón | 23 s, 17 s | -28.0 | -13.8 | 227 KB | 2777 de 28791 | 28736 |
| Noche tranquila | 29 s, 37 s, 47 s | -28.0 | -10.2 | 820 KB | 37 de 28791 | 28736 |
| Concentración | 19 s, 23 s, 29 s | -27.0 | -14.2 | 531 KB | 23 de 28791 | 28736 |
| Fondo suave | 30 s, 41 s, 17 s | -27.0 | -17.3 | 569 KB | 20 de 28791 | 28736 |

- v1 repetía el 99.8 % de los tramos.
- Con tres capas, lo que queda (menos del 0.2 %) son coincidencias de un
  segundo por redondeo, no un tramo reconocible.
- El marrón repite más porque son dos capas de ruido sin rasgos: ahí el oído
  no tiene nada que reconocer.
- Ambientes: 3.6 MB. Todo el sonido: 4.8 MB (tope de 6 MB, con prueba).
- APK release x64 en el CI (rama `prueba/peso-sonido-v2`): 28 056 KB.
  Son +2 660 KB sobre la etapa C y +4 916 KB sobre la app sin sonido.

**Solo de oído, sin juzgar todavía.** Si suenan premium, sobre todo la
noche y la concentración, y si el cruce se nota. Si alguno no llega, se
saca: no es caro quitarlo.

**Apagado.**
- Temporizador de 15, 30 o 60 min, o toda la noche (se corta a las 10 h).
- Al final baja suave durante 90 s, con prueba.
- Sigue con la pantalla bloqueada:
  - iOS: `UIBackgroundModes audio`, agregado en Info.plist.
  - Android: `stayAwake`, con el permiso WAKE_LOCK que ya existía.
- **No está:** un servicio en primer plano de Android. Algunos Android (como
  Honor) pueden cortar el audio tras mucho rato con la pantalla apagada.
  Agregarlo pide un servicio nuevo y su notificación, y queda como decisión
  aparte.
- **La alarma:** SUEÑO le pasa un temporizador que termina antes, o lo
  detiene con fundido. En Android la alarma va por el canal de alarma; en
  iPhone, AlarmKit suena por encima.

**Convivencia (qué pasa en cada caso).**

| Caso | Efectos | Ambiente | Cómo se comprobó |
|---|---|---|---|
| Spotify o YouTube sonando | No lo cortan ni lo pausan. iOS: *ambient*. Android: sin pedir foco. | Al iniciarlo pausa la otra música: es lo que Gian puso. | Prueba de la configuración y lectura del código nativo de audioplayers (FocusManager) |
| Llamada | El sistema los calla. | Se pausa y sigue al colgar. | Prueba con una sesión falsa. Falta el teléfono. |
| Audífonos o bluetooth que se desconectan | No aplica. | Se detiene: no salta al parlante de noche. | Prueba con una sesión falsa. Falta el teléfono. |
| Interruptor de silencio del iPhone | Callan. | Suena, porque lo pidió Gian. | Prueba de la configuración. Falta el teléfono. |
| No molestar | Suenan: no silencia el audio de las apps. En Android, "silencio total" calla todo. | Suena. | Comportamiento del sistema, sin prueba propia |
| Dictado | Callan (regla de la capa). | Se pausa y vuelve solo. | Pruebas |
| Matix hablando | Callan. | Baja a un tercio. | Pruebas |
| Volver de segundo plano | La sesión de efectos se reafirma al soltar la voz y al terminar un ambiente. | Siguió sonando. | Prueba de reafirmar |

audio_session 0.2.4 (versión exacta) manda el foco, las llamadas y los
audífonos. No pide permisos nuevos.

**Efectos: menos es más.** Un día normal (estimado, no medido en el
teléfono) son unos 30 a 40 sonidos:
- completar tareas y vasos de agua: 10 a 20 "completado";
- guardar o crear: unos 10 "guardado";
- borrar: 1 a 3;
- celebrar: 1 a 3 "meta".

Los días de entreno se suman unos 15 "fin del descanso".

Se quitaron estos (siguen vibrando):
- empezar el box: la campana del round ya avisa;
- registrar una serie: el fin del descanso ya avisa;
- mantener presionado un día en el calendario: abría un evento con el
  sonido de "borrar".

Mantener presionado el botón central ahora suena "aparece Matix", porque
abre el chat.

**Para otras zonas (no se tocaron):**
- **HOY:** el "Hecho" y el completar del resumen deberían pasar
  `Tacto.exito(EfectoMatix.completado)`; hoy suenan "guardado".
- **SUEÑO:** agregar el atajo al panel rápido (`FichaPanel.agregada`) podría
  ir sin sonido, con `Tacto.exito(null)`.
- **Chat (matix/):** queda igual; "guardado" al guardar algo desde el chat
  calza.

**Página para escuchar.** `tools/sonido/pagina_v2.py` genera
`tools/sonido/salida/escuchar_v2.html`: un archivo de 8 MB que funciona sin
internet.
- Trae los efectos en Mixto, Cálido y Cristal.
- Cada ambiente tiene un botón "antes" y otro "después" (el nuevo), con
  temporizador. El "después" corre en el navegador el mismo programador
  que la app.

### Peso del APK
- `arranque-android.yml` escribe el peso del APK release x64 en el resumen
  del run.
- Medido el 26-dic con el APK release x64 del CI:

  | Versión | Peso |
  |---|---|
  | main sin sonido | 23 140 KB |
  | con la etapa C | 25 396 KB |
  | **Diferencia** | **+2 256 KB** |

  Son los assets más el motor nativo de audioplayers. Las dos compilaciones
  abrieron bien en el emulador.

### Plan que tenía la etapa C (hecho; queda como registro)

1. Agregar audioplayers con la versión exacta fijada. Escribir
   `MotorAudioplayers`:
   - iOS: `AudioContextIOS` en categoría *ambient* (ya mezcla);
   - Android: sin foco y con uso *assistanceSonification*;
   - SoundPool (baja latencia) para los efectos;
   - no tocar la sesión mientras la voz no esté libre.
   Este paso cambia `pubspec.lock`, así que pide una versión completa.
2. Copiar los WAV del estilo elegido a `app/assets/sonido/<estilo>/`.
3. Enganchar `Tacto.exito`, `Tacto.fuerte` y `celebrar()`, nunca
   `Tacto.ligero`. Conectar el dictado y la voz de Matix a `cambiarVoz`
   (VOZ ya está avisado).
4. Ajustes > Sonidos con "Escuchar" en cada efecto.
