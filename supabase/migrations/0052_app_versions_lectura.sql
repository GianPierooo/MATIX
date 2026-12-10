-- 0052_app_versions_lectura.sql — la app (anon) LEE app_versions, sin escribir.
--
-- 0050_apks_privado (sesion APP) creo la politica app_versions_anon_read para
-- que la app consulte la version publicada y pida una URL firmada del APK.
-- 0051_acceso_anon (sesion BASE) cerro app_versions revocando los privilegios
-- de tabla a anon, lo que anulaba esa politica. Aqui se devuelve SOLO el
-- SELECT: insertar o cambiar versiones sigue siendo cosa del CI (service_role).
--
-- Aditiva: solo un grant.

grant select on table public.app_versions to anon;
