-- 0056_cron_recordatorios.sql — pg_cron llama a la Edge Function cada minuto.
-- ESTADO: escrita, PENDIENTE de aplicar hasta desplegar la Edge Function.
--
-- Plan sin servidor, Fase 0.4. Reemplaza al scheduler del cerebro (que vivía en
-- Railway y ya no existe). La función `recordatorios` está en
-- supabase/functions/recordatorios/.
--
-- La llamada lleva la anon key en Authorization (la función verifica JWT).
-- La llave NO va en este archivo (el repo es público): vive en Supabase Vault
-- con el nombre `recordatorios_auth`, cargada por BASE con la Management API.
-- Si ese secreto falta, el job no manda nada (la cabecera queda vacía y la
-- función responde 401), sin romper nada más.
--
-- Aditiva: activa extensiones y crea (o reemplaza) un job de cron.

create extension if not exists pg_cron;
create extension if not exists pg_net;

select cron.unschedule(jobid)
  from cron.job
 where jobname = 'recordatorios-cada-minuto';

select cron.schedule(
  'recordatorios-cada-minuto',
  '* * * * *',
  $$
  select net.http_post(
    url := 'https://jtxlkwhgqeubvgfwmwcd.supabase.co/functions/v1/recordatorios',
    headers := jsonb_build_object(
      'Content-Type', 'application/json',
      'Authorization', 'Bearer ' || coalesce(
        (select decrypted_secret from vault.decrypted_secrets
          where name = 'recordatorios_auth' limit 1), '')
    ),
    body := '{}'::jsonb,
    timeout_milliseconds := 30000
  );
  $$
);
