-- SueloPro · simulador para cualquier empresa de suelos (6 dic 2026)
-- PASO OBLIGATORIO antes de publicar simulador.html, simulacion.html y legal.html de SueloPro.
-- Solo añade y rehace funciones (sin borrar nada) y rellena los datos públicos de Suelos La Giralda
-- que aún estaban vacíos en comun.negocios (los mismos que ya enseña su aviso legal).
-- Se puede pasar dos veces seguidas sin problema.

-- 1) Datos públicos de una empresa (los que la ley obliga a enseñar en el aviso legal y la privacidad,
--    más su web y su logo). Lo usan, sin sesión, el simulador y la página legal de SueloPro.
--    Solo empresas de suelos activas; si el slug no existe, devuelve null.
create or replace function public.empresa_publica_suelos(p_slug text)
returns jsonb
language sql
stable
security definer
set search_path to ''
as $function$
  select jsonb_build_object(
    'slug', n.slug,
    'nombre', n.nombre,
    'logo', n.logo,
    'telefono', n.telefono_legal,
    'web', n.datos_extra ->> 'web',
    'titular', n.titular,
    'nif', n.nif,
    'domicilio', n.domicilio_fiscal,
    'correo', n.correo_legal)
  from comun.negocios n
  where n.slug = lower(btrim(coalesce(p_slug, ''))) and n.tipo = 'suelos' and n.activo
  limit 1;
$function$;

revoke all on function public.empresa_publica_suelos(text) from public;
grant execute on function public.empresa_publica_suelos(text) to anon, authenticated;

-- 2) La página de la simulación sabe de qué empresa es (nombre, WhatsApp y web).
--    Mismos datos que antes y la clave nueva «empresa»: la página vieja de La Giralda sigue igual.
create or replace function public.simulacion_suelos(p_token text)
returns jsonb
language sql
stable
security definer
set search_path to ''
as $function$
  select jsonb_build_object(
    'nombre', l.nombre,
    'foto_url', l.foto_url,
    'foto_resultado_url', l.foto_resultado_url,
    'empresa', jsonb_build_object(
      'slug', n.slug,
      'nombre', n.nombre,
      'logo', n.logo,
      'telefono', n.telefono_legal,
      'web', n.datos_extra ->> 'web'))
    from suelos.leads_suelos l join comun.negocios n on n.id = l.negocio_id and n.activo
   where p_token ~ '^[a-z0-9]{6,32}$' and l.resultado_token = p_token and l.foto_resultado_url is not null
   limit 1;
$function$;

-- 3) Suelos La Giralda: sus datos públicos (de su aviso legal, sueloslagiralda.es/legal.html).
--    Solo se rellena lo que esté vacío; no se cambia nada que ya tenga valor.
update comun.negocios set
  titular          = coalesce(titular, 'Carlos Rafael Rodríguez Ortiz'),
  nif              = coalesce(nif, 'Z2298899P'),
  domicilio_fiscal = coalesce(domicilio_fiscal, 'Avenida de la Paz, 75, 41013 Sevilla (España)'),
  correo_legal     = coalesce(correo_legal, 'info@sueloslagiralda.es'),
  telefono_legal   = coalesce(telefono_legal, '605288673'),
  datos_extra      = case when coalesce(datos_extra ->> 'web', '') = ''
                          then coalesce(datos_extra, '{}'::jsonb) || '{"web":"https://sueloslagiralda.es"}'::jsonb
                          else datos_extra end
where slug = 'suelos-la-giralda' and tipo = 'suelos';

-- 4) Ajustes del panel: también el slug de la empresa, para enseñar el enlace de su simulador
--    (simulador.html?empresa=<slug>). Mismas claves que antes más «negocio_slug».
create or replace function privado.datos_negocio_suelos(p_negocio integer)
returns jsonb
language sql
stable
security definer
set search_path to ''
as $function$
  select jsonb_build_object(
    'negocio_nombre', n.nombre,
    'negocio_nif', n.nif,
    'negocio_telefono', n.telefono_legal,
    'negocio_web', n.datos_extra ->> 'web',
    'negocio_slug', n.slug)
  from comun.negocios n where n.id = p_negocio;
$function$;
