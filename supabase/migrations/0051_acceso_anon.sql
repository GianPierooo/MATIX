-- 0050_acceso_anon.sql — la app habla directo con Supabase usando la anon key.
--
-- Contexto (decision de Gian, 10-dic-2026, docs/Plan_Sin_Servidor.md): sin login
-- ni RLS "solo dueno" por ahora. Gian es el unico usuario y el APK nunca se
-- publica. La app usa la anon key; este archivo abre las tablas del hub al rol
-- anon (y a authenticated, para que activar el login despues no rompa nada) y
-- deja CERRADAS las internas o sensibles.
--
-- Aditiva y no destructiva: no borra filas ni columnas. Crea politicas, activa
-- RLS donde faltaba y revoca privilegios de tabla a anon/authenticated en las
-- tablas cerradas (defensa en profundidad: RLS ya las bloquea).
--
-- Regla para tablas NUEVAS (secciones): toda tabla nueva activa RLS y, si la
-- app la usa, crea su politica igual que aqui (ver docs/Guia_Repos_Supabase.md).

-- 1) RLS activo en las 3 tablas que no lo tenian (hoy estaban abiertas a anon
--    sin ninguna regla).
alter table public.automatizaciones        enable row level security;
alter table public.despertar_dia           enable row level security;
alter table public.pings_rendicion_cuentas enable row level security;

-- 2) Tablas del hub: lectura y escritura completas para la app.
do $$
declare
  t text;
  abiertas text[] := array[
    -- Tareas y proyectos
    'tareas', 'subtareas', 'proyectos', 'proyecto_detalles', 'arbol_nodos',
    'set_diario_items', 'tracks',
    -- Calendario y horario
    'eventos', 'automatizaciones', 'despertar_dia',
    -- Universidad y apuntes
    'cursos', 'evaluaciones', 'sesiones_clase', 'apuntes', 'cuadernos',
    -- Finanzas
    'movimientos', 'categorias',
    -- Inicio, cierre del dia y ajustes
    'cierres_dia', 'profile', 'config_horario', 'config_rituales',
    'config_nudges', 'config_planificacion', 'config_proactividad',
    -- Push: la app registra su token FCM
    'device_tokens'
  ];
begin
  foreach t in array abiertas loop
    execute format('alter table public.%I enable row level security', t);
    execute format('drop policy if exists app_anon_todo on public.%I', t);
    execute format(
      'create policy app_anon_todo on public.%I for all to anon, authenticated '
      'using (true) with check (true)', t);
    execute format(
      'grant select, insert, update, delete on table public.%I to anon, authenticated', t);
  end loop;
end $$;

-- 3) Tablas CERRADAS: RLS activo, sin politicas y sin privilegios para
--    anon/authenticated. Solo el service_role (Edge Functions, keep-alive,
--    migraciones) las toca.
do $$
declare
  t text;
  cerradas text[] := array[
    -- Secretos y credenciales
    'secretos_runtime', 'oauth_google',
    -- Infraestructura interna
    'latido', 'app_versions', 'costos_api', 'config_costos', 'config_matix',
    -- Bitacoras del motor de recordatorios (las escribe la Edge Function)
    'recordatorios_enviados', 'nudges_enviados', 'rituales_enviados',
    'planificacion_enviados', 'proactividad_enviados', 'pings_rendicion_cuentas',
    -- IA retirada: chat, memoria y RAG (datos personales sin uso en la app)
    'conversaciones', 'mensajes_chat', 'chat_operaciones', 'memoria',
    'memoria_conversacional', 'recuerdos', 'apunte_chunks', 'material_chunks',
    'entrevistas_perfil'
  ];
begin
  foreach t in array cerradas loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on table public.%I from anon, authenticated', t);
  end loop;
end $$;

-- 4) Secuencias del esquema publico: la app necesita usarlas al insertar.
grant usage, select on all sequences in schema public to anon, authenticated;
