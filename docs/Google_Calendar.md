# Google Calendar sin cerebro (CALENDARIO, 10-dic-2026)

La conexión con Google Calendar ya no pasa por el cerebro: vive en la Edge
Function `supabase/functions/google-calendar/` (lógica pura en `logica.ts`,
tests con `node --test supabase/functions/google-calendar/logica_test.ts`).
La app la llama con `GoogleRepositorySupabase` (flag `calendario`).

## Qué hace

- **Conectar**: la app pide la URL de Google, Gian autoriza en el navegador y
  Google vuelve a `.../functions/v1/google-calendar/callback`. La función
  guarda los tokens en `oauth_google` (cerrada a la app) y hace el primer sync.
- **Sincronizar**: corre solo al abrir la Agenda o el Calendario y al volver
  a la app (como mucho cada 10 min, con un indicador sutil); el botón de
  Ajustes sigue para forzarlo. Sube a Google lo nuevo y lo editado en Matix
  (series con su RRULE, INTERVAL incluido, y fechas excluidas), borra allá lo que mandaste a la
  papelera, trae lo de Google (30 días atrás, 1 año adelante) y manda a la
  papelera lo que se borró en Google. Si ambos lados cambiaron, gana el más
  reciente. Si la regla de una serie de Matix se cambia en Google (cada 2
  semanas, hasta otra fecha, otros días), el sync la trae al hub; lo que el
  hub no guarda (anual, "el primer lunes del mes") se deja como está.
- **Desconectar**: revoca el permiso en Google y borra los tokens.
- No hay empuje en cada edición: se sincroniza con el botón.

## Estado

- Código y tests: HECHOS (función + app).
- 11-dic-2026: secretos `GOOGLE_CLIENT_ID`, `GOOGLE_CLIENT_SECRET` y
  `MATIX_ANON_KEYS` subidos y función desplegada (con OK de Gian).
  `estado` responde 200 con la anon antigua y con la publishable.
- La app muestra el tile por defecto (`MATIX_GOOGLE_VISIBLE` = true).
- La conexión vieja (mayo 2026, solo lectura) está vencida (`invalid_grant`):
  hay que reconectar.
- 11-dic-2026: Gian creó un cliente OAuth nuevo en su cuenta personal (la URI de
  retorno ya está registrada ahí); sus credenciales se subieron como secretos y
  la función se redesplegó. El enlace de Conectar usa ya el client_id nuevo.
- La pantalla de consentimiento está en modo Prueba: el Gmail con el que se
  conecta Matix tiene que estar en "Usuarios de prueba" (Google Auth Platform >
  Público). En modo Prueba Google vence el acceso cada 7 días; para que no
  venza, publicar la app (En producción) aunque quede sin verificar.
- 12-dic-2026: Gian reconectó con permiso de escritura.
- 13-dic-2026 (auditoría, migración `0075`): el sync compara contra
  `eventos.sincronizado_en` (lo pone un trigger con el reloj de la base) para
  saber si algo se editó en Matix; antes cada evento importado se volvía a
  subir a Google (eco). Importa por lotes de 200 y corre con candado
  (`oauth_google.sincronizando_desde`, 3 min). Los eventos ligados a Google
  que se borran para siempre en Matix dejan una lápida
  (`eventos_google_borrados`): el sync los borra en Google y no los vuelve a
  traer. Restaurar desde la papelera conserva el vínculo. Un día entero de
  varios días guarda su último día. Un 5xx del refresh no pide reconectar;
  solo el 400/401. El primer sync tras conectar corre en segundo plano.
  Medido: primer sync tras el arreglo 22 s, el siguiente 4 s sin cambios.
- 26-dic-2026 (en el repo, SIN desplegar): lo que Gian manda a la papelera de
  Matix ya no revive aunque el evento cambie en Google (`decisionExistente`);
  solo revive lo que el propio sync mandó a la papelera porque se borró en
  Google y luego se restauró allá. Freno: si hay más de 25 borrados pendientes
  (papelera ligada o lápidas) el sync no borra nada en Google y lo informa en
  `retenidos_en_papelera`. Ese día había 717 en la papelera ligados a Google
  (678 ocurrencias de rutinas, Flambo y Catch-up): con la versión desplegada,
  el próximo sync las borraría una por una en el Google de Gian.
  Más tarde ese día Gian mandó también a la Papelera los futuros
  "Despertar 8:00" y "A DORMIR" de Google (desde ahora manda Sueño).
- 26-dic-2026 (en el repo, SIN desplegar), borrados por tandas: el sync lee
  TODAS las filas por páginas (Supabase entrega 1000 como mucho por consulta
  y había 1029 ligadas: las últimas no se veían). Los borrados en Google se
  retienen si son más de 25 hasta que la llamada traiga
  `confirmar_borrado: true` (acciones `sincronizar` o `subir`); confirmados,
  van de a 250 por llamada, 4 a la vez y como mucho 1 por segundo por
  trabajador, y si Google pide bajar el ritmo (429 o 403 por límite) se para
  y el resto queda en `pendientes_borrado_google` para la próxima llamada. Lo
  que sigue sin borrar en Google no vuelve a Matix (`clasificarRemotos`,
  probado con 678 rutinas). Opción más limpia para una rutina entera: terminar
  la serie en Google (una sola edición) en vez de borrar cada fecha.
- 16-dic-2026: empuje inmediato. Cada cambio de evento guardado en Matix (UI o
  comando; el gancho es `EventosRepository.alCambiar`) llama a la acción
  `subir` de la función, que manda a Google solo lo pendiente del hub con el
  mismo candado del sync (sin duplicados). Sin red queda una marca persistente
  (`google_empuje_pendiente`) y se reintenta con espera creciente (15 s a
  10 min) y al volver a la app. Conexión de solo lectura o permiso vencido:
  línea clara en Agenda y Calendario que lleva a Ajustes.

## Para activarlo

1. **Subir los secretos y desplegar la función** (necesita OK de Gian, toca
   producción). Desde la raíz del repo, con `SUPABASE_ACCESS_TOKEN` del
   `tools/.env.prod.local` en el entorno y un archivo temporal con SOLO
   `GOOGLE_CLIENT_ID` y `GOOGLE_CLIENT_SECRET` (copiados de `cerebro/.env`,
   fuera del repo):

   ```
   npx supabase secrets set --env-file <archivo_temporal> --project-ref jtxlkwhgqeubvgfwmwcd
   npx supabase functions deploy google-calendar --project-ref jtxlkwhgqeubvgfwmwcd --no-verify-jwt --use-api
   ```

   `--no-verify-jwt` es porque Google llama al callback sin JWT; las demás
   rutas exigen una clave pública de la app: la que el runtime expone como
   `SUPABASE_ANON_KEY` (aquí, la publishable) o las del secreto
   `MATIX_ANON_KEYS` (la anon antigua, JWT).
2. **Google Cloud Console** (solo Gian): en el cliente OAuth de Matix, añadir
   como URI de redirección autorizada
   `https://jtxlkwhgqeubvgfwmwcd.supabase.co/functions/v1/google-calendar/callback`.
3. **En la app**: Ajustes > Conexiones > Google Calendar > Conectar, aceptar
   en Google, volver a Matix y tocar Sincronizar.
