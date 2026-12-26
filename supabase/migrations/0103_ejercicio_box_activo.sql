-- 0103: interruptor "Entreno box" en los ajustes de Entreno.
-- Apagado por defecto: la app no muestra box (pantalla, opción en el plan y en
-- el entreno rápido, avisos ni textos). No borra nada: las sesiones de box
-- viejas siguen en el historial y el plan guardado queda igual.
alter table public.ejercicio_config
  add column if not exists box_activo boolean not null default false;
