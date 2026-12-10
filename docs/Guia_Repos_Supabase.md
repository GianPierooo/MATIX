# Guía corta: repositorios de la app contra Supabase

Para las sesiones de sección (TAREAS, CALENDARIO, FINANZAS, UNIVERSIDAD,
NUTRICIÓN). Contexto: `docs/Plan_Sin_Servidor.md`. Dueña de esta pieza: BASE.

## Lo que ya existe (no lo dupliques)

- `app/lib/core/supabase/supabase_base.dart`
  - `SupabaseBase.inicializar()`: se llama en `main()` antes de `runApp`.
  - `supabaseClientProvider`: el `SupabaseClient` global. Si el build no trae
    Supabase, lanza `SupabaseNoConfigurado` (sale en el estado de error de la
    pantalla, no como crash).
- `app/lib/config.dart`
  - `MatixConfig.supabaseUrl` / `supabaseAnonKey` (por `--dart-define`).
  - `MatixConfig.usaSupabase('<seccion>')`: el flag cerebro/Supabase. Por
    defecto TODO va a Supabase. Para volver una sección al cerebro:
    `--dart-define MATIX_CEREBRO_SECCIONES=tareas,finanzas`.
- Sin login: la app usa la anon key. Qué tablas ve la decide
  `supabase/migrations/0051_acceso_anon.sql` (25 abiertas, 22 cerradas).

## El patrón (ejemplo vivo: `app/lib/features/push/data/push_repository.dart`)

1. Una interfaz con lo que la UI necesita:

   ```dart
   abstract class MovimientosRepository {
     Future<List<Movimiento>> listar();
     Future<Movimiento> crear(Movimiento m);
   }
   ```

2. Dos implementaciones: la vieja del cerebro (renombra la clase actual a
   `...Cerebro`, sin cambiarle la lógica) y la nueva `...Supabase`:

   ```dart
   class MovimientosRepositorySupabase implements MovimientosRepository {
     MovimientosRepositorySupabase(this._db);
     final SupabaseClient _db;

     @override
     Future<List<Movimiento>> listar() async {
       final filas = await _db
           .from('movimientos')
           .select()
           .order('fecha', ascending: false);
       return filas.map(Movimiento.fromJson).toList();
     }
   }
   ```

3. El provider elige; la UI no cambia:

   ```dart
   final movimientosRepositoryProvider = Provider<MovimientosRepository>((ref) {
     if (MatixConfig.usaSupabase('finanzas')) {
       return MovimientosRepositorySupabase(ref.watch(supabaseClientProvider));
     }
     return MovimientosRepositoryCerebro(ref.watch(matixClientProvider));
   });
   ```

   Si el repo lo usa un servicio que se crea al ARRANCAR la app (como
   `PushService`), pásale el cliente perezoso,
   `() => ref.read(supabaseClientProvider)`, para que un build sin Supabase no
   reviente al construirlo.

## Reglas

- **Invariantes en la base**: lo que debe cumplirse siempre (repetición al
  completar, papelera, árbol/set del día) va en una función Postgres (`rpc`)
  atómica, no en Dart. Desde la app: `_db.rpc('completar_tarea', params: {...})`.
  Las RPC nuevas: `security invoker`, `set search_path = public` y
  `grant execute ... to anon, authenticated`.
- **Tabla nueva**: siempre `enable row level security`. Si la app la usa, en
  la misma migración:

  ```sql
  alter table public.mi_tabla enable row level security;
  create policy app_anon_todo on public.mi_tabla for all
    to anon, authenticated using (true) with check (true);
  grant select, insert, update, delete on table public.mi_tabla
    to anon, authenticated;
  ```

  Si es interna (bitácora, secreto), RLS sin políticas y
  `revoke all ... from anon, authenticated`.
- **Tablas cerradas**: si tu sección necesita una de las 22 cerradas de
  `0051`, ábrela con tu propia migración y justifícalo en el plan.
- **Migraciones**: `git pull` antes, siguiente número libre, aplica con
  `bash tools/aplicar-migracion.sh`, y si al hacer push choca el número,
  renumera la tuya.
- **Fechas**: la base guarda `timestamptz` en UTC; muestra en
  America/Lima. Manda `DateTime.toUtc().toIso8601String()`.
- **Tests**: el `SupabaseClient` no se finge fácil. Deja puras y testeadas
  las funciones de mapeo (`fromJson`, armar la fila, normalizar respuestas),
  como `PushRepositorySupabase.filaToken` y `resumenPrueba`, y prueba la
  consulta real contra la base con la anon key (script local, sin imprimir la
  llave).
- **Secretos**: la anon key y la URL llegan por `--dart-define`. Nunca las
  escribas en el código, el repo ni los logs. La `service_role` jamás va en
  la app.

## Build local con Supabase

```powershell
flutter run --dart-define SUPABASE_URL=<url> --dart-define SUPABASE_ANON_KEY=<anon key>
```

En el CI vienen de los secrets `SUPABASE_URL` y `SUPABASE_ANON_KEY` del repo
(los pasa el workflow de la sesión APP).
