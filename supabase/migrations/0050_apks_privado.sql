-- 0050 · Distribución PRIVADA del APK (Plan sin servidor · sesión APP).
--
-- Antes: bucket `apks` PÚBLICO + política `apks_public_read` (cualquiera con la
-- URL bajaba el APK, y el repo es público). El APK lleva la anon key, y sin
-- login (decisión 10-dic-2026) quien la tenga puede leer/borrar el hub. Por eso
-- el instalable NUNCA debe quedar público.
--
-- Ahora:
--   1. El bucket `apks` deja de ser público (sin URLs /object/public/...).
--   2. Se quita la política de lectura para `public` (todos los roles).
--   3. El rol `anon` puede LEER objetos de `apks`, lo justo para que la app ya
--      instalada pida una URL firmada de corta vida (createSignedUrl). La anon
--      key solo vive dentro del APK, así que esto no amplía la exposición.
--   4. `app_versions` guarda el NOMBRE del objeto (`apk_objeto`), no una URL
--      pública, y la app (rol anon) puede leer la tabla sin pasar por el
--      cerebro (que ya no existe).
--
-- Aditiva y no destructiva: no borra filas ni objetos (los APKs viejos siguen
-- en el bucket, ahora privados; borrarlos se consulta aparte con Gian).

update storage.buckets set public = false where id = 'apks';

drop policy if exists apks_public_read on storage.objects;

do $$
begin
  if not exists (
    select 1 from pg_policies
    where schemaname = 'storage' and tablename = 'objects'
      and policyname = 'apks_anon_read'
  ) then
    create policy apks_anon_read on storage.objects
      for select to anon
      using (bucket_id = 'apks');
  end if;
end $$;

alter table public.app_versions add column if not exists apk_objeto text;

-- Filas viejas: derivamos el objeto de la URL pública que guardaban.
update public.app_versions
   set apk_objeto = regexp_replace(apk_url, '^.*/apks/', '')
 where apk_objeto is null and apk_url like '%/apks/%';

do $$
begin
  if not exists (
    select 1 from pg_policies
    where schemaname = 'public' and tablename = 'app_versions'
      and policyname = 'app_versions_anon_read'
  ) then
    create policy app_versions_anon_read on public.app_versions
      for select to anon
      using (true);
  end if;
end $$;
