-- SueloPro · diseño completo de cada empresa (6 dic 2026)
-- PASO OBLIGATORIO antes de publicar SueloPro v1.4.
-- Crea una tabla nueva (cerrada) y rehace funciones (sin borrar nada). Se puede pasar dos veces seguidas.
-- El diseño lo pone la plataforma (Carlos); la empresa no puede cambiarlo desde su panel
-- (por eso va en su propia tabla y no en ajustes_suelos, que el dueño puede editar).

-- 1) Tabla del diseño: una fila por empresa.
create table if not exists suelos.temas_suelos (
  negocio_id integer primary key references comun.negocios(id),
  tema jsonb not null default '{}'::jsonb check (jsonb_typeof(tema) = 'object' and pg_column_size(tema) < 4000),
  updated_at timestamptz not null default now()
);
alter table suelos.temas_suelos enable row level security;
revoke all on table suelos.temas_suelos from public, anon, authenticated;

-- 2) Limpia un diseño: solo las claves y los valores conocidos. Lo demás se descarta.
--    acento, oscuro, fondo, tarjeta: colores #RRGGBB · letra: pareja de letras de la lista
--    esquinas: rectas | suaves | redondas · portada: foto https · app: tiene icono y nombre propios.
create or replace function privado.tema_limpio_suelos(p jsonb)
returns jsonb
language plpgsql
immutable
set search_path to ''
as $function$
declare r jsonb := '{}'::jsonb; k text;
begin
  if p is null or jsonb_typeof(p) <> 'object' then return '{}'::jsonb; end if;
  foreach k in array array['acento', 'oscuro', 'fondo', 'tarjeta'] loop
    if coalesce(p->>k, '') ~ '^#[0-9A-Fa-f]{6}$' then r := r || jsonb_build_object(k, upper(p->>k)); end if;
  end loop;
  if p->>'letra' in ('clasica', 'elegante', 'moderna', 'geometrica', 'artesana', 'robusta', 'serena', 'tecnica') then
    r := r || jsonb_build_object('letra', p->>'letra');
  end if;
  if p->>'esquinas' in ('rectas', 'suaves', 'redondas') then
    r := r || jsonb_build_object('esquinas', p->>'esquinas');
  end if;
  if coalesce(p->>'portada', '') ~ '^https://[^[:space:]"''()<>\\]+$' and length(p->>'portada') <= 500 then
    r := r || jsonb_build_object('portada', p->>'portada');
  end if;
  if jsonb_typeof(p->'app') = 'boolean' and (p->>'app')::boolean then
    r := r || jsonb_build_object('app', true);
  end if;
  return r;
end $function$;
revoke all on function privado.tema_limpio_suelos(jsonb) from public, anon, authenticated;

-- 3) El diseño de una empresa (ayudante): {} si no tiene.
create or replace function privado.tema_suelos(p_negocio integer)
returns jsonb
language sql
stable
security definer
set search_path to ''
as $function$
  select coalesce((select t.tema from suelos.temas_suelos t where t.negocio_id = p_negocio), '{}'::jsonb);
$function$;
revoke all on function privado.tema_suelos(integer) from public, anon, authenticated;

-- 4) yo_suelos: igual que antes y, dentro de «empresa», su «tema».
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
             'color', (select a.color_marca from suelos.ajustes_suelos a where a.negocio_id = n.id limit 1),
             'tema', privado.tema_suelos(n.id)))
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

-- 5) Simulador, aviso legal, pantalla de entrar con enlace de invitación y página de la simulación: con su diseño.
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
    'tema', privado.tema_suelos(n.id),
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
      'tema', privado.tema_suelos(n.id),
      'telefono', n.telefono_legal,
      'web', n.datos_extra ->> 'web'))
    from suelos.leads_suelos l join comun.negocios n on n.id = l.negocio_id and n.activo
   where p_token ~ '^[a-z0-9]{6,32}$' and l.resultado_token = p_token and l.foto_resultado_url is not null
   limit 1;
$function$;

-- 6) Ficha de la plataforma: igual que antes y con «tema».
create or replace function privado.ficha_empresa_suelos(p_id int)
returns jsonb
language sql
stable
security definer
set search_path to ''
as $function$
  select jsonb_build_object(
    'id', n.id, 'slug', n.slug, 'nombre', n.nombre, 'activo', n.activo,
    'alta', n.created_at, 'baja', n.baja_at, 'logo', n.logo,
    'telefono', n.telefono_legal, 'web', n.datos_extra ->> 'web',
    'titular', n.titular, 'nif', n.nif, 'domicilio', n.domicilio_fiscal, 'correo', n.correo_legal,
    'color', (select a.color_marca from suelos.ajustes_suelos a where a.negocio_id = n.id limit 1),
    'tema', privado.tema_suelos(n.id),
    'duenos', coalesce((select jsonb_agg(jsonb_build_object('nombre', u.name, 'email', u.email) order by u.id)
                          from suelos.miembros_suelos m join comun.usuarios u on u.id = m.usuario_id
                         where m.negocio_id = n.id and m.es_dueno), '[]'::jsonb),
    'equipo', (select count(*) from suelos.miembros_suelos m where m.negocio_id = n.id and m.activo),
    'sin_rol', (select count(*) from suelos.miembros_suelos m
                 where m.negocio_id = n.id and m.activo and m.rol_id is null and not m.es_dueno),
    'leads', (select count(*) from suelos.leads_suelos l where l.negocio_id = n.id),
    'leads_30d', (select count(*) from suelos.leads_suelos l
                   where l.negocio_id = n.id and l.created_at > now() - interval '30 days'),
    'obras', (select count(*) from suelos.proyectos_suelos p where p.negocio_id = n.id),
    'ultimo_lead', (select max(l.created_at) from suelos.leads_suelos l where l.negocio_id = n.id))
  from comun.negocios n
  where n.id = p_id and n.tipo = 'suelos';
$function$;
revoke all on function privado.ficha_empresa_suelos(int) from public, anon, authenticated;

-- 7) Poner o quitar el diseño de una empresa (solo la plataforma). {} o null = quitarlo.
create or replace function public.plataforma_tema_empresa_suelos(p_id int, p_tema jsonb)
returns jsonb
language plpgsql
security definer
set search_path to ''
as $function$
declare v jsonb := privado.tema_limpio_suelos(p_tema);
begin
  perform privado.exigir_plataforma_suelos();
  if not exists (select 1 from comun.negocios where id = p_id and tipo = 'suelos') then
    raise exception 'NO_EXISTE';
  end if;
  if p_tema is not null and jsonb_typeof(p_tema) <> 'object' then raise exception 'FALTAN_DATOS'; end if;
  if v = '{}'::jsonb then
    update suelos.temas_suelos set tema = '{}'::jsonb, updated_at = now() where negocio_id = p_id;
  else
    insert into suelos.temas_suelos (negocio_id, tema) values (p_id, v)
    on conflict (negocio_id) do update set tema = excluded.tema, updated_at = now();
  end if;
  return privado.ficha_empresa_suelos(p_id);
end $function$;
revoke all on function public.plataforma_tema_empresa_suelos(int, jsonb) from public, anon;
grant execute on function public.plataforma_tema_empresa_suelos(int, jsonb) to authenticated;
