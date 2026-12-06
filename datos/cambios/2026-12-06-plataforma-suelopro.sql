-- SueloPro · panel de plataforma /plataforma/ (Fase 2, 6 dic 2026)
-- PASO OBLIGATORIO antes de publicar /plataforma/.
-- Solo crea funciones nuevas (sin tocar tablas ni borrar nada). Se puede pasar dos veces seguidas.
-- Las usa solo la cuenta de plataforma de Carlos (privado.es_plataforma(): negocio de tipo 'plataforma').
-- Copiadas del modelo de Gymbro (plataforma_*_gymbro), con login de Supabase.

-- 1) Comprobación: solo la cuenta de plataforma.
create or replace function privado.exigir_plataforma_suelos()
returns void
language plpgsql
stable
security definer
set search_path to ''
as $function$
begin
  if not privado.es_plataforma() then
    raise exception 'SESION_CADUCADA';
  end if;
end $function$;

-- 2) Quién soy (para saludar y comprobar la entrada).
create or replace function public.plataforma_yo_suelos()
returns jsonb
language plpgsql
stable
security definer
set search_path to ''
as $function$
begin
  perform privado.exigir_plataforma_suelos();
  return (select jsonb_build_object('nombre', u.name, 'email', u.email)
            from comun.usuarios u where u.auth_id = auth.uid() limit 1);
end $function$;

-- 3) Ficha de una empresa (ayudante).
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

-- 4) Lista de empresas de SueloPro con sus cifras.
create or replace function public.plataforma_empresas_suelos()
returns jsonb
language plpgsql
stable
security definer
set search_path to ''
as $function$
begin
  perform privado.exigir_plataforma_suelos();
  return coalesce((select jsonb_agg(privado.ficha_empresa_suelos(n.id) order by n.activo desc, n.nombre)
                     from comun.negocios n where n.tipo = 'suelos'), '[]'::jsonb);
end $function$;

-- 5) Alta de una empresa: negocio, producto, ajustes (precios por defecto) y su dueño.
--    El dueño entra en el panel con «¿Olvidaste tu contraseña?» y su correo (contraseña al azar que nadie sabe).
create or replace function public.plataforma_alta_empresa_suelos(p_datos jsonb)
returns jsonb
language plpgsql
security definer
set search_path to ''
as $function$
declare
  v_nombre text := btrim(coalesce(p_datos->>'nombre', ''));
  v_slug   text := lower(btrim(coalesce(p_datos->>'slug', '')));
  v_email  text := rtrim(lower(btrim(coalesce(p_datos->>'email', ''))), '.');
  v_dueno  text := btrim(coalesce(p_datos->>'dueno', ''));
  v_tel    text := nullif(left(btrim(coalesce(p_datos->>'telefono', '')), 30), '');
  v_web    text := btrim(coalesce(p_datos->>'web', ''));
  v_id int; v_uid int;
begin
  perform privado.exigir_plataforma_suelos();
  if v_nombre = '' or length(v_nombre) > 60 then
    raise exception 'FALTAN_DATOS';
  end if;
  if v_slug !~ '^[a-z0-9][a-z0-9-]{1,39}$'
     or v_slug in ('autonomialab', 'plataforma', 'panel', 'admin', 'www', 'api', 'suelos', 'suelopro',
                   'gymbro', 'multibar', 'simulador', 'simulacion', 'legal') then
    raise exception 'SLUG_NO_VALIDO';
  end if;
  if exists (select 1 from comun.negocios where slug = v_slug) then
    raise exception 'SLUG_EN_USO';
  end if;
  if v_email !~ '^[^@[:space:]]+@[^@[:space:]]+[.][^@[:space:]]+$' or length(v_email) > 254 then
    raise exception 'EMAIL_NO_VALIDO';
  end if;
  if exists (select 1 from comun.usuarios where lower(email) = v_email) then
    raise exception 'EMAIL_EN_USO';
  end if;
  if v_web <> '' and (v_web !~ '^https://[^[:space:]]+$' or length(v_web) > 200) then
    raise exception 'WEB_NO_VALIDA';
  end if;
  if v_dueno = '' then v_dueno := 'Administrador'; end if;
  v_dueno := left(v_dueno, 60);

  insert into comun.negocios (slug, nombre, tipo, telefono_legal, correo_legal, datos_extra)
  values (v_slug, v_nombre, 'suelos', v_tel, v_email,
          case when v_web = '' then '{}'::jsonb else jsonb_build_object('web', v_web) end)
  returning id into v_id;
  insert into comun.productos_contratados (negocio_id, producto) values (v_id, 'suelos');
  insert into suelos.ajustes_suelos (negocio_id) values (v_id);
  insert into comun.usuarios (negocio_id, email, name, password_hash, must_change_password)
  values (v_id, v_email, v_dueno,
          privado.crypt(encode(privado.gen_random_bytes(24), 'hex'), privado.gen_salt('bf', 10)), true)
  returning id into v_uid;
  insert into suelos.miembros_suelos (usuario_id, negocio_id, es_dueno, activo) values (v_uid, v_id, true, true);
  return privado.ficha_empresa_suelos(v_id);
end $function$;

-- 6) Dar de baja o volver a activar una empresa (no borra nada: su equipo deja de poder entrar).
create or replace function public.plataforma_estado_empresa_suelos(p_id int, p_activo boolean)
returns jsonb
language plpgsql
security definer
set search_path to ''
as $function$
begin
  perform privado.exigir_plataforma_suelos();
  if p_activo is null then raise exception 'FALTAN_DATOS'; end if;
  if not exists (select 1 from comun.negocios where id = p_id and tipo = 'suelos') then
    raise exception 'NO_EXISTE';
  end if;
  update comun.negocios set activo = p_activo, baja_at = case when p_activo then null else now() end
   where id = p_id;
  update comun.productos_contratados set activo = p_activo where negocio_id = p_id and producto = 'suelos';
  return privado.ficha_empresa_suelos(p_id);
end $function$;

-- 7) Cambiar los datos de una empresa (solo las claves que llegan; vacío = quitar). El slug no se cambia.
create or replace function public.plataforma_datos_empresa_suelos(p_id int, p_datos jsonb)
returns jsonb
language plpgsql
security definer
set search_path to ''
as $function$
declare v text;
begin
  perform privado.exigir_plataforma_suelos();
  if p_datos is null or jsonb_typeof(p_datos) <> 'object' then raise exception 'FALTAN_DATOS'; end if;
  if not exists (select 1 from comun.negocios where id = p_id and tipo = 'suelos') then
    raise exception 'NO_EXISTE';
  end if;

  if p_datos ? 'nombre' then
    v := btrim(coalesce(p_datos->>'nombre', ''));
    if v = '' or length(v) > 60 then raise exception 'FALTAN_DATOS'; end if;
    update comun.negocios set nombre = v where id = p_id;
  end if;
  if p_datos ? 'web' then
    v := btrim(coalesce(p_datos->>'web', ''));
    if v <> '' and (v !~ '^https://[^[:space:]]+$' or length(v) > 200) then raise exception 'WEB_NO_VALIDA'; end if;
    update comun.negocios
       set datos_extra = case when v = '' then coalesce(datos_extra, '{}'::jsonb) - 'web'
                              else coalesce(datos_extra, '{}'::jsonb) || jsonb_build_object('web', v) end
     where id = p_id;
  end if;
  if p_datos ? 'logo' then
    v := btrim(coalesce(p_datos->>'logo', ''));
    if v <> '' and (v !~ '^https://[^[:space:]]+$' or length(v) > 500) then raise exception 'LOGO_NO_VALIDO'; end if;
    update comun.negocios set logo = nullif(v, '') where id = p_id;
  end if;
  if p_datos ? 'correo' then
    v := rtrim(lower(btrim(coalesce(p_datos->>'correo', ''))), '.');
    if v <> '' and (v !~ '^[^@[:space:]]+@[^@[:space:]]+[.][^@[:space:]]+$' or length(v) > 254) then
      raise exception 'EMAIL_NO_VALIDO';
    end if;
    update comun.negocios set correo_legal = nullif(v, '') where id = p_id;
  end if;
  if p_datos ? 'telefono' then
    update comun.negocios set telefono_legal = nullif(left(btrim(coalesce(p_datos->>'telefono', '')), 30), '') where id = p_id;
  end if;
  if p_datos ? 'titular' then
    update comun.negocios set titular = nullif(left(btrim(coalesce(p_datos->>'titular', '')), 120), '') where id = p_id;
  end if;
  if p_datos ? 'nif' then
    update comun.negocios set nif = nullif(upper(left(btrim(coalesce(p_datos->>'nif', '')), 20)), '') where id = p_id;
  end if;
  if p_datos ? 'domicilio' then
    update comun.negocios set domicilio_fiscal = nullif(left(btrim(coalesce(p_datos->>'domicilio', '')), 200), '') where id = p_id;
  end if;
  if p_datos ? 'color' then
    v := btrim(coalesce(p_datos->>'color', ''));
    if v <> '' and v !~ '^#[0-9A-Fa-f]{6}$' then raise exception 'COLOR_NO_VALIDO'; end if;
    insert into suelos.ajustes_suelos (negocio_id) select p_id
     where not exists (select 1 from suelos.ajustes_suelos where negocio_id = p_id);
    update suelos.ajustes_suelos set color_marca = nullif(v, '') where negocio_id = p_id;
  end if;
  return privado.ficha_empresa_suelos(p_id);
end $function$;

-- 8) Permisos: nadie salvo la sesión iniciada (y dentro, solo la plataforma).
revoke all on function privado.exigir_plataforma_suelos() from public, anon, authenticated;
revoke all on function privado.ficha_empresa_suelos(int) from public, anon, authenticated;
revoke all on function public.plataforma_yo_suelos() from public, anon;
revoke all on function public.plataforma_empresas_suelos() from public, anon;
revoke all on function public.plataforma_alta_empresa_suelos(jsonb) from public, anon;
revoke all on function public.plataforma_estado_empresa_suelos(int, boolean) from public, anon;
revoke all on function public.plataforma_datos_empresa_suelos(int, jsonb) from public, anon;
grant execute on function public.plataforma_yo_suelos() to authenticated;
grant execute on function public.plataforma_empresas_suelos() to authenticated;
grant execute on function public.plataforma_alta_empresa_suelos(jsonb) to authenticated;
grant execute on function public.plataforma_estado_empresa_suelos(int, boolean) to authenticated;
grant execute on function public.plataforma_datos_empresa_suelos(int, jsonb) to authenticated;
