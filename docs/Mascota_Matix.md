# Matix, el personaje: poses, animaciones y dónde sale

Pedido de Gian (16-dic-2026): usar la cara de Matix que ya existe en
Logimatix, adaptada a la app. Lo que sigue es el análisis y el plan.

## De dónde viene y qué se tomó

Fuente: `public/matix/` del repo de Logimatix (PR 210). Trae 7 poses en WebP
con transparencia (64 a 512 px), 5 videos mp4 y el `matix.js` que los
reproduce.

- **Es el mismo personaje** que ya usaba la app: esfera de vidrio violeta en
  dos tapas, visor oscuro, luz cian en el corte y ojos cian. Los 5 PNG de
  `app/assets/mascota/` salieron de la misma serie.
- **Qué faltaba en la app**: las poses sorpresa y visor-vacio, y los 5 videos
  (entrada, saluda, explica, piensa y celebra).
- **Qué estaba mejor hecho allá**: las poses vienen todas del mismo encuadre
  (Matix siempre en el mismo sitio y del mismo tamaño), en WebP liviano; y la
  forma de reproducir (imagen fija de respaldo, video solo cuando se ve, nada
  con "reducir movimiento").
- **Claro y oscuro**: el vidrio violeta con borde cian se lee bien sobre los
  dos fondos de la app (`#F5F7FB` y `#0B0F1A`). En claro, Logimatix le pone
  una sombra suave para que no flote pegado; aquí no hace falta en tamaños
  chicos.
- **Videos**: no traen transparencia. Son H.264 en **fondo verde croma**
  (720 px, 24 cps, 5 s; celebra en 900 px porque salta fuera del cuadro).
  Logimatix quita el verde en vivo con WebGL. En la app el verde se quita
  **una sola vez, al generar los assets** (`tools/mascota/generar_mascota.py`),
  y se guardan como WebP animado con alfa. Así no hace falta plugin de video
  ni shader, funciona igual en Android, iOS y web, y se ve el fondo real de
  cada pantalla detrás de Matix.
- **Limpieza**: solo se copió el personaje. No vienen textos de negocio, logos
  de Logimatix ni datos de clientes (ni `demo.html`, ni `matix.js`, ni los
  textos de la guía). Revisado cuadro por cuadro en una hoja de contacto.

## Peso

| Qué | Antes | Ahora |
|---|---|---|
| Poses fijas | 5 PNG, 560 KB | 7 WebP de 384 px, 145 KB |
| Animaciones | — | 5 WebP animados, 15 cps, ~1,8 MB |

El APK sigue lejos del tope de 50 MiB (hoy unos 29 MB).

## Dónde sale cada pose o animación

| Pose o animación | Tipo | Dónde |
|---|---|---|
| entrada | animación, una vez | Bienvenida, paso 1: aparece y luego saluda |
| saluda | animación, una vez | Bienvenida, paso 1, después de entrar; al abrir Pregúntale a Matix |
| explica | animación, una vez | Bienvenida, paso 2 (cómo anotar) y estados vacíos grandes |
| piensa | animación, en bucle | Bienvenida, paso 3; mientras algo se procesa, si el tamaño da |
| celebra | animación, una vez | Celebraciones (todo lo de hoy hecho, metas, rachas) y bienvenida, paso 4 |
| normal | fija | Botón central de la barra, tips, respaldo de todo |
| feliz | fija | Saludo de Hoy, listas al día |
| piensa | fija | Hoja de anotar, búsqueda |
| celebra | fija | Respaldo de la celebración |
| sorpresa | fija | Avisos que piden atención (lo vencido, la bandeja) |
| duerme | fija | Sueño y el Cierre de noche, Hoy de noche |
| visor-vacio | fija | Estados vacíos de "no hay nada aquí" |

"Pregúntale a Matix" (el asistente sin IA, encendido desde el 16-dic) abre
con Matix saludando una vez (`respuesta_asistente_widgets.dart`).

## Cómo se reproduce (`MatixAnimado`)

- Igual que `matix.js`: cada estado tiene una animación y una pose fija.
  La pose fija se ve primero y la animación entra con un fundido corto
  cuando su primer cuadro está listo.
- Encadena: entrada termina y pasa a saluda; las de "una vez" terminan en su
  pose fija. Avisa al terminar (`alTerminar`).
- Pose fija en vez de animación si: "reducir movimiento" está activo
  (`menosMovimiento`), Matix mide menos de 64 px, la pestaña no se ve
  (`TickerMode`), o la animación falla al cargar.
- Los cuadros se decodifican de a uno fuera del hilo de la UI y la animación
  se suelta al salir de la pantalla. `MatixAnimado.precargar` deja los bytes
  listos antes (la bienvenida precarga entrada y saluda).
- No es invasivo: las animaciones no se repiten solas salvo piensa, y la
  presencia flotante sigue con su dosificación (`dosificacion.dart`).

## Ícono de la app, splash y notificaciones (16-dic-2026)

Revisado todo lo de Matix en el repo de Logimatix (`public/matix/`,
`docs/marca/matix/index.html` y `rig.html`) y el brand kit de Logimatix. El
brand kit es solo de la marca Logimatix (hexágono, logotipo, fuentes): no se
usa nada de ahí. De la guía de Matix se toma el personaje, sus colores y su
ícono plano para tamaños chicos.

Lo que había: en Android, el ícono por defecto de Flutter; en iPhone, una
estrella azul vieja; el splash nativo en blanco; y las notificaciones usaban
el ícono de la app como ícono chico (Android lo muestra como un cuadro
blanco). Todo eso era peor que Matix, así que se cambió:

| Pieza | Ahora |
|---|---|
| Ícono Android | Adaptativo: fondo violeta profundo a `#0B0F1A`, Matix normal en 56 dp con sombra suave, y capa monocromo (silueta plana) para los íconos temáticos de Android 13+. `ic_launcher.png` de respaldo con esquinas redondeadas. |
| Ícono iPhone | El mismo dibujo, sin transparencia, en todos los tamaños de `AppIcon`. |
| Splash Android | Matix sobre `#6B4FD8` (el morado del arranque de Flutter, `moradoFuerte`), en Android 12+ con `windowSplashScreen*` y antes con `launch_background`. Sin salto de color al entrar a la app. |
| Splash iPhone | `LaunchImage` con Matix de 120 pt sobre el mismo morado. |
| Ícono de notificación | `@drawable/ic_stat_matix`: la silueta plana de la guía (dos tapas, visor hueco, dos ojos), en vector. `res/raw/keep.xml` evita que el recorte de recursos lo quite. |
| Bienvenida | Matix animado (ver arriba). |

Colores de acento: la guía de Matix usa violeta (`#7C3AED`, `#6D28D9`,
`#4C1D95`) y cian (`#22D3EE`). La app ya usa ese mismo par (`purple` y
`teal` de `matix_colors.dart`), con contraste AA medido en claro y en
oscuro, así que la paleta de la app no se toca.

Regenerar: `python tools/mascota/generar_iconos.py <carpeta con public/matix>`.

## Widgets de inicio

Hecho por WIDGETS (277d84f). Pose en cada widget:

| Widget | Pose |
|---|---|
| Hoy | feliz por defecto; sorpresa si hay algo atrasado; celebra si ya no queda nada de hoy; duerme en la noche del horario de sueño; visor-vacio sin datos |
| Sueño | duerme |
| Pregúntale (solo Android) | feliz |

Dart publica `hoy_pose` y las dos noches del horario de sueño. El lado nativo
solo decide la noche y el "todo listo" que viene de la cola.

Las imágenes son PNG de 144 px (unos 7 KB cada uno), exportadas desde
`app/assets/mascota/`:
- Android: `res/drawable-nodpi/w_matix_{feliz,sorpresa,celebra,duerme,visor_vacio}.webp (216 px)`.
- iPhone: `app/ios/MatixWidgets/Assets.xcassets` (`MatixFeliz`, `MatixSorpresa`,
  `MatixCelebra`, `MatixDuerme`, `MatixVisorVacio`).

Si cambian las poses, hay que volver a exportar estos PNG (a 144 px y
cuantizados): ver `docs/Widgets.md`, sección 4, punto 6.

## Regenerar

```
python tools/mascota/generar_mascota.py <carpeta con los archivos de public/matix>
```
