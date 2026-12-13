-- 0073_apuntes_img_privado.sql — el bucket `apuntes-img` deja de ser público (BASE, 13-dic-2026).
--
-- Era público (cualquiera con el enlace veía las imágenes) y ya no lo usa
-- nadie: 0 archivos y ninguna referencia en app/, cerebro/ ni supabase/. Pasarlo
-- a privado no borra nada y se revierte con `public = true`. Si una sección
-- vuelve a guardar imágenes de apuntes, que use URLs firmadas
-- (createSignedUrl) y una política de Storage para anon, como `apks`.
update storage.buckets set public = false where id = 'apuntes-img';
