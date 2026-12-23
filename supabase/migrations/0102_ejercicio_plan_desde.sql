-- Entreno: desde qué día cuenta el plan. Los días anteriores a activarlo no
-- son "faltó" y la primera semana se mide en proporción. Aditiva.
alter table public.ejercicio_config
  add column if not exists plan_desde date;

-- Quien ya tenía plan: el día (Lima) en que se guardó por última vez.
insert into public.ejercicio_config (id) values (1) on conflict (id) do nothing;
update public.ejercicio_config
   set plan_desde = (
     select min((actualizado_en at time zone 'America/Lima')::date)
       from public.ejercicio_plan where activo
   )
 where id = 1 and plan_desde is null;
