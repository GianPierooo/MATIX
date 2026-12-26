# Sonidos y música de Matix

Estado (26-dic-2026):
- **En main:** efectos con audioplayers (etapa C). Estilo **Mixto** por
  defecto (Cálido el día a día, Cristal nivelado para "aparece Matix" y la
  meta), cambiable en Ajustes > Sonidos > Estilo. Callan con el micrófono
  abierto y mientras Matix habla.
- **En la rama `claude/matix-app-ac7897` (rondas 2 y 3):** seis ambientes por
  capas, versión "Para dormir", servicio de Android mientras suenan. Entra a
  main cuando el DIRECTOR avise.
- Nada de esto se ha probado en un teléfono.

## Cómo escucharlas

```
python tools/sonido/sintetizar.py   # efectos (y los ambientes v1, ya no se usan)
python tools/sonido/ambientes_v2.py # capas de los ambientes (ronda 2)
python tools/sonido/ronda3.py exportar  # pulido de la ronda 3 -> app/assets
python tools/sonido/calidad.py      # medidas sin oído de los ambientes
python tools/sonido/muestras_r3.py  # despertar y avisos (solo muestras)
python tools/sonido/pagina_v3.py    # salida/escuchar_v3.html
```

`escuchar_v3.html` es un solo archivo, sin internet, con los audios dentro
(10.5 MB). Se abre en Chrome o Edge. `salida/` no va a git.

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

Los 3 candidatos de la ronda 3 están más abajo. Lo de los canales sigue igual:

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
  repite sin corte. La subida propuesta está en la ronda 3, abajo.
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

## Capa de sonido

Está en `app/lib/core/sonido/`. En el teléfono el motor es
`MotorAudioplayers`; `MotorMudo` solo se usa en las pruebas y en la web.

- **`efectos.dart`:** los 10 efectos, con su grupo, su prioridad y sus
  variantes, y `rutaEfecto(estilo, efecto, variante)`.
- **`reglas_sonido.dart`:** las reglas, puras.
  - No suena nada apagado ni mientras el micrófono está abierto o Matix habla.
  - Nunca suenan dos encima: lo más importante corta y lo demás calla.
  - La meta cumplida suena sola.
  - Tope de 4 en 4 s para guardar, completar, borrar y aparecer.
  - Las variantes se turnan.
- **`sonido_matix.dart`:** `AjustesSonido` (se guarda en el teléfono),
  `SonidoMatix` (`tocar`, `escuchar`, `marcarMicrofono`, `marcarHabla`,
  `cambiarVoz`, `preparar`; si el motor falla tres veces seguidas, la app
  sigue en silencio) y, en la rama, `AmbienteNotifier`.
- **`ambientes.dart` (rama):** el programador de los ambientes, la versión
  para dormir y el servicio de Android.
- **Pruebas:** `test/core/sonido_test.dart`. Una impide que algo fuera de
  `core/sonido/` use el motor directo.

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
  - el dictado va sin sonido, a pedido de VOZ.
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
- El volumen de cada capa se mueve despacio entre -3 y 0 dB, cada 15 a 40 s
  (en la ronda 2 era -4; se achicó en la ronda 3 para que el timbre se mueva
  menos).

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
- Android, además, con un servicio en primer plano (ronda 3, ver abajo).
- **La alarma gana:** ver "Servicio de Android y alarma" en la ronda 3.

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

### Ronda 3 (rama `claude/matix-app-ac7897`)

**Calidad sin oído.** `tools/sonido/calidad.py` decodifica los .m4a que van en
la app, los programa como la app (arranque al azar, cruce, vaivén) y mide 10
minutos. Las metas se fijaron antes de tocar nada. Un cambio de método se
hizo después de ver los primeros números: el tono fijo se mide hasta 6 kHz y
no hasta 8, porque el AAC corta en seco cerca de 7.5 kHz y ese borde parecía
un tono que no está en el sonido.

| Medida | Meta | Qué delata |
|---|---|---|
| Nivel lento (desvío en ventanas de 3 s) | 0.4 a 2.5 dB | plano o que bombea |
| Timbre lento (desvío del centroide) | 3 a 25 % | estático o que se mueve de más |
| Picos (p99 menos mediana, ventanas de 50 ms) | marrón ≤ 3, noche ≤ 6, música ≤ 6, lluvia y mar ≤ 9 dB | golpes que despiertan |
| Golpe (máximo menos mediana) | noche ≤ 9 dB | el peor golpe |
| Aspereza (energía de 2 a 5 kHz) | lluvia y mar ≤ -12, noche ≤ -15, el resto ≤ -20 dB | cansa al oído |
| Tono fijo (línea sobre su tercio de octava) | ruidos ≤ 8 a 10 dB, música ≤ 22 dB | un pito que resalta |
| Correlación estéreo | 0.2 a 0.85 | estrecho o que se cae en mono |
| Caída en mono | ≥ -3 dB | cancelaciones |
| Parlante de celular (400 Hz a 10 kHz) | ≥ -12 dB | desaparece en el parlante |

Antes (ronda 2) y ahora (ronda 3). En negrita, lo que no llega a la meta.

| | Lluvia | Mar | Marrón | Noche | Concentración | Fondo |
|---|---|---|---|---|---|---|
| Nivel lento dB | 0.74 → 1.15 | **4.75** → 1.35 | 0.88 → 0.78 | 1.66 → 1.27 | **3.73** → 2.33 | 1.52 → 1.39 |
| Timbre lento % | 5.7 → 24.8 | **36.3** → **27.3** | 3.1 → 6.0 | 5.6 → **27.4** | 14.8 → 11.2 | 12.2 → 11.9 |
| Picos dB | 4.8 → 3.7 | **12.5** → 3.4 | **4.0** → 2.9 | **11.1** → 3.5 | **7.3** → 4.6 | 5.1 → 5.0 |
| Golpe dB | 8.0 → 5.7 | **14.4** → 5.7 | 5.9 → 4.6 | **17.0** → 5.6 | 10.0 → 6.3 | 7.1 → 6.8 |
| Aspereza dB | **-5.8** → -12.6 | **-4.8** → -19.8 | -33.7 → -28.9 | **-0.4** → -24.5 | -69.9 → -65.8 | -22.4 → -22.5 |
| Tono fijo dB | 4.1 → 3.3 | 2.1 → 1.5 | 2.2 → 3.1 | **17.5** → **11.8** | **48.4** → **47.1** | **34.1** → **36.4** |
| Correlación | **0.09** → 0.32 | 0.78 → 0.25 | **0.00** → 0.54 | 0.69 → 0.49 | **0.90** → 0.77 | **0.13** → 0.45 |
| Caída en mono dB | -2.7 → -1.9 | 0.3 → -1.8 | -3.0 → -1.1 | -0.6 → -1.3 | -0.3 → -0.7 | -2.5 → -1.4 |
| Parlante dB | -3.4 → -5.0 | 0.2 → -6.0 | **-13.0** → -8.6 | -0.7 → -5.2 | -1.6 → -2.2 | -5.8 → -4.8 |

Qué se hizo (`tools/sonido/ronda3.py`, sobre las capas de la ronda 2):
- **Lluvia y mar:** agudos -12 a -14 dB desde 1.8 kHz. Lluvia más estrecha
  y su capa grave +4 dB. Olas y resaca comprimidas; el brillo de la rompiente
  se comprime aparte.
- **Marrón:** paso alto a 60 Hz, graves -5 dB bajo 110 Hz (se oye mejor en el
  parlante), más estrecho, y un vaivén lento de nivel y brillo, como un
  ventilador de verdad.
- **Noche:** sin golpes. Los grillos cerca bajan 29 dB y el coro 16 dB, con
  agudos recortados; cada canto se corre hasta un 6 % de tono. La brisa pasa
  al frente (+5 dB) y más estrecha.
- **Concentración:** más ancha y con compresión lenta.
- **Fondo:** más estrecho.
- Peso de los ambientes: 3.6 MB, igual que antes.

Lo que no llega, y por qué:
- **Tono fijo en concentración y fondo:** son notas a propósito. La medida
  compara cada nota con el silencio que la rodea, así que da 36 a 47 dB. La
  meta de 22 estaba mal planteada para música; no se tocó para forzarla.
- **Tono fijo en la noche (11.8 dB, meta 10):** es el borde de arriba de la
  banda de los grillos. Al correr el tono de cada canto, el borde se corre
  con él. Con los grillos 29 dB abajo no se oye como un pito, pero no está
  medido.
- **Timbre lento en mar y noche (27 %, meta 25):** el centroide es bajo (320
  y 395 Hz), así que un movimiento chico da mucho porcentaje. Lo mueven las
  olas y la brisa, que son el sonido mismo.

**Para dormir.** Interruptor en Ajustes > Sonidos y `iniciar(a, paraDormir:
true)`. En 30 minutos, con curva suave, cada capa baja lo suyo
(`CapaAmbiente.dormirDb`, de -3 a -14 dB). Las capas claras bajan más, así
que el sonido se vuelve más oscuro además de más bajo. Se suma a la bajada
final del temporizador. Curva medida (`salida/dormir_curva.json`):

| | Al empezar | 15 min | 30 min |
|---|---|---|---|
| Lluvia | -25.8 LUFS / 928 Hz | -29.5 / 667 | -32.1 / 408 |
| Mar | -26.1 / 354 | -28.9 / 292 | -31.3 / 231 |
| Marrón | -28.0 / 210 | -31.0 / 204 | -33.7 / 216 |
| Noche | -28.2 / 379 | -30.3 / 329 | -32.8 / 333 |
| Concentración | -27.0 / 479 | -29.7 / 483 | -33.8 / 473 |
| Fondo | -27.0 / 418 | -30.0 / 410 | -32.9 / 369 |

Baja de 5 a 7 dB en todos. Se oscurecen lluvia, mar, fondo y algo la noche.
El marrón y la concentración casi no cambian de timbre: el marrón ya es todo
grave, y la concentración son notas que no se pueden oscurecer sin un filtro.
audioplayers no tiene filtros.

**Mezclar dos ambientes:** no lo recomiendo por ahora. Sube de 6 a 12
reproductores abiertos y la pantalla necesitaría elegir dos ambientes y
mover dos volúmenes. "Fondo suave" y "Para dormir" ya cubren la mezcla más
pedida. Si Gian lo pide, se hace con un tope de suma (-3 dB a cada uno).

**Servicio de Android y alarma.**
- `AmbienteService` (archivo `AmbienteSonando.kt`) es un servicio en primer
  plano de tipo mediaPlayback. Existe solo mientras suena un ambiente. Tiene
  una notificación discreta en un canal propio "Ambientes", de importancia
  baja, sin sonido ni vibración. Muestra la cuenta regresiva (la lleva
  Android) y los botones Pausar o Seguir y Apagar.
- **Sin paquete nuevo:** es código propio, sin `audio_service`.
- **Sin permisos nuevos:** FOREGROUND_SERVICE y
  FOREGROUND_SERVICE_MEDIA_PLAYBACK ya estaban por la alarma, y son normales.
  Si los avisos están apagados, el servicio corre igual y la notificación no
  se ve.
- **La alarma gana.** El tono de `AlarmaService` no pide foco de audio, así
  que el ambiente no se enteraría por el sistema. El servicio mira una vez
  por segundo `AlarmaService.sonando` (solo lectura) y le avisa a Flutter,
  que calla el ambiente en 1 s y no lo vuelve a prender.
- **Propuesta a SUEÑO (no se tocó):** que la alarma pida foco transitorio,
  para que también calle a Spotify.
- **Los avisos** van por sus propios canales y suenan encima del ambiente.
  No se tocó ningún canal.
- **iPhone:** no hace falta el servicio (UIBackgroundModes audio). La alarma
  de iPhone suena por encima. Si el ambiente se calla o no, no está probado.
- Pausar desde la notificación es una pausa de Gian: una llamada que termina
  no la levanta.

**Batería y memoria.** Prueba de 8 h simuladas (paso de 100 ms): siempre 6
reproductores (2 por capa) que se reusan, como mucho 6 sonando a la vez y 3
la mayor parte del tiempo. Al apagar, todos se paran y se sueltan. Con la
pantalla bloqueada es lo mismo: el motor no cambia. El consumo real de
batería no está medido.

**Despertar (propuesta para SUEÑO, no se tocó).** La frase de 8 s en bucle
sube de -30 dB a 0 en 60 s, recta en dB, desde el reproductor de la alarma.
El archivo va parejo. Medido en la muestra: -48.7 LUFS al empezar, -32.4 a
los 30 s y -19.9 a los 60 s. Respaldo: si el archivo no carga o el
reproductor falla, el tono del sistema, como hoy. Muestra:
`salida/r3/despertar_subida.ogg`.

**Sonido propio para avisos (3 candidatos, solo muestras).** Más fuertes y
largos que "guardado", con 2 o 3 golpes, para que se reconozcan en el
bolsillo. Se mide igual para todos: mono en los dos canales. "En el
bolsillo" es con los agudos -6 dB desde 2 kHz y nada bajo 400 Hz.

| | LUFS | Pico | Dura | Golpes | Centroide | En el bolsillo |
|---|---|---|---|---|---|---|
| Campanita (Cristal, quinta que sube) | -13.9 | -3.0 dBTP | 1125 ms | 2 | 1738 Hz | -13.7 |
| Ta-tán (Cálido, cuarta que baja) | -16.5 | -3.0 | 946 ms | 2 | 537 Hz | -16.9 |
| Tres pasos (sube y queda) | -15.7 | -3.0 | 1040 ms | 3 | 1124 Hz | -15.1 |
| Guardado (el de hoy) | -24.0 | -12.0 | 254 ms | 1 | 893 Hz | -23.4 |

Lo de los canales de Android sigue como arriba: lo decide la sesión de avisos.

**Página para escuchar.** `tools/sonido/salida/escuchar_v3.html`, de 10.5 MB.
Por cada ambiente tiene "Ronda 2", "Ahora" y "Para dormir" (con la bajada de
30 min apretada en 1 minuto), además del despertar y los avisos con "En el
bolsillo". Comprobado en el navegador: los 39 audios decodifican con su
largo exacto y sin errores.

**Solo de oído (nadie lo ha escuchado todavía):**
- si la lluvia y el mar, ahora más oscuros, siguen sonando a lluvia y a mar;
- si la noche, casi sin grillos, se siente noche o solo viento;
- si el cruce se nota;
- si "Para dormir" se nota sin despertar;
- cuál aviso se reconoce mejor y si alguno molesta.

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
