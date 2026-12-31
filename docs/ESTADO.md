# Estado de Matix

> **ESTADO: Matix 1.0 — TERMINADA (8 de junio de 2026).**
> Tag de versión: `v1.0.0`. La rama `main` queda en modo mantenimiento de la
> 1.0 hasta arrancar formalmente la 2.0.
>
> **PRODUCCIÓN (2-dic-2026): el cerebro está CAÍDO.** Railway responde
> "Application not found" (servicio inexistente). Supabase estuvo pausado
> desde ~julio (el keep-alive fallaba y GitHub lo desactivó); se restauró el
> 2-dic con los datos intactos. Rumbo decidido: Matix sin servidor propio y
> sin IA → `docs/Plan_Sin_Servidor.md`.
>
> **ANDROID NO ABRÍA (26-dic-2026):** desde AGP 9, R8 quitaba el constructor
> de `WorkDatabase_Impl` y la app release se cerraba al arrancar (vista en la
> 488). Arreglado en `proguard-rules.pro` y `gradle.properties`.
> `.github/workflows/arranque-android.yml` abre el APK release en un emulador
> (Android 16) y bloquea la publicación completa si la app se cierra.
>
> **CUERPO QUE TE DICE QUÉ HACER HOY (31-dic-2026):** Entreno abre con una
> propuesta lista (trote al parque, barras y lo que les falta: empuje, piernas,
> abdomen, movilidad), sin elegir plan. Cambia con lo último que hiciste, cómo se
> sintió, el sueño, la agenda y píldoras de un toque (15/30/45 min, cansado, en
> casa, solo barras, solo trote, hoy no puedo) y dice por qué. La salida en vivo
> junta trote, series y sensación en una sesión; "Ya lo hice" no inventa
> repeticiones. Comida sugiere platos peruanos sencillos con las cifras del
> catálogo, se registran con un toque y aprende por conteo. Las pestañas llevan su
> dato y las listas ya no quedan bajo la barra de Android. Reglas y fuentes en
> `docs/Ejercicio_Apps_Pro.md`. Migración 0126. Sin probar en el teléfono.
>
> **MODO CAMA MÁS VIVO Y OÍDO DEL IPHONE (28-dic-2026):** el dictado del iPhone
> (`DictadoNativoService`, toda la app) escucha de corrido, sin reabrir el
> micrófono a los 4 s, con el reconocedor normal de Apple (el audio va a Apple,
> como el dictado del teclado) y el del teléfono de respaldo; "Te escucho" sale
> solo con el micrófono abierto y se ve lo que va entendiendo. Modo cama: respirar
> juntos, aflojar el cuerpo, relatos, "ayúdame a dormir" de corrido, sonidos por
> voz, cielo de noche y pantalla que cambia con la hora (`docs/Modo_Cama.md`).
> Sin probar en iPhone real.
>
> **INGLÉS EN 60 DÍAS Y HÁBITOS QUE AGUANTAN (28-dic-2026):** sección Inglés en
> Vida (`features/idiomas/`), sin IA: 300 frases propias por temas (5 nuevas al
> día), repaso espaciado con reglas fijas (1, 2, 4, 8, 16, 30 y 60 días), "Repite
> conmigo" (voz y dictado del teléfono en `en-US`; marca qué palabras reconoció, no
> califica la pronunciación), "Tu minuto" (se graba un minuto por semana; el audio
> queda solo en el teléfono) y "Qué escuchar" con cuánto entendió. La práctica
> diaria es una meta de hábito con clave `ingles`: de ahí salen racha y avisos.
> Hábitos (todos): "después de", versión mínima y hora de aviso propias; los de
> todos los días perdonan uno por semana, empezar a media semana ya no nace "en
> riesgo", si ayer falló avisa "que no sean dos seguidos" y quedan programados los
> avisos de los dos días siguientes aunque no abra la app. Migración 0125. Vuelven
> al pubspec `record` y `path_provider`. Sin probar en teléfono: voz y dictado en
> inglés, y la grabación.
>
> **MATIX APRENDE, MOTOR COMÚN (26-dic-2026):** `core/aprender/` cuenta lo que
> repites, sin IA: con dos veces lo ofrece y con tres lo deja puesto a la vista; si
> lo cambias, baja. Plata nunca se decide sola. Dos primeros usos: Anotar gasto
> ofrece la categoría y la cuenta de siempre de cada comercio (la cuenta ahora se
> ve y se cambia ahí), y Nueva tarea pone la hora a la que de verdad terminas cosas
> así en vez de las 9. "Lo que Matix sabe de ti" (en Más y en Atajos) reúne lo
> aprendido, con el porqué, corregir, olvidar una o todo y pausar. En una persona
> inventada de 60 días acertó 93 % en categoría, 88 % en cuenta y 83 % en hora. Sin
> migraciones. Sin probar en teléfono. Hoy muestra una frase por semana, un solo día.
> Detalle y cómo se conecta otra área: `docs/Aprender_Sin_IA.md`.
>
> **SIN IA DE VERDAD, LIMPIEZA (26-dic-2026):** se borró el código viejo de IA
> que estaba apagado (unas 21 000 líneas): `cerebroActivo`, `chatIaActivo` y el
> interruptor por sección ya no existen; `MatixClient` y los repositorios HTTP
> del cerebro tampoco, todo va directo a Supabase. Fuera briefing y cierre
> viejos, cámara en vivo, modos, nudges (queda `kMaxNudges`), proactividad,
> Spotify, mascota, modelo, Sobre mí, manos libres, wake word, voz en la nube,
> Whisper, adjuntar documento o audio en el chat, acción en la PC, notis
> proactivas, rollover y pendientes de confirmar. La voz es solo la del
> teléfono (dictado y TTS). Los botones de la notificación usan las RPC de
> Supabase. Fuera del pubspec: `record`, `audioplayers` y `path_provider`.
> `test/core/sin_ia_test.dart` falla si `app/lib` o `supabase/functions`
> nombran a un proveedor de IA o llaman a un host fuera de los permitidos.
> En Android (27f1a98) salieron el servicio de accesibilidad, las burbujas
> flotantes, el canal de acciones de teléfono y los permisos SYSTEM_ALERT_WINDOW,
> FOREGROUND_SERVICE_MICROPHONE y READ_MEDIA_*; READ_CONTACTS se queda por el
> adjunto Contacto del chat.
> La carpeta `cerebro/` y las tablas de la base se quedan (borrarlas lo decide
> Gian).
>
> **PAGOS, DEUDAS CON FECHA Y METAS DICHOS (26-dic-2026):** "mañana pago 80 de
> internet" crea el pago de Plata con su aviso (reconoce el que ya existe), "le
> debo 50 a Luis para el viernes" guarda el vencimiento y "quiero ahorrar 500 para
> marzo" muestra la meta antes de guardarla. La hoja de anotar dice qué guardó y
> para cuándo. Detalle en `docs/Asistente_Sin_IA.md`, 15. Sin probar en teléfono.
> Segunda vuelta (26-dic): completa lo sobreentendido ("le presté 20 a Ana y 30 a
> Luis") y, si un monto o un día no cuadra, muestra lo entendido y no guarda hasta
> el sí. Medido a ciegas en tres bancos de 120 frases: 81,7, 76,7 y 80,8 %, con 6,
> 3 y 4 errores graves; no llega al 90 % buscado. Ya corregidos: 95,0, 95,0 y 95,8 %.
> Tarjeta antes de guardar (26-dic): pagos, deudas y metas dichos se ven con monto,
> fecha y sentido ("Tú le debes a Luis") y no se escriben hasta Guardar o "sí", en
> el chat y en la hoja. Sin contestar, la tarjeta espera en Matix y sale en Hoy. Se
> apaga en Lo que Matix sabe de ti, "Confirmar pagos y deudas antes de guardar". Sin probar en teléfono.
>
> **CUENTAS ENTRE VARIOS (26-dic-2026):** «entre Ana y yo le debemos 200 a
> Luis», «Luis y Ana me deben 100» y «pagué 90 de la cena, somos tres» salen en
> tarjeta; si no dijiste el reparto, lo pregunta. A ciegas, deudas entre varios
> de 10 % a 42,5 % bien y en silencio de 11 a 4; relatos con dos cosas juntas
> casi igual (22,5 % a 25 %). Falta probarlo en el teléfono. Detalle en
> `docs/Asistente_Sin_IA.md`, 16.

> **CONFIANZA Y RELATOS (26-dic-2026):** la voz mide cuánto de lo dicho quedó
> explicado. Si cuadra guarda con Deshacer, si no lo muestra antes, y si no lo
> entiende lo deja en Apuntes como «Por revisar». Lo largo sale en una lista
> para marcar. Errores en silencio a ciegas, por cada 60: cortas de 2 a 1,
> relatos de 17 a 3. «Me levanto a las 5» pone la alarma y un trámite a las
> nueve es de la mañana. «Mil 200» ya se guarda como 1200. `speech_to_text` sigue en la versión estable. Detalle en
> `docs/Asistente_Sin_IA.md`, sección 16. Sin probar en el teléfono.
>
> **HÁBITOS EN LA HOJA, DEUDAS AL REVÉS Y QUITAR ALARMAS (28-dic-2026):** la hoja de anotar
> entiende los hábitos igual que el chat, con Deshacer. «Es al revés, ella me debe a mí»
> voltea la deuda recién anotada; si duda, pregunta. Matix no puede quitar una alarma del
> Reloj: lo dice y abre el Reloj (en iPhone, dice que sigue puesta). A ciegas, en 60 frases
> nuevas, de 10 a 42 bien y en silencio de 3 a 2. «Me debe doce cincuenta» ya es 12.50.
> Trae código nativo de Android: pide versión nueva, no parche. En `main`, sin publicar ni
> probar en el teléfono; el CI ya compiló el APK.
>
> **HÁBITOS, SUEÑO Y ALARMA POR VOZ (28-dic-2026):** en el chat, «ya hice inglés», «ayer
> no leí», «avísame a las 9 para leer» y «ponme inglés» marcan el hábito, lo dejan sin
> marcar, le cambian la hora o abren Inglés; si duda, pregunta. Se corrige lo recién
> anotado («no, fue ayer», «eran dos», «mejor a las 5 y media»). A ciegas, en 150 frases
> nuevas, de 58 a 114 bien y en silencio de 24 a 16; tras arreglar esas causas, 130 y 2,
> ya vistas. «Gasté doce cincuenta» ya no se guarda como 62. En `main`, sin publicar ni
> probar en el teléfono.
>
> **DEUDAS ENTRE VARIOS, SEGUNDA RONDA (27-dic-2026):** varias personas cada una con su
> monto, dólares y muchas más formas de decirlo. A ciegas entiende 60 % (antes 30 %) y lo
> mal guardado sin aviso baja de 14 a 6 de 50. Los relatos con dos cosas casi no
> mejoran con frases nuevas (34 a 42 %) y salen en tarjeta. En `main`, sin publicar.
>
> **APRENDE LO QUE OYE MAL (26-dic-2026):** al corregir una palabra la recuerda: con
> una vez la sugiere, con dos la cambia y lo dice. Se enseña ("cuando digo la chamba es
> Tambora") y se olvida ("olvida eso") hablando. Nunca aprende montos, fechas ni el
> nombre de otra persona. A ciegas, en dos bancos de 51 frases: de 25 a 33 y de 22 a 40
> aciertos; 1 empeoró, ninguna grave. Sin probar en teléfono. Detalle en
> `docs/Asistente_Sin_IA.md`, 15.
>
> **DICTADO A FONDO (26-dic-2026):** limpia lo que ensucia el dictado (cifras
> partidas, repeticiones, muletillas), corrige lo mal oído con los nombres que ya hay
> en el teléfono y muestra la tarjeta cuando algo no cuadra. El micrófono dice por qué
> se detuvo y no pierde lo dicho. Comida, agua, peso, sueño, entreno y apuntes se
> corrigen o deshacen desde el chat. Medido a ciegas en tres bancos de 120 frases:
> 74,2, 46,7 y 77,5 %, con 11, 35 y 9 errores en silencio (tras corregir, 3, 7 y 5).
> Falla sobre todo al contar una historia. Sin probar en teléfono. Detalle en
> `docs/Asistente_Sin_IA.md`, 15.
>
> **VOZ SIN IA (23-dic-2026):** motor nuevo en `features/asistente/entender/`.
> Dictas varias cosas de un tiro y cada una sale en su tarjeta con tipo, día,
> hora y monto; se corrige, se quita o se guarda todo con un toque, con
> Deshacer por cada una. "Pagué la luz" da por hecho el pago fijo y "me acosté
> a las 11" completa la noche. Lo que no entiende lo dice y lo ofrece como
> tarea. Medido a ciegas: 87,5 % (antes 16,7 %) en un banco nuevo de 120 frases, 78,1 % en el primero reservado de 270 (la meta era 95 %). Falta probarlo en el
> teléfono. Detalle: `docs/Asistente_Sin_IA.md`, sección 14.
> Segunda ronda (23-dic): prestar, deber, fiar y "me debe" van a Deudas en
> cualquier orden (antes caían como gasto); "Luis me pagó" baja o pregunta por
> su deuda; "del 10 al 14 de enero" ocupa esos días; títulos sin restos ni
> detalles perdidos; "mañana no hay clase" ofrece cancelarla en el chat.
>
> **AVISOS Y HORAS DUDOSAS (26-dic-2026), sin IA:** si la hora llega respondiendo
> una pregunta, queda el mismo aviso previo (tarea 15 min, evento 10). "El martes
> a las 7" sin pista pregunta si es de la mañana o de la noche y lo aprende;
> "temprano" y "mañana en la tarde" terminan con una hora puesta, su aviso y tres
> botones para cambiarla; dicho de una vez no pregunta. "Saliendo del trabajo" usa
> la agenda. Mover una tarea mueve su aviso. Un lugar que no suena a lugar se quita de un toque. "Crear un curso y venderlo" y "antes que me la
> corten" son una sola cosa. A ciegas 91,0 %. Falta probarlo en el teléfono.
>
> **MATIX CONVERSA (25-dic-2026), sin IA:** después de guardar pregunta lo que
> falta (tres como mucho, con botones, voz o texto, y siempre "Así está bien"),
> en el chat y en la hoja de anotar. Parte lo grande en pasos editables, ofrece
> ratos libres reales, cuenta tus respuestas (0124, se ven y se olvidan en
> Atajos) y pregunta "¿Cómo te fue?" solo en Hoy. A ciegas: 78,3 %. Falta
> probarlo en el teléfono. Detalle: `docs/Asistente_Sin_IA.md`, sección 15.
>
> **REDISEÑO (11-dic-2026, 6 pasos hechos):** estructura nueva aprobada por Gian
> (nota `Proyectos/Matix/Rediseno/Rediseno.md` de la biblioteca). Paso 1 HECHO:
> barra fija Hoy · Agenda · [Matix] · Vida · Más (se retiró la barra
> configurable de Ajustes); Matix al centro es el personaje (PNG en
> `app/assets/mascota/`, widget `MatixPersonaje`); Vida (`features/vida/`)
> muestra una tarjeta por área con su número clave (Finanzas tienes / cierras
> el mes, Nutrición kcal y vasos, Proyectos activos y el más atrasado,
> Apuntes, Skills). Agenda junta Tareas y Calendario con un selector.
>
> Paso 2 HECHO: Universidad DESACTIVADA por defecto (`core/universidad_activa.dart`,
> preferencia del teléfono). Apagada no sale en Vida, Hoy, Agenda (sin
> clases), búsqueda ni el selector de curso de eventos, y sus avisos locales
> de evaluaciones se cancelan; los datos no se borran. Interruptor en Ajustes
> > Avanzado (reprograma los avisos al encenderla).
>
> Paso 3 HECHO: Hoy rehecho (`features/hoy/`): saludo con el personaje
> (feliz; celebra si terminaste todo), tarjeta Siguiente (evento en curso o
> lo próximo con hora), tareas de hoy (máx. 5, con hora primero), atrasadas
> en una fila gris plegada (esta semana / viejas), pendiente por área solo si
> hay algo (Nutrición, Finanzas por pagar, Proyectos sin paso) y de noche el
> cierre del día (personaje duerme), que ya guarda directo en Supabase
> (`cierres_dia`). `InicioScreen` queda fuera de la barra.
>
> Paso 4 HECHO: el botón Matix es la captura universal (`features/captura/`):
> toque = hoja con una caja (y dictado), vista previa del área antes de
> guardar, chips Tarea / Evento / Gasto / Comida / Agua / Apunte para
> cambiarla, y Deshacer al guardar. Reusa los parsers de cada área (tareas,
> fechas, finanzas, nutrición con su catálogo) y los atajos aprendidos.
> Mantener presionado abre el chat.
>
> Paso 5 HECHO: Agenda une Tareas y Calendario en una línea de tiempo
> (`features/agenda/`): Hoy (hora, línea roja de Ahora, todo el día arriba,
> tareas sin hora deslizables, próximos días), Semana (7 días) y Mes
> (cuadrícula con puntos y lista del día). Filtro Todo / Tareas / Eventos;
> la lista completa de tareas queda en el botón Todas las tareas.
>
> Paso 6 HECHO: Más ordenado (Apariencia, Matix, Notificaciones simples, Tus
> datos con Papelera, zona horaria fija America/Lima) y lo técnico plegado en
> Avanzado (Universidad, diagnósticos, alarmas exactas, pendientes
> programados). Calidad: Proyectos en riesgo solo con 14 días quietos Y fecha
> meta (columna `fecha_meta`, migración 0070; si no, gris "Sin actividad");
> cuentas sin saldo inicial muestran "Poner saldo" en vez de rojo; Apuntes
> con vacío de ejemplo y error con Reintentar (`widgets/estados.dart`);
> notificaciones programadas siempre en hora de Lima.
>
> Bocetos fila 2 y 3 (hechos, falta probar en el teléfono): Más agrupado en
> Tú, Matix, Avisos (mañana, cierre del día y Tu semana del domingo
> programados en el teléfono, agua), Áreas que ves (`core/areas_visibles.dart`),
> Cuentas y datos (Google, Papelera, Exportar mis datos a JSON) y Avanzado
> aparte. Resumen de la mañana (`features/manana/`), Cierre del día de noche,
> Proyectos con meta, barra y SIGUIENTE ("Sin avance N días"), detalle con
> tarjeta de meta y notas y tareas. Chat sin IA con sugerencias y "Lo guardé
> así" (Deshacer, Editar). Apuntes con buscador y etiquetas como filtro.
> Tareas agrupadas (Atrasadas, Hoy, Esta semana, Sin fecha) con fila Limpiar;
> Limpiar atrasadas una tarjeta a la vez (Ya no va va a la papelera). Alta con
> selector Tarea o Evento y chips de Cuándo. Buscar en todo agrupado por área
> (tareas, eventos, finanzas, proyectos, apuntes, cursos). Tu semana
> (`features/semana/`): números, tareas hechas por día y foco de la próxima
> semana (`proyectos/providers/foco_provider.dart`, lo usan la mañana y la
> mascota).
>
> **Sin servidor, Fase 0 (BASE, 10-dic-2026):** 0.3 acceso anon HECHO
> (`0051_acceso_anon`: 25 tablas del hub abiertas a la app, 22 internas
> cerradas, probado con la anon key real). 0.5 cliente Supabase en la app
> HECHO (`app/lib/core/supabase/`, guía `docs/Guia_Repos_Supabase.md`). 0.4
> recordatorios HECHO: Edge Function `recordatorios` desplegada y llamada cada
> minuto por pg_cron (`0056_cron_recordatorios`); manda los push FCM de tareas,
> eventos, rituales y nudges sin el cerebro. Push de prueba aceptado por FCM.
> Respaldo y seguridad (BASE, 13-dic-2026): respaldo diario de 49 tablas al
> bucket privado `backups` (`tools/respaldo.py` + workflow `respaldo.yml`,
> 30 días, con restauración), bitácora `auditoria_cambios` de todo lo editado
> o borrado (`0072`, 30 días), push de prueba limitado a uno por minuto y
> bucket `apuntes-img` privado (`0073`). Detalle y qué expone la anon key en
> `docs/Respaldo.md`.
>
> **NOTIFICACIONES (13-dic-2026): todo local.** Hallazgos: el AndroidManifest no
> declaraba los receivers de `flutter_local_notifications` (las alarmas
> programadas no disparaban, los botones no llegaban con la app cerrada y el
> reinicio borraba todo); iOS nunca inicializaba las locales; tareas y eventos
> NO se programaban en el teléfono (solo push); tocar con la app cerrada no
> abría nada. Ahora: `core/notificaciones/` (plan puro + registro en el
> teléfono + botones) y `features/avisos/` (sincronizador y pantalla Más >
> Notificaciones). El sincronizador escucha tareas y eventos y rehace al abrir,
> volver y cambiar algo: recordatorios a su hora con Hecho y Posponer (10 min,
> 1 h, mañana 9:00; en Android un botón Posponer con opciones), atrasadas en UN
> aviso al día (17:00), resumen de la mañana con lo de ese día (7 días
> adelante), cierre del día y Tu semana. Cinco canales con su importancia,
> horas de silencio (22:30 a 7:00; mueven atrasadas y Finanzas, saltan
> comidas y agua, respetan lo que pusiste a una hora), tope de 60 en iPhone
> (los más cercanos), y permisos con botón Arreglar. PENDIENTE de decidir antes
> de publicar: la Edge Function `recordatorios` sigue mandando push de tareas,
> eventos, rituales (briefing 8:00, cierre 22:00, repaso dom 20:00) y nudges;
> con lo local llegarían dos veces.
>
> **NOTIFICACIONES, segunda ronda (13-dic-2026, diseño fila 5):** botones
> "Listo, hecho", "En 1 hora" y "Posponer…" (abre la app con la hoja
> Posponer compartida de `widgets/hoja_posponer.dart`); el aviso de atrasadas
> trae "Ver y ordenar" (Limpiar atrasadas) y "Mover a hoy" (con Deshacer).
> Avisos de tope de Finanzas (80 % y 100 %) en el canal Finanzas, una vez por
> clave (`features/avisos/application/vigia_topes.dart`). "Avisarme antes de
> un evento" (15 min por defecto) para eventos sin recordatorio propio.
> Silencio de fábrica 23:00 a 6:30. Pantalla con banner de permisos
> (Arreglar) y guía para Honor/Huawei; la prueba dice "Enviada. ¿Te llegó?".
> Duplicado de rituales resuelto en la app: mientras `config_rituales` tenga
> activo el briefing, el cierre o el repaso, el teléfono no programa su copia
> local (llega solo el push); si se apagan allá, el local toma el relevo solo.
> Recordatorios de tareas y eventos con `recordar_en` siguen pudiendo llegar
> dos veces (push + local) hasta decidir lo de la Edge Function.
>
> **NOTIFICACIONES, tercera ronda (13-dic-2026):** canales nuevos Pagos y
> Metas (7 en total). Pagos: el sincronizador lee `fin_programados` (sin red,
> la última lista) y avisa unos días antes, el día que vence y, si se pasó, al
> día siguiente, a las 9:00 de Lima, con "Ya pagué" / "Ya lo recibí" (marca el
> pago con `fin_registrar_programado` sin abrir la app) y "Mañana"; tocarlo
> abre Por pagar. Menos molesto: tope diario por canal automático (atrasadas
> 1, Finanzas 2, Pagos 3, Metas 1, Nutrición 6; lo que pusiste a una hora no
> tiene tope), varios recordatorios o pagos a la misma hora llegan en uno ("3
> cosas para las 9:00", con la lista en el estilo grande de Android), y lo que
> ya hiciste no suena (`yaLoHice`: comida registrada apaga su aviso del día,
> un vaso de agua pausa el siguiente 90 min, pesarte apaga el de la semana;
> en iPhone los diarios repetidos pueden sonar igual). Resumen de la mañana
> con los pagos de la semana y la meta más atrasada; Tu semana del domingo
> con el avance de las metas. Nutrición suma "Pesarme" (lunes 7:30). Tocar
> abre la pantalla exacta (Por pagar, Peso, Nutrición). Más > Notificaciones
> con secciones Finanzas y Nutrición y "Así se ven": vista previa de cada
> aviso, que al tocarla te lo manda. Metas conectado: el sincronizador programa
> los avisos de hoy de `avisosMetasDeHoy` (hábito que toca, fecha cerca, en
> riesgo los lunes; tocar abre la meta) y usa "Mis metas" para el resumen de
> la mañana y el domingo. Las deudas que vencen (`avisosDeudasProvider` de
> Finanzas) también llegan por el canal Pagos y abren Por pagar; las metas de
> compra ("vas bien", "te atrasaste", "ya juntaste", "se pasó la fecha") por
> Finanzas, una vez por clave. Canales Ejercicio y Sueño (9 en total):
> `programarConPrioridad` suena exacto aunque haya silencio, sueño o tope (fin
> del descanso, campana de rounds); `AccionesAviso.dormir` trae "Me voy a
> dormir"; mientras duermes (franjas de `actualizarSueno`) nada suena salvo
> Sueño y lo de prioridad: lo demás espera a que despiertes y Nutrición se
> salta. SUEÑO manda las franjas de las próximas noches con `actualizarSueno`
> y "Me voy a dormir" registra la hora real.
> Bandeja de avisos (campana en Hoy): lo que sonó hoy y ayer, con su estado
> (sin ver, lo abriste, listo, pospuesto, descartado) y su botón todavía
> tocable (Listo, hecho / Ya pagué / Mover a hoy); tocar abre su pantalla.
> El resumen de la mañana de hoy dice "Lo importante hoy: A, B y C." con los
> mismos `AvisoHoy` de Hoy (`avisosHoyProvider`); la bandeja los muestra arriba
> como Pendiente hoy, con su botón y Quitar por hoy.
>
> **AVISOS, segunda pasada (26-dic-2026), en `main`:** con una semana simulada
> (`test/features/avisos/semana_simulada.dart`, datos inventados) se corrigió:
> el cierre del día va 30 min antes de dormir (salía a las 6 am); una tarea que
> cae de noche sale al despertar con "La pusiste para las 11:00 pm y no te quise
> despertar"; sin hora dice "Es para hoy"; el resumen no cuenta A DORMIR. "Ya
> pagué" ya no anota plata solo: abre Matix con "¿Ya pagaste Luz?" (Todavía no
> / Sí, ya pagué). En la pantalla bloqueada no se ven montos ni a quién le
> debes ("Paga Luz hoy", "Hoy vence una deuda"), con Mostrar montos en los
> avisos en Notificaciones. Textos con la acción primero y sin culpa. En
> iPhone (tope de 64) entra todo lo de 24 h y luego lo Urgente e Importante de
> 3 días. Si sigues el plan de dormir más temprano, el silencio de esa noche
> empieza en la meta y la rutina de la noche también ("En una hora a dormir"
> y "Hora de ir a la cama" según la meta; si abres la app entre tu hora
> guardada y la meta, esa noche no se pierde).
> **Menos y mejor (NOTIFICACIONES, 26-dic-2026, en main):** como mucho 6
> avisos automáticos suenan al día (lo demás entra callado a la barra), nunca
> dos timbres en 15 min salvo lo Urgente (el resumen le gana al desayuno), lo
> Normal cercano de la misma clase va junto y los pagos juntos van en frases;
> la noche en 2 avisos (el cierre dentro de "En una hora a dormir"; si ya
> cerraste el día, entra callado); en la oficina lo Normal espera y el pago
> Urgente sale antes de salir de casa; pesarte va 10 min tras despertar y ese
> día el desayuno entra callado; el agua 3 veces con textos distintos ("Vas
> bien" solo si ya anotaste) y callada si cumpliste la meta; la misma lista de
> pasadas se espacia (día 1, 2 y 4, con una salida que pide confirmar); Matix
> aprende sin IA qué aviso automático no atiendes y pregunta una vez en la
> bandeja si lo baja (nunca tareas, pagos, deudas, eventos ni la alarma).
> "Luz e Internet" (y/e, o/u en `enumerar`). Semana simulada: de 94 a 42
> automáticos que suenan. Código en `core/notificaciones/orden_dia.dart` y
> `features/avisos/domain/aprender_avisos.dart`.
>
> **Avisos en el aprendizaje común (NOTIFICACIONES, 26-dic-2026):** lo que
> aprende avisos usa el motor y la memoria de `core/aprender`: cada aviso que
> sonó es una señal (atendido o ignorado) y `concluir` decide cuándo preguntar
> "¿Bajo este aviso?" (5 seguidas en Android, 8 en iPhone, una sola vez). Lo
> que respondes queda en la memoria común (`matix_aprender_v1`) y sale en "Lo
> que Matix sabe de ti" en Avisos: se ve, se corrige, se olvida y se pausa (en
> pausa los avisos suenan como siempre). Lo ya respondido en la ronda 3 pasa
> solo y una vez, sin volver a preguntar (`core/notificaciones/
> memoria_avisos.dart`). Las reglas siguen: 6 al día, nada a 15 min de otro,
> lo Importante y Urgente nunca se baja. La semana simulada no cambia. Sin
> probar en teléfono.
>
> **Eventos por comando (CALENDARIO, 16-dic-2026):** el chat sin IA agenda,
> mueve, cambia la duración y cancela eventos (`features/agenda/domain/
> orden_evento.dart` puro + `application/comandos_agenda.dart`, prioridad 500
> en el registro `ComandoMatix`). Cancelar siempre confirma; un "sí" tardío no
> cancela nada. Rangos, duración, "en 2 horas", repetición semanal, diaria o
> mensual, lugar y aviso se entienden aquí; "a las 5" sin a. m./p. m. toma la
> hora probable y ofrece el chip para corregirla. Los cambios llegan a Google
> por el empuje al instante.
> Las series repiten también cada N días, semanas o meses (columna
> `recurrencia_intervalo`, migración 0115): la app, los recordatorios de la
> base y Google (INTERVAL en la RRULE, en los dos sentidos) lo respetan.
> "Más opciones" de la hoja rápida abre el formulario con la repetición y el
> aviso que ya se eligieron. En el formulario, el contador de un evento va en
> ámbar si falta menos de un día y en rojo solo si ya pasó o falta 1 h o menos.

> **AVISOS POR NIVEL (26-dic-2026):** cada aviso tiene nivel Urgente,
> Importante o Normal con reglas puras (`core/notificaciones/nivel_aviso.dart`
> y `plan_avisos.dart`, sin IA): Urgente si ya se pasó el plazo, el pago vence
> hoy o el evento empieza en 15 minutos o menos (y lo de "Pendiente hoy" con
> prioridad 90 o más); Importante si es de hoy con hora, la víspera, la tarde
> o la noche; Normal los hábitos, resúmenes y la tarea de prioridad baja. Un
> aviso agrupado toma el nivel más alto. La bandeja ordena lo sin atender
> primero y lo urgente arriba, cada tarjeta dice su nivel con ícono y texto
> en el color del tema (rojo, ámbar, azul; contraste del tema en claro y
> oscuro), la acción principal es un botón lleno y lo ya atendido y lo de
> ayer van apagados. En la notificación del sistema, Android pinta el color
> del nivel y pone "Urgente"/"Importante" al lado; la importancia sigue
> siendo la del canal (no se tocan los canales ni sus ajustes) y la
> prioridad sube solo en Android 7 o menos. iPhone lleva el nivel de
> subtítulo; `timeSensitive` NO se usa porque la app no tiene ese
> entitlement (solo `aps-environment`). Los títulos y textos se muestran sin
> emojis (`sinEmojis`), sin cambiar el dato. Corregido: un evento que cae
> dentro de la franja de Sueño (A DORMIR a las 23:30) se corría a la hora
> de despertar (6:00, "Empieza ahora"); ahora se salta, y una tarea sí
> espera a que despiertes. Pruebas: `test/features/avisos/
> nivel_aviso_test.dart` y `bandeja_niveles_test.dart`.

> **NOTIFICACIONES, nada con fecha queda mudo (26-dic-2026):** lo de hoy sin
> hora (vence 23:59 o 00:00 de Lima) avisa el mismo día: a las 17:00 un solo
> aviso con lo de hoy pendiente y lo atrasado juntos (antes salía recién al
> día siguiente como atrasada); lo creado después de las 17:00 avisa a las
> 20:00 (solo lo que no iba en el de la tarde, `avisadasEnLaTardeDeHoy`);
> después, lo nombra el cierre del día (ahora uno por día, 7 días). El
> resumen de la mañana nombra hasta tres cosas (eventos especiales de día
> entero y tareas, "y 2 más") y dice qué evento con hora va primero. Víspera
> a las 19:00 para cumpleaños, exámenes, entregas y citas de día entero; no
> para series, instancias sueltas de Google, títulos que se repiten en varios
> días, bloques de varios días ni descansos. Víspera y noche se saltan en
> silencio o durmiendo (no se corren a la mañana). "Listo, hecho" desde la
> notificación rehace la tarde, la noche y el cierre sin abrir la app. Lógica
> en `avisosDeTareas` (`plan_avisos.dart`), pruebas en
> `test/features/avisos/nada_mudo_test.dart`. Edge Function `recordatorios`
> CAMBIADA EN EL REPO, SIN DESPLEGAR: el briefing nombra las cosas como el
> resumen local y el cierre nombra lo de hoy sin hora; compatible con la app
> 495 (mismos payloads). El push de recordatorios de tareas y eventos SIGUE
> PRENDIDO como respaldo (otro teléfono, app sin abrir, Honor que mata
> alarmas) y no avisa lo hecho, borrado o archivado en otro teléfono; lo
> movido avisa a su hora nueva. Puede llegar junto al local con la app
> cerrada: compartir identidad no sirve (Android: las locales programadas se
> pintan con `notify(id)` sin tag y FCM con su tag e id 0, nunca se pisan, y
> reemplazar vuelve a sonar; iOS: lo mismo, y un local ya quitado vuelve) y
> mandar solo a los teléfonos que no "tienen programado" perdería el aviso
> justo cuando Honor mata la alarma. Con la app abierta, el push no se
> muestra si su aviso local ya está a la vista (`pushYaVisible`). Mientras
> `config_rituales` tenga activos briefing, cierre y repaso, esos tres llegan
> por push y el teléfono no programa su copia (no salen los dos).

> **Sin servidor, Fase 2 (CALENDARIO, 10-dic-2026):** eventos por Supabase
> HECHO: `EventosRepository` es interfaz con implementación cerebro/Supabase
> (flag `calendario`). Migración `0063_eventos_rpc`: `editar_evento` y
> `eliminar_evento` con alcance (toda la serie / solo esta / esta y las
> siguientes), `restaurar_evento`, `marcar_asistencia_evento` y trigger que
> valida la regla de repetición; test SQL como anon
> (`supabase/tests/eventos_rpc_test.sql`). La app salta las fechas excluidas
> de una serie y, al tocar una ocurrencia, pregunta el alcance (antes editar
> una ocurrencia le borraba la repetición a toda la serie). La respuesta
> "¿Fuiste?" va a la RPC. Horario de clases ya iba por Supabase
> (UNIVERSIDAD); ahora una clase se edita (día, horas, aula) desde
> Universidad o tocándola en el Calendario. Uso diario: evento en dos toques
> (hoja rápida que entiende "Dentista mañana 5pm" con el parser de Tareas,
> aviso 10 min antes por defecto; mantener presionado un día también crea),
> vista Día con lo pasado atenuado y "Todo el día" arriba. `0067`: los
> eventos que se repiten avisan CADA vez (antes solo la primera). Google
> Calendar: Edge Function `google-calendar` desplegada con sus secretos
> (11-dic) y tile visible en Ajustes; falta solo la URI en Google Cloud
> (Gian) y reconectar → `docs/Google_Calendar.md`. Falta probarlo en el teléfono.
> 13-dic: Agenda con huecos libres que se tocan para crear a esa hora, "+" y
> Ahora en la Semana; Google se sincroniza solo al abrir Agenda o Calendario
> o al volver a la app (cada 10 min como mucho, indicador sutil); los
> eventos de Google traen aviso previo (su aviso emergente o 10 min).
> Auditoría 13-dic (`0075`): Gian ya reconectó (1012 eventos de Google en el
> hub). El sync ya no hace eco (antes reescribía en Google cada evento
> importado), corre por lotes en segundos con candado, lo borrado para siempre
> no reaparece (lápidas), restaurar no duplica, los días enteros de varios días
> no se recortan y salen en todos sus días, lo borrado en Google va a la
> papelera también si nació en Matix, un error pasajero ya no pide reconectar,
> y si Google pide reconectar la Agenda lo dice con una línea que lleva a
> Ajustes. Errores sin internet con mensaje legible en Calendario.
>
> **Sin servidor, Fase 3 (FINANZAS, 10-dic-2026):** 3.1 movimientos por
> Supabase HECHO: `MovimientosRepository` es interfaz con implementación
> cerebro/Supabase (flag `finanzas`); CRUD probado con la anon key real.
> Resúmenes y gráficos ya eran Dart puro.
> Bloque A (inspirado en Wallet) HECHO: migración `0062` con cuentas
> (saldo por cuenta), categorías de dos niveles (17 principales, 30 subs),
> etiquetas y transferencias; editor, lista, pantalla Cuentas y Categorías.
> Bloque B (3.2) HECHO: captura rápida sin IA. Barra en Finanzas y en la
> tarjeta de Inicio (texto o dictado del teléfono, vista previa de lo que
> entendió, guarda al toque con Deshacer, "Ajustar" abre el editor
> prellenado) y frecuentes de un toque (lo que repites). En el chat de Matix
> (`FinanzasChat`): "gasté 15 en almuerzo con yape", "me pagaron 500 de
> sueldo", "pasé 100 del banco a yape", "cuánto gasté en comida este mes",
> "en qué gasté más", "cuánto tengo en yape", "mi balance", "borra el
> último" (pregunta antes).
> Bloque C HECHO (migración `0068`): pagos programados (Netflix, alquiler,
> sueldo) con frecuencia y día ancla; "Pagado"/"Saltar" van por RPC con la
> fecha esperada como candado (el Android y el iPhone no duplican); aviso
> LOCAL el día antes y el día a las 9:00 (no usa la Edge Function); "Por
> pagar" en Finanzas e Inicio; "qué me toca pagar" en el chat. Presupuestos
> por categoría (mes o semana) con barra, marca de ritmo, cuánto queda por
> día y aviso al cruzar 80 % / 100 % al guardar un gasto (barra y chat).
> Bloque D HECHO: medidores en Finanzas y Dashboard (cuánto tienes,
> con cuánto cierras el mes si sigues al ritmo de tu gasto variable más los
> pagos programados que faltan, y si vas gastando más o menos que el mes
> pasado a la misma altura); lupa con filtros y total; tocar una categoría
> del dashboard abre su lista; "cómo cierro el mes" en el chat.
> Bloque E HECHO (migración `0069`): deudas (me deben / debo) con abonos;
> Postgres la cierra sola al completarse y la reabre si borras un abono; el
> préstamo mueve el saldo de la cuenta elegida sin contar como gasto. En el
> chat: "le presté 50 a Juan con yape", "Juan me devolvió 20", "le debo 30
> a Ana", "le pagué 30 a Ana" (abono si hay deuda; si no, gasto), "quién me
> debe". Falta: probar todo Finanzas en el teléfono con el cerebro apagado.
>
> Captura automática de Plata (15-dic-2026, tipo Monedita, sin IA ni
> servidor): los yapeos, plineos y consumos con tarjeta entran solos por dos
> vías que terminan en `fin_capturas` (0081): el Apps Script del Gmail
> (`tools/apps-script/`, cada 5 min, importa 30 días) llama a la Edge
> Function `plata-captura`, y en Android un lector de avisos nativo filtra
> Yape y los bancos en el teléfono. Un solo parser en SQL entiende BCP
> (débito, yapeo, wardadito), Interbank/Plin, Sip, agora y los avisos;
> deduplica, pone cuenta por fuente y categoría (reglas por palabra y último
> uso del comercio), y lo que va entre tus cuentas entra como transferencia.
> En Plata: "Gastos que entran solos" (revisar antes o guardar al instante,
> salud del lector y del correo, qué capta cada vía) y la bandeja Por
> revisar / Sin categoría / No entendido. La función ya está desplegada y
> probada (16-dic). Falta: pegar el script y release completa para el lector.
>
> Plata bloque 1 (16-dic-2026, hoja de ruta en docs/Captura_Automatica_Plata.md):
> tarjetas de crédito con día de cierre, día de pago y línea (0083); Plata
> calcula cuánto pagar del estado de cuenta (lo facturado al cierre menos lo
> que pagaste después), hasta cuándo, si está atrasada, la línea que queda y
> el mejor día para comprar. Las compras son gastos y el pago una
> transferencia, así que nada se cuenta dos veces. "Hoy puedes gastar S/ X"
> arriba en Plata y en la tarjeta Plata de Vida: tu plata en cuentas (sin
> tarjetas ni lo apartado para metas) menos pagos, deudas y tarjetas que
> vencen antes de tu cobro, repartido por los días que faltan. Toca y ves
> tus próximos 30 días (pagos, tarjetas, ingresos) con cómo queda tu plata
> después de cada uno. En Hoy: aviso de tarjeta que vence (3 días antes,
> mañana, hoy, atrasada) y "te faltan S/ X antes de tu sueldo".
>
> Plata bloque 2 (16-dic-2026): el Cierre del día trae "Tu plata de hoy":
> lo que entró solo y espera revisión (se guarda o se bota ahí mismo), lo
> que hoy se anotó solo con su monto y un atajo a la bandeja. "¿Esto es tu
> luz?": si un gasto anotado se parece a un pago programado (nombre o
> categoría y monto cercano, o monto exacto en fecha cercana), Plata y el
> Cierre preguntan; con "Sí" el gasto se enlaza al pago y su fecha avanza
> sin anotarlo dos veces (RPC fin_enlazar_programado, 0120). Cuadrar el
> saldo con un toque desde Cuentas: dices cuánto hay de verdad y Matix
> anota la diferencia como gasto o ingreso sin detalle o solo corrige el
> saldo. Cuando entra tu sueldo (o un ingreso de 300 o más), Plata y el
> Cierre sugieren cuánto apartar para cada meta (lo del mes si tiene
> fecha, un 10 % si no; nunca más de la mitad del ingreso ni de lo libre
> de su cuenta) y lo apartas en un toque. Los "No" y "Ahora no" se
> recuerdan en el teléfono.
>
> Plata bloque 3 (16-dic-2026), avisos sin IA: "Ojo con estos cobros" en
> Plata y en Hoy avisa de una suscripción nueva (el mismo comercio cobra
> cada mes y no está en tus pagos; se agrega en un toque), de una subida
> de precio (un cobro mensual que siempre fue igual vino más caro) y de un
> cobro duplicado (mismo monto en el mismo comercio en dos días, si es algo
> mensual o de S/ 100 o más). "Gastos grandes del año": los pagos anuales,
> cada 3 meses o únicos lejanos (SOAT, regalos de diciembre) con cuánto
> apartar al mes; un toque crea la meta para juntarlo. Resumen del domingo
> (domingo y lunes, en Plata y en Hoy): lo gastado contra tu semana normal,
> gastos hormiga, cuánto se fue el fin de semana y qué categoría se disparó
> contra el mismo tramo del mes pasado.
>
> Plata bloque 4 (16-dic-2026), dólares (0121): una cuenta o tarjeta puede
> ser en soles o en dólares (se elige al crearla). Cada movimiento guarda su
> monto en soles en `monto` y, si fue en dólares, el monto en dólares y el
> tipo de cambio de ese día (`moneda`, `monto_original`, `tipo_cambio`):
> el histórico no cambia aunque el dólar se mueva. El tipo de cambio del día
> se baja de una fuente gratis sin llave (open.er-api.com; si falla,
> currency-api en jsDelivr), sin servidor ni IA, y se guarda en el teléfono;
> sin internet se usa el último guardado y se avisa (si nunca se pudo bajar,
> S/ 3.75 de referencia, también avisado). Las cuentas en dólares muestran
> su saldo en dólares; el total, "Hoy puedes gastar", metas y Vida suman en
> soles convirtiendo. Las tarjetas en dólares dicen cuánto pagar en dólares
> y apartan los soles. En el editor eliges soles o dólares y el tipo de
> cambio viene puesto pero se puede cambiar por el de tu casa de cambio; la
> captura rápida y el chat entienden "20 dólares" y "$15". Cuadrar saldo
> funciona en la moneda de la cuenta. Pendiente: pagos programados y metas
> siguen en soles; las deudas sobre una cuenta en dólares se suman en soles.
>
> Correcciones de Plata tras la prueba completa (23-dic-2026, 0122): cuándo
> te pagan vive en la base (`fin_config_plata`: día, segundo día por
> quincena y pago irregular), no solo en el teléfono; el asistente pide el
> monto de los pagos fijos elegidos sin monto en vez de descartarlos; lo
> apartado en metas sin cuenta baja el "Hoy puedes gastar" (una sola vez);
> sin saldos puestos se invita a ponerlos en vez de "S/ 0.00"; "Te queda"
> negativo lleva signo; Pagos por hacer se ve aunque no haya pagos; textos
> en Plata (sin "Finanzas" ni "Dashboard"). `application/pagar_fijo.dart`
> (`pagoFijoDeTexto`, `pagarFijo`) es la función única de "Ya pagué" y
> lista para que VOZ la use en "pagué la luz".
>
> Revisión transversal de UI (13-dic-2026): errores en español claro
> (`core/error_amable.dart`, `explicarError`) en vez de la excepción cruda;
> Más sin inglés ni "cerebro", intensidad de avisos oculta sin servidor y filas
> solo-Android ocultas en iPhone; texto legible sobre color en modo oscuro
> (`MatixColors.tintaSobre`, `moradoFuerte`); toques de 44 px; Buscar y Tu
> semana con cargando y error; saludo de Hoy con el nombre del Perfil.
>
> Belleza y movimiento (13-dic-2026): primer arranque con splash de la mascota
> y bienvenida de 4 pantallas (qué es, cómo anotar, mantener el botón Matix
> para el chat, tu nombre y áreas, permiso de avisos), saltable y repetible
> desde Más. Tokens de movimiento en `core/movimiento.dart` (`MovMatix`,
> `Tacto`, `rutaDesdeTarjeta`) y componentes en `widgets/animados.dart`
> (anillo, barra, contador, pulso, rebote, `celebrar`), `widgets/
> refresco_matix.dart` (deslizar para actualizar con la mascota) y `widgets/
> tarjeta_matix.dart` (tarjeta con degradado del área, `FondoMatix`). Todo
> respeta reducir movimiento. Anotar unificado: la barra de Hoy y el botón
> central abren la misma hoja con los seis tipos. "Skills" pasa a
> "Habilidades". Falta verlo en el teléfono.
>
> Revisión a fondo, REDISEÑO (13-dic-2026): Hoy con Lo importante hoy (hasta 3 avisos de todas las áreas, acción en un toque que se pone verde con Hecho; deslizar = por hoy no), Ahora, Luego hoy con eventos y tareas por hora, Tu día en números (Agua toca +1) y la meta que necesita un empujón; Vida en 4 tarjetas (Plata, Cuerpo con 3 anillos, Metas, Apuntes) más Tu semana; Cuerpo con pestañas Entreno · Comida · Sueño; el botón Matix solo anota (Entreno incluido) y el chat con IA queda apagado como Pronto (`chatIaActivo`); bienvenida al boceto de la fila 6, con lo que quieres lograr. Falta verlo en el teléfono.
>
> Matix en Hoy, segunda vuelta (26-dic-2026): un solo Matix por pantalla (Cierre del día lleva un ícono; "Terminaste todo" ya no sale aparte porque lo dice Matix). La motivación "Para hoy" pasó a ser una frase de Matix con su botón Mis porqués, así que AHORA sube. Matix mide 104 px y sale por arriba de su tarjeta, con sombra en el piso y brillo propio. Entra cayendo y rebotando una vez por apertura de la app, se inclina hacia AHORA y después se calma. El cambio de ánimo es con transición, y celebra en el momento si completas algo en Hoy. Debajo de AHORA va la tarjeta de SUEÑO para recuperar sueño (`TarjetaRecuperarSueno`); sin sugerencia no deja hueco.
>
> Hoy, pasada de detalle (26-dic-2026): la tarjeta de SUEÑO tiene la misma caja que las demás (borde fino y sombra suave), con el ícono en un círculo y título, texto y "Hoy no" en un solo margen. Las sombras moradas de Matix y AHORA son más suaves y van metidas bajo la tarjeta, para que no parezca otra tarjeta asomando. Matix deja 14 px de aire a la izquierda y en pantallas angostas mide 88 px. Con el día terminado, en vez del vacío sale MAÑANA con tus tareas de mañana (o "Mañana está libre por ahora.") y "Cerrar el día ahora" si aún no es de noche. Los títulos de las filas de Hoy y de las listas de tareas toman la letra de la app (antes `AnimatedDefaultTextStyle` la reemplazaba por la del sistema). También el bloque "Llevas apartado" de Metas de plata; `test/core/estilo_texto_hereda_test.dart` falla si vuelve un `DefaultTextStyle` / `AnimatedDefaultTextStyle` sin heredar o un `RichText` (fuera de asistente/ y modo_cama/).
>
> Letra Inter dentro de la app (26-dic-2026): `app/assets/fuentes/` lleva Inter 3.019 en los 5 pesos que se usan (400, 500, 600, 700 y 800; mismos SHA-256 que fija google_fonts 6.3.3; 1 545 505 bytes con OFL.txt). `prepararLetraMatix()` en main apaga la descarga (`allowRuntimeFetching = false`) y registra la licencia SIL OFL 1.1 en Licencias: la letra se ve igual desde la primera apertura, sin red y sin pedir nada a Google. Fuera JetBrains Mono (nadie la usaba). `test/theme/letra_inter_test.dart` falla si el código usa un peso sin su archivo; `test/flutter_test_config.dart` precarga Inter para que las pruebas midan con la letra real. Con letra grande en 320 px, "Hecho"/"Después" de AHORA se achican en vez de partirse y la frase de Matix admite 4 renglones. El tipo de cambio ya no toca `ref` si su notifier se desechó mientras esperaba (fallo latente que destaparon las pruebas).
>
> Matix protagonista en Hoy (26-dic-2026): arriba de Hoy, Matix grande (88 px) en una tarjeta con el saludo y una frase con tus datos (lo que toca y cuándo, cuántas cosas te quedan, lo que se te pasó, cuántas cerraste). Su ánimo sale de la hora y de tu día (`hoy/domain/animo_matix.dart`, puro): saluda de mañana, está atento de día, se preocupa con lo atrasado de esta semana, celebra al cerrar todo y duerme de 22:00 a 5:59, con su halo del color del ánimo. Flota y respira; al tocarlo rebota, hace su gesto y cambia la frase. Sin IA. Con reducir movimiento queda quieto; la pestaña oculta silencia sus tickers. La tarjeta AHORA se sigue viendo sin deslizar desde 320x568.
>
> Bienvenida (26-dic-2026): en el paso 3 las seis metas son chips del ancho de su texto; la elegida va en tono suave con borde y check, distinta de las otras y de Siguiente (antes, en el iPhone, se estiraban a todo el ancho, la elegida se salía y se cortaba en recto). Ya no sale en un teléfono nuevo o tras reinstalar si el hub ya tiene tareas: la marca de vista vive en el teléfono y se perdía. Pruebas: 390 claro y oscuro, elegir y desmarcar, atrás sin perder lo elegido, tocar rápido, 320x568 con letra 1,5.
>
> Arreglos del iPhone (25-dic-2026): el final de las pestañas y la barra "Anota algo" ya no quedan debajo de la barra de abajo (`MatixLayout.altoBarra` usa el alto real que pasa el HomeShell; dentro de las pestañas `viewPadding` llegaba en 0 y faltaban los 34 del indicador); la hoja de anotar abre sin teclado, con Guardar fijo encima del teclado y tres ejemplos cortos; Tu día en números con colores opacos; en Agenda la hora no toca el bloque y no se repite Dormir si hay un evento para dormir. Pruebas en 390x844 (34) y 360x800 (0 y 24). Falta verlo en el iPhone.
>
> Agenda más clara (26-dic-2026): cada bloque tiene tipo con ícono y color del tema (trabajo, estudio, salud, comida, descanso, sueño, gente, personal, tarea; reglas puras en `features/agenda/domain/agenda_viva.dart`); los títulos se muestran sin emojis (`eventos/domain/titulo_visible.dart`, el dato no cambia); lo que pasa ahora se resalta con cuánto falta y lo siguiente dice en cuánto empieza; el hueco que corta la hora de dormir dice "Libre hasta tu hora de dormir, 10:00 pm" y un hueco sugiere avanzar una tarea pendiente de hoy o atrasada (un toque la separa ahí); en los próximos días las rutinas que se repiten (Despertar, A dormir) van juntas en una línea y los días con solo rutinas no salen. Google (en el repo, SIN desplegar): lo que mandaste a la papelera de Matix ya no revive aunque cambie en Google, y si hay más de 25 borrados pendientes el sync no borra nada en Google (`retenidos_en_papelera`) hasta que Gian decida. Hoy hay 717 eventos ligados en la papelera (678 son ocurrencias de Despertar, A dormir, Flambo y Catch-up): la función desplegada los borraría todos en su Google al reconectar. Luego: el sync lee todas las filas por páginas (Supabase corta en 1000 y había 1029 ligadas) y, si Gian lo confirma (`confirmar_borrado`), borra en Google por tandas de 250 a un ritmo que Google aguanta; lo que queda pendiente no vuelve. La Agenda y los eventos arman los días en hora de Lima aunque el teléfono esté en otra zona (antes usaban la zona del teléfono; el CI en UTC lo destapó). Falta verlo en el teléfono.
>
> Más dinámico (23-dic-2026): la línea de Ahora de Agenda baja sola cada minuto (`relojMinutoProvider`, `core/reloj.dart`); Esqueleto en vez de la rueda en Universidad, Archivadas, Revisión de vencidas, Categorías de Plata, Sobre mí y Briefing; los vacíos de Agenda, Tareas, Historial de Ejercicio y Nutrición invitan a la primera acción; la pestaña Comida de Cuerpo muestra lo que comiste hoy. Hoy cambia su orden y su acción principal en mañana, tarde y noche sin saltar bajo el dedo, y Luego hoy y sus avisos avanzan con el reloj; kilos y dólares con `numeroMatix`. Recorrido en `docs/Dinamismo.md`. Falta verlo en el teléfono.
>
> Matix oficial (16-dic-2026): el personaje de Logimatix entra a la app. 7 poses WebP (sorpresa y visor vacío nuevas) y 5 animaciones WebP con transparencia (el verde se quita al generar, con la fórmula de `matix.js`; `tools/mascota/generar_mascota.py`). `MatixAnimado` encadena entrada y saluda, pausa fuera de vista y cae a la pose fija con reducir movimiento o si mide menos de 64. Sale en la bienvenida, Pregúntale a Matix (saluda), la fiesta (celebra), los vacíos (explica) y Hoy (sorpresa si hay avisos). Unos 2 MB más en el APK. Plan en `docs/Mascota_Matix.md`. Falta verlo en el teléfono.
>
> Búsqueda y Dividir en pasos sin IA (26-dic-2026): la búsqueda global usa un
> buscador puro (`features/busqueda/domain/`): palabras en cualquier orden, sin
> tildes ni artículos, singular o plural y un error de tecleo (reusa
> `distanciaEdicion` y `palabrasClave` del asistente); filtros escritos normal
> ("tareas vencidas", "gastos de más de 50 en diciembre", "eventos de mañana",
> "apuntes de inglés") con fechas en hora de Lima; orden por relevancia y lo
> pendiente o próximo primero; los eventos repetidos salen una vez con su
> próxima fecha. Suma metas, porqués, deudas, pagos programados, comidas y
> entrenos respetando las áreas ocultas; chips por área, recientes solo en el
> teléfono, "¿Quisiste decir…?" y crear tarea con lo escrito. Banco de 106
> búsquedas escrito antes: 105/106 a ciegas, 106/106 tras arreglar un
> desempate; 5 ms por búsqueda con 3000 cosas. "Dividir en pasos" vuelve a
> Editar tarea sin servidor: plantilla según el tipo de tarea (`pasosPara`) o
> pasos escritos a mano, se editan y quedan como subtareas; `features/desglose`
> borrado. Falta verlo en el teléfono.
>
> Búsqueda, segunda vuelta (26-dic-2026): fechas "24 de diciembre", "el
> viernes", "viernes pasado", "próximo miércoles", "del 5 al 10", "desde el
> 5", "hasta el 10", "últimos 7 días" y "el 20" (nombres de mes y día desde
> `fechas_es.dart`, ampliado sin tocar lo que ya usan los demás); sinónimos
> peruanos en una tabla a la vista (`busqueda/domain/sinonimos.dart`: plata,
> chamba, cumple, doctor, luz, súper, pasaje/taxi/uber…), siempre debajo de
> lo exacto; "¿cuánto gasté en taxi en diciembre?" muestra el total de lo
> encontrado arriba; un solo error de tecleo (dos letras vecinas al revés
> cuentan como uno). Abre el elemento: pago programado (su editor), deuda (su
> detalle), porqué (su hoja), entreno (su detalle en el Historial); una
> comida abre Nutrición en ese día (no hay editor por registro). Banco 2 de
> 100 escrito por un agente que no vio el código: 94/100 a ciegas, 100/100
> tras los arreglos; el banco 1 sigue 106/106. 2,6 ms con 3000. Falta verlo
> en el teléfono.
>
> Auditoría de Tareas, Proyectos, Apuntes, Búsqueda y Papelera (13-dic-2026):
> tareas repetidas sin desfase (mensual/anual en hora de Lima: 31 ene, 28 feb,
> 31 mar), la siguiente nace en el futuro aunque estuviera atrasada, deshacer
> "Hecha" ya no deja copias y la copia hereda subtareas (`0074`, aplicada);
> sin internet nada se queda cargando ni muestra la excepción cruda
> (`conErroresLegibles` traduce la red; `core/errores_legibles.dart`); Editar
> tarea y Editar apunte no dejan guardar encima si la carga falló, y el apunte
> avisa antes de salir sin guardar; el check de la fila vuelve atrás y avisa
> si no se guardó (y el doble toque ya no completa y reabre); los Deshacer
> funcionan aunque la pantalla ya se cerró (`invalidadorHub`); posponer una
> tarea con bloque no adelanta su entrega; archivar apaga sus alarmas locales;
> borrar definitivo de eventos y apuntes solo toca lo que sigue en la
> papelera; el selector de fecha meta no se cae con metas viejas. Falta:
> probarlo en el teléfono.
>
> Ronda "mejoremos todo" (13-dic-2026): Vaciar papelera respeta el filtro
> elegido y el diálogo dice cuántas y que lo demás se queda; la prioridad de
> un proyecto activo se cambia desde su detalle ("Cambiar": eliges el lugar y
> los demás se corren, RPC `proyectos_ordenar`, `0076`), y reactivar uno
> pausado cuyo número ya está tomado ofrece ponerlo primero o al final; un
> proyecto nuevo en pausa no guarda número. Tareas, Apuntes y Buscar solo
> construyen las filas que se ven. El formulario de tarea y la fila de la
> lista usan la hora de Lima aunque el teléfono esté en otra zona. Para la
> revisión de apartados: el texto del aviso de atrasadas para Lo importante
> hoy. Un paso de meta se pasa a tarea desde Metas (`metas_pasos.tarea_id`).
> `avisosHoyTareasProvider`: un aviso de atrasadas con Mover a hoy. Proyectos
> ya no es apartado propio: se entra desde Mis metas (la ruta "proyectos" abre
> Mis metas) y se crea desde Nueva meta.
>
> Más simple, fila 5 (13-dic-2026): Hoy simple (tarjeta AHORA con Hecho y
> Después, Luego hoy, Gastaste hoy y Comiste, barra fija "Anota algo"),
> Anotar en una línea (`widgets/captura_linea.dart`: día, hora y aviso 15
> min como etiquetas tocables, parser de Tareas), hoja Posponer compartida
> con Notificaciones (`widgets/hoja_posponer.dart`), deslizar Hecho/Después.
>
> Más dinámico (13-dic-2026): transición suave entre pantallas (fundido y
> leve subida en Android; iPhone conserva la suya), esqueletos de carga en
> vez de ruedita en las listas principales, mascota en los estados vacíos,
> completar una tarea se ve al instante (check con pop, título tachado) con
> vibración ligera, y toque al cruzar el umbral al deslizar. Todo respeta
> "quitar animaciones" del sistema (`core/movimiento.dart`). Falta: Inicio
> simplificado y Avisos, cuando lleguen sus bocetos.
>
> Bocetos fila 4, pantallas internas (11-dic-2026, falta probar en el
> teléfono): Papelera con chip por tipo, "Se borra en N días", Recuperar y
> Vaciar con confirmación; lo que cumple 30 días en la papelera se borra
> para siempre al abrirla (`papelera/domain/plazo_papelera.dart`, campo
> `eliminadoEn` en Tarea, Evento y Apunte). Atajos con frase, comando, veces
> usado, Editar y "Enseñar un atajo nuevo". Más > Perfil abre "Sobre mí"
> (`perfil/presentation/perfil_screen.dart`): nombre en el teléfono, hora del
> resumen y del cierre, peso, metas de kcal y agua, cuentas y topes (sin
> datos nuevos: hora de despertar y día de cobro no existen y no se
> inventaron). Finanzas: botón visible "Leer recibo o Yape" (cámara local; el
> escaneo con IA quedó tras `cerebroActivo`) y la tarjeta de saldo abre "Tu
> mes" (entró, salió, te queda, topes con barra verde/ámbar/roja). Revisión
> de recibo con monto grande, Leído/Sugerida/Opcional y cuadre de IGV, y
> Transferencia con "Sale de" y "Entra a" (cuenta destino en `crear`, fed8575).
> Registrar comida con momento en chips, + para sumar y Guardar todo junto.
>
> Botón de cámara de vuelta en Tareas, Apuntes y Calendario (11-dic-2026):
> el mismo icono "Leer con la cámara" (`captura_camara/presentation/
> boton_camara.dart`) en el AppBar de las tres, sin cerebro: ML Kit lee y las
> reglas locales deciden tareas / eventos / recibo / apunte. Falta probarlo
> en el teléfono.
>
> Recibos y Yape con la cámara, SIN cerebro (11-dic-2026): Finanzas > Más >
> "Leer recibo o Yape" abre la cámara inteligente (ML Kit en el teléfono).
> El texto lo interpreta `captura_camara/domain/lector_recibo.dart` (reglas
> del lector de Raztrea portadas a Dart: TOTAL etiquetado que no confunde
> subtotal/IGV/efectivo/vuelto, base + IGV = total con aviso si no cuadra,
> RUC del emisor con dígito verificador, fecha, comercio con su marca
> "Tambo"/"Plaza Vea"); capturas de Yape/Plin enviadas (gasto) y recibidas
> (ingreso) con persona, fecha, hora y cuenta. Categoría con las mismas
> pistas de la captura rápida. La clasificación (recibo / eventos / tareas
> / apunte) y la extracción de tareas y eventos también son locales cuando
> el cerebro está apagado (`lectura_local.dart`). Nada se guarda sin pasar
> por la hoja de revisión. Falta: probarlo en el teléfono con fotos reales.
>
> PDF en el teléfono, SIN IA ni servidor (26-dic-2026): el menú de adjuntar
> del chat trae "PDF" y Matix aparece en Compartir / Abrir con (Android:
> intent-filter application/pdf; iPhone: CFBundleDocumentTypes, sin firma ni
> extensión nueva). Se lee con lo del sistema, 0 MB extra: PDFKit en iPhone y
> PdfRenderer en Android (texto con posición en Android 15+; en 14 o menos
> toda página va al OCR). Página por página: si trae texto legible se usa,
> si no (escaneada) se pasa a imagen y la lee ML Kit; avance con Cancelar.
> Clave pedida y nunca guardada (en Android 14 o menos un PDF con clave da
> un mensaje claro), tope de 50 MB y de 30 páginas por tramo (eliges
> cuáles), dañado o vacío con mensaje y salida. Columnas y tablas se rearman
> por filas (`domain/renglones.dart`); lo entendido va a la misma pantalla
> de la foto (editable, con tipo corregible) y nada se guarda sin
> confirmar. Estado de cuenta o lista de movimientos: tabla revisable
> (`revision_movimientos_screen.dart`) con quitar filas, gasto/ingreso, y
> lo ya registrado sin marcar (`domain/estado_cuenta.dart`: 1,234.50 /
> 1.234,50, S/ y US$, dd/mm, signo por saldo o CR). Apunte con título (el
> nombre del PDF). Las fotos usan el mismo rearmado por renglones (foto
> girada enderezada) y avisan si salió borrosa o con dos boletas. Probado
> con PDF inventados (`tools/pdf_prueba/generar_pdfs.py`); el lector nativo
> solo lo compila el CI: falta probarlo en el teléfono.
>
> Finanzas "más dinámico y simple" (13-dic-2026): el botón + abre "Anotar
> gasto": escribes el monto y tocas la categoría (sugerida por el comercio,
> un monto parecido o la última vez; `categoriasSugeridas` en
> `captura_rapida.dart`), queda anotado con un check animado y Deshacer.
> Arriba de Finanzas, "Este mes gastaste" con el tope general del mes
> (migración `0071_finanzas_tope_mes`: presupuesto sin categoría que cuenta
> todo el gasto) y una barra que se llena y cambia de verde a ámbar (80 %) y
> rojo (pasado). Lógica de avisos de tope lista (`avisosTope` /
> `avisosTopeProvider`, clave única por periodo y nivel); la notificación
> la dispara NOTIFICACIONES. Falta probarlo en el teléfono.
>
> Auditoría de Finanzas (13-dic-2026): un solo lector de montos para todos
> los formularios (`montoDeCampo` / `saldoDeCampo` en `captura_rapida.dart`;
> antes el editor guardaba «1,200» como 1.20). Los abonos de deudas no se
> pasan de lo que falta: el chat los reparte entre las deudas abiertas de
> esa persona, la más vieja primero (`repartirAbono`), y lo que sobra no se
> anota; en la pantalla se rechaza con el monto que falta. Errores legibles
> (`errorLegible`) y Reintentar (`EstadoError`) en vez del texto técnico;
> Deshacer avisa si no pudo borrar; fechas de Finanzas en hora de Lima; la
> transferencia desde un recibo ya no se guarda dos veces con doble toque.
>
> Metas de compra y Pagos por hacer (13-dic-2026, migración
> `0080_finanzas_metas_compra`): "quiero comprar X por S/ N para tal fecha"
> con anillo animado, cuánto apartar por semana o por mes, "Apartar" y "Me
> ahorré algo" en un toque, "Ya la compré" (crea UN gasto y libera lo
> apartado) y celebración con la mascota. Apartar NO mueve saldos: la plata
> sigue en su cuenta y Cuentas muestra lo apartado y lo libre
> (`apartadoPorCuenta`); no se aparta más de lo libre ni de lo que falta.
> "Pagos por hacer" (la pantalla de programados) suma "esta semana pagas",
> atrasados en rojo y calendario del mes; une programados de gasto y deudas
> que debes con vencimiento (`domain/pagos.dart`), sin tablas nuevas.
> Lógica de avisos lista para NOTIFICACIONES: `avisosMetasProvider` (vas
> bien / te atrasaste semanal, ya juntaste, se pasó la fecha) y
> `avisosDeudasProvider` (deuda que vence: un día antes y el día).
>
> Plata (13-dic-2026, Revision_Apartados §2): la pantalla de Finanzas va
> en este orden: saldo total en verde (al tocarlo, el detalle por cuenta y
> lo apartado para metas), "Este mes" (entró, salió, te queda y la barra
> del gasto contra el tope), pagos por hacer de la semana, metas de compra,
> "En qué se va la plata" (categorías del mes con barras) y los últimos
> movimientos. Asistente de primer uso en 3 pasos que se pueden saltar:
> cuentas con su saldo (ajusta el saldo inicial sin tocar movimientos), día
> de pago (se guarda en el teléfono; con monto crea el Sueldo como ingreso
> fijo) y hasta 5 pagos fijos. Reemplaza el "Tienes · Poner saldo". En Vida,
> la tarjeta muestra el saldo total, "Esta semana pagas S/ X" y con cuánto
> cierras el mes. `avisosHoyFinanzasProvider` (con `AvisoHoy`) da a Hoy los
> pagos de hoy, de mañana y atrasados con "Ya pagué" de un toque, y el tope
> al 80 % y al 100 %. Detalle de cada meta de compra con aportes rápidos
> +50/+100/+200 y Pagos por hacer con "esta semana / resto del mes", tira
> de dos semanas y "Ya pagué" que tacha. Finanzas usa los animados
> compartidos (`widgets/animados.dart`).
>
> Entreno (13-dic-2026, sesión EJERCICIO): pestaña Entreno de Cuerpo
> (`features/ejercicio/`, `EntrenoTab` para la carcasa de REDISEÑO y
> `EntrenoScreen` suelta). Migración `0100_ejercicio` (rutinas, plan semanal,
> sesiones de calistenia y box, series, nivel por progresión, ajustes).
> Calistenia deja de ser habilidad: el proyecto queda aparcado con nota y su
> nivel (Bloque 2, ~40 flexiones, ~30 dominadas) pasa a `ejercicio_config`.
> Plan semanal por día con hora de Lima (calistenia o box); primer uso con
> "Seguir con el Bloque 2" (lun a sáb 7:00, las 6 rutinas de su biblioteca)
> o plantillas en casa (empuje, tirón, piernas, core, cuerpo completo).
> Rutinas editables (series × reps, tiempo o rondas; descanso; por lado;
> lastre). 11 progresiones de calistenia (flexiones, dominadas, fondos, HSPU,
> muscle-up, front lever, piernas, L-sit, core colgado, dragon flag,
> plancha): al cumplir la meta en todas las series sugiere subir. Entreno en
> vivo: ejercicio y serie X de N, contador ± en un toque que arranca con lo
> de la vez pasada, cuenta para los de tiempo, lastre, deshacer y saltar;
> descanso con anillo que avisa al terminar con notificación local (pantalla
> apagada); al final resumen, récords nuevos, subir de nivel y celebración.
> Box: rounds configurables con campana al empezar y terminar cada round y
> aviso de los últimos 10 s (programados como notificaciones), pausa, y
> registro (saco, sombra, cuerda, sparring) que suma un avance a la meta
> "Volver al box" (clave `box` de METAS). Historial: calendario del mes,
> racha que no se corta en días libres, semanas cumplidas, volumen por
> semana y récords. Para otras áreas: `entrenoDeHoyProvider` (Hoy,
> Nutrición, Agenda), `avisosHoyEjercicioProvider` (aviso "Hoy toca X" con
> Empezar), `resumenMetaEjercicioProvider` enchufado en Mis metas ("Entrenar
> N veces por semana"), `planSemanalProvider` y `mostrarEntrenoRapido` para
> la hoja Matix. "Hoy toca" se programa solo a la hora del plan (7 días).
> Avisos en el canal Ejercicio: fin del descanso y campanas con prioridad
> (`programarConPrioridad`), "Hoy toca" normal; tocar cualquiera abre
> Entreno (payload `ejercicio`). Diseño de la fila 7 del lienzo: tarjeta
> ámbar "Hoy toca" con Empezar, semana L-D con el tipo de entreno en cada
> día y racha de semanas, progresiones con barra y estado (En camino, Casi
> subes desde el 80 %, Sube a X), accesos a Box y Rutinas; entreno en vivo
> en pantalla oscura con "la última vez" y el récord de cada serie; box en
> rojo profundo con barras de rounds, fase PELEA / ÚLTIMOS 10 / DESCANSO y
> la modalidad elegible en pleno round.
> Entrenador (16-dic-2026, análisis de Hevy, Strong, Fitbod, Calimove y apps
> de combos en `docs/Ejercicio_Apps_Pro.md`; migración `0101`): meta de hoy
> por serie con doble progresión, esfuerzo por serie (RIR) y "Para la
> próxima" al terminar; calentamiento de 5 min según el enfoque; técnica
> clave de cada progresión y nota propia por ejercicio; voz que cuenta 3-2-1
> y anuncia lo que sigue (silenciable); pantalla encendida mientras
> entrenas (`wakelock_plus`); tarjeta "Tu entrenador" con el sueño de
> anoche (versión ligera si dormiste < 6 h), semana suave sugerida (6
> semanas seguidas o 2 estancados), estancamientos y series por músculo
> contra 10-20; "Día malo: 10 min"; box con combos cantados por voz por tipo
> de round y nivel. Alternativas por ejercicio solo con barra, paralelas,
> silla y piso ("Cambiar" en vivo y en el editor). Correcciones de la
> prueba completa (23-dic-2026, migración `0102`): el entreno en vivo tiene
> colores propios aunque la app esté en modo claro; el plan cuenta desde el
> día en que lo activas (los días previos no son "faltó" y la primera
> semana de la meta va en proporción); sin plan, Hoy invita a armar la
> semana en vez de "Hoy descansas"; el resumen dice "Entreno completo" solo
> si hiciste todas las series; el sueño se muestra como "7 h 20 min".
> Sin box (25-dic-2026, migración `0103`): interruptor "Entreno box" en
> Ajustes de Entreno, apagado de fábrica. Apagado no hay box en Entreno, el
> plan semanal, el entreno rápido, los avisos ni lo que leen Hoy, Agenda,
> Metas y Nutrición (los días de box del plan se ven como descanso, sin
> tocar la base); el historial sigue mostrando sesiones de box viejas y
> "hice box 40 minutos" por voz se sigue guardando. Ningún flujo crea ni
> reactiva la meta `box` (solo suma avances si está activa). Sin plan,
> Entreno propone tres planes listos de calistenia según el nivel guardado
> (Bloque 2 completo de 6 días, Bloque 2 en 4 días, Base en 3 días); se
> activan con un toque y se cambian en Plan semanal.
> Falta: probarlo en el teléfono.
>
> Metas (13-dic-2026, sesión METAS): metas generales de tres tipos: con
> número ("leer 12 libros", avances que suman), hábito ("gimnasio 3 veces por
> semana", con racha de semanas y días que tocan) e hito ("terminar el
> curso", con pasos). Cada una con su porqué, fecha límite opcional y
> siguiente paso. Migración `0090_metas` (metas, metas_avances, metas_pasos).
> Lógica pura en `features/metas/domain/ritmo_metas.dart`: ritmo esperado vs.
> real ("vas adelantado", "te faltan 2 esta semana"), riesgo, siguiente paso
> sugerido, celebración con la mascota y semana de lunes a domingo en hora de
> Lima. "Mis metas" en Vida junta las generales con las de Finanzas y
> Nutrición vía `ResumenMeta` (`domain/resumen_meta.dart`; cada área enchufa
> su provider en `providers/fuentes_metas.dart`); las en riesgo y atrasadas
> van arriba y resaltadas. Registro en un toque ("Hoy sí", "+1"), pasar un
> paso a Tareas con un toque. Tarjeta `TarjetaTusMetas` lista para Hoy (la
> coloca REDISEÑO) y avisos puros `avisosMetasDeHoy` / `avisosMetasGeneralesProvider`
> para el canal Metas (los programa NOTIFICACIONES; payload `meta:<id>`).
> Revisión a fondo (13-dic-2026): Metas absorbe Proyectos y Habilidades.
> Los proyectos (no habilidades) salen en Mis metas como tipo "Proyecto"
> (`domain/proyectos_como_metas.dart`: avance del árbol, quieto 14 días =
> atrasado, con fecha meta = en riesgo) y abren el detalle de proyecto de
> siempre; "Nueva meta" ofrece "Es un proyecto" (tope de 3 activos, igual que
> antes). Migración `0091_metas_habilidades_box`: Inglés, Guitarra, Trading y
> Portugués pasan a "Practicar X" 3 veces por semana (en pausa si estaban
> aparcadas), sin tocar los proyectos; Calistenia no (la tomó EJERCICIO).
> Crea "Volver al box" (2 por semana, `clave = 'box'`, EJERCICIO le suma un
> avance al registrar box). `AreaMeta` suma proyectos, ejercicio y sueño.
> Diseño de la fila 6: Mis metas con filtros Todas/Plata/Cuerpo/Vida,
> tarjetas con anillo animado, entrada escalonada y botón +; detalle con la
> tarjeta morada del contador (X/3 esta semana), la semana L-D, racha y por
> qué, siguiente paso con "Pasar a tareas" y el botón grande "Hoy lo hice"
> con la celebración compartida (`celebrar`). Tarjeta morada "Metas" para
> Vida (`TarjetaMetasVida`). El canal Metas de NOTIFICACIONES ya está
> conectado. `avisosHoyMetasProvider` (hábito que toca hoy con "Hoy lo
> hice" en un toque; meta o proyecto en riesgo; máximo 2). Finanzas,
> Nutrición, Ejercicio y Sueño ya enchufados en Mis metas. Falta: probar en
> el teléfono.
>
> Mis porqués (21-dic-2026, sesión METAS, migración `0092_porques`): las
> razones de fondo de Gian con sus palabras (por qué quiere el dinero, lo que
> no quiere volver a vivir, frases), editables y ligables a una meta general,
> a una meta de compra de Plata o a "la plata" en general. Motivación del día
> en Hoy con Matix (arriba por la mañana, junto a Tus metas el resto del
> día): rota sin repetir dos días seguidos; con 3 o más solo las suyas, con
> menos se intercalan con un banco propio de frases cortas (sin IA ni citas).
> Al abrir una meta (general o de plata) se ven sus porqués ligados. Opcional
> y apagada de fábrica: la motivación al final del resumen de la mañana (el
> mismo aviso, sin duplicar). El asistente sin IA entiende "anota una
> motivación: …", "por qué quiero el dinero: …", "lo que no quiero volver a
> vivir: …" y "dame mi motivación". Nunca va a logs ni al widget de bloqueo.
> Falta: probar en el teléfono.
>
> Sueño (13-dic-2026, sesión SUEÑO): pestaña Sueño (`features/sueno/`, hoy
> como pantalla suelta y desde Perfil > Me despierto / Me duermo, lista para
> la carcasa de Cuerpo como `SuenoTab`). Migración `0105_sueno`
> (`sueno_horario` por día, 22:00 a 6:00 por defecto; `sueno_registros` por
> noche). Horario por día de la semana con aviso si quedan menos de 7 h;
> rutina de la noche (avisos a -60 y -15 min, payload `sueno`); alarma de
> despertar NATIVA: Android con `setAlarmClock` + servicio que suena por el
> canal de alarma + pantalla completa (`AlarmaSueno.kt`), iPhone con AlarmKit
> en iOS 26+ y 3 avisos en iOS anterior (`AlarmaSueno.swift`); "Ya estoy
> despierto" en un toque y "5 min más" con tope de 2; lo tocado con la app
> cerrada se registra al volver. Registro de horas, racha, gráfico semanal
> con la franja de 7 a 8 h y consejo ("hoy intenta acostarte 9:30 pm").
> Contratos: `horarioSuenoProvider` (silencio y Agenda),
> `avisosHoySuenoProvider` (Hoy), meta "Dormir 7-8 h" enchufada en
> `fuentes_metas.dart`. CI: job `ios-build-check` compila iOS sin firmar en
> cada cambio nativo de iOS. Lectura de sueño opcional: Android lee Health
> Connect (`SaludSueno.kt`, permiso desde la tarjeta de Sueño, minSdk 26) y
> solo llena noches sin toques (los toques mandan); iPhone (HealthKit) queda
> APAGADO detrás de `kSaludIos` y `MATIX_HEALTHKIT` hasta activar HealthKit
> en el App ID y la firma. Marcar en un toque (16-dic): en Android, botón
> Dormir del panel de ajustes rápidos (`SuenoTileService`, se ofrece con el
> diálogo del sistema en Android 13+) y atajos del ícono (`AtajoSuenoActivity`),
> los dos en la misma cola local del widget Sueño de WIDGETS; en el iPhone,
> App Intents Me voy a dormir / Ya estoy despierto en Runner (Siri, Spotlight,
> botón de Acción, Tocar atrás y automatización del modo Dormir, pasos en
> `docs/Sueno_Atajos_iPhone.md`), sin cambiar la firma. Me voy a dormir apaga
> los avisos de rutina de esa noche ANTES de guardar (sin red o en segundo
> plano) y `sincronizarSueno` ya no los reprograma. Hora real en que te
> dormiste (16-dic, migración `0106_sueno_dormido`: `dormido_en` y
> `dormido_confirmado`): en Android, con la opción prendida y el permiso de
> Acceso al uso, en la mañana Matix estima cuándo te dormiste con el último uso
> del teléfono después de acostarte (`estimar_dormido.dart`; un hueco de 60 min
> ya es sueño) y pregunta en Sueño; solo una hora confirmada cuenta para las
> horas dormidas (si no, horas en cama). iPhone, ya hecho pero APAGADO con la
> extensión de WIDGETS: Sueño en la pantalla de bloqueo, botones del Centro de
> control (iOS 18) y actividad en vivo Durmiendo con Ya estoy despierto
> (`SuenoExtras.swift`, `SuenoActividad.swift` compartido, `SuenoActividadApp.swift`;
> `--activar` suma `NSSupportsLiveActivities`). Falta: probar en el Honor y
> en el iPhone.
> Noches sin hora de dormir (23-dic): en producción las 7 noches tenían solo la
> hora de levantarse (nunca se tocó Me voy a dormir; ningún camino perdía el
> toque). Ahora, al tocar Ya estoy despierto sin esa hora, Sueño pregunta ¿A qué
> hora te dormiste? con horas de un toque (tu horario, lo de costumbre, por tu
> teléfono si hay permiso de Acceso al uso), Otra hora y No me acuerdo; si se
> despertó desde la alarma, el widget o la notificación, Hoy lo pide en la
> mañana. Anoche dice qué falta y tiene Completar; las noches viejas se
> completan una por una en su tarjeta. Solo cuenta la hora que él elige. Anoche
> separa las horas de la hora de acostarse (dormiste bien, te acostaste 1 h 10
> min tarde) y usa un solo formato de hora (11:10 pm).
> Recuperar sueño (26-dic, sin IA): TarjetaRecuperarSueno + recuperarSuenoProvider,
> listas para que REDISEÑO las ponga en Hoy. Cuenta lo que faltó dormir (solo
> noches completas; sin hora de dormir pide completarla), propone una siesta en
> un hueco libre de hoy (eventos y tareas con hora; corta de 20 min por defecto,
> de 1 h 30 si faltaron 2 h o más; desde las 12 y nunca después de las 3 pm) con
> Agendar siesta (avisos para acostarse y despertar), Otra hora y Hoy no; sin
> hueco, acostarse 15 o 30 min antes. Desde las 5 pm avisa si la alarma no
> alcanza para lo de mañana temprano (2 h antes; Flambo a las 9). Una al día,
> calla si durmió bien. La siesta va aparte de las noches. Fuentes en
> docs/Sueno_Recuperar.md. Falta: insertarla en Hoy (REDISEÑO) y probar.
> Con mucha deuda y la tarde libre ofrece corta o larga (él elige; si la larga
> acaba tarde, una frase con el costo) y cuenta el total del día (noche +
> siesta) aparte de la noche. Plan de ajuste gradual en Sueño: meta de esta
> noche = su hora típica reciente (mediana de 5 noches) menos 15 min (30 si
> está a más de 2 h), nunca antes del objetivo guardado, que no cambia; la
> hora de levantarse queda fija; una noche mala no retrocede todo; barra de
> avance.
> Alarma reforzada (Sueño > Alarma y rutina > Para levantarte de verdad, todo
> apagado por defecto y ajustable): veces de posponer de 0 a 3; en Android,
> apagarla resolviendo una suma corta, con salida clara (mantener presionado
> "Apagar sin la suma"); volver a sonar a los 5 min con "¿Sigues de pie?"
> (Android hasta 3 veces si no responde; iPhone con iOS 26 una vez). En
> iPhone no hay suma: el botón de apagar de AlarmKit es del sistema. Antes de
> iOS 26 solo hay avisos, sin estas opciones. No probado en teléfono.
> Rama sueno/modo-cama (para la versión siguiente): en Android la alarma toma
> el audio mientras suena (sin poder retrasarse) y hay despertar suave
> apagado de fábrica (sube 60 s y pasa al tono normal; se prende tras
> escuchar la muestra). docs/Sueno_Recuperar.md.
> Modo cama (prueba, rama sueno/modo-cama): pantalla negra con la hora, lo de
> mañana y Matix tenue, espejo y girar 180°, atenuar y mover contra el
> quemado; conversación por turnos con el asistente de siempre (nunca escucha
> mientras habla), "me voy a dormir", cierre del día hablado y lo que suele
> pedir a esa hora aprendido solo en el teléfono. docs/Modo_Cama.md.
> Ronda visual: Matix grande que respira y cambia por fase (escucha, piensa,
> habla, dormido), letra para el techo en horizontal, sonidos para dormir de
> core/sonido que se callan mientras escucha.
> Ronda 3 (noche real): lugares fijos, avisos claros por tipo de error (una
> vez en voz), toque que corta, vibración al escuchar, salir con dos veces
> atrás, voz de noche, respuestas en partes con "¿sigo?", repite/más
> bajo/para, "acuérdame de..." con borra, hora del plan y alarma de mañana,
> soltar la pantalla a los 20 min dormido, cero repintados atenuado o dormido.
> Remates: alarmas por voz confirmadas con día y parte del día; "borra" solo
> quita lo último dictado en esa charla; aviso sin internet según el teléfono.
> Bancos sellados (agentes sin ver el código, una medida): 27/40 y 32/40,
> ninguna alarma con hora equivocada.
> Rutina de la noche programada 4 noches adelante (antes 2): si no abre la
> app, igual le llega "Hora de ir a la cama"; 8 avisos dentro del tope de
> iPhone, la de esta noche primero. La meta del plan va en la noche de hoy;
> las siguientes con la hora guardada hasta que la app recalcule.
> Sueño y el Modo cama aprenden con el motor común (`core/aprender`): en "Lo
> que Matix sabe de ti" sale el área Sueño con la hora en que te acuestas y lo
> que pides en la cama; se corrige la hora del pedido, se olvida y se pausa.
> La pausa solo corta lo de la cama: el plan gradual y la rutina siguen igual
> con pausa, con todo en pausa y tras olvidar. Migración local sin preguntar:
> el interruptor viejo del Modo cama pasa a la pausa.
> Bancos sellados sin excepción y sin errores en silencio.
>
> **Sin servidor, Fase 8 (NUTRICIÓN, 10-dic-2026):** sección NUEVA, diseño
> aprobado por Gian en `docs/Nutricion.md`. N1 HECHA: migración
> `0058_nutricion` (6 tablas con acceso anon + catálogo semilla de 76
> alimentos y platos peruanos con porciones, del INS o estimados), pantalla
> Nutrición "Hoy" (kcal con rango ±10 %, proteína, carbos, grasa, agua en
> vasos, 4 comidas, días anteriores), hoja Registrar (recientes por franja
> horaria, favoritos, búsqueda tolerante, porción por defecto = la última,
> chips ½/1/1½/2, registro rápido solo kcal, deshacer), peso con tendencia,
> perfil y metas (Mifflin-St Jeor, objetivo ganar +300) y tarjeta en Inicio.
> N2 HECHA: "lo mismo que ayer" por comida, comidas guardadas (`0059`,
> pestaña Guardadas en Registrar y "Guardar como comida"), y el chat local de
> Matix entiende nutrición sin IA ("almorcé lomo saltado", "desayuné 2 panes
> con palta", "cené lo mismo que ayer", "tomé 2 vasos de agua", "peso 63,5",
> "cuánto llevo hoy"); pregunta con opciones si un alimento es dudoso. Se
> engancha por `ExtensionChatLocal` (`features/matix/data/`), sin tocar las
> reglas de tareas. N3 HECHA: guía
> del plato (etiquetas como pastillas y pantalla de guía), nota del día con
> una sugerencia concreta, 60 tips (el del día según lo que más falló en la
> semana, también en Inicio) y plan de comidas semanal por reglas (`0061`,
> "Lo comí" lo registra, "Cambiar por otro" plato por plato). N4
> casi hecha (`0064`): recordatorios de comidas y agua (se activan en Perfil
> y metas) y ajuste semanal de la meta según la pendiente del peso (tarjeta
> en Hoy, tú aceptas). Barra a elección
> hecha: en Ajustes eliges las 4 pestañas de los lados (Matix siempre al
> centro); por defecto, la de siempre. Falta la prueba en device.
> Cuerpo > Comida (13-dic): `ComidaCompacta` (tres anillos, Registrar,
> atajos, +vaso en ml, Tus metas de comida) para la pestaña de Cuerpo; agua en
> ml; metas de hoy con ajuste de entreno (EJERCICIO); `avisosHoyNutricionProvider`
> (agua baja de tarde con +1 vaso, proteína pendiente de noche); peso con
> tendencia animada y proyección punteada a la meta; puntos de la semana.
>
> **Sin servidor, Fase 1 (TAREAS, 10-dic-2026):** 1.1 RPCs y triggers de
> tareas en Postgres HECHO (`0053`, `0057`: completar/reabrir con repetición +
> sync árbol/set del día por trigger, papelera, borrado permanente; tests SQL
> como anon). 1.2 `TareasRepository` y `SelectoresRepository` con
> implementación cerebro/Supabase (flag `tareas`), probados con la anon key
> real (`tools/smoke-tareas.py`). 1.3/1.4 parser de fechas y ruta rápida en
> Dart (`app/lib/core/comandos/`), paridad con Python por fixtures
> (`docs/fixtures/`). 1.4/1.5 sin cerebro el chat de Matix es local y sin
> IA (`MatixChatLocal`: crear, consultar, completar, mover, borrar y
> restaurar tareas por título; pregunta en vez de adivinar) y el mic usa el
> dictado del teléfono. Revisión de vencidas viejas (`0065`): en Inicio las
> pendientes vencidas hace más de 30 días van en UNA fila ("Tienes N tareas
> viejas, ¿las revisamos?") que abre una revisión una por una (Ya la hice /
> Archivar / Reprogramar hoy, mañana o fecha / Mantener, con deshacer) y
> "archivar todas las de más de 30/60/90/180 días" con deshacer. Archivar no
> borra (`archivada_en`); Tareas > Archivadas las devuelve. Uso diario:
> Inicio abre con HOY (lo de hoy primero, "+ Tarea" en un toque); crear tarea
> en segundos escribiendo o dictando con el teclado ("pagar luz mañana a las
> 5", muestra cómo entendió la fecha y si supuso a. m./p. m. un toque la
> cambia); deslizar una tarea a la derecha la pasa a hoy y a la izquierda a
> mañana, con deshacer (Inicio y Tareas). Rollover sin cerebro: lo que quedó
> sin hacer (hasta 30 días) sale aparte en Inicio con "Todas a hoy",
> "Revisar una por una" y el aviso honesto si se arrastra mucho
> (`veces_reprogramada`). Planificador local (Fase 5, sin IA ni servidor):
> "Siguiente hueco libre" en Limpiar atrasadas y "Mover al siguiente hueco
> libre" en el detalle de la tarea buscan, hasta 7 días adelante y en hora de
> Lima, un hueco de 30 min dentro de tu disponibilidad por día (Ajustes, ahora
> visible sin cerebro), sin pisar eventos (también recurrentes), clases ni
> otras tareas con hora; la dejan como bloque, con deshacer. Si no hay hueco,
> lo dice. Más simple y dinámico (13-dic): deslizar a la derecha = hecha,
> a la izquierda = posponer (lo atrasado va a hoy; lo demás, un día después),
> ambos con deshacer; Tareas en Todas / Hoy (con lo atrasado) / Próximo /
> Algún día; atrasadas resaltadas en rojo con "Todo a hoy" o "Con el
> planificador" (las acomoda seguidas sin pisarse), un deshacer para todas;
> tarea del proyecto en una línea desde su detalle. Hooks de avisos
> (`tareas/data/avisos_tareas.dart`: alGuardar / alQuitar) para que
> Notificaciones programe los recordatorios. Falta: la prueba en device.
>
> **Sin servidor, Fase 4 (UNIVERSIDAD, 10-dic-2026):** cursos, horario de
> clases, evaluaciones, apuntes (papelera, archivar, retomar), proyectos y
> repaso semanal leen y escriben DIRECTO en Supabase (flags `universidad`,
> `apuntes`, `proyectos`, `repaso`). Reglas de proyectos en la base
> (`0054_proyectos_reglas`: tope de 3 activos, prioridad única, acción
> siguiente coherente, `inactivo_desde`/`ultima_actividad_en`; tests SQL como
> anon). Repaso semanal sin IA (`0055_repaso_semanal` + plantillas en Dart).
> % de avance portado a Dart con paridad de casos. Plan del proyecto editable
> sin IA (`0066_arbol_editable`): plantillas por tipo (app, estudio, negocio,
> contenido, evento, simple), fases y pasos a mano (agregar, renombrar,
> subir/bajar, borrar, tocar para avanzar estado); crear un proyecto abre su
> plan. Universidad para el día a día: panel con clases de hoy, lo que se
> viene en 3 semanas (hoy/mañana/en N días), "¿cómo te fue?" para poner notas,
> promedio sobre 20 y nota que necesitas para aprobar (10.5), editar/borrar
> cursos y evaluaciones, horario de la semana. Falta probar en el teléfono.

## Estado real por capa (gana el código)

| Capa | Estado | Evidencia |
|---|---|---|
| 1 — Armazón del hub | HECHA | migr. 0001+, `home_shell`, CRUD completo, notis locales |
| 2 — Chat/voz | HECHA, sin IA desde dic-2026 | chat local determinista (`features/asistente`, `MatixChatLocal`), dictado y voz del teléfono; Whisper, manos libres y wake word retirados |
| 3 — Memoria/RAG | HECHA | migr. 0048 `recuerdos` (RAG unificado auto-recuperado), tutor |
| 4 — Google | PARCIAL | OAuth (0007), `routers/google.py`, Calendar con sync manual |
| 5 — Casa (Home Assistant) | Fuera del repo | stack Docker local (homeassistant/whisper/piper) |
| 6 — PC/archivos | HECHA hasta 6.3 | `agente_pc/` funcional + tools `pc_*` + control de pantalla |
| 7 — Visión | HECHA | cámara en vivo + `/matix/digitalizar-captura` |
| 8 — Proactividad | Base HECHA | `matix/proactividad.py` con detectores de riesgo |

Última migración aplicada en prod por BASE: `0073_apuntes_img_privado.sql` (las sesiones crean migraciones en paralelo: mira `supabase/migrations/` y usa el siguiente número libre).
Migraciones 0038-0048 confirmadas aplicadas en prod.

Bitácora viva del proyecto. Si la sesión se reinicia, lee primero
`CLAUDE.md`, después `docs/Mapa_del_Hub.md`, después
`docs/Plan_Capa1.md` y por último este archivo para saber dónde
estamos.

Convención: el paso "en curso" tiene `→`, los terminados `✓`, los
pendientes `·`.

---

## Criterio de "Matix 1.0 terminada"

1. ✓ Capas 1-3 (hub, chat y voz, memoria/tutor) funcionan sólidas a diario.
2. ✓ El horario automático arma el día, replanifica, y se confía en él.
3. ✓ El acceso agéntico al teléfono (C.2) hace los flujos seguros habituales.
4. ✓ Resiliencia de proveedores: si uno cae, Matix sigue funcionando.
5. ✓ Usado como sistema principal 7 días seguidos sin romperse nada crítico.

Fuera de 1.0 (post-1.0 / 2.0): agente PC completo, casa inteligente,
Google sync completo, cámara avanzada, proactividad plena, capa de
comandos unificada, voz con ElevenLabs.

---

## Qué entregó 1.0

Superficie que quedó viva y se usa a diario:

- **Hub completo**: Inicio (presencia Matix, robot, "Tu día", widgets),
  Tareas (con prioridad, fechas, subtareas, papelera), Calendario (mensual +
  lista del día, eventos fijos y recurrentes, asistencia con confirmación),
  Universidad (cursos, entregas, exámenes, calificaciones, sesiones de clase,
  evaluaciones), Apuntes (etiquetas, búsqueda, conversión a tareas), Proyectos
  (con árbol, fase actual, capacidad estimada y modalidad), Finanzas básicas
  (movimientos, categorías, consultas), y la búsqueda global desde Inicio.
- **Chat + voz con Matix**: chat persistente con historial, modo voz manos
  libres, wake word entrenado por el usuario, transcripción Whisper, captura
  rápida desde Inicio (tarea o apunte en un toque). **Voz UNIFICADA**: una
  sola voz del dispositivo (flutter_tts) en TODOS los puntos (chat, manos
  libres, cámara, briefing, cierre), config centralizada en `VozConfig`/
  `VozPrefs` (voz/tono/velocidad) que todos aplican; ajuste "Voz de Matix" en
  Ajustes (elige voz es, sliders, probar, ayuda voces Google). El cloud
  (OpenAI tts-1) es solo ÚLTIMO recurso; ElevenLabs fuera por defecto.
- **Memoria + RAG + modo tutor**: memoria personal de Matix (lo que sabe del
  usuario), RAG sobre apuntes y biblioteca de material por skill/bloque
  (calistenia, inglés con bloques 1-6 ingeridos, etc.), recall semántico del
  historial, modo tutor que explica y genera práctica.
- **Horario automático**: plan del día determinístico que coloca tareas en
  ventanas libres reales, respeta anclas, buffer de transición tras
  compromisos fuera de casa, replanificación desde "me acabo de levantar",
  rollover de lo aceptado-no-hecho, apartado de huecos libres con sugerencia
  dosificada.
- **Acceso agéntico al teléfono (C.2)**: enviar mensaje (WhatsApp/SMS/correo),
  iniciar llamada, crear evento del teléfono, abrir app/URL/mapa, leer la
  galería, leer la pantalla — todos con confirmación previa cuando es
  irreversible.
- **Resiliencia de proveedores**: failover OpenAI ↔ Anthropic para chat,
  visión y JSON; cadena de respaldo de TTS (ElevenLabs/OpenAI cloud → voz
  nativa); embeddings degrada a sin-RAG si falla; cámara con reintentos y
  timeout agresivo.
- **Cámara en vivo con narración**: muestreo de frames, narración corta del
  modelo, voz device-first del Honor con fallback a cloud.
- **Notificaciones de accountability + proactivas**: rendición de cuentas y
  nudges de plazos con dial de intensidad (suave/medio/intenso/máximo),
  asistencia a eventos fuera de casa, recordatorios pre-actividad (lead
  ~15 min), resumen matutino, nudges del próximo bloque, programadas con el
  AlarmManager nativo (sobreviven a MagicOS sin depender del receiver del
  plugin), respetando quiet hours y dedup.
- **Widgets de pantalla de inicio (Android, 16-dic-2026)**: ocho widgets
  (Anotar, Hoy, Próximo, Plata, Sueño, Agua y comida, Metas, Pregúntale a
  Matix), claro/oscuro con la paleta de Matix y responsivos (RemoteViews).
  Los botones (Hecho, Ya pagué, Hoy sí, +1 vaso, Me voy a dormir, Ya estoy
  despierto) escriben primero en una cola local, repintan al instante y Dart
  los sube en segundo plano con la lógica de cada área (reintento con
  WorkManager y al abrir). Investigación, bocetos y decisiones en
  `docs/Widgets.md` y `docs/bocetos/widgets.html`. Matix sale en Hoy (su
  pose cambia con el día: feliz, sorpresa, celebra, duerme, visor-vacio),
  Sueño (duerme) y Pregúntale (feliz). Falta probarlos en el Honor
  (necesitan release completo, no patch).
- **Widgets dinámicos (23-dic-2026)**: Siguiente (antes Próximo: lo que
  toca ahora con cuenta regresiva nativa, Hecho, Posponer y pasar al
  siguiente), Calendario + urgentes (el mes con puntos por día, lo atrasado,
  hoy y próximo con Hecho; tocar un día lo muestra), Sueño pregunta a qué
  hora te dormiste con horas de un toque, y Deshacer de 6 s tras cada Hecho.
  Se repintan solos en cada borde (inicio y fin, modo de Sueño, medianoche
  de Lima) con una alarma inexacta que no despierta el teléfono. Se ponen
  desde Ajustes > Widgets de inicio con un toque (pin del launcher).
  Análisis por widget y orden recomendado en `docs/Widgets.md` §6. En el
  iPhone, lo mismo en la extensión apagada.
- **Widgets rediseñados (31-dic-2026)**: los diez (se suma Entreno) con un solo
  sistema visual en Android y iPhone, vista previa real en el selector
  (`previewImage`, claro y oscuro; en Android 15+ también `setWidgetPreview`)
  y menos trabajo al ponerlos (una escritura por refresco, pintado fuera del
  hilo principal y una sola vez). Se ven en el CI con "Galería de widgets"
  (fotos y tiempos en emulador y simulador). Sistema, causas y medidas en
  `docs/Widgets.md` §7. Falta probarlos en el Honor (release completo).
- **Widgets del iPhone (WidgetKit) APAGADOS**: los mismos diez en
  `app/ios/MatixWidgets/` (iOS 17, App Intents, misma cola), fuera
  del proyecto de Xcode y con `kWidgetsIos = false`; el CI los compila sin
  firmar. Encenderlos pide los pasos del portal de Apple de
  `docs/Widgets.md` §3 y un release completo.
- **Robot companion**: presencia de Matix en Inicio + burbuja flotante;
  acción siguiente tocable; despedida nocturna.
- **Base del agente PC (Capa 6 — Fase 1)**: agente local en la PC,
  autotest de conexión, listar/leer/mover/renombrar archivos, organizar
  carpeta, resumir documento — con confirmación para acciones destructivas.

Bajo la línea: cerebro y app con tests verdes, CI bloqueante (analyze + tests
+ APK release), instrumentación de latencia por turno (clasificador rápido
pre-LLM + tools en paralelo + prompt caching en ambos proveedores), backups
deterministas, y migraciones siempre aplicadas vía helper.

---

## Siguiente capítulo: 2.0

Distribución (10-dic-2026, sesión APP): el APK ya no es público (bucket `apks`
privado, URL firmada temporal leída con la anon key); existe `app/ios/` y un job
de CI que firma y sube a TestFlight sin Mac. Los 5 secrets de iOS están cargados;
el CI ya registra el bundle id, crea certificado y perfil y compila el IPA (build
222). El 228 crasheaba al abrir: `flutter_contacts` 1.x desenvolvía a la fuerza la window del AppDelegate, que con UIScene es nil; se usa una copia parchada en `app/third_party/flutter_contacts` (quitarla al migrar Android a AGP 9 y pasar a la 2.x). Primer build aceptado por Apple: 228 (Xcode 26.3, SDK iOS 26.2; el 222
se rechazó por SDK 18.5, ITMS-90725). PENDIENTE con fecha límite ABRIL 2027:
Apple exigirá el SDK de iOS 27 (Xcode 27). El job `ios-testflight` ya elige
solo el Xcode más nuevo del runner (paso "Xcode 26 o más nuevo"); cuando GitHub
traiga Xcode 27 el aviso desaparece solo. Si para marzo 2027 el runner
`macos-15` no lo tiene, cambiar `runs-on` a la imagen macOS más nueva y subir
el mínimo del paso a 27. En iOS se
quita `flutter_onnxruntime` del build (download.onnxruntime.ai murió; wake word es
solo Android). DEMO WEB (11-dic-2026): https://matix-demo.vercel.app (proyecto `matix-demo` en el Vercel de Gian), con la protección gratuita de Vercel en todos los despliegues: solo abre quien inicia sesión en Vercel con su cuenta. Gian aceptó que la web lleve la anon key con sus datos reales. El job `web-vercel` compila y despliega en cada push a `main` que toque `app/` tras el gate verde (no cuenta como publicar a teléfonos); usa los secrets `VERCEL_TOKEN` (token `matix-ci`, solo el proyecto matix-demo), `VERCEL_ORG_ID` y `VERCEL_PROJECT_ID`, todos cargados el 11-dic; sin ellos el job se salta. En web no corren widget, notificaciones ni segundo plano (`esAndroid`). PUBLICAR ES A PROPÓSITO (decisión de Gian, 10-dic-2026): un push a `main` corre solo el gate; a los teléfonos (APK, TestFlight, patches de Shorebird) se publica solo a mano (workflow_dispatch) o con un tag `v*`. Actualizaciones por aire con Shorebird: si un cambio es solo Dart, el CI
publica un patch que la app baja sola, sin pasar por TestFlight ni por el APK;
si es nativo, hace el build completo. Base actual: release 1.0.0+292 (11-dic-2026, primera con AGP 9, Android + TestFlight); los patches de Shorebird van sobre ella. Android ya está en AGP 9.1.1 / Gradle 9.3.1 / Kotlin 2.3.20 (11-dic-2026; el job `android-build-check` compila el APK con Flutter 3.44.1 sin publicar; pasar a 3.50 exige Kotlin 2.4 y subir `flutter_onnxruntime`). Todas las plataformas de un release usan el mismo Flutter (3.44.1) y se compila con `--no-tree-shake-icons`, porque si no, cualquier ícono nuevo rompe los patches. Guía: [`docs/DISTRIBUCION.md`](DISTRIBUCION.md).

El norte de la 2.0 vive en [`docs/Matix_2.0_Norte_Capa_de_Comandos.md`](Matix_2.0_Norte_Capa_de_Comandos.md).

Capa 7 (digitalización por cámara) — sobre la capa de comandos: HECHO. Generaliza
el OCR de sílabo a cualquier documento/pizarra y crea por los comandos canónicos.
`llm.extraer_documento_json` clasifica (tareas/sílabo/horario/eventos/apunte) y
estructura en UNA sola llamada al modelo barato (gpt-4o-mini, modo JSON), por
texto (OCR on-device — la imagen se queda en el teléfono) o por imagen (pipeline
de visión barato con failover); solo digitaliza lo escrito, no inventa.
`POST /matix/digitalizar-captura` propone (no persiste). La creación de lo
CONFIRMADO va por `digitalizacion.crear_desde_captura` → cada ítem por su comando
canónico (crear_tarea / crear_curso + crear_sesion_clase + crear_evaluacion con
el curso_id enlazado / crear_evento; apunte por insert+índice, gap de comando de
apuntes), expuesta en `POST /matix/crear-desde-captura` (solo tras confirmar).
Extracción y creación son endpoints separados = gate de confirmación. Lo nativo
(captura + OCR on-device + pantallas de revisión de la app) no corre en tests.

Capa 8 (proactividad) — detección anticipada de riesgo + intervención dosificada:
HECHO. El motor `cerebro/app/matix/proactividad.py` (ya existente, con toda la
dosificación: niveles con tope diario, baja-el-tono-si-se-ignora, dedup por tema
en `proactividad_enviados`, silencio/ventana vía `permitido_ahora`, un aviso a la
vez) se EXTENDIÓ con los detectores de riesgo, deterministas y sin LLM en el
trigger: día sobrecargado (el planificador recortó trabajo), proyecto estancado
en la banda temprana [3,5) días (el aviso sostenido a 5+ lo sigue dando el motor
de evolución, no se pisan), evaluación próxima (1..7 días) sin estudio agendado,
y skill activa sin práctica ≥7 días (toque ligero). Cada uno surfacea por el push
existente con acción de un toque (deep-link rollover / proyecto / hoy). Corre en
el tick del scheduler que ya existía. Lo nativo (FCM + scheduling local de la
app) no corre en tests; la lógica determinista (detectores, dosificación,
selección) sí está cubierta con FakeDB.

Avance — Fase 1 (cimiento de la capa de comandos): HECHO. Existe un registro
tipado de comandos (`cerebro/app/comandos/`): cada comando declara nombre,
params, riesgo (segura/consecuente/prohibida) y UN handler único, con logging
por invocación. El comando es la única fuente de lógica; el endpoint de la app
(UI) y la tool de la IA son envoltorios delgados sobre el MISMO handler — una
sola ruta canónica. Tareas migrado como piloto (crear/lote/editar/completar/
reabrir/eliminar/restaurar). Consolidó dos bugs reales: D1 (la captura rápida
crea siempre Tarea, nunca Evento) y D5 (completar por checkbox, por comando o
por el bloque de Tu día deja el mismo estado, con repetición y sync de árbol).

Avance — Fase 2 (Universidad): HECHO. La sección Universidad entera pasó al
registro con el mismo patrón. Comandos en `comandos/universidad.py`: cursos
(crear/editar/eliminar/consultar), sesiones de clase (crear, crear_sesiones_
clase recurrente, editar/eliminar/consultar) y evaluaciones (crear/editar/
eliminar/consultar con filtro por curso y rango de fechas). Los routers
`cursos`/`evaluaciones`/`sesiones_clase` quedaron como envoltorios (POST/PATCH/
DELETE → comando; GET de lectura directos). Hito de capacidad: la IA ahora VE
Universidad — 13 tools nuevas (antes la sección era invisible para Matix), así
responde «¿qué cursos llevo?» o «¿qué evaluaciones tengo esta semana?». La
recurrencia de clases NO usó G5: una clase «lunes y miércoles» es N filas de
sesiones (una por día), el modelo existente; la recurrencia general de
`crear_evento` queda para Fase 3 (Calendario). Helper comando→HTTP extraído a
`comandos/http.py`, compartido por los 4 routers. Borrados de Universidad son
duros → la IA pide confirmación.

Avance — Fase 3 (Calendario / Eventos): HECHO. Eventos migrado al registro:
crear/editar/eliminar/restaurar/consultar como comandos (`comandos/eventos.py`),
con el endpoint de la app y la tool de la IA envolviendo el MISMO handler. Se
creó el motor de recurrencia ÚNICO (`comandos/recurrencia.py`): una sola fuente
de verdad para "esto se repite". `horario` lo importa y re-exporta (compat);
las sesiones de clase (Universidad) y los eventos semanales miden el día con la
misma vara, así la recurrencia de clases que la Fase 2 dejó pendiente de G5
quedó reconciliada. Recurrencia general (G5): diaria/semanal(días)/mensual +
fin nunca/hasta/conteo, con editar/borrar recurrente en los tres alcances
estilo Google Calendar (toda_serie / solo_esta / esta_y_futuras); "solo_esta"
usa la columna nueva `recurrencia_excepciones` (migración 0046, aditiva).
Consolidó D4: formulario manual, OCR de sílabo e IA crean por `crear_evento` —
una sola ruta con acceso a recurrencia; el router conserva la orquestación de
Google Calendar sobre el comando.

Avance — Fase 4 (Proyectos): HECHO. Proyectos migrado al registro
(`comandos/proyectos.py`): crear/editar/aparcar/terminar/reactivar/eliminar/
consultar como comandos con handler único; el endpoint de la app y la tool de
la IA envuelven el MISMO handler. Consolidó la lógica que estaba duplicada
entre el router y las tools (tope de 3 activos, prioridad única, coherencia de
la acción siguiente, `inactivo_desde`, tope blando de skills) en una sola
fuente. Acción siguiente (G9): nuevo `definir_accion_siguiente` para DEFINIR o
CAMBIAR la acción siguiente desde la IA (antes solo se marcaba hecha o se
cambiaba por el PATCH del router); `marcar_accion_siguiente_hecha` migrado.
Resto de D5: nuevo `completar_avance_proyecto` cierra un nodo del árbol por
cualquier camino (UI, IA, o el bloque agendado de Tu día) — el camino del
bloque pasaba por un update directo y ahora enruta al comando, que refresca la
actividad del proyecto, así el % y el motor de evolución quedan consistentes.
El motor de evolución sigue intacto: el % se deriva de los estados de los nodos
y la suite de árbol/intake sigue delegando a sus módulos (no se reescribió).

Avance — Fase 5 (Planificador / Tu día): HECHO. El subsistema más
interconectado (set del día, plan en ventanas, rollover, despertar, bloques)
migrado al registro (`comandos/planificador.py`): 12 comandos, todos
ENVOLTORIOS DELGADOS sobre las funciones deterministas que ya existían en
`matix.horario`/`planificador_diario`/`rollover`. UI/robot e IA invocan el mismo
handler. Determinismo preservado (no negociable): los handlers no importan ni
llaman al LLM (módulos `matix` importados perezosamente); la IA solo elige qué
comando llamar, el trabajo (huecos, colocación, rundown del despertar, rollover)
lo hace el motor determinista — hay un test-bomba que revienta si algún camino
del bucle tocara el modelo. D3 consolidado: «agregar al día» tiene una sola ruta
canónica vía `agendar_bloque` (UI POST /horario/agendar e IA entran por el mismo
comando; sigue creando Tarea con bloque, nunca Evento pelado). D5/Fase 4
reconciliado: `completar_bloque` enruta a `completar_tarea` y
`completar_avance_proyecto`. La IA ahora maneja el bucle completo (6 tools
nuevas: despertar, agendar, saltar/completar bloque, proponer/aplicar rollover).
El contrato de /rollover/decidir se preservó (sin_hueco/no_existe siguen siendo
200, no error).

Auditoría de la capa de comandos (post-Fase 5): HECHA. Revisión exhaustiva
multi-agente (9 dimensiones + verificación adversarial por hallazgo): 22
hallazgos, 9 confirmados reales, 6 arreglados + limpieza (los 13 restantes,
falsos positivos). Correcciones: mapeo HTTP de tipos de error que faltaban
(no_soportado/sin_accion_siguiente/inconsistencia → 422); /horario/replanificar
volvió a respetar el `ahora` del body; la tool de rollover traduce sus flags a
error tipado para el LLM (el endpoint REST mantiene el dict crudo 200); marcar
acción siguiente propaga el error si completar_tarea falla; guard de ancla
inválida en los splits recurrentes de eventos; imports muertos limpiados.

Siguiente: Apuntes, Finanzas y Ajustes (marginales) si se quisieran; gate de
confirmación de acciones consecuentes (anotado desde Fase 1) — el cimiento de
riesgo por comando ya está puesto en las 5 fases.

Parqueado para 2.0 (no entra en 1.0):

- Agente PC completo y Capa 6 restante (ejecutar comandos, control real más
  allá de archivos, integración con apps de escritorio).
- Voz premium con ElevenLabs (la cadena ya soporta el respaldo; falta la
  voz pinneada del usuario).
- Google sync completo (Calendar, Tasks, Mail vía MCP).
- Casa inteligente (Home Assistant).
- Cámara avanzada (más allá de la narración en vivo: visión continua, modo
  estudiar-conmigo, reconocimiento de pizarras).
- Proactividad plena (Matix actuando por iniciativa propia, no solo
  reaccionando).
- Tier B de acceso al teléfono (acciones más sensibles y compuestas).
- Logimatix / Peyo (las dos extensiones de Matix para los flujos de la empresa
  y la familia).

---

## INVENTARIO — qué tiene Matix HOY (leído del repo · 2026-06-04)

Foto honesta del estado real, sacada del código (no de memoria). Marcas:
COMPLETO (backend + UI usable) · PARCIAL (a medias o solo por chat) ·
SOLO-BACKEND (existe en el cerebro, sin pantalla propia en la app).

### Confirmaciones rápidas (para zanjar dudas)

- Búsqueda web / internet: SÍ existe. Tool `buscar_web` vía Tavily
  (`cerebro/app/matix/busqueda_web.py`, key en `TAVILY_API_KEY`). El modelo
  sintetiza con su voz y cita fuentes.
- Wake word "oye Matix": SÍ existe. Modelo `oye_matix.onnx` (~214 KB) en la
  raíz, endpoints `/matix/wakeword/muestras*`, pantalla `entrenar_voz_screen`.
- Cámara en vivo: SÍ (desde 2026-06-04). Sesión en vivo con narración continua
  por muestreo inteligente (frame cada ~3 s + cambio de escena; topes de
  frames/min, duración y auto-stop). Frame → gpt-4o-mini (detail=low) → frase
  corta → TTS onyx. Endpoint `/matix/narrar-frame`; muestreo y topes en la app
  (`features/live_camara`). Además sigue la visión por FOTO/galería (recibos,
  pizarras, documentos) → OCR/extracción. No promete tiempo real frame-perfect.
  Ritmo en vivo (2026-06-07): loop de captura y visión DESACOPLADOS — la captura
  deja el frame más fresco que pasó el muestreo (ÚLTIMO GANA, sin cola) y la
  visión procesa una sola petición a la vez tomando siempre el más reciente; el
  TTS es interrumpible (época: una descarga superada no suena → sin audio viejo
  acumulado); timeout agresivo por proveedor (~3.5 s) con failover rápido, y se
  respeta el proveedor pinneado (si está en Claude, no intenta OpenAI).
  Indicador honesto "mirando…" mientras la visión piensa. Topes de costo y
  auto-stop intactos.
- Teléfono Tier B: NO. Solo hay Fase 1 (intents), Tier C.0 (leer pantalla, solo
  lectura) y Tier C.1 (enviar WhatsApp tras confirmación). No hay automatización
  libre de tocar/escribir en apps arbitrarias.

### Cerebro — proveedores (RESILIENCIA multi-proveedor)

- Chat/razonamiento/JSON: OpenAI o Anthropic con **failover real**. Si el
  proveedor preferido cae por error transitorio (timeout/5xx/429) **o por
  auth/crédito agotado (401/403/insufficient_quota)**, reintenta UNA vez con el
  modelo comparable del OTRO proveedor. Aislado en `matix/llm.py`.
- **Proveedor preferido** (`config_matix.proveedor_preferido`: openai /
  anthropic / auto, default auto): a cuál apuntar primero; el failover cae al
  otro. Editable desde Ajustes → Modelo. GET/POST `/api/v1/modelos[/proveedor]`.
- Visión (cámara/imágenes): por la MISMA abstracción → gpt-4o-mini o Claude
  (ambos ven imágenes), con failover. La cámara revive aunque OpenAI no esté.
- TTS (texto→voz): voz UNIFICADA del DISPOSITIVO (flutter_tts) como la voz de
  Matix en toda la app; **cadena device-first**: voz del dispositivo → (último
  recurso) OpenAI tts-1 vía `/matix/voz` → texto. ElevenLabs FUERA por defecto
  (gate `tts_elevenlabs_activo`, código conservado). Config centralizada en la
  app (`VozConfig`/`VozPrefs`): misma voz/tono/velocidad en chat, manos libres,
  cámara, briefing y cierre; ajuste "Voz de Matix" en Ajustes.
- STT (voz→texto): Whisper (`whisper-1`, "es") + filtro de alucinaciones;
  **respaldo NATIVO** de Android (`speech_to_text`) cuando Whisper no responde.
- Embeddings (RAG): OpenAI `text-embedding-3-small`. Degradan elegante: sin
  crédito, la búsqueda RAG/recall vuelve vacía (el chat NO se cae) y la ingesta
  responde honesto ("ingesta en pausa: sin crédito de embeddings").

### Memoria UNIFICADA de la vida del usuario — RAG auto-recuperado (Capa 3)

**Causa raíz que cierra:** hasta hoy TODO el recall era por herramienta (el
modelo decidía si llamar `buscar_apuntes`/`buscar_memoria`/`buscar_en_historial`)
→ a menudo NO lo hacía y "Matix no recordaba la vida"; y tareas/proyectos/
universidad no tenían NINGÚN embedding. Ahora hay una tienda semántica ÚNICA,
`recuerdos` (migración `0048`), que el chat recupera **SOLO, automático, cada
turno** e inyecta como contexto — sin depender de que el modelo decida buscar.

- **Tabla `recuerdos`** (`fuente_tipo` ∈ tarea/nota/proyecto/universidad/chat,
  `fuente_id`, `contenido`, `contenido_hash`, `embedding vector(1536)`, `fecha`,
  `metadata`, UNIQUE(tipo,id)). HNSW coseno; RLS sin políticas (solo service
  role). RPC `buscar_recuerdos(query_embedding, match_count, tipos[])`.
- **Ingesta incremental** (`cerebro/app/matix/recuerdos.py`): `indexar` salta el
  re-embeber si el `contenido_hash` no cambió (sin re-embeber cada edición);
  best-effort (si OpenAI cae, guarda sin vector y reintenta luego). Hooks en UN
  punto: `comandos/registro.ejecutar` llama `recuerdos.hook_comando` tras cada
  comando OK (UI + IA convergen) → indexa/olvida tareas, proyectos, universidad
  (cursos/evaluaciones/eventos, enriquecidos con el nombre del curso); las notas
  se enganchan en el router de apuntes (índice doble: `apunte_chunks` para la
  tool + `recuerdos` para el recall). `sesiones_clase` se omite a propósito
  (franjas recurrentes, ruido). Borrar → olvida; restaurar nota → re-indexa.
- **Recuperación AUTOMÁTICA** (`chat.py::_recall_automatico`): embebe el mensaje
  UNA vez por turno y trae, en paralelo, los recuerdos del hub (`recuerdos`) +
  el recall de conversaciones pasadas (`memoria_conversacional`, reusando el
  embedding) — inyecta un bloque MEMORIA con dos secciones. Acotado (top-K 6+3)
  y con UMBRAL de distancia (0.75: descarta matches flojos → no mete ruido). Si
  no hay nada relevante o no hay crédito, no inyecta y el chat sigue igual. Solo
  en la ruta normal (la ruta rápida sin-LLM no lo necesita).
- **Backfill**: `cerebro/scripts/backfill_recuerdos.py` (idempotente por hash;
  omite lo borrado). Corrido en prod: 70 entidades reales indexadas
  (26 tareas, 9 proyectos, 7 cursos, 3 evaluaciones, 25 eventos).
- **Validado**: "¿qué tenía pendiente de OneXotic?" recupera el proyecto +
  tareas reales; A/B confirma que la respuesta pasa de "no tengo acceso a tus
  datos" (sin memoria) a la lista real de pendientes (con memoria).

### Endurecimiento por auditoría adversarial (app/cerebro/agente)

Auditoría multi-agente (10 dimensiones × verificación adversarial, 54 hallazgos
confirmados, 0 críticos). Arreglado lo seguro y claro: (1) **errores tragados**
— `.json()` de Spotify/secretos ahora captura `ValueError` (un 200 con cuerpo
malformado degradaba lanzando JSONDecodeError sin avisar); persistencia del
turno de chat loguea su fallo; el latido del WS del agente y el guard de
instancia del daemon dejan rastro; las tareas del agente loguean el traceback
real. (2) **WS del agente robusto**: si falla el transporte al responder,
re-lanza para reconectar; si falla serializar, manda un error estructurado al
cerebro (nunca lo deja colgado esperando). (3) **Riel de pantalla FAIL-CLOSED**:
si conocía la ventana objetivo pero no puede leer el foco actual, ABORTA en vez
de teclear a ciegas (`ventana_indeterminada`). (4) **Higiene**: el callback de
Spotify ya no renderiza el detalle de la excepción al navegador (solo loguea) ni
usa emojis. Confirmado por la auditoría que SIGUEN sólidos: denylist (gana sobre
allowlist), sin ejecución de shell, credenciales nunca logueadas, `.env`
gitignored y no versionado, anti-inyección en documentos/visión/recuerdos.
Pendientes de DECISIÓN del dueño (no tocados): ver cierre del prompt.
- Observabilidad: el medidor de costos etiqueta proveedor (`por_proveedor`); el
  chat surfacea `failover`/`modelo_usado` (la app muestra "respondiendo con …").
- Búsqueda web: Tavily. Push: Firebase Cloud Messaging (FCM).

### Optimización de tokens / determinismo (palancas estructurales)

- **Flujos deterministas (cero LLM, cero tokens):** rollover (propuesta +
  aceptar/otro-día/lo-suelto), ventanas libres, briefing matutino, cierre del
  día, hitos, contenido de TODAS las notificaciones (incl. rendición de
  cuentas), set/sugerencias del día. El juicio del modelo se mantiene SOLO en:
  chat, intake de proyecto, visión, resumen de documentos, extracción de OCR,
  repaso semanal, y la desambiguación de proactividad (tie-break raro). Un test
  estático (`test_audit_determinista`) enforza que los deterministas no llamen
  al modelo (gate rojo si alguien mete un LLM ahí).
- **Filtrado de tools por turno** (`seleccion_tools.py`): el chat manda solo un
  CORE (~37) + grupos disparados por keyword en vez de las 93 — ~50% menos
  tokens de tools en turnos comunes, sin perder potencia (mensaje largo/ambiguo
  o modo pesado → todas; salvaguarda nunca cae bajo el CORE).
- **Prompt caching:** system ya se cachea en Anthropic; ahora las TOOLS también
  (`cache_control` en la última). OpenAI auto-cachea por prefijo estable.
- **Routing a barato por defecto** (enrutador, modo auto) + recorte de historial
  por turno (`_MAX_HISTORIAL_MENSAJES`) + RAG top-k=5 (verificado razonable).
- **Notis proactivas programadas** (`notis_programadas.py` + endpoint
  `/horario/notis-programadas` + `NotisProactivasService` en app): el cerebro
  arma la lista determinista (resumen matutino + pre-actividad por cada bloque
  con lead default 15 min + nudges del próximo bloque dosificados por dial
  suave/medio/intenso/maximo). La app las mete al scheduler local con
  `flutter_local_notifications.zonedSchedule` → las dispara el AlarmManager
  nativo aunque la app esté dormida (robusto contra MagicOS sin depender del
  receiver del plugin). Respeta quiet hours, dedup por dedup_key estable
  (re-pedir cancela las anteriores y reprograma; cero duplicados). Triggers:
  tras "me acabo de levantar", tras agendar bloques, on-resume throttled 10 min.
  Cero LLM, cero FCM, cero tokens.
- **Clasificador rápido pre-LLM** (`clasificador_rapido.py`): para casos
  LIMPIOS — saludos ("hola", "gracias"), "anota: X" sin verbo-de-acción ni
  fecha, "crea tarea X" / "recuérdame X" sin fecha — el chat se SALTA el LLM
  entero y ejecuta la tool directo (o responde plantilla). De ~2s a ~50ms en
  los inputs más comunes. Defensivo: ante la mínima ambigüedad (fecha,
  imagen/documento adjunto, modo pesado, contenido extra), cae al camino LLM.
- **Tool calls en paralelo** dentro de una vuelta del loop (`asyncio.gather`):
  si el modelo pide `consultar_tareas` + `consultar_eventos` en una respuesta,
  ahora arrancan juntos en vez de en serie — el tiempo de esa vuelta cae a la
  tool más lenta, no a la suma. Antes sumaba round-trips a la BD.
- **Latencia instrumentada por etapa** (`chat.py:_Cronometro`): cada turno emite
  un log estructurado `contexto=Xms llm=Yms tools=Zms persistir=Wms total=…
  modelo=… vueltas=…`. Permite diagnosticar dónde se va el tiempo sin adivinar.
- **Robot instantáneo:** la burbuja de rollover y posponer/reprogramar son
  update OPTIMISTA (instant al tocar) + operación de BD en background; nada pasa
  por el modelo. **Bolita persistente** del robot abajo-izquierda (tocar = chat).
- **"Me acabo de levantar"** (`POST /horario/despertar`, migración 0042): setea
  el ancla de despertar SOLO-HOY (no toca la rutina estándar) y materializa el
  set del día desde esa hora — determinista, instantáneo.
- **Inteligencia del planificador (determinista, sin LLM):**
  - **Transición tras compromisos fuera de casa** (migración 0043): tras una
    clase o un evento con `ubicacion`, reserva un buffer de transición
    (`config_horario.transicion_min`, default 60 min; override por evento en
    `eventos.transicion_min`) donde NO coloca trabajo de casa. Editable por chat
    con `configurar_horario`.
  - **Ningún proyecto activo sin acción siguiente:** si un proyecto de trabajo no
    quedó en el set ni con tarea de hoy, el planificador deriva su siguiente paso
    del árbol (primer nodo fino abierto) o sintetiza "Definir el siguiente paso
    de X". Mata el bug "0%, sin acción".
  - **Apartado de huecos libres:** el plan del día expone `huecos` (ventana libre
    real + duración legible) con UNA sugerencia dosificada que de verdad cabe por
    hueco (pool = lo que no entró, en orden de prioridad). Instantáneo, sin
    tokens. Se surface por el chat/`plan_de_hoy` y la vista nativa "Tu día" en
    Flutter YA lo dibuja (`plan_dia_section.dart`: filtra huecos ≥20min, apartado
    de huecos con botones "Hacer"/"Ahora no"); el REST lleva `huecos`/`sugerencias`.

### Cerebro — tools del chat (128)

Hub básico: crear_tarea, crear_tareas (lote), editar_tarea, completar_tarea,
reabrir_tarea, eliminar_tarea(conf), marcar_accion_siguiente_hecha, crear_evento,
editar_evento, eliminar_evento(conf), crear_apunte, editar_apunte,
eliminar_apunte(conf), registrar_cierre. · Consultas (solo lectura):
consultar_tareas, consultar_eventos, consultar_proyectos, consultar_apuntes,
consultar_movimientos, consultar_uso. · Proyectos: crear_proyecto, editar_proyecto,
aparcar/terminar/reactivar_proyecto, eliminar_proyecto(conf). · Finanzas:
crear_movimiento, editar_movimiento, eliminar_movimiento(conf),
registrar_movimientos (lote por foto), revertir_ultimo_lote. · RAG/biblioteca:
buscar_apuntes, leer_apunte, buscar_material. · Memoria personal: recordar,
actualizar_memoria, olvidar(conf), buscar_memoria. · Memoria conversacional:
buscar_en_historial. · Web: buscar_web. · UX: navegar, preguntar_con_opciones. ·
Modos: activar_modo, desactivar_modo. · Perfil profundo de proyecto:
ver_perfil_proyecto, actualizar_perfil_proyecto, anotar/corregir/borrar_detalle,
iniciar/continuar_entrevista_proyecto. · Árbol (plan): generar_arbol_proyecto,
ver_arbol_proyecto, agregar/actualizar/eliminar_nodo, refinar_fase,
avance_proyecto. · Intake analítico: intake_proyecto, guardar_parametro_proyecto,
puede_planear_proyecto, material_para_proyecto, capacidad_proyectos,
importar_plan_proyecto. · Evolución: revisar_proyecto. · Set del día:
proponer_set_dia, ver_set_dia, aceptar_set_dia, saltar_item_set,
configurar_planificacion. · Horario: plan_de_hoy, replanificar_dia,
configurar_horario. · Automatizaciones: crear/listar/eliminar_automatizacion. ·
Teléfono: redactar_mensaje (SMS/correo), iniciar_llamada, crear_evento_telefono,
abrir_en_telefono, leer_galeria (Fase 1) · leer_pantalla (C.0) · escribir_whatsapp
(C.1). · PC (agente local · Capa 6): lectura (6.0b) pc_listar_carpeta,
pc_buscar_archivos, pc_leer_archivo, pc_resumir_documento · organización (6.1,
proponen y la app confirma) pc_mover_archivo, pc_renombrar_archivo,
pc_crear_carpeta, pc_organizar_carpeta · apps y tareas (6.2, proponen y la app
confirma) pc_abrir_app, pc_ejecutar_tarea, pc_cerrar_app · control de pantalla
(6.3, autónomo con rails, OFF por defecto) pc_controlar_pantalla. (conf) = pide
confirmación por ser destructiva.

### Rendición de cuentas — push con botones de acción

Notificaciones push del SISTEMA con 3 botones ("Sí, lo hice" / "Más tarde hoy"
/ "Mañana") que funcionan con la app cerrada. Contenido determinista
(plantilla, cero LLM/tokens). El botón "Más tarde hoy" aparece SOLO si hay
ventana útil real antes del ancla de dormir (reusa `horario.ventanas_libres`
con `buffer_pre_sueno_min`). Escalada con tope (3 niveles, dedup por tarea,
cooldown 20h; una tarea resuelta no vuelve a aparecer). Silencio nocturno
respetado vía `permitido_ahora` (config_nudges + anclas). Disparo: enganchado
al ritual del cierre (primera ronda) + tick periódico del scheduler cada
minuto. Lado app: el push viene con `data.tipo=rendicion_cuentas`, el handler
de background de FCM repinta con `flutter_local_notifications` (que sí soporta
actions); los taps disparan `manejarTapNotificacionEnBackground` (top-level
`@pragma('vm:entry-point')`) → POST `/push/rendicion-cuentas/accion` (el
cerebro hace completar / rollover.otro_dia / mover al próximo hueco real).
MagicOS/Honor: tile en Ajustes para conceder exención de optimización de
batería (`permission_handler` + `REQUEST_IGNORE_BATTERY_OPTIMIZATIONS`); si
el OEM bloquea el diálogo, abre Ajustes de la app. Migración 0041
(`pings_rendicion_cuentas`). Detalle en `docs/Rendicion_Cuentas.md`.

Extensión (2026-06-07, migración 0044):
- **Asistencia a eventos fuera de casa** (`asistencia_eventos.py`): tras un
  evento con `ubicacion` (clase/gym/cita) que termina, push "¿Fuiste a X?" con
  "Sí fui" / "No fui" / "Reprogramar". La respuesta vive en `eventos.asistencia`
  y alimenta el motor de evolución. Endpoint `/push/asistencia/accion`; tipo de
  push `asistencia_evento`, payload `as:<id>`, handler
  `manejarTapAsistencia`. Dedup por `asistencia_preguntada_en`.
- **Tareas re-etiquetadas** "¿Hiciste X?": Sí / No, mañana / No, más tarde
  (mismo motor `hecho`/`manana`/`mas_tarde`; "más tarde" solo con ventana útil).
- **Intensidad graduable** (`config_nudges.intensidad`, dial en Ajustes:
  suave/medio/intenso/máximo, default intenso). El cerebro la manda en el push;
  la app la mapea (puro, `intensidad_notif.dart`) a mecanismos Android:
  suave=estándar, medio=heads-up, intenso=heads-up+persistente, máximo=+full-
  screen para lo crítico vencido. Canales: `matix_suave` (default),
  `matix_recordatorios` (alta), `matix_critico` (máx). La cadencia de re-alerta
  escala con la intensidad (20/12/6/3 h).
- **Evolución alimentada por dos señales reales**: tasa de cierre de tareas +
  tasa de asistencia (`combinar_tasas`, conservador: la peor manda → faltar a
  eventos también achica el set).
- **Silencio nocturno** gatea ambos ticks (ni el máximo dispara full-screen
  mientras duermes). MagicOS: la guía del modo máximo (batería + full-screen
  intent + autoarranque) reusa `entrega_background_service` y el canal nativo de
  `wakeword_bg_service`. Lo nativo (heads-up/full-screen/ongoing real) es de
  DISPOSITIVO: no corre en CI; cubierto por tests puros del mapeo + contratos.

Refuerzo MagicOS (2026-06-07):
- **Pantalla "Diagnóstico de notificaciones"** (Ajustes → Notificaciones):
  estado de POST_NOTIFICATIONS, alarmas exactas, batería sin restricciones y
  full-screen intent (canal nativo), con CTA que abre el ajuste del sistema
  correspondiente. Botón "Enviar prueba con botones AHORA" que dispara una noti
  real (con la `tareaId='diag-ping'` que el cerebro responderá 404 sin tocar
  datos del usuario). Historial reciente del [ConfirmacionService] muestra
  el último intento + status para cada acción — convierte "no sé por qué falla"
  en "veo qué eslabón falla".
- **ConfirmacionService** centraliza los POST de las acciones de tareas y de
  asistencia (mismos endpoints que la noti). Lo usan: los handlers de background
  (instrumentados), la UI in-app y la pantalla de diagnóstico. Persiste un log
  rotatorio (~30) con `cuando/tipo/ref/accion/ok/statusCode/error`.
- **Confirmación IN-APP** (`ConfirmarPendientesCard`) en Tu día y en Cierre del
  día: muestra tareas pasadas sin completar + eventos fuera-de-casa terminados
  sin asistencia (endpoint nuevo `GET /push/pendientes-confirmacion`), con
  botones que aplican exactamente las mismas acciones del cerebro. El motor de
  evolución sigue alimentándose aunque la noti nunca llegue.
- **Logging en cerebro**: `/push/rendicion-cuentas/accion` y `/push/asistencia/
  accion` ahora hacen `logger.info("…/accion recibida: …")`. El user puede
  verificar contra los logs de Railway si la acción llegó al servidor.

### Widgets de pantalla de inicio (Android · 2026-06-07)

Dos widgets nativos: **"Próximo"** (compacto, una sola cosa: lo que toca ahora o
lo siguiente) y **"Hoy"** (lista del día desde ahora, capada a 4 con "+X más",
diferenciando fijo de tentativo). Puente `home_widget`: la app EMPUJA el plan del
día YA determinista al almacenamiento del widget y dispara el refresco; el nativo
(**RemoteViews**, no Glance — Compose no está en el classpath) SOLO lee y pinta,
sin lógica ni llamadas al cerebro. Selección pura en Dart
(`features/widgets_inicio`, reusa `bloqueActual`/`bloqueSiguiente`). Tokens de
Matix espejados en `res/values/colors.xml`. Refresco: push on-change (un
`ref.listen(planDiaProvider)` cubre completar/saltar/replanificar/despertar/
rollover) + WorkManager periódico (90 min, solo con red) + `updatePeriodMillis`
nativo de respaldo. Tap en ítem → deep link (`matixwidget://abrir?payload=…`,
reusa `_enrutarPayload`); tap en encabezado → Inicio. Estado vacío limpio ("Abre
Matix para ver tu día"). Marcar hecho desde el widget queda para Fase 2 (solo
lectura + deep link). MagicOS: el refresco en background puede morir por la
gestión agresiva — reusa la exención de batería (`entrega_background_service`).
Render nativo: validación en DISPOSITIVO (el unit local no lo prueba); la lógica
de empuje sí está testeada.

Pulido (2026-06-07): se corrigió la CAUSA real del deep link roto en "Hoy" — el
helper `HomeWidgetLaunchIntent` hardcodea requestCode=0 y la igualdad de
PendingIntent ignora el `data`, así que todas las filas colapsaban en un solo
intent (abrían el mismo destino). Ahora un `deepLink(payload, requestCode único)`
por ítem/widget hace que cada fila aterrice en su pantalla. Frescura: además del
push on-change + WorkManager, se re-empuja al volver al frente (recalcula el
"próximo" contra el reloj) y se invalida el plan si cambió la fecha (cubre "día
nuevo"). Diseño: jerarquía fuerte (hora grande monospace + relativo "en X min"),
barra de color por semántica (proyecto azul, evento fijo verde, vencido rojo,
práctica tentativa ámbar), encabezado "HOY · fecha" con distintivo, primer ítem
destacado y resto sobrio, estado celebratorio "¡Todo hecho!", y responsive de
verdad (`onAppWidgetOptionsChanged`: chico = solo el próximo, grande = la lista).
Fuente: monospace del sistema para la hora (Inter/JetBrains Mono no se pueden
bundlear nativo sin GMS en el Honor; documentado).

### Capa 6 — Agente de PC (6.0a cimiento · 6.0b lectura · 6.1 organización · 6.2 apps y tareas · 6.3 control de pantalla)

Daemon local `agente_pc/` (Python) que corre en la PC del usuario y abre una
conexión SALIENTE persistente al cerebro (WebSocket sobre TLS, reconexión por
backoff). La PC siempre inicia; el cerebro nunca inicia hacia la PC; no se abren
puertos. Autenticación por secreto compartido `AGENTE_PC_TOKEN` (header
`X-Agente-PC-Token`, distinto de la API key de la app) + verificación de host
por TLS (CA estándar, sin pinning). Framework de acciones TIPADO (registry con
nivel de riesgo segura/consecuente/prohibida, extensible).

Acciones: **6.0a** listar_carpeta. **6.0b (lectura, SEGURA)** buscar_archivos
(nombre/glob → ruta, tamaño, fecha), leer_archivo (texto, con tope; binarios
no), resumir_documento (PDF/DOCX/TXT/MD → bytes por el canal → extractor del
cerebro reutilizado → resumen con el modelo mini). **6.1 (organización,
CONSECUENTE con gate)** mover_archivo, renombrar_archivo, crear_carpeta,
organizar_aplicar (por tipo/fecha/proyecto: primero PLAN, luego ejecución paso a
paso revalidando cada movimiento). **6.2 (apps y tareas, CONSECUENTE con gate)**
abrir_app (allowlist DURA de apps configurable + denylist hardcoded que gana:
shells/terminales, intérpretes, sistema, instaladores, credenciales, y todo lo
que viva en C:\Windows; lanzado con subprocess SIN shell), ejecutar_tarea
(tareas PREDEFINIDAS y tipadas del registro `tareas.py` — sesion_de_foco,
abrir_proyecto — que componen primitivas seguras; cero comandos arbitrarios),
cerrar_app (graceful, solo los PIDs que el agente abrió esta sesión). **6.3
(CONTROL DE PANTALLA, la más peligrosa — OFF por defecto)** pc_controlar_pantalla:
bucle en el cerebro capturar→visión(gpt-4o-mini, falla cerrado)→rails→actuar,
acotado a 12 pasos; el agente pone las manos (pantalla_capturar/pantalla_accion
con pyautogui FAILSAFE, sin shell). Rails: pantalla prohibida (login/banca/pago/
contraseñas)→abort; anti-inyección (lo visible es DATO); acción irreversible→
gate (pantalla_accion_confirmada); kill switch (mouse a la esquina o Ctrl+C) +
indicador rojo; tope de acciones/sesión; master switch AGENTE_PC_CONTROL_PANTALLA.
Sin borrado todavía (irreversible → fase propia con confirmación reforzada).
Recalibración del riel anti-inyección (`_CONTROL_SYSTEM`): `prohibida` se RESERVA
para pantallas SENSIBLES (login/banca/claves) — un escritorio/navegador/terminal/
Spotify, o una pantalla "con instrucciones", NUNCA es prohibida; el texto de la
pantalla es DATO que se IGNORA, la única intención es el objetivo del usuario. Si
la app aún no está abierta, NAVEGA (no aborta). Antes el modelo sobrecargaba
`prohibida` con "no es relevante / no sé qué hacer" (reproducido: 4/8 falsos
positivos en un escritorio con texto → 0/8 tras la recalibración; un login
sintético sigue dando prohibida). `interpretar_pantalla` ahora loguea el veredicto
del piloto (prohibida/motivo/acción) para diagnosticar futuros aborts.

**Robustez del canal + nunca silencio (D).** Diagnóstico: el agente NO crasheaba
(PID estable en los logs); el WS se caía A MITAD del bucle de control (corte del
proxy de Railway) y el cerebro veía `_ws=None` durante el ~1s de reconexión y
abortaba al instante; además el bucle podía exceder el timeout del chat (45s) →
silencio. Fixes: (1) `canal.enviar_accion` ahora da una **gracia de reconexión**
(12s) si el WS cayó hace poco — un blip a mitad del control ya no aborta la tarea;
si la PC nunca conectó o lleva rato caída, responde "desconectada" al instante.
(2) `bucle_control` tiene **presupuesto de tiempo** (70s): si se agota, para con
"tope" y mensaje claro, nunca silencio. (3) El timeout del chat de la app subió a
**90s** para que el control entre. (4) `registro.ejecutar` del agente loguea el
**traceback real** de cualquier handler que falle (ninguna acción tumba el
proceso). **Acceso amplio (D3):** `AGENTE_PC_ALLOWLIST=~` (todo el perfil del
usuario) — la denylist dura (.env/.ssh/credenciales/AppData/sistema) sigue
ganando, verificado.

Rails: allowlist (default Documentos/Escritorio/Descargas, editable); denylist
dura que GANA (.ssh, .env, llaves, .git, AppData/perfiles de navegador, sistema);
path traversal y symlinks bloqueados por canonicalización (realpath antes de
validar); revalidación por paso (anti-TOCTOU) y sin sobreescritura; sin shell;
audit log local; kill switch (Ctrl+C/SIGTERM); anti-inyección (lo leído es DATO,
nunca instrucciones — el mini que resume recibe orden explícita de no obedecer al
documento); rechazo a correr elevado.

Gate de las consecuentes (triple capa): el modelo solo PROPONE (las tools
devuelven un bloque `accion_dispositivo` tipo `pc_accion`); la app reusa el sheet
de confirmación del agéntico del teléfono; al confirmar, `POST /api/v1/agente/
ejecutar` (whitelist server-side) cruza el canal con `confirmado=true`; el agente
exige esa marca y revalida cada ruta en su borde. Nota (fix del caso «abre
Spotify»): el Literal de `AccionDispositivo.tipo` ya incluye `pc_accion` (antes
la propuesta de PC no validaba contra `ChatResponse` y el chat moría en 500
mudo); hay handler dedicado de `ResponseValidationError` (motivo claro, nunca
silencio) y test de paridad emisor↔schema. El system prompt lleva una sección
«CAPACIDADES EN LA PC» GENERADA del catálogo de tools (`capacidades_pc.py`,
fuente única con test de cobertura): ruteo multi-paso → `pc_controlar_pantalla`
(6.3) y límites reales — el doc de autoconocimiento ya no declara la PC como
«capa futura». Lado cerebro: canal singleton
(`app/agente/canal.py`) + WS `/agente/ws` + GET `/agente/estado` + POST
`/agente/ejecutar`. Si la PC no está conectada, todo responde limpio (no se
cuelga). App: indicador "PC: conectada/desconectada" en Ajustes → Conexión +
chips de las tools en el chat. Guía completa en `docs/Capa6_Agente_PC.md`.

**Arranque automático (autostart).** El agente solo conecta mientras corre; si
no está vivo, Matix ve "PC desconectada" (síntoma de "lo de pc no funciona").
Se deja permanente con un acceso directo en la **carpeta de Inicio** del usuario
(`scripts/instalar_autostart.ps1`; se quita con `desinstalar_autostart.ps1`):
arranca al iniciar sesión, con `pythonw.exe` (sin ventana), sin admin, sin
elevación. Se eligió la carpeta de Inicio y NO una Tarea Programada porque bajo
Task Scheduler el `pythonw` del venv de uv (trampolín que re-ejecuta el
intérprete base) se cuelga en el arranque por handles de stdio inválidos en esa
sesión; la carpeta de Inicio lanza en la sesión interactiva real, donde conecta
sin problemas. Operabilidad: lanzador `scripts/arrancar.py` (resuelve la raíz por
`__file__`, independiente del CWD, y redirige stdout/stderr a
`agente_autostart.log` porque `pythonw` los deja en None) + log de runtime
rotativo `agente_runtime.log` + guard de **instancia única** (mutex de sesión
`Local\MatixAgentePC`: un segundo agente lanzado a mano sale con código 6 en vez
de pelear por el canal).

**Apps en modo PERMISIVO (C2).** `abrir_app` ya NO exige una allowlist: cualquier
app instalada que el usuario nombre se resuelve sola (PATH → App Paths del
registro → búsqueda acotada en `LOCALAPPDATA`/`APPDATA`/`Program Files`). El
único rail que queda es la **denylist DURA** (shells/terminales, instaladores,
herramientas de sistema, todo `C:\Windows`) — innegociable. `AGENTE_PC_APPS_ALLOWLIST`
sobrevive solo como overrides opcionales de ruta. `cerrar_app` cierra solo lo que
el agente abrió en la sesión (por PID). Honestidad: el resultado real de cada
acción de PC (abrió / no encontró / bloqueó por denylist) se inyecta en el CHAT
(`agregarNotaMatix`), no solo en un toast.

**Librería de capacidades TIPADAS (E) — el control de pantalla es el ÚLTIMO
recurso.** Lección (arquitectura tipo OpenClaw): la fiabilidad viene de una
herramienta DETERMINISTA por tarea, no de clicar a ciegas. Nuevo módulo
`agente_pc/capacidades.py` (registrado en `crear_registro`): `abrir_carpeta`
(abre carpeta en Explorador o archivo en su app, sin shell, ruta validada),
`tomar_captura` (PNG full-res a ~/Pictures/Matix, SEGURA), `crear_documento_word`
(`.docx` REAL con python-docx: título/párrafos/tablas, sin tocar la GUI de Word)
y `reproducir_spotify` (URI `spotify:`, determinista, sin clics). Cerebro:
tools `pc_abrir_carpeta`/`pc_captura`/`pc_crear_word`/`pc_reproducir_spotify` +
ruteo en `capacidades_pc.py` que PREFIERE la capacidad tipada y deja
`pc_controlar_pantalla` como fallback.

**Spotify que SUENA de verdad + fin del interrogatorio (F).** Dos cambios:
(1) **Sin fricción en órdenes reversibles**: `abrir_app`, `abrir_carpeta`,
`crear_documento_word` (archivo nuevo, nunca sobreescribe) y
`reproducir_spotify` pasaron de CONSECUENTE a **SEGURA** — se ejecutan DIRECTO,
sin sheet de confirmación ni preguntas («cualquier canción de X» es orden
completa). La confirmación queda para lo que puede perder datos: `cerrar_app`,
mover/renombrar/organizar, tareas tipadas y la acción irreversible de pantalla.
(2) **Reproducción REAL y verificada**: pipeline en `_pc_reproducir_spotify` →
con `SPOTIFY_CLIENT_ID/SECRET` resuelve el track más popular vía Web API; el
agente abre el URI y **MIDE si suena** (`agente_pc/audio.py`: peak de audio del
proceso Spotify vía pycaw + título de ventana «Artista - Canción»); si no
arrancó y hay `SPOTIFY_REFRESH_TOKEN` (Premium, se obtiene una vez con
`tools/spotify_autorizar.py`), ordena play por `PUT /me/player/play` al device
Computer y RE-VERIFICA (`verificar_spotify`). El mensaje dice «suena» SOLO si
se midió; si no, narra el muro exacto (qué variable falta) sin loops. Hallazgo
empírico (en la PC real): abrir `spotify:track:…` a veces auto-reproduce y a
veces solo navega — por eso se mide siempre en vez de asumir. Módulo
`cerebro/app/matix/spotify_web.py` (client-credentials + refresh token, caché
de tokens, mockeado en `test_spotify_web.py`).

**Spotify — vía garantizada PRIMERO (cierre).** El pipeline de
`_pc_reproducir_spotify` se invirtió: con OAuth (Premium) la Web API es el
camino PRINCIPAL, no el rescate. Orden: (1) resolver track; (2) asegurar el
dispositivo — si el cliente de escritorio está cerrado, el agente lo ABRE
(`abrir_app spotify`) y se espera ACOTADO (~12s máx) a que figure en
`/me/player/devices` (`dispositivo_objetivo`, prefiere `SPOTIFY_DEVICE_NAME` =
hostname de la PC, nunca la laptop); (3) `PUT /me/player/play` a ese device;
(4) re-verificar el audio con el agente. Estados honestos: `sonando` (API
confirmó Y se mide audio), `reproduccion_ordenada` (API confirmó pero no se
mide audio local — volumen/mezclador), `abierto_sin_sonar` (con la CAUSA
exacta: sin dispositivo / token vencido o revocado → reautorizar con
`tools/spotify_autorizar_auto.py` / sin Premium 403 / faltan credenciales).
Renovación del access token automática (refresh + caché con expiración).
Credenciales: env vars o `secretos_runtime` (Supabase, solo service role);
`spotify_autorizar_auto.py` guarda todo sin imprimir valores. PENDIENTE del
dueño (una sola vez): crear la app en developer.spotify.com y autorizar
(pasos exactos en el cierre del prompt).

**Spotify — OAuth DESDE LA APP (I).** Se reemplazó el OAuth local por 127.0.0.1
por un flujo authorization-code con el cerebro como redirect público — el dueño
conecta su Premium desde Ajustes, sin Chrome en la PC. Cerebro: router
`spotify.py` (espejo de `google.py`) — `GET /spotify/status`,
`GET /spotify/oauth/url` (URL de consentimiento con scopes
`user-modify-playback-state` + `user-read-playback-state`, state CSRF en memoria
con TTL), `GET /spotify/callback` (PÚBLICO, sin `X-Matix-Key`: Spotify redirige
desde el navegador; valida el state e intercambia el code) y
`DELETE /spotify/disconnect`. `spotify_web` ganó `url_de_autorizacion`,
`intercambiar_code` (guarda el refresh en `secretos_runtime` vía nuevo
`secretos.guardar`, NUNCA lo loggea), `conectado` y `olvidar_refresh`. Redirect
URI: `https://matix-production.up.railway.app/api/v1/spotify/callback` (a
registrar en el dashboard de la app de Spotify). App: tile «Conectar Spotify» en
Ajustes › Conexiones (`features/spotify/`), abre la URL en el navegador del
teléfono y al volver «Ya autoricé» re-chequea. Client ID/Secret YA cargados y
validados (la búsqueda resuelve tracks); falta solo que el dueño toque conectar
una vez. VERIFICADO local: la authorize URL trae scopes y el redirect correcto.

**Spotify — cambio de canción limpio + controles del player (J).** Dos pulidos:
(1) **Reemplazo limpio**: al cambiar de canción ya no se encima una segunda.
`_elegir_dispositivo` ahora prefiere la entrada ACTIVA de ESTA PC (Spotify a
veces registra una entrada duplicada al reconectar → apuntar a la otra dejaba
DOS sonando); el `PUT /me/player/play` reemplaza en la misma sesión. Y la
confirmación pasó a leer el ESTADO REAL del player (`estado_reproduccion` →
`GET /me/player`: qué track suena de verdad) en vez del título de ventana —
se dice «puse X» solo si el player confirma que suena justo esa. (2) **Controles
sin cambiar de track**: nueva `pc_control_spotify` (pausa/reanuda/siguiente/
anterior vía `spotify_web.control_player` → endpoints del player apuntando al
device de la PC), con sinónimos tolerantes a tildes/frases («pásala», «para la
música»). MÚSICA NUNCA CONFIRMA: `pc_reproducir_spotify` y `pc_control_spotify`
son directas; el prompt (`capacidades_pc.py`) prohíbe explícitamente el
«¿quieres que…?» para órdenes de música. Resultado siempre leído del estado
real. Solo cerebro (la app no cambió): redeploy, sin build nuevo.

**Fiabilidad del agente PC — autoarranque con VIGILANTE (G).** Causa raíz del
agente muerto tras un reinicio (boot 2026-06-12): el venv del disco real
apuntaba a un build de Python que no existía ahí (las instalaciones de uv desde
la sesión de Claude caen en un overlay que el sistema real no ve) → el `.lnk`
del Startup lanzaba un trampolín que moría en silencio. Fix en dos capas:
(1) `uv sync` (+ `--extra control`) ejecutado EN CONTEXTO REAL vía tarea
programada → venv real sano (Python 3.14 + todas las deps); (2) tarea
`MatixAgenteVigilante` (cada 5 min, `scripts/vigilar_agente.ps1`, instalador
`scripts/instalar_vigilante.ps1`): si el proceso del agente no está, lo relanza
oculto vía `cmd /c` con stdio explícito a `agente_vigilante.log` (pythonw
directo bajo el scheduler se cuelga; y redirigir a `agente_autostart.log`
chocaba con arrancar.py → PermissionError). El `.lnk` del Startup queda como
arranque inmediato al logon; el vigilante cubre boots donde el Startup no
dispara y cualquier muerte a mitad de sesión. VERIFICADO en vivo: kill →
resurrección + reconexión al cerebro. Reconexión WS con backoff + latido de
datos (25s) + motivo de cada caída logueado ya estaban (sobrevivió 2 redeploys
de Railway reconectando en ~1s); ninguna acción tumba el proceso
(`registro.ejecutar` captura todo y reporta error estructurado). Lote 1
re-verificado EN EL SISTEMA REAL: abrir_carpeta (Explorador), tomar_captura
(PNG 1920x1080 en ~/Pictures/Matix) y crear_documento_word (.docx con tabla,
releído y validado). **Confinamiento del control de pantalla
(la seguridad que falló):** cada captura reporta la VENTANA enfocada; antes de
cada acción el agente verifica que la ventana siga siendo esa (`ventana_esperada`)
y NUNCA actúa si el foco es una superficie de comandos (terminal/Claude/cmd/
PowerShell) — si el foco saltó, aborta. Así no vuelve a teclear en otra app.
Rieles previos intactos (banner, kill switch, tope, denylist, confirmación).

**Librería de capacidades — lote 2 (H): gestión de archivos directa, abrir web,
resumen con modelo fuerte.** Tres incorporaciones, todas deterministas y con la
denylist intacta (`.ssh`, `.env`, credenciales, repo, AppData, sistema →
INVISIBLES aunque estén en el perfil; verificado en vivo: copiar/mover a `.ssh`
o AppData devuelven `rechazada` con el original intacto). (1) **Archivos**: nueva
`copiar_archivo` (`shutil.copy2`, origen intacto, nunca sobreescribe) +
`pc_copiar_archivo`; y migración de criterio: como NINGUNA op de un solo archivo
sobreescribe (todas rechazan si el destino existe), `mover_archivo`,
`renombrar_archivo`, `crear_carpeta` y `copiar_archivo` pasan de CONSECUENTE a
**SEGURA** → se ejecutan DIRECTO, sin sheet de confirmación («solo confirmar lo
irreversible»). `organizar_aplicar` (lote, mueve muchos) SIGUE confirmando con
plan previo. (2) **abrir_web**: capacidad nueva (`capacidades.py`) que abre una
URL en el navegador por defecto sin shell, con riel de esquema (solo http/https;
`file://`, `javascript:`, `data:` → rechazados; un host pelado tipo «youtube.com»
se prefija https tras parsear) + `pc_abrir_web` directo. (3) **resumir_documento**
arreglado de raíz: usaba el modelo BARATO y cortaba a 16k chars; ahora usa el
**modelo FUERTE** y si el doc excede ~12k chars **trocea con sensatez**
(map-reduce: resume cada trozo en paralelo y combina, tope 12 trozos con aviso de
parcial). `extraccion_documentos` ganó `extraer_completo` (sin cap) y `trocear`.
Ruteo en `capacidades_pc.py`; selección en `seleccion_tools.py`. Probado EN LA PC
REAL: copiar (preserva original), mover, buscar, crear carpeta y abrir_web.

**Captura de pantalla (C1).** El control 6.3 captura con `pyautogui`→`pyscreeze`→
`Pillow`. Pillow NO era dependencia dura de pyscreeze, así que faltaba y
`screenshot()` reventaba con un críptico «(PyAutoGUIException)». Se fija `Pillow`
explícito en el extra `control` del pyproject y `capturar_pantalla` ahora loguea
el traceback REAL en `agente_runtime.log` + da una pista accionable.

**Ruteo de modelos por dificultad + failover de crédito (C3).** El modo
Automático ya escala mini↔fuerte por mensaje (enrutador); ahora **operar la PC /
controlar pantalla rutea al FUERTE** (tarea dura). Y el failover entre
proveedores detecta el crédito agotado de **Anthropic (400 «credit balance too
low»)**, no solo el de OpenAI (429): antes ese 400 mataba el turno; ahora cruza a
un GPT fuerte (`claude-sonnet-4-6`→`gpt-5.5`). El par barato/fuerte es
configurable (`/modelos/par`); sirve como camino OpenAI-only cuando Anthropic no
está disponible.

### Cerebro — endpoints REST (~126 rutas, prefijo /api/v1)
(Nota 2026-06-04: se retiró el router /tracks, legacy; ver «Consolidación» abajo.)

CRUD del hub: profile, categorias, cursos, sesiones-clase, tareas, subtareas,
evaluaciones, eventos (con papelera/restaurar/permanente), cuadernos, apuntes
(archivar/restaurar/retomar/permanente), movimientos, proyectos, memoria,
cierres_dia. · Matix/IA: chat, transcribir, voz, capturar-apunte,
clasificar-captura, desglosar-tarea, estimar-duraciones, extraer-documento,
extraer-eventos, extraer-recibo, extraer-tareas, uso, wakeword/muestras. ·
Notificaciones: push (registrar-token, probar, revisar), nudges, rituales. ·
Briefing: hoy, cierre, repaso-semanal. · Horario: GET plan, replanificar,
bloque/completar, bloque/saltar, calendario. · Aprendizaje:
material/ingestar. · Modelos/modos: modelos (par, seleccionar), modos
(activar/desactivar). · Google (Capa 4): oauth/url, oauth/callback, status, sync,
disconnect. · Infra: health, version, docs.

### Cerebro — jobs del scheduler (APScheduler, cada minuto; solo si hay FCM)

recordatorios de tareas/eventos/evaluaciones · rituales (briefing mañanero,
cierre, repaso semanal) · nudges de tareas pendientes · automatizaciones del
usuario · planificador diario (propuesta del set, escalación sobre lo aceptado,
nudge de dormir, sugerencia ligera de skill) · evolución (check-in semanal por
proyecto, celebración de hito de fase, hito de % 25/50/75/100, aviso de
estancamiento). Todo respeta el silencio 22:00–08:00 (America/Lima).

### Cerebro — sistemas de proyectos/skills/intake/evolución/horario

- Perfil profundo de proyecto (0029): objetivo, estado, fase, horizonte +
  detalles con fecha (componentes/próximos pasos/blockers/notas) + entrevista.
  SOLO-BACKEND (se opera por chat; la app solo muestra % y acción siguiente).
- Árbol de descomposición (0030): fases→pasos, elaboración progresiva (fase
  actual fina, lejanas gruesas), % ponderado. SOLO-BACKEND (por chat).
- Intake analítico (0032): tipo (negocio, contenido, construir, skill, físico,
  genérico) con esquema de requeridos+opcionales, gate de meta medible + porqué,
  y análisis de realismo (incoherencias/metas irreales) antes de planear.
  COMPLETO en cerebro; se usa por chat e importación de plan.
- Skills/hábitos (0034): flag `es_skill`; no consumen el tope de 3 (tope blando
  de 2), dosis ligera (nudge suave opcional, sin la insistencia de una tarea).
  Creadas: Inglés (B2) y Guitarra activas con ruta por bloques desde la
  biblioteca; Trading y Portugués parqueadas. SOLO-BACKEND (aparecen como
  proyectos en la app; sin pantalla dedicada).
- Evolución/seguimiento (0033): review holístico (modelo fuerte), generación
  progresiva sin duplicar, check-in semanal honesto, hitos, estancamiento +
  re-scope, adaptación al ritmo (no apila si vas atrasado). SOLO-BACKEND + push.
- Set del día (0031): set chico priorizado desde los árboles, insistencia sana,
  anti-fatiga. Se ve dentro de la vista «Hoy» y por chat (el viejo
  `planificar_dia` se retiró el 2026-06-04).
- Horario (0035): config_horario (anclas/despertar/dormir/pico/buffers),
  ventanas libres, colocación del set (pico para lo importante, skills en
  ventanas ligeras), replan, empuje al calendario. COMPLETO backend + UI nueva
  (vista «Hoy» en Inicio); falta validación en device.

### Cerebro — integraciones

- FCM (push): notificaciones locales/push; el scheduler solo corre con
  `FIREBASE_SERVICE_ACCOUNT_JSON`.
- RAG/biblioteca_material (0015): `material_chunks` (skill+bloque+embedding);
  tool `buscar_material` + `POST /material/ingestar`. Skills con material:
  ingles, guitarra, calistenia, trading, portugues. Skills activas como
  proyectos: Inglés, Guitarra, Calistenia; parqueadas: Trading, Portugués.
  SOLO-BACKEND (sin UI para
  navegar la biblioteca).
- Teléfono: Fase 1 intents (abrir app/url/mapa, llamar, SMS/correo prellenado,
  leer galería) COMPLETO · Tier C.0 leer_pantalla (accesibilidad, solo lectura)
  · Tier C.1 escribir_whatsapp (envía tras confirmación). Tier B NO existe.
- Google (Capa 4): OAuth + sync de calendario. PARCIAL/temprano (tile en
  Ajustes + endpoints; no es el foco actual).

### App (Flutter) — pantallas y secciones

- Atajos aprendidos (10-dic-2026, migración 0060): cuando el chat local no
  entiende una frase, pregunta qué quiso decir (crear tarea, apunte, ver
  pendientes, otra frase o nada) y la guarda en `atajos_aprendidos` (frase
  normalizada → comando + parámetros). La próxima vez la reconoce directo.
  Offline-first: copia local en SharedPreferences con cola de cambios que se
  sube a Supabase con red. Ajustes > Lo que Matix aprendió los lista y borra.
  Sin IA (`features/atajos/`, integrado en `MatixChatLocal`).
- Sonidos, rondas 2 y 3 (26-dic-2026, en la rama `claude/matix-app-ac7897`,
  entran a main cuando el DIRECTOR avise): seis ambientes por capas de largos
  distintos que arrancan al azar (lluvia, mar, ruido marron, noche tranquila,
  concentracion, fondo suave), medidos sin oido (aspereza, golpes, tonos fijos,
  estereo, mono y parlante) y corregidos; version "Para dormir" que en 30 min
  se vuelve mas oscura y baja; temporizador con bajada suave; llamadas,
  audifonos, dictado y voz de Matix; en Android un servicio en primer plano
  con notificacion (Pausar, Apagar, cuenta regresiva) solo mientras suena, y
  la alarma de Sueño lo calla. Propuestas sin tocar otras zonas: despertar con
  subida de 60 s y 3 sonidos propios para avisos. Detalle en docs/Sonidos.md.
- Sonidos, etapa C (26-dic-2026): Matix suena (audioplayers 6.8.1, solo
  efectos con sesion ambiente). Estilo Mixto por defecto (calido el dia a dia,
  cristal nivelado para aparece y meta), cambiable en Ajustes > Sonidos con
  Escuchar por efecto, volumen propio e interruptores. Suenan Tacto.exito,
  Tacto.fuerte, celebrar() y los avisos del entreno y el box; Tacto.ligero no.
  Ambientes (lluvia, mar, fondo) en bucle cruzado, solo si Gian los inicia;
  falta probar el bucle en iPhone. Cambia algo nativo: version completa.
- Sonidos, etapa B (26-dic-2026): capa de sonido en `app/lib/core/sonido/`,
  separada del motor y sin dependencias nuevas, sin conectar a pantallas (motor
  mudo). Reglas: silencio con la voz, nunca dos encima, la meta va sola, tope al
  repetir y variantes; ajustes guardados (encendidos y bajitos). 14 pruebas.
- Sonidos, etapa A (26-dic-2026): muestras para elegir de oído, sin tocar la app.
  `tools/sonido/sintetizar.py` crea por síntesis propia (sin bancos, sin IA, sin
  licencias ajenas) dos estilos de efectos, Cristal y Cálido, con 10 sonidos
  cada uno en Re mayor, y cuatro ambientes en bucle sin corte: lluvia, mar, pad
  lento y despertar. `tools/sonido/pagina.py` arma `salida/escuchar.html`
  (local, no va a git). Las medidas y la comparación de motores están en
  `docs/Sonidos.md`. Pendiente: que Gian elija el estilo de oído; integrar
  después.
- Hora única y colores de marca (23-dic-2026): una sola forma corta de hora en
  toda la app, "1:23 pm" (`horaMatix`/`sufijoMatix` en `core/formatos.dart`;
  se acabó "p. m."), también en el chat y las notificaciones; las columnas de
  hora de Agenda y Calendario usan `HoraEnUnaLinea` (`widgets/hora_en_una_linea.dart`)
  y nunca se parten; el anillo de Sueño en Vida muestra la duración ("7 h 20 min");
  el `ColorScheme` define todos los roles con la paleta (`esquemaMatix()`): se fue
  el turquesa de fábrica de los segmentos elegidos, con prueba que lo vigila.
- Detalles de Hoy tras la prueba web (23-dic-2026): el encabezado lleva el día y
  la hora en dos líneas (antes se cortaba la hora a 375 y 320 px); "Lo importante"
  pone solo el nombre del evento y la hora va abajo con lo que falta ("2:23 p. m. ·
  En 57 min"); las horas visibles de la app pasan a 12 h con `horaMatix` y el nuevo
  `fechaYHoraMatix` (avisos, notificaciones, posponer, tareas, eventos, universidad,
  búsqueda, Ajustes; las columnas fijas del calendario y los widgets siguen en 24 h
  con `horaCompactaMatix`); la tarjeta Agua dice solo "Agua" y Entreno dice "Elige
  tu plan" si no hay plan (también en Cuerpo).
- Correcciones de la prueba completa (23-dic-2026): (1) todo aviso con
  Deshacer pasa por `core/undo_snackbar.dart`, que entrega al Deshacer el
  contenedor de la APP (`onUndo: (app) async {...}`): funciona aunque la
  pantalla que lo mostró ya se cerró (Hoy, Plata, agua, peso, plan, tareas);
  (2) todo aviso con botón se arma con `avisoMatix` (`persist: false`, 6 s):
  ya no queda pegado; (3) los avisos usan los colores del tema
  (`coloresAviso`), legibles en modo claro; una prueba vigila que nadie arme
  un `SnackBarAction` fuera del helper. (4) `MatixLayout.alturaBarraNav` = 98
  (la barra real; una prueba la mide): "Anota algo" y el final de cada
  pestaña ya no quedan tapados. (5) App en español de Perú
  (`flutter_localizations`, `core/idioma_app.dart`): selector de fecha y hora,
  "Atrás" y menús en español, semana desde el lunes. (6) Hoy: saludo en una
  línea (fecha y botones arriba), el evento de la tarjeta AHORA no se repite
  en "Lo importante", "Vas bajo de agua" no sale si no anotaste agua en la
  semana, y la hora avanza sola (`core/reloj.dart`). (7) "Tu semana" muestra
  cuánto dormiste (promedio de la semana); Editar tarea oculta "Curso" con
  Universidad apagada. (8) Formatos únicos en `core/formatos.dart`:
  `numeroMatix` (2,147 · 2,147.50), `horaMatix` (11:10 p. m.),
  `duracionMatix` (7 h 20 min) y `horaCompactaMatix` (14:30, solo para la
  columna de 40 dp de los widgets de inicio). Hoy, Cuerpo, Sueño y Tu semana
  ya los usan; las demás áreas migran lo suyo.
- Pregúntale a Matix, interfaz (16-dic-2026, docs/Asistente_Sin_IA.md): el
  chat local se presenta como asistente detrás del flag `asistenteLocal`
  (`--dart-define MATIX_ASISTENTE=true`, apagado por defecto, separado de
  `chatIaActivo`). Encendido: bienvenida con ejemplos por tema, un mismo cuadro
  para escribir o dictar (lo dictado se manda solo y se quita «Oye Matix» del
  inicio), lectura en voz alta opcional, tarjetas tocables (evento, lista,
  gasto) que llevan a su sección, chips para corregir lo dudoso, Deshacer,
  carita "no te entendí" con opciones, aviso calmado sin internet y las
  animaciones compartidas. "Conversar · Pronto" (Hoy y hoja de captura) y el
  long-press del botón central abren el asistente. Contrato para los comandos:
  `features/matix/domain/respuesta_asistente.dart` (`ChatTurno.tarjetas`,
  `correcciones`, `deshacer`, `noEntendido`). Conectado al registro
  `ComandoMatix`: los ejemplos de la bienvenida salen de los comandos seguros
  registrados (`ejemplosDeRegistro`), así que cada área que se conecta
  aparece sola. Hoy solo "mis pendientes" trae tarjeta; evento, gasto y
  Deshacer se ven cuando sus handlers llenen esos campos. El «Oye
  Matix» siempre escuchando NO vuelve (se retiró con el APK más liviano).
- Asistente sin IA completo (SIN-IA, 16-dic-2026, docs/Asistente_Sin_IA.md
  §8-§13): registro único `ComandoMatix`; tubería con muletillas, jerga y
  números en palabras, pedidos compuestos, empates, «muévelo / lo de mañana»,
  búsqueda por parecido con confirmación, Deshacer; fechas ampliadas (a las 5
  con chip, en 2 horas, finde, rangos, repetición); preguntas sobre sus datos
  (qué tengo, cuándo es, estoy libre, sueño, entreno, metas); utilidades
  (hora, cuentas, conversiones, clima, dólar, Wikipedia con aviso sin red).
  Fase 6: aprende de correcciones (`asistente_alias`, 0110) y guarda lo no
  entendido solo en la base (`asistente_no_entendido`, 0111). Banco de 470
  frases al 100 % (frases nuevas sin ajustar: 91,5 %). Listo para encender
  `asistenteLocal`. ENCENDIDO por defecto desde el 16-dic-2026.
- APK más liviano (13-dic-2026): se retiró el wake word «oye Matix» con su
  motor (flutter_onnxruntime, libonnxruntime.so, el foreground service nativo
  y los modelos .onnx). Ya estaba oculto y sin IA; el APK arm64 había llegado
  al tope de 50 MiB de Supabase Storage (413 al subir). La UI vieja queda
  oculta y, si algo lo llama, falla limpio («se retiró de esta versión»).
- SIN SERVIDOR, limpieza (13-dic-2026): sin cerebro ninguna llamada sale a
  la red: `MatixClient` y las subidas directas (documento, dictado Whisper,
  voz en la nube, muestras del wake word) fallan al instante con un mensaje
  claro (`MatixConfig.servidorDisponible`). El «hecho» del widget de inicio
  completa por el repositorio de Tareas (Supabase) y los botones viejos de
  rendición de cuentas van por la RPC `completar_tarea` o pasan la tarea a
  mañana por REST. Los avisos viejos `briefing`/`cierre` abren el resumen de
  la mañana y el cierre de noche locales. El chat ya no pide modos al
  servidor. El widget de inicio ya se arma en local
  (`construirDatosWidgetHoy`, misma lógica que la tarjeta AHORA y LUEGO HOY
  de Hoy: lo que toca ahora, lo demás por hora, las sin hora y lo atrasado de
  la semana en rojo). Se refresca al cambiar tareas o eventos, al volver a la
  app, a la medianoche de Lima y cada 90 min en segundo plano leyendo
  Supabase.
- SIN IA (10-dic-2026): flag `MatixConfig.cerebroActivo` (`MATIX_CEREBRO`,
  apagado por defecto). Esconde todo lo que dependía del cerebro con IA:
  Modelo, Sobre mí, Conexión (URL/API key/ping), PC, Spotify, wake word, leer
  pantalla, mascota, proactividad, nudges, disponibilidad, rituales, briefing,
  cierre, despertar y plan del día, medidor de OpenAI, modos, manos libres,
  cámara en vivo, adjuntar en el chat, desglose y sesión de estudio por voz. La captura rápida de Inicio
  guarda local como apunte general (sin Whisper: se dicta con el teclado). Ya
  no hay ping al cerebro al abrir. Chat, voz (dictado del sistema) y TTS ya
  eran locales. Inicio tiene accesos directos a Universidad, Finanzas,
  Nutrición y Apuntes. Pendiente: Calendario (eventos) y horario siguen
  apuntando al cerebro; los porta CALENDARIO.
- Tema (10-dic-2026): modo blanco por defecto con selector Claro / Oscuro /
  Sistema en Ajustes > Apariencia (`theme/modo_tema.dart`, guardado en
  SharedPreferences). `MatixColors` lee la paleta del modo activo (clara con
  contraste AA, oscura = la de siempre); `MatixShadows` y `MatixText` la siguen.
  El widget nativo de Inicio y las pantallas de cámara siguen oscuros a propósito.
- Navegación: `home_shell` — 5 pestañas (Inicio · Tareas · Matix(FAB) ·
  Calendario · Proyectos) + Universidad/Finanzas/Apuntes/Ajustes fuera de barra.
- Inicio (`inicio_screen`): panel del día — rituales, captura rápida, vista
  «Hoy» (línea de tiempo del plan, NUEVA), finanzas del mes, apuntes recientes,
  reflote de ideas, 3 proyectos activos, universidad. COMPLETO.
- Tareas: lista con vistas/filtros + crear/editar. COMPLETO.
- Calendario/Eventos: grid mensual + lista del día + crear evento + clases
  recurrentes + detección de choques. COMPLETO.
- Universidad: cursos + detalle (promedio) + evaluaciones + horario de clases.
  COMPLETO.
- Apuntes: lista + editor con etiquetas. COMPLETO.
- Proyectos: lista + detalle (acción siguiente + barra de %) + nuevo (con tope).
  COMPLETO el CRUD; el árbol/perfil/intake se ven por chat (PARCIAL en UI).
- Matix: chat (`matix_chat_screen`), manos libres con voz (`manos_libres`),
  accesibilidad (C.0), confirmación de acciones de dispositivo. COMPLETO.
- Finanzas: dashboard + lista + editor + captura por foto. COMPLETO.
- Nutrición (`features/nutricion`, sección nueva, fuera de barra, tarjeta en
  Inicio): Hoy + Registrar + peso + perfil y metas. N1 a N4 HECHAS (ver arriba).
  Desde 13-dic-2026: atajos de un toque arriba (lo de ayer, guardadas,
  recientes y favoritos de la comida de la hora), anillo de kcal animado y
  agua con un toque en toda la tarjeta. Recordatorios opcionales con plan puro
  (`planRecordatoriosNutricion`); van por el canal "Nutrición" (90aa10d).
  Auditoría (13-dic-2026): sin internet los mensajes dicen "no hay internet"
  en vez del error técnico (`motivoError`); el chat de Nutrición ya no lanza
  errores (si guardó y falló la lectura de después, confirma igual: antes
  "Reintentar" duplicaba el registro); Hoy sigue al día nuevo pasada la
  medianoche; el tip y la próxima comida del plan en Inicio se recalculan con
  la hora; borrar un registro de "Lo comí" devuelve el ítem del plan a
  pendiente (y Deshacer lo vuelve a marcar).
  Metas (13-dic-2026, migraciones 0085-0086): peso meta y fecha con ritmo
  sano explicado (kcal y proteína calculadas), peso en un toque con línea de
  meta y proyección de llegada, anillos de proteína/agua/verduras, racha,
  hábitos con check de un toque, "te faltan X g de proteína, por ejemplo..."
  con tus comidas, resumen de 7 días, la mascota celebra, y las metas de
  Nutrición salen en Mis metas (Vida). "Snacks" pasó a "Entre comidas".
- Cierre del día + Briefing + Repaso semanal: rituales. COMPLETO.
- Captura cámara (visión): captura + revisión de tareas/eventos/recibos + OCR.
  COMPLETO (foto, no cámara en vivo).
- Memoria («Sobre mí»), Búsqueda global, Papelera, Wake word (entrenar voz),
  Selección de modelo, Conexión Google (tile), Auto-update: presentes.
- La vista «Hoy» (timeline) es la ÚNICA vista del plan; el viejo
  `planificar_dia` se retiró (2026-06-04). En Inicio queda «Pendientes» (tareas
  de hoy/vencidas) bajo la timeline. La «Disponibilidad por día» (Ajustes) se
  conserva (alimenta los nudges).
- SIN pantalla propia (se operan por chat / scheduler): automatizaciones,
  intake/árbol/evolución de proyectos, skills (se ven como proyectos),
  biblioteca de material. (tracks legacy: código retirado; la tabla con 1 fila
  Calistenia queda sin uso — Calistenia ahora es una skill en Proyectos.)

### Base de datos — migraciones (0001 → 0035, todas aplicadas)

0001 esquema base (profile, categorias, cursos, sesiones_clase, tareas,
subtareas, evaluaciones, eventos, cuadernos, apuntes) · 0002 proyectos · 0003
cierres_dia · 0004 papelera (eliminado_en) · 0005 apuntes RAG (embeddings) · 0006
app_versions · 0007 google_oauth · 0008-0010 eventos (sync bidireccional,
offset de recordatorio, recurrencia) · 0011 apuntes reflote · 0012 tareas bloque
(Urgency-3) · 0013 tracks de aprendizaje · 0014 movimientos · 0015
biblioteca_material (material_chunks) · 0016 device_tokens · 0017
recordatorios_enviados · 0018 rituales · 0019 nudges (config_nudges) · 0020
repaso_semanal · 0021 modos (config_matix) · 0022 memoria · 0023 modelo_chat ·
0024 par_auto_modelo · 0025 movimientos_lote · 0026 chat_operaciones · 0027
automatizaciones · 0028 memoria_conversacional · 0029 perfil_proyecto
(+proyecto_detalles, entrevistas_perfil) · 0030 arbol_proyecto (arbol_nodos) ·
0031 planificador_diario (set_diario_items, config_planificacion,
planificacion_enviados) · 0032 intake_analitico (proyectos.tipo, parametros) ·
0033 evolucion_proyecto (arbol_nodos.celebrado_en) · 0034 es_skill_proyectos ·
0035 config_horario.

Últimas tres: 0033 evolución de proyectos, 0034 skills (es_skill), 0035 config
de horario (anclas del día).

---

## Capa actual

**Capa 2 — Matix conversacional + voz + capacidad total** ·
iniciada el 2026-05-26, en validación al cierre del Paso 5.1
(2026-05-27).

La Capa 1 quedó cerrada en sus features (hub funcional con CRUD
manual + notificaciones) — su validación visual la fue haciendo
el usuario en paralelo con la Capa 2.

Pasos completados de Capa 2:

- ✓ Paso 1 — Chat solo texto (cerrado 2026-05-26).
- ✓ Paso 2 — Tool calling, primera tanda aditiva (cerrado 2026-05-26).
- ✓ Paso 3 — Voz de entrada con Whisper (cerrado 2026-05-26).
- ✓ Paso 4 — Modo manos libres con TTS (cerrado 2026-05-26).
- ✓ Paso 5 — Hub indulgente + capacidad total + medidor (cerrado 2026-05-27).
- ✓ Paso 5.1 — Correcciones: VAD, en pausa, OpenAI TTS onyx,
       `consultar_uso`, filtro de alucinaciones, aislamiento de
       tests, bugs banner/papelera (cerrado 2026-05-27).

---

## Avance por pasos

- ✓ **Paso 1 — Cimientos** (cerrado 2026-05-24)
  - ✓ Verificación de entorno (Python 3.14.5, uv 0.11.16, Flutter 3.41.9, Android SDK).
  - ✓ Acceso a Supabase confirmado; proyecto existente vacío.
  - ✓ `docs/Plan_Capa1.md` y `docs/ESTADO.md` creados.
  - ✓ `supabase/migrations/0001_initial_schema.sql` con las 10 tablas, triggers y RLS.
  - ✓ Esqueleto del cerebro (`cerebro/` con `pyproject.toml`, `app/main.py` `/health`, `app/config.py`, `.env.example`).
  - ✓ Esqueleto de la app Flutter (`app/`).
  - ✓ `.gitignore` raíz y `README.md` raíz.
  - ✓ Migración aplicada al proyecto Supabase `matix` vía Management API.
- ✓ **Paso 2 — Conexión BD ↔ Cerebro** (cerrado 2026-05-24)
  - ✓ Cliente PostgREST `app/db.py` (httpx, lazy, `service_role`). En vez de `supabase-py` que en Windows arrastra `pyiceberg` con compilación nativa.
  - ✓ Dependencia `require_api_key` (`app/security.py`) que valida `X-Matix-Key` → 401 si falla.
  - ✓ Schemas Pydantic v2 (`Create` / `Update` / `Read`) para las 10 entidades: `profile`, `categorias`, `cursos`, `sesiones_clase`, `tareas`, `subtareas`, `evaluaciones`, `eventos`, `cuadernos`, `apuntes`.
  - ✓ 10 routers CRUD bajo `/api/v1/...` con el mismo patrón (`GET` lista, `GET` por id, `POST` 201, `PATCH`, `DELETE` 204; 404 en inexistentes).
  - ✓ Tests pytest de integración: 24/24 verde. Cubren el ciclo CRUD de las 10 entidades, auth (401), validación (422) en `tareas`, `profile`, `categorias`, `evaluaciones`, `sesiones_clase`, `apuntes`, y el `ON DELETE CASCADE` de `subtareas`.
  - ✓ Smoke test con `curl` confirmado contra Supabase real (POST/PATCH/DELETE + UTF-8).
- ✓ **Paso 3 — App: navegación y tema** (cerrado 2026-05-24, pendiente verificación visual del usuario)
  - ✓ Design tokens extraídos y aprobados: colores (`bg #0B0F1A`, `card #161B2E`, `cardHi #1B2138`, `accent #2D7FF9`, semánticos), tipografía Inter + JetBrains Mono vía `google_fonts`, escala de radios (8/10/12/14/18/pill), 6 sombras nombradas, escala de espaciado de 2px.
  - ✓ `app/lib/theme/`: `matix_colors.dart`, `matix_typography.dart`, `matix_radii.dart`, `matix_shadows.dart`, `matix_spacing.dart`, `matix_semantic_colors.dart` (ThemeExtension), `matix_theme.dart` (ThemeData M3 dark).
  - ✓ Bottom nav (NavigationBar M3) con las 5 secciones + `IndexedStack` que preserva estado al cambiar de pestaña.
  - ✓ Stubs por sección: `InicioScreen`, `TareasScreen`, `CalendarioScreen`, `UniversidadScreen`, `ApuntesScreen` con badge "Próximamente".
  - ✓ Cliente HTTP `app/lib/api/matix_client.dart` (paquete `http`). Métodos `health/getList/getOne/post/patch/delete`. Inyecta header `X-Matix-Key`.
  - ✓ Configuración por `--dart-define` (`app/lib/config.dart`): `MATIX_API_URL`, `MATIX_API_KEY`, `MATIX_ENV`. Default URL = `http://10.0.2.2:8000` (emulador Android).
  - ✓ Ping al cerebro al arrancar (HomeShell `initState`): si falla, SnackBar con botón "Reintentar".
  - ✓ Widget genérico `AsyncView<T>` para el patrón estándar cargando / error / vacío / con datos.
  - ✓ `flutter analyze`: sin issues. `flutter test`: 2/2 verde (smoke + cambio de pestaña). `flutter build apk --debug`: OK.
- ✓ **Paso 4 — Sección Tareas** *(plantilla)*
  - ✓ **4.A — Backend de Proyectos** en el cerebro
    (`/api/v1/proyectos`, tope de 3 activos como 409, coherencia
    acción siguiente ↔ proyecto con auto-vinculación si la tarea está
    libre, `inactivo_desde` automático, `ultima_actividad_en`
    refrescado en cada PATCH). Tests: 18/18 verde, suite completa
    42/42. Schemas de `tareas/apuntes/eventos` expuestos con
    `proyecto_id`.
  - ✓ **4.B — Sección Tareas en la app** con Riverpod.
    Pubspec con `flutter_riverpod`, `riverpod_annotation`,
    `riverpod_generator`, `build_runner`, `intl`. `ProviderScope`
    envuelve el `MatixApp`. Estructura `app/lib/features/tareas/`
    con `data/`, `domain/`, `providers/`, `presentation/`. Pantalla
    `TareasListScreen` con 5 vistas (Hoy, Esta semana, Todas,
    Completadas, Por curso). Bottom sheet de filtros con curso,
    categoría, proyecto, prioridad, vencimiento. Pantalla
    `NuevaTareaScreen` para crear y editar (modo edición incluye
    subtareas inline). Vencidas resaltadas. `flutter analyze` sin
    issues; APK instalado y corriendo en el Huawei del usuario.
- ✓ Paso 5 — Sección Calendario (grid mensual + lista del día +
  crear eventos con recordatorio).
- ✓ Paso 6 — Sección Universidad MVP (lista cursos + detalle con
  promedio + crear curso/evaluación).
- ✓ Paso 7 — Sección Apuntes MVP (lista + editor con etiquetas).
- ✓ Paso 8 — Sección Inicio (panel del día real).
- ✓ Paso 9 — Sección Proyectos UI (lista + detalle + nuevo con
  bloqueo del tope + cambio de estado).
- ⏳ Paso 10 — Transversales (Ajustes hecho; FAB captura rápida
  cubierto vía botón "Nueva tarea" en Tareas; búsqueda global
  pendiente).
- ✓ Paso 11 — Recordatorios y notificaciones locales (tareas,
  eventos y evaluaciones). Pendientes finos: pedir permiso runtime
  proactivo, probar e2e en teléfono real.
- → Paso 12 — Cierre de Capa 1: APK debug + APK release listos en
  `app/build/app/outputs/flutter-apk/`. Doc completa
  `docs/Como_correr_Matix_desde_cero.md` con requisitos, setup,
  arranque y troubleshooting. **Pendiente**: validación visual del
  usuario en su Huawei + firma con keystore propio si quiere
  publicar fuera de Play Console.

---

## Decisiones tomadas

- 2026-06-05 — **El CI ahora corre un GATE de calidad real**, no solo arma el
  APK. `.github/workflows/release.yml` (renombrado a "CI · gate + Release APK")
  corre en cada push y PR: `gate-flutter` (`flutter analyze` + `flutter test`
  en `app/`) y `gate-cerebro` (tests PUROS del cerebro con `uv` + `pytest`). El
  job `build-and-publish` DEPENDE de ambos gates (`needs`): si analyze o tests
  fallan, el APK NO se construye ni publica. El build solo corre en push y solo
  si cambió `app/**` (paths-filter), para no republicar un APK idéntico en
  cambios solo-cerebro. Los tests de integración del cerebro (pytest contra
  Supabase) NO corren en CI: el conftest entró en "modo solo-puros" cuando falta
  `cerebro/.env.test` (antes hacía `pytest.exit`; ahora omite integración con
  `skip` y no toca Supabase). El gate no usa secretos nuevos (solo un
  `SUPABASE_URL` dummy para que la app importe); los del build siguen en GitHub
  Secrets. Con esto la calidad se enforza sin importar desde qué máquina se
  codee.
- 2026-05-26 — **Proveedor LLM para Capa 2: OpenAI**, no Claude. El
  usuario ya tiene su `OPENAI_API_KEY` y prefiere un solo proveedor.
  Decisión asociada: **la llamada al modelo vive en un único módulo
  `cerebro/app/matix/llm.py`** que es el ÚNICO punto del cerebro que
  importa `openai`. Esto permite que un futuro cambio de proveedor
  (Claude, Gemini, modelo local) sea reescribir ese archivo y nada
  más. El resto del cerebro recibe `dict`/`str` simples, no tipos del
  SDK. Plan_Capa2.md actualizado con esa arquitectura.
- 2026-05-23 — Proyecto Supabase nuevo creado: nombre `matix`,
  `ref=jtxlkwhgqeubvgfwmwcd`, región `us-east-1`, organización
  `MATIX`. El proyecto antiguo (`xapqlnyzblhnhnnvttyy`) se deja como
  está; el usuario decide después si lo borra.
- 2026-05-23 — RLS activada en las 10 tablas sin políticas; el
  cerebro accede con `service_role`. La app nunca habla con
  Supabase directamente.
- 2026-05-23 — Recordatorios viven como columna inline
  `recordar_en` en `tareas`, `evaluaciones` y `eventos` — no
  hay tabla separada. Etiquetas de apuntes son `TEXT[]`.
- 2026-05-24 — En `evaluaciones`, la columna de texto libre se llama
  `descripcion` (no `nota`), para evitar confusión con
  `nota_obtenida` / `nota_maxima`.
- 2026-05-24 — Migración 0001 aplicada vía Management API
  (`POST /v1/projects/{ref}/database/query`) con el access token —
  `supabase db push` falló por la DB password y se cambió de canal.
- 2026-05-24 — Capa 1 NO usa `supabase-py`: arrastra `pyiceberg`
  con extensión Cython que necesita MSVC en Windows. El cerebro habla
  directo con PostgREST vía `httpx` con el `service_role` key. Si más
  adelante se necesita Storage o Realtime, se reintroduce el SDK
  detrás de un wrapper limpio.
- 2026-05-24 — Los tests del cerebro son de **integración real**
  contra el proyecto Supabase `matix`, no contra mocks. Cada test
  limpia las filas que crea (try/finally). Justificación: validar
  el esquema, los triggers y el comportamiento de PostgREST sin
  ilusiones de mock.
- 2026-05-24 — Mockup `Curso Detalle.html` + `curso-detalle.jsx`
  (23-may) descartado y movido a `mockups/_old/`. La versión
  canónica del detalle de curso es `Detalle Curso.html` +
  `detalle-curso.jsx` (24-may), que además alinea el nombre con el
  patrón `Detalle X` / `Nueva X` del resto.
- 2026-05-24 — Agregado al `Mapa_del_Hub.md` el bottom sheet de
  filtros sobre Tareas (curso, categoría, prioridad, vencimiento).
  No es funcionalidad nueva: viene en `mockups/Filtros.html` y se
  documenta para que no quede como "asumido" al construir Tareas.
- 2026-05-24 — En Capa 1 cada `profile` se trata como entidad CRUD
  normal (la BD admite múltiples filas). La regla "una sola fila"
  vive en la app móvil: la crea una vez al primer arranque. Si más
  adelante hace falta, se agrega un endpoint `GET /profile/me` o
  un constraint en la BD.
- 2026-05-24 — Tokens visuales aprobados; sólo dark theme en Capa 1.
- 2026-12-10 — Modo blanco por defecto + selector Claro/Oscuro/Sistema (Gian).
  El outlier `cardHi #1F2542` de `modal-borrar.jsx` se normalizó al
  estándar `#1B2138` para tener una sola fuente de verdad. Si hace
  falta una variante explícita para modales sobre scrim, se agrega
  como token aparte.
- 2026-05-24 — Fuentes Inter y JetBrains Mono se cargan vía paquete
  `google_fonts` (descarga + caché en disco), no como TTFs
  embebidos. Pro: cero archivos en el repo; contra: la primera
  carga necesita red. Si más adelante molesta el flash inicial, se
  cambia a TTFs en `assets/fonts/`.
- 2026-05-24 — Capa 1 no usa librería de estado todavía
  (`provider` / `riverpod` / `bloc`). Las pantallas son
  `StatefulWidget` + `FutureBuilder` vía `AsyncView<T>`. Si al
  llegar al Paso 4 (Tareas con filtros/edición) se vuelve
  incómodo, se introduce el state mgmt antes de los siguientes
  pasos.
- 2026-05-25 — **State management**: Riverpod entra desde el inicio
  del Paso 4.B (no se empieza con `StatefulWidget+FutureBuilder` para
  migrar después — sería propagar churn). Se usa el patrón **clásico**
  (`Provider`, `FutureProvider`, `NotifierProvider`) en lugar de
  codegen con `@riverpod` — mismo Riverpod, sin tener que correr
  `build_runner` antes de cada `flutter build`. Las deps
  `riverpod_annotation` y `riverpod_generator` quedan en el `pubspec`
  por si se decide migrar a anotaciones más adelante.
- 2026-05-25 — `ultima_actividad_en` de `proyectos` se asigna desde
  el cerebro (Python `datetime.now()`) tanto en POST como en PATCH,
  no se delega al `default now()` de Postgres. Razón: el reloj del
  cerebro y el de Supabase pueden discrepar por segundos y la
  comparación de strings ISO 8601 puede salir "al revés"; con el
  cerebro asignándolo en ambos lados, las comparaciones son
  monotónicas. `creado_en` y `actualizado_en` siguen viniendo del
  reloj de Postgres como antes — no se comparan con timestamps del
  cerebro.
- 2026-05-26 — **Dos fixes críticos para APK release** (descubiertos
  al instalar la release en el Huawei real):
  1. **INTERNET permission faltante en release**. Flutter SOLO
     añade `android.permission.INTERNET` automáticamente en builds
     debug y profile (vía `android/app/src/debug/AndroidManifest.xml`
     y `src/profile/AndroidManifest.xml`). El manifest **main** lo
     necesita explícito o la APK release no puede abrir sockets →
     `SocketException: Operation not permitted (errno=1)` en cada
     request. Añadido al manifest principal.
  2. **Cleartext HTTP a localhost bloqueado**. Android 9+ bloquea
     cleartext por política de seguridad. Creado
     `res/xml/network_security_config.xml` que permite cleartext
     SOLO para `localhost`, `127.0.0.1`, `10.0.2.2` (dominios de
     desarrollo). El resto sigue exigiendo HTTPS — sin debilitar la
     app cuando Capa 2 hable con Anthropic/Supabase.
  Tras los dos fixes la APK release carga datos del seed en
  Inicio, Proyectos, Tareas, Universidad y Calendario sin errores.
- 2026-05-26 — **Cierre final de Capa 1**. Tres mejoras grandes
  cierran la mecánica del Documento Maestro:
  - **Acción siguiente del proyecto en UI**: `DetalleProyectoScreen`
    muestra la tarea siguiente como bloque destacado con dos botones
    (Marcar hecha → abre selector próxima · Cambiar). El selector
    es un bottom sheet con las tareas pendientes del proyecto.
  - **Detección de choques de horario**: módulo `domain/choque.dart`
    con `seSolapan(...)` puro (6 tests). Integrado en
    `CalendarioScreen` — eventos que pisan otras filas (eventos o
    clases recurrentes) salen con badge rojo CHOQUE + fondo rojo
    suave. El caso del Documento Maestro (clase L/Mi 20:15–21:45 vs
    box 21:00–22:00) se detecta solo.
  - **Cierres pasados colapsables**: sección al final de
    `CierreDiaScreen` con histórico (hasta 30) — fecha, items con
    check verde, nota extra en cursiva. Colapsada por defecto.
  Doc nueva `docs/Como_correr_Matix_desde_cero.md` con guía
  completa para levantar Matix desde una PC nueva.
  Tests: cerebro 46/46, flutter 19/19.
- 2026-05-26 — **Notificación diaria del cierre del día**. Nuevo
  método `programarDiaria` en `NotificacionesService` usa
  `matchDateTimeComponents: DateTimeComponents.time` para que el
  plugin la repita cada día a las 21:30 sin tener que reprogramarla.
  Toggle en `AjustesScreen` → sección "Rituales" → Switch
  "Recordarme el cierre del día". Id estable `1001` para poder
  cancelarla sin persistir nada (se detecta si está activa
  preguntando a `pendientes()`). Limpieza colateral:
  `mockups/_old/` borrado.
- 2026-05-26 — Mockup `inicio.jsx` repulido con datos reales:
  header con 5 iconos (lupa, calendario, apuntes, **luna del
  cierre**, ajustes), MatixCard con alerta de Shadows Games en
  riesgo, "Para hoy" / "Próximas entregas" / "Tu día" con cursos
  reales del DM y horario del martes. `Mapa_del_Hub.md` añade
  sección 8 (Cierre del día) y detalle del acceso a Búsqueda.
  `CLAUDE.md` §4 sincronizado.
- 2026-05-25 — **Datos demo cargados + bug crítico cazado**.
  Script `cerebro/scripts/seed_demo.py` (idempotente por nombre)
  pre-pobló la BD del proyecto matix con los datos del Documento
  Maestro: 7 cursos universitarios, 13 sesiones del horario semanal
  exacto, 3 categorías generales y los 3 proyectos activos +
  3 aparcados (Matix #1, OnExotic #2, Shadows Games #3 / Peyo,
  Idiomas, Automatizaciones). De paso destapó que el endpoint del
  cerebro era `/sesiones-clase` (con guión), no `/sesiones_clase`,
  y mi `CursosRepository` en Flutter usaba el path equivocado. Sin
  este fix, las sesiones recurrentes en el Calendario nunca habrían
  cargado. Arreglado en ambos lados.
- 2026-05-25 — **Cierre del día (ritual nocturno)** del Documento
  Maestro sección 7. Migración 0003 con tabla `cierres_dia` (fecha
  unique, items text[], nota_extra opcional). Endpoint
  `/api/v1/cierres_dia` con UPSERT: POST a una fecha ya cerrada
  actualiza el cierre existente, no duplica. Pantalla
  `CierreDiaScreen` accesible desde el icono de luna en Inicio:
  campos numerados (mínimo 1, sugerencia 3), botón "Añadir otra",
  espacio para "Algo que te haya rondado". Tono empático: "No
  tiene que ser épico. Cualquier paso real cuenta." Test cerebro
  cubre CRUD + UPSERT (46/46 verde).
- 2026-05-25 — **Segunda mega-tirada**:
  - **Búsqueda global** (`features/busqueda/`): pantalla con
    TextField + resultados agrupados (Proyectos, Tareas, Apuntes,
    Cursos), filtro en cliente sobre providers cacheados. Acceso
    desde el icono lupa en Inicio.
  - **Sesiones de clase recurrentes en Calendario**: las clases del
    horario semanal aparecen en el calendario sin que el usuario
    cree eventos. Domain `SesionClase` + repositorio + provider
    `sesionesDelDiaProvider`. Cards marcadas con badge "SEMANAL".
  - **Repetición de tareas al completar** (cerebro): al marcar como
    completada una tarea con `repeticion` (diaria/semanal/mensual/
    anual), el cerebro crea automáticamente la próxima instancia
    con `vence_en` y `recordar_en` desplazados. 2 tests nuevos
    verifican el comportamiento. 45/45 verde en cerebro.
  - **UX pulidos**: validación `recordar_en < vence_en` en
    `NuevaTareaScreen`; pedir permiso runtime de notificaciones
    proactivamente la primera vez que se programa una notif
    (tareas, eventos y evaluaciones); cuerpo de notif ya legible
    con vencimiento humano.
- 2026-05-25 — **Mega-tirada autónoma**: construidos Pasos 5, 6, 7,
  8, 9 + extensión 11 + apertura 10. Estructura agregada:
  `features/proyectos/`, `features/eventos/`, `features/cursos/`,
  `features/evaluaciones/`, `features/universidad/`,
  `features/apuntes/`. Pantallas nuevas: ProyectosListScreen,
  DetalleProyectoScreen, NuevoProyectoScreen (con bloqueo del tope),
  CalendarioScreen (grid mensual + lista del día), NuevoEventoScreen,
  UniversidadScreen (lista cursos), DetalleCursoScreen (promedio +
  próximas + historial), NuevoCursoScreen, NuevaEvaluacionScreen,
  ApuntesListScreen, EditorApunteScreen. InicioScreen reescrita
  como panel del día real (3 proyectos activos, Para hoy, Próximas
  entregas, Tu día) con acceso a Calendario/Apuntes/Ajustes desde
  el AppBar. Notificaciones integradas con tareas, eventos y
  evaluaciones. Stubs muertos eliminados. 13/13 tests Flutter
  verde, analyze clean. La app pasa de tener 1 sección real
  (Tareas) a tener todo el armazón funcional de Capa 1.
- 2026-05-25 — **Optimización del listado de subtareas**. Antes el
  endpoint `/api/v1/subtareas` devolvía TODAS las subtareas de la
  BD y el provider de Flutter filtraba en cliente por `tarea_id`.
  Ahora el endpoint acepta `?tarea_id=<uuid>` (vía
  `db.list(filters=...)` que ya existía desde 4.A) y el cliente
  solo recibe las que necesita. Test nuevo
  `test_listar_filtrado_por_tarea_id` verifica que no devuelve
  subtareas de otras tareas. Total: 43/43 verde en cerebro.
- 2026-05-25 — Pequeño cumplimiento de regla propia: el provider
  derivado de tareas en `tareas_list_screen.dart` ahora muestra
  `e.message` cuando el error es `MatixApiException`, y solo cae a
  `e.toString()` para errores genéricos. La regla la habíamos
  documentado en `features/tareas/README.md` ("no parsees
  `e.toString()` para mostrar errores"), tocaba aplicarla.
- 2026-05-25 — Pulido infraestructura: `MatixClient` con timeout
  configurable (10 s CRUD, 5 s health) — antes solo `/health`
  tenía timeout y un cerebro caído colgaba la UI indefinidamente.
  `.env.example` ampliado con `SUPABASE_ACCESS_TOKEN` y
  `SUPABASE_PROJECT_REF` para futuras migraciones. `.gitignore`
  añade `matix_*.png` (screenshots de debug por `adb screencap`) y
  `hs_err_pid*.log` (JVM crash dumps de Gradle). 9 PNGs basura
  borrados de la raíz.
- 2026-05-25 — `Plan_Capa1.md` actualizado: Paso 11 marca como
  hechos los tres sub-pasos ya implementados; queda pendiente la
  petición runtime del permiso (Android 13+) y replicar el patrón
  a `eventos` y `evaluaciones`. Paso 10 marca como adelantado el
  trabajo de Ajustes.
- 2026-05-25 — **Integración Notificaciones ↔ Tareas (Paso 11
  parcial)**. `TareasRepository` ahora recibe el `NotificacionesService`
  y lleva la sincronización en sus métodos: `crear` programa (si
  hay `recordar_en` futuro), `actualizar` y `marcarCompletada` hacen
  cancel+reprogramar (idempotente), `borrar` cancela. El cuerpo de
  la notificación se calcula a partir de `vence_en` ("Vence hoy a
  las 14:30", "Vence mañana a las…", "Vence en N días"). El id de
  notificación se deriva del uuid de la tarea vía
  `core/notif_id.dart` (primeros 7 hex = 28 bits → cabe en
  Integer.MAX_VALUE, estable entre runs, colisión <1/268M). Sin
  cambios en UI. Tests: 13/13 verde (añadidos 4 de `notifIdDe`).
- 2026-05-25 — Limpieza pubspec: removidos `riverpod_annotation`,
  `riverpod_generator` y `build_runner`. Quedaron sin usar tras la
  decisión "Riverpod clásico, sin codegen" (2026-05-25). Se quitaron
  42 dependencias transitivas.
- 2026-05-25 — **Bug fix de producción detectado por test**:
  `DateFormat('...', 'es')` en `TareasListScreen` lanzaba
  `LocaleDataException` en dispositivos sin locale 'es' pre-cargado
  (mi Huawei sí lo trae, pero no es garantía). Se añadió
  `initializeDateFormatting('es', null)` en `main.dart` antes de
  `runApp`. Lo descubrió el `widget_test.dart` al pumpear `MatixApp`
  fuera del path `main`.
- 2026-05-25 — Tests Flutter del lado app: `9/9 verde` (`flutter
  test`). Cubren la lógica pura de `tareasFiltradasProvider` (vistas
  hoy / todas / completadas, filtros por prioridad / proyecto, orden
  vencidas primero, `FiltrosTareasNotifier.limpiar()`) más dos
  smoke-widget tests que validan el bottom nav y la navegación
  básica.
- 2026-05-25 — Plantilla del Paso 4.B documentada en
  `app/lib/features/tareas/README.md` para que el Paso 5 (Calendario)
  y siguientes la copien al pie de la letra cuando el usuario apruebe.
- 2026-05-25 — `MatixClient` ahora decodifica el `detail` JSON de
  FastAPI antes de lanzar `MatixApiException`. Cuando el cerebro
  responde 409 con `{"detail": "Ya tienes 3 proyectos activos: aparca
  o termina uno primero."}`, el `e.message` que ve la UI ya es el
  texto plano — antes era el JSON crudo. También maneja el formato
  de lista 422 de Pydantic (une los `msg` con " · ").
- 2026-05-25 — **Setup parcial del Paso 11 (Notificaciones
  locales)** sin integrarlo a Tareas (esa integración espera a luz
  verde de 4.B). Se añadieron al `pubspec` las deps
  `flutter_local_notifications: ^17.2.4` y `timezone: ^0.9.4`. El
  `AndroidManifest` declara `POST_NOTIFICATIONS`,
  `RECEIVE_BOOT_COMPLETED`, `SCHEDULE_EXACT_ALARM` y
  `USE_EXACT_ALARM`. Servicio aislado en
  `app/lib/core/notificaciones_service.dart` con `inicializar()`,
  `pedirPermisos()`, `programar(id, titulo, cuerpo, cuando)`,
  `cancelar(id)`, `cancelarTodo()`, `pendientes()`. Decisiones del
  servicio: zona horaria fija `America/Lima` (Capa 4+ se podría leer
  del perfil); `AndroidScheduleMode.inexactAllowWhileIdle` para
  evitar pedir el permiso extra de alarmas exactas (se cambia a
  exact si la imprecisión molesta); la repetición de tareas la
  maneja el cerebro creando una nueva fila al completar, no el
  servicio. La integración real desde TareasRepository / Eventos /
  Evaluaciones se enchufa en el Paso 11 oficial.
- 2026-05-25 — Mockups del Paso 9 (Proyectos) redactados como
  borrador para revisión del usuario: `Proyectos.html` (lista con los
  3 activos del Documento Maestro, aparcados y terminados),
  `Detalle Proyecto.html` (línea de meta editable, acción siguiente
  con CTA "marcar hecha", meta-rows estado/bloque protegido/última
  actividad, footer "Aparcar / Terminar"), `Nuevo Proyecto.html`
  (vista "tope alcanzado": banner ámbar + lista de los 3 activos con
  acciones "Aparcar/Terminar" antes de habilitar el form). El
  placeholder anterior se reemplazó por la pantalla real.
- 2026-05-25 — Coherencia "acción siguiente ↔ proyecto" en el router:
  si se acepta una tarea libre como `tarea_siguiente_id`, el cerebro
  también la **vincula** al proyecto (le pone `proyecto_id`). Sin
  esto, un proyecto podía apuntar a una acción siguiente que no
  figuraba entre sus tareas.
- 2026-05-25 — Rediseño del bottom nav alineándolo con
  `mockups/matix-nav.jsx`: 5 pestañas con **Matix elevado al
  centro** (FAB con gradiente azul→púrpura). Disposición:
  Inicio · Proyectos · Matix(centro) · Tareas · Universidad.
  Calendario y Apuntes salen de la barra y se accederán desde
  otras pantallas (Calendario desde Inicio; Apuntes desde
  Universidad y Proyectos). El FAB lateral de mic se difiere a
  la Capa 2. Cambios: `home_shell.dart` (bottom nav custom),
  nuevos stubs `matix_screen.dart` y `proyectos_screen.dart`,
  `matix-nav.jsx` (añade Proyectos, reordena), `inicio.jsx`
  (limpia `BottomNav()` muerto), nuevos `Proyectos.html` +
  `proyectos.jsx` como placeholder.

---

## Convenciones que NO deben regresar (bugs de raíz cerrados)

- **Agregar al día = SIEMPRE Tarea, nunca Evento pelado** (2026-06-07). El único
  camino canónico es `horario.agendar_plan` (endpoint `/horario/agendar`,
  repo `HorarioRepository.agendar`): cada bloque tentativo engancha su Tarea
  (existente vía tarea_id, promovida vía set_item_id, o creada nueva) a su
  bloque_inicio/fin, reusando el modelo Tarea↔bloque. Así aparece en Tareas Y en
  Tu día. Se ELIMINÓ `empujar_a_calendario` (insertaba eventos pelados — era el
  bug recurrente). Los EVENTOS solo nacen por la ruta explícita de evento fijo
  (clase, gym / NuevoEventoScreen). La captura rápida ya creaba tarea/apunte.
- **Refresco sistémico**: toda mutación (crear/agendar/completar/posponer/saltar)
  llama a `invalidarHub` (Tareas + Tu día + rollover + Proyectos). Nada de
  estados rancios: el ítem aparece al instante sin refresco manual.
- **Scroll**: TODA pantalla scrolleable reserva `MatixLayout.scrollBottom(ctx)`
  como `padding.bottom` (= inset del sistema + alto de la barra inferior +
  holgura; `conRobot:` añade el robot flotante en Inicio). El bug era que el
  guard leía solo el `viewPadding` y olvidaba el alto de la barra (~64) → cortaba
  el último ítem (p. ej. el domingo del calendario semanal). Pantalla nueva
  hereda la convención (o usa `PantallaScroll`).

## Pendientes y dudas abiertas

- Norte de 2.0 — capa de comandos unificada: ver docs/Matix_2.0_Norte_Capa_de_Comandos.md.
- La pantalla de chat con Matix es de Capa 2; no se diseña ahora.
- Hay un segundo proyecto Supabase en la organización (el viejo
  `xapqlnyzblhnhnnvttyy`). El plan free permite 2 proyectos, así
  que no urge; el usuario puede borrarlo cuando quiera desde el
  panel.
- **Rotación de credenciales pendiente** (quedaron expuestas en el
  chat durante la aplicación de la migración): access token de
  Supabase `sbp_4fa97…1bf4d5` y DB password del proyecto matix.
  El usuario rotará más adelante. Cuando lo haga, además debe
  copiar el `service_role` key al `cerebro/.env`
  (`SUPABASE_SERVICE_ROLE_KEY=`, ahora vacío).

---

## Cómo retomar

1. Leer `CLAUDE.md` (visión y reglas), `docs/Mapa_del_Hub.md` (qué
   hay en cada pantalla) y `docs/Plan_Capa1.md` (plan de la capa).
2. Leer este archivo: ver qué paso tiene `→` y qué casillas faltan
   en él.
3. Continuar por el siguiente `·` del paso en curso.

---

## Capa 2 — bitácora detallada

### Paso 1 — Chat solo texto (2026-05-26)

- Decisión: **OpenAI como único proveedor LLM**. La llamada vive
  aislada en `cerebro/app/matix/llm.py`; ningún otro módulo importa
  `openai`. Si en el futuro hay que mover a Claude/Gemini/local, se
  reescribe ese archivo y nada más.
- `cerebro/app/matix/` con `__init__.py`, `llm.py`, `system_prompt.py`,
  `contexto.py`, `chat.py`. El system prompt = reglas/tono + el
  `Documento Maestro` literal. El contexto vivo va aparte por turno
  con proyectos activos + sus ids, tareas hoy/vencidas, eventos,
  cursos. Prompt caching automático de OpenAI lo aprovecha (prefijo
  estable ≥1024 tokens).
- `POST /api/v1/matix/chat` devuelve `{respuesta, tools_usadas,
  tablas_cambiadas}`. La app usa los dos últimos para invalidar
  providers (los chips verdes y refresh del hub).
- Flutter: `features/matix/` con domain/data/providers/presentation.
  Pantalla de chat real con burbujas, "Matix está pensando…",
  reintentar inline, limpiar conversación. Stub `MatixScreen`
  eliminado.

### Paso 2 — Tool calling, primera tanda (2026-05-26)

- 6 tools aditivas/reversibles: `crear_tarea`, `crear_evento`,
  `crear_apunte`, `completar_tarea`, `marcar_accion_siguiente_hecha`,
  `registrar_cierre`. `reabrir_tarea` se sumó casi en el acto como
  escape hatch (la voz puede malinterpretar y completar por error).
- `cerebro/app/matix/tools.py`: `TOOL_DEFINITIONS` (schemas JSON
  Schema) + `ejecutar_tool(db, name, args)` dispatcher. Cada handler
  valida con Pydantic, atrapa excepciones y devuelve `{ok, ...}` o
  `{ok: false, tipo, mensaje, sugerencia}` — nunca un error HTTP
  crudo.
- `chat.py` reescrito como loop modelo↔tools con tope de 6 vueltas.
- `system_prompt.py` reescrito: lista de tools, regla "Capa 2 = solo
  conversación" REEMPLAZADA por la lista de capacidades, y "lo que
  todavía no podés hacer". Regla nueva: si faltan datos, preguntar,
  no inventar.
- Contexto vivo expone ids inline (`id=...`) para que el modelo pueda
  citarlos en tool calls sin alucinarlos.
- Flutter: chip de acciones bajo cada turno de Matix ("Tarea
  creada", "Apunte guardado"…). El `ChatMatixNotifier` invalida los
  providers de las tablas afectadas tras cada turno.

### Paso 3 — Voz de entrada con Whisper (2026-05-26)

- `POST /api/v1/matix/transcribir` recibe multipart `audio/mp4`,
  llama a Whisper, devuelve `{texto}`. Validación: 400 si vacío,
  413 si >24 MB, 503 si no hay OPENAI_API_KEY, 502 si Whisper
  rechaza.
- Flutter: `record ^5.2.1` + `permission_handler ^11.3.1` +
  `path_provider`. AAC mono 16 kHz a 32 kbps (compacto y nítido).
- Botón mic en el composer del chat; estados visuales `idle ·
  grabando · transcribiendo · error`. La transcripción cae en el
  input, NO se manda sola — el usuario revisa y aprieta enviar.
- Dependency override de `record_linux: 1.3.1` por desfasaje de
  versiones transitivas con `record_platform_interface 1.6.0` en el
  build de Android (afecta el bundle aunque no se use Linux).

### Paso 4 — Modo manos libres con TTS (2026-05-26)

- Bucle: escuchar → transcribir → pensar → hablar → repetir, con
  detección de silencio del lado app para auto-cortar al final de
  cada turno.
- Pantalla overlay con indicador de fase + animaciones + cards de
  los dos últimos mensajes.
- TTS inicial: `flutter_tts` ^4.2.0. AndroidManifest declara
  `TTS_SERVICE` intent para Android 11+. Voz `es-ES` por defecto.

### Paso 5 — Hub indulgente + capacidad total + medidor (2026-05-27)

- **Borrado suave**. Migración `0004_papelera.sql` añade
  `eliminado_en timestamptz` a `tareas`, `eventos`, `apuntes` +
  índices parciales. Routers reescritos: `GET ?papelera=true`,
  `DELETE` ahora soft, `POST /{id}/restaurar`, `DELETE /{id}/permanente`
  (la única destructiva, no expuesta como tool).
- `contexto_vivo` filtra eliminados — Matix no ve la papelera.
- **Medidor de uso** (`matix/uso.py`): singleton thread-safe.
  Captura `usage` de chat (incluye `cached_tokens`), estima
  segundos de Whisper, cuenta chars de TTS. Costo USD con tarifas
  como constantes editables. `GET /api/v1/matix/uso` lo expone.
- **18 tools** (suma 11 nuevas): crear/editar/completar/reabrir/eliminar
  tareas; crear/editar/eliminar eventos y apuntes; crear/editar +
  aparcar/terminar/reactivar proyectos (con tope de 3 enforced);
  `marcar_accion_siguiente_hecha`; `registrar_cierre`.
- System prompt extendido: ahora Matix puede hacer todo salvo
  vaciar la papelera, y la regla "si falta info, preguntá — no
  inventes ni sustituyas" cubre el escape hatch crítico.
- Flutter: repositorios con `listarPapelera()`, `restaurar(id)`,
  `borrarPermanente(id)`. Pantalla `PapeleraScreen` en Ajustes →
  Hub con secciones por entidad y "Vaciar papelera" con doble
  confirmación. Snackbar "Deshacer" tras completar/borrar (`core/
  undo_snackbar.dart`). Banner medidor sobre el chat. Chips
  ampliados a 18 etiquetas.

### Paso 5.1 — Correcciones (2026-05-27)

- **Limpieza BD**. Borrados 3 proyectos `_test_*` huérfanos.
- **Aislamiento tests**. Conftest reescrito: fixture session-level
  `_barrer_residuos_test` que barre `_test_*` / `test_*` al cerrar.
  Audit de cleanups → todos los `delete` de tareas/eventos/apuntes
  ahora usan `/permanente`. Soporte para `.env.test` que apunta a
  un proyecto Supabase aparte (cargado antes de importar
  `app.config`). Sin `.env.test` cae al `.env` real con las redes
  de seguridad. Documentado en `docs/Plan_Capa2.md` y
  `cerebro/.env.test.example`.
- **Bug medidor banner**: la lógica `vacio` lo escondía cuando el
  contador era cero o cuando el endpoint cargaba lento. Ahora el
  banner se muestra SIEMPRE con su estado actual (cargando · error
  · cero · datos). Marco visual estable.
- **Bug vaciar papelera**: `Future.wait` propagaba la primera
  excepción y abortaba sin invalidar. Reescrito con try/catch por
  item + snackbar con `okCount` / `failCount`.
- **VAD de dos fases** en `grabacion_voz_service.dart`: fase 1
  espera la primera voz (-30 dB) hasta 6s; si no llega, devuelve
  `sinVoz` y nada va a Whisper. Fase 2 corta tras 1.3s de
  silencio sostenido o tope de 60s.
- **Estado "en pausa"** en manos libres: por silencio sin voz o
  por botón "Pausar" manual. Mic CERRADO; un completer espera a
  `reanudar()` para arrancar otra ronda.
- **Filtro de alucinaciones de Whisper** en `llm.py`:
  `_es_alucinacion_de_whisper()` descarta "Subtítulos ... Amara.org",
  "[Música]", "♪", repeticiones de la misma frase, solo signos. El
  endpoint devuelve `""` y el modo manos libres reanuda sin
  contaminar a Matix.
- **Voz onyx (OpenAI TTS)**. Razón: el motor TTS del Huawei solo
  expone voces femeninas en es-ES que suenan sintéticas. Cambiamos
  `flutter_tts` por `audioplayers` + `POST /api/v1/matix/voz` (cerebro
  llama a `tts-1`). Costo despreciable (~$0.003/respuesta). La API
  key sigue solo en el cerebro. Medidor extendido para trackear
  TTS chars.
- **Pantalla manos libres rehecha**: transcript scrolleable (mismo
  historial que el chat normal, sin recortes con `...`), indicador
  compacto, botones contextuales "Pausar" / "Hablar" / "Detener" /
  "Salir".
- **Tool `consultar_uso`** (solo lectura): Matix puede responder
  "¿cuánto he gastado?" leyendo el medidor.
- Cobertura de tests aumentada: `test_matix_tools_extra.py` (7
  tests), `test_matix_uso_endpoint.py` (2), `test_whisper_alucinaciones.py`
  (8). Total cerebro: 105 tests verdes.

---

## Decisiones acumuladas de Capa 2

- LLM provider: **OpenAI**. Único, aislado en `matix/llm.py`.
- Modelo de chat: **gpt-4o-mini**. Costo bajo, calidad suficiente.
  Cambiar a `gpt-4o` solo si la calidad se queda corta.
- Modelo de transcripción: **whisper-1** con `language="es"` fijo.
- Modelo de voz: **tts-1 con voz `onyx`** (masculina grave). `tts-1-hd`
  cuesta el doble y la diferencia perceptual es menor.
- Borrado en `tareas`, `eventos`, `apuntes`: **soft delete** via
  `eliminado_en`. Hard delete solo desde la UI vaciando la papelera.
- Proyectos: ciclo de vida `activo / aparcado / terminado` — no
  entran a la papelera. El tope de 3 activos vive en el cerebro
  (`crear_proyecto` y `reactivar_proyecto` lo enforce-an).
- Medidor de uso: **en memoria, sin persistir**. Si se reinicia el
  cerebro vuelve a cero. Es consumo de sesión, no histórico.
- Detección de silencio del lado app (VAD por amplitud), filtro de
  alucinaciones de Whisper del lado cerebro. Doble red.
