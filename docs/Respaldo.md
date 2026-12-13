# Respaldo, restauración y exposición de la anon key

BASE, 13-dic-2026. El plan gratis de Supabase no trae respaldos. Esto es lo
que hay para no perder datos y lo que puede hacer quien tenga la anon key.

## 1. Respaldo diario

- `tools/respaldo.py respaldar` exporta todas las tablas de datos del usuario
  (49 hoy; ~1,6 MB comprimido) a `matix-respaldo-AAAA-MM-DD.json.gz` en el
  bucket PRIVADO `backups` de Supabase. Guarda 30 días y rota los viejos.
- Lo corre a diario el workflow `.github/workflows/respaldo.yml` (04:10 Lima),
  con los secrets que ya usaba el keep-alive (`SUPABASE_URL`,
  `SUPABASE_SERVICE_ROLE_KEY`). Nada va al repo ni a artefactos públicos.
- No se respaldan: secretos y tokens (`secretos_runtime`, `oauth_google`,
  `device_tokens`), bitácoras del motor de avisos, `app_versions`, `latido`,
  `costos_api`, `auditoria_cambios`, `pruebas_push` y los fragmentos con
  embeddings (`material_chunks`, `apunte_chunks`), que se reconstruyen.
- Límite: el respaldo vive en el mismo proyecto de Supabase. Si se pierde el
  proyecto entero, se pierden también los respaldos. Para tener una copia
  fuera, descárgala a la PC (abajo) o decide un segundo lugar.

### Comandos (desde la raíz del repo; las llaves salen de `cerebro/.env`)

```
python tools/respaldo.py --env cerebro/.env listar
python tools/respaldo.py --env cerebro/.env descargar            # el último, a ~/Matix_backups
python tools/respaldo.py --env cerebro/.env restaurar ARCHIVO    # simulación: no escribe
python tools/respaldo.py --env cerebro/.env restaurar ARCHIVO --tablas tareas,subtareas --aplicar
```

`restaurar --aplicar` hace UPSERT por llave primaria: vuelve a crear lo borrado
y devuelve lo editado a como estaba en el respaldo. No borra lo creado después.
Los triggers corren (por ejemplo `actualizado_en` se renueva). Restaura solo
las tablas que necesitas.

## 2. Bitácora de cambios (lo de hoy)

Migración `0072_auditoria_cambios`: cada UPDATE o DELETE en una tabla abierta a
la app guarda la fila ANTERIOR en `auditoria_cambios` (cerrada a anon), con la
tabla, la operación, el rol que lo hizo (anon, service_role) y la hora. Se
guarda 30 días. Sirve para deshacer un borrado o una edición de hoy, que el
respaldo diario todavía no tiene. Ejemplo, devolver una tarea borrada:

```sql
insert into public.tareas
select * from jsonb_populate_record(null::public.tareas,
  (select fila from public.auditoria_cambios
   where tabla = 'tareas' and operacion = 'DELETE' and fila->>'id' = '<id>'
   order by en desc limit 1));
```

Las tablas que se abran a anon DESPUÉS de 0072 no quedan cubiertas solas:
vuelve a correr el bloque `do $$ … $$` del final de 0072 (es idempotente).

## 3. Qué puede hacer quien saque la anon key

La key va dentro del APK (que nunca es público) y de la demo web en Vercel
(protegida con el inicio de sesión de Vercel). Si alguien la obtiene:

- Puede LEER, CREAR, EDITAR y BORRAR todas las tablas abiertas a la app (40
  hoy): tareas, eventos, proyectos y árbol, cursos, evaluaciones, apuntes,
  movimientos y finanzas, nutrición, cierres del día, set diario, perfil y
  configuraciones. Es todo el hub: datos personales y financieros.
- Puede llamar las RPC de la app (completar, archivar o borrar tareas,
  vaciar la papelera, editar eventos, finanzas…). Todas son `security
  invoker`, así que no le dan más que las tablas.
- Puede llamar la Edge Function `recordatorios`: el ciclo normal no duplica
  avisos (deduplica), y el push de prueba ahora sale como mucho una vez por
  minuto.
- Puede bajar el APK del bucket `apks`.
- NO puede: secretos, tokens de Google, chat, memoria y recuerdos, bitácoras,
  `auditoria_cambios`, el bucket `backups` ni `rpc/latir`.

### Mitigaciones

Hechas (13-dic-2026): respaldo diario, bitácora de cambios, tope de un push de
prueba por minuto, bucket `apuntes-img` privado (estaba público y vacío).

Propuestas, gratis, sin pantalla de login (necesitan a Gian):

1. Pasar a las llaves nuevas de Supabase (`sb_publishable_…`). La anon key
   actual es un JWT que no se puede revocar sin rotar el secreto de todo el
   proyecto; la publishable sí se revoca y se cambia sola. Si se filtra, se
   corta en un minuto. Requiere un build nuevo de la app con la llave nueva.
2. Sesión anónima de Supabase (Anonymous Sign-In) y RLS por `auth.uid()`: la
   app inicia sesión sola, sin pantalla, y la key sola deja de dar acceso.
   Contra: cada aparato (Android, iPhone, web) sería un usuario distinto, así
   que hay que enlazarlos; es trabajo de varias secciones.
3. Quitar el DELETE directo a anon en las tablas con papelera (`eliminado_en`)
   y dejar el borrado definitivo solo en RPC. Limita el daño de un borrado
   masivo. Requiere revisar sección por sección que la app no borre directo.

Supabase no tiene límite de peticiones por llave en el plan gratis para la API
de datos; por eso las mitigaciones van por respaldo, bitácora y llaves.
