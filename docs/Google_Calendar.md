# Google Calendar sin cerebro (CALENDARIO, 10-dic-2026)

La conexión con Google Calendar ya no pasa por el cerebro: vive en la Edge
Function `supabase/functions/google-calendar/` (lógica pura en `logica.ts`,
tests con `node --test supabase/functions/google-calendar/logica_test.ts`).
La app la llama con `GoogleRepositorySupabase` (flag `calendario`).

## Qué hace

- **Conectar**: la app pide la URL de Google, Gian autoriza en el navegador y
  Google vuelve a `.../functions/v1/google-calendar/callback`. La función
  guarda los tokens en `oauth_google` (cerrada a la app) y hace el primer sync.
- **Sincronizar** (botón): sube a Google lo nuevo y lo editado en Matix
  (series con su RRULE y fechas excluidas), borra allá lo que mandaste a la
  papelera, trae lo de Google (30 días atrás, 1 año adelante) y manda a la
  papelera lo que se borró en Google. Si ambos lados cambiaron, gana el más
  reciente.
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
- Falta solo el paso 2 (Google Cloud Console), que hace Gian.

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
