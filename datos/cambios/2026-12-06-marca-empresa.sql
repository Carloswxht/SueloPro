-- SueloPro · marca de cada empresa para todo el equipo (6 dic 2026)
-- PASO OBLIGATORIO antes de publicar SueloPro v1.2.
-- Solo añade una columna y rehace funciones (sin borrar nada). Se puede pasar dos veces seguidas.

-- 1) Color de la marca de cada empresa (Ajustes → «Color de tu marca»). Vacío = el ocre de siempre.
alter table suelos.ajustes_suelos add column if not exists color_marca text;
do $$
begin
  if not exists (select 1 from pg_constraint where conname = 'ajustes_suelos_color_marca_ok') then
    alter table suelos.ajustes_suelos add constraint ajustes_suelos_color_marca_ok
      check (color_marca is null or color_marca ~ '^#[0-9A-Fa-f]{6}$');
  end if;
end $$;

-- 2) yo_suelos: lo de siempre y, además, «empresa» (nombre, slug, logo y color) para todo el equipo,
--    también para quien no puede abrir Ajustes. El panel lo usa para la cabecera, el color y «Invitar».
create or replace function public.yo_suelos()
returns jsonb
language plpgsql
stable
security definer
set search_path to ''
as $function$
declare v_uid uuid := auth.uid(); v_res jsonb;
begin
  if v_uid is null then return null; end if;
  select jsonb_build_object(
           'id', v_uid, 'nombre', u.name, 'email', u.email, 'rol_id', m.rol_id,
           'activo', (m.activo and u.active), 'es_dueno', m.es_dueno, 'created_at', m.created_at,
           'roles', (select to_jsonb(r) - 'negocio_id' from suelos.roles_suelos r
                      where r.id = m.rol_id and r.negocio_id = m.negocio_id),
           'empresa', jsonb_build_object(
             'nombre', n.nombre, 'slug', n.slug, 'logo', n.logo,
             'color', (select a.color_marca from suelos.ajustes_suelos a where a.negocio_id = n.id limit 1)))
    into v_res
    from comun.usuarios u
    join suelos.miembros_suelos m on m.usuario_id = u.id
    join comun.negocios n on n.id = m.negocio_id
   where u.auth_id = v_uid and n.activo and n.tipo = 'suelos';
  if v_res is not null then return v_res; end if;
  if exists (select 1 from comun.usuarios u where u.auth_id = v_uid) then
    return jsonb_build_object('otra_cuenta', true);
  end if;
  return null;
end $function$;

-- 3) El simulador y la página de la simulación, con el color de la empresa.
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
    'color', (select a.color_marca from suelos.ajustes_suelos a where a.negocio_id = n.id limit 1),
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
      'color', (select a.color_marca from suelos.ajustes_suelos a where a.negocio_id = n.id limit 1),
      'telefono', n.telefono_legal,
      'web', n.datos_extra ->> 'web'))
    from suelos.leads_suelos l join comun.negocios n on n.id = l.negocio_id and n.activo
   where p_token ~ '^[a-z0-9]{6,32}$' and l.resultado_token = p_token and l.foto_resultado_url is not null
   limit 1;
$function$;
