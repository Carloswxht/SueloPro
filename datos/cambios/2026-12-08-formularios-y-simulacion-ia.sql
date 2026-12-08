-- SueloPro v1.58 · Formularios de cada empresa y simulación con IA (Carlos, 8 dic).
-- Cada empresa tiene cinco opciones que SOLO enciende y apaga la plataforma (Carlos):
--   simulador        📷 Simulador (foto + WhatsApp). Encendido por defecto (ya lo tenían todas).
--   form_presupuesto 📋 «Pide presupuesto» (material, m², rodapié, muebles, ascensor). Apagado.
--   form_visita      🏠 «Pide visita técnica» (zona y teléfono). Apagado.
--   asesor           🧭 Asesor de suelo (cuestionario que recomienda un material). Apagado.
--   simulacion_ia    ✨ Simular con IA (Gemini hace la simulación sola desde el panel). Apagado; de pago.
-- La Giralda: presupuesto y visita encendidos (su web propia ya manda esos leads).
--
-- 1) Columnas nuevas en ajustes_suelos.
-- 2) Disparador ajustes_opciones: solo la plataforma cambia estas opciones y leer_tickets
--    (arreglo: hasta hoy el dueño podía encender «Leer tickets», que es de pago, desde actualizar_suelos).
-- 3) crear_lead_suelos y archivo_permiso_suelos (mismas firmas y cuerpo, más la comprobación de la
--    opción): con la opción apagada, OPCION_APAGADA.
-- 4) empresa_publica_suelos devuelve además 'opciones' y 'materiales' (los que tienen precio en Ajustes).
-- 5) opciones_suelos(): las opciones de mi empresa, para el panel (cualquier miembro).
-- 6) Simulación con IA: tabla cerrada simulaciones_ia_suelos (tope 20 al día y 200 al mes por empresa),
--    simulacion_ia_permiso_suelos(lead, material) (la llama la Edge Function «simulacion-suelos» con la
--    sesión de quien la pide) y simulacion_ia_hecha_suelos(...) (solo service_role: guarda el resultado en el lead).
-- 7) Plataforma: plataforma_opciones_empresa_suelos con las opciones nuevas y plataforma_opcion_suelos(id, opcion, activo).
-- Sin borrar nada. Se puede aplicar dos veces.
begin;

-- 1) Columnas
alter table suelos.ajustes_suelos add column if not exists simulador boolean not null default true;
alter table suelos.ajustes_suelos add column if not exists form_presupuesto boolean not null default false;
alter table suelos.ajustes_suelos add column if not exists form_visita boolean not null default false;
alter table suelos.ajustes_suelos add column if not exists asesor boolean not null default false;
alter table suelos.ajustes_suelos add column if not exists simulacion_ia boolean not null default false;

-- La Giralda (antes del disparador): su web propia ya manda presupuestos y visitas.
update suelos.ajustes_suelos a set form_presupuesto = true, form_visita = true
  from comun.negocios n where n.id = a.negocio_id and n.slug = 'suelos-la-giralda'
   and not exists (select 1 from pg_trigger t where t.tgname = 'ajustes_opciones' and t.tgrelid = 'suelos.ajustes_suelos'::regclass);

-- 2) Solo la plataforma cambia las opciones (una cuenta con sesión que no es la plataforma no puede).
create or replace function privado.ajustes_opciones_suelos()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is not null and not coalesce(privado.es_plataforma(), false) then
    if tg_op = 'INSERT' then
      new.leer_tickets := false; new.simulador := true; new.form_presupuesto := false;
      new.form_visita := false; new.asesor := false; new.simulacion_ia := false;
    else
      new.leer_tickets := old.leer_tickets; new.simulador := old.simulador; new.form_presupuesto := old.form_presupuesto;
      new.form_visita := old.form_visita; new.asesor := old.asesor; new.simulacion_ia := old.simulacion_ia;
    end if;
  end if;
  return new;
end $$;
revoke all on function privado.ajustes_opciones_suelos() from public, anon, authenticated;
do $d$ begin
  if not exists (select 1 from pg_trigger where tgname = 'ajustes_opciones' and tgrelid = 'suelos.ajustes_suelos'::regclass) then
    create trigger ajustes_opciones before insert or update on suelos.ajustes_suelos
      for each row execute function privado.ajustes_opciones_suelos();
  end if;
end $d$;

-- Ayuda: ¿esta empresa tiene la opción encendida?
create or replace function privado.opcion_suelos(p_neg integer, p_opcion text)
returns boolean language sql stable security definer set search_path = '' as $$
  select coalesce((select case p_opcion
      when 'simulador' then a.simulador when 'form_presupuesto' then a.form_presupuesto
      when 'form_visita' then a.form_visita when 'asesor' then a.asesor
      when 'simulacion_ia' then a.simulacion_ia else false end
    from suelos.ajustes_suelos a where a.negocio_id = p_neg limit 1),
    p_opcion = 'simulador');
$$;
revoke all on function privado.opcion_suelos(integer, text) from public, anon, authenticated;

-- 3) Leads de la web: solo de las opciones encendidas
create or replace function public.crear_lead_suelos(p_slug text, p_datos jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $function$
declare
  v_neg integer := privado.negocio_suelos(p_slug);
  v_tel text; v_form text; v_foto text; v_prefijo text;
  v_piso integer;
  v_url text := 'https://dorunbacwnkwdatfscri.supabase.co/storage/v1/object/public/suelos/simulador/';
  function_limite constant integer := 60;
begin
  if v_neg is null or p_datos is null or jsonb_typeof(p_datos) <> 'object' then raise exception 'DATOS_NO_VALIDOS'; end if;
  v_form := left(btrim(coalesce(p_datos->>'formulario', '')), 40);
  if v_form not in ('Presupuesto', 'Visita técnica', 'Simulador', 'Contacto') then raise exception 'DATOS_NO_VALIDOS'; end if;
  if (v_form = 'Simulador' and not privado.opcion_suelos(v_neg, 'simulador'))
     or (v_form = 'Presupuesto' and not privado.opcion_suelos(v_neg, 'form_presupuesto'))
     or (v_form = 'Visita técnica' and not privado.opcion_suelos(v_neg, 'form_visita')) then
    raise exception 'OPCION_APAGADA';
  end if;
  v_tel := left(btrim(coalesce(p_datos->>'telefono', '')), 30);
  if length(privado.telefono_suelos(v_tel)) < 9 then raise exception 'DATOS_NO_VALIDOS'; end if;
  v_foto := nullif(btrim(coalesce(p_datos->>'foto_url', '')), '');
  if v_foto is not null and (left(v_foto, length(v_url)) <> v_url or v_foto !~ '^[A-Za-z0-9:/._-]+$') then
    raise exception 'DATOS_NO_VALIDOS';
  end if;
  if (p_datos->>'piso') ~ '^-?[0-9]{1,3}$' then v_piso := (p_datos->>'piso')::integer; end if;
  if (select count(*) from suelos.leads_suelos where negocio_id = v_neg and created_at > now() - interval '1 hour') >= function_limite
     or (select count(*) from suelos.leads_suelos where negocio_id = v_neg and created_at > now() - interval '1 hour'
           and privado.telefono_suelos(telefono) = privado.telefono_suelos(v_tel)) >= 5 then
    raise exception 'DEMASIADOS_INTENTOS';
  end if;
  insert into suelos.leads_suelos (negocio_id, formulario, nombre, telefono, zona, material, estancia, metros_cuadrados,
                                     mensaje, rodapies, muebles_pesados, piso, foto_url, plazo, consiente_uso_foto,
                                     consentimiento_fecha, estado)
  values (v_neg, v_form,
          left(nullif(btrim(coalesce(p_datos->>'nombre', '')), ''), 80),
          v_tel,
          left(nullif(btrim(coalesce(p_datos->>'zona', '')), ''), 120),
          left(nullif(btrim(coalesce(p_datos->>'material', '')), ''), 80),
          left(nullif(btrim(coalesce(p_datos->>'estancia', '')), ''), 80),
          left(nullif(btrim(coalesce(p_datos->>'metros_cuadrados', '')), ''), 10),
          left(nullif(btrim(coalesce(p_datos->>'mensaje', '')), ''), 1000),
          left(nullif(btrim(coalesce(p_datos->>'rodapies', '')), ''), 10),
          left(nullif(btrim(coalesce(p_datos->>'muebles_pesados', '')), ''), 10),
          v_piso, v_foto,
          left(nullif(btrim(coalesce(p_datos->>'plazo', '')), ''), 60),
          case when (p_datos->>'consiente_uso_foto') = 'true' then true end,
          case when (p_datos->>'consiente_uso_foto') = 'true' then now() end,
          'Nuevo');
  return jsonb_build_object('ok', true);
end $function$;

create or replace function public.archivo_permiso_suelos(p_auth uuid, p_tipo text, p_slug text default null::text)
returns integer language plpgsql security definer set search_path = '' as $function$
declare
  v_neg integer; v_dueno boolean; v_perm jsonb; v_activo boolean; v_rol bigint;
begin
  if p_tipo = 'foto_simulador' then
    v_neg := privado.negocio_suelos(p_slug);
    if v_neg is null then raise exception 'DATOS_NO_VALIDOS'; end if;
    if not privado.opcion_suelos(v_neg, 'simulador') then raise exception 'OPCION_APAGADA'; end if;
    if (select count(*) from suelos.subidas_publicas_suelos where negocio_id = v_neg and created_at > now() - interval '1 hour') >= 40 then
      raise exception 'DEMASIADOS_INTENTOS';
    end if;
    insert into suelos.subidas_publicas_suelos (negocio_id) values (v_neg);
    return v_neg;
  end if;
  select m.negocio_id, m.es_dueno, coalesce(r.permisos, '[]'::jsonb), (m.activo and u.active), m.rol_id
    into v_neg, v_dueno, v_perm, v_activo, v_rol
    from comun.usuarios u
    join suelos.miembros_suelos m on m.usuario_id = u.id
    join comun.negocios n on n.id = m.negocio_id
    left join suelos.roles_suelos r on r.id = m.rol_id and r.negocio_id = m.negocio_id
   where p_auth is not null and u.auth_id = p_auth and n.activo and n.tipo = 'suelos';
  if not found then raise exception 'SESION_CADUCADA'; end if;
  if not v_activo then raise exception 'CUENTA_DESACTIVADA'; end if;
  if v_rol is null and not v_dueno then raise exception 'SIN_ROL'; end if;
  if v_dueno then return v_neg; end if;
  if p_tipo = 'pdf' and v_perm ?| array['editar_presupuesto','gestionar_leads'] then return v_neg; end if;
  if p_tipo = 'foto_obra' then return v_neg; end if;
  if p_tipo = 'foto_simulada' and v_perm ?| array['gestionar_leads','subir_simulaciones'] then return v_neg; end if;
  raise exception 'SIN_PERMISO';
end $function$;

-- 4) Datos públicos de la empresa, con sus opciones y los materiales que tiene con precio
create or replace function public.empresa_publica_suelos(p_slug text)
returns jsonb language sql stable security definer set search_path = '' as $function$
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
    'correo', n.correo_legal,
    'opciones', jsonb_build_object(
      'simulador', privado.opcion_suelos(n.id, 'simulador'),
      'presupuesto', privado.opcion_suelos(n.id, 'form_presupuesto'),
      'visita', privado.opcion_suelos(n.id, 'form_visita'),
      'asesor', privado.opcion_suelos(n.id, 'asesor')),
    'materiales', coalesce((select to_jsonb(array_remove(array[
        case when coalesce(a.precio_laminada, 0) > 0 then 'laminada' end,
        case when coalesce(a.precio_vinilica_spc, 0) > 0 or coalesce(a.precio_vinilica_lvt, 0) > 0 then 'vinilica' end,
        case when coalesce(a.precio_multicapa, 0) > 0 then 'multicapa' end,
        case when coalesce(a.precio_maciza, 0) > 0 then 'maciza' end,
        case when coalesce(a.precio_wpc, 0) > 0 then 'wpc' end], null))
      from suelos.ajustes_suelos a where a.negocio_id = n.id limit 1),
      '["laminada","vinilica","multicapa","maciza","wpc"]'::jsonb))
  from comun.negocios n
  where n.slug = lower(btrim(coalesce(p_slug, ''))) and n.tipo = 'suelos' and n.activo
  limit 1;
$function$;

-- 5) Opciones de mi empresa (panel)
create or replace function public.opciones_suelos()
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  y suelos.yo_suelos := privado.yo_suelos();
begin
  return jsonb_build_object(
    'simulador', privado.opcion_suelos(y.negocio_id, 'simulador'),
    'presupuesto', privado.opcion_suelos(y.negocio_id, 'form_presupuesto'),
    'visita', privado.opcion_suelos(y.negocio_id, 'form_visita'),
    'asesor', privado.opcion_suelos(y.negocio_id, 'asesor'),
    'simulacion_ia', privado.opcion_suelos(y.negocio_id, 'simulacion_ia'),
    'slug', (select n.slug from comun.negocios n where n.id = y.negocio_id));
end $$;
revoke all on function public.opciones_suelos() from public, anon;
grant execute on function public.opciones_suelos() to authenticated;

-- 6) Simulación con IA
create table if not exists suelos.simulaciones_ia_suelos (
  id bigint generated always as identity primary key,
  negocio_id integer not null references comun.negocios(id),
  usuario_id integer,
  lead_id bigint,
  material text,
  created_at timestamptz not null default now(),
  ok boolean not null default false
);
create index if not exists simulaciones_ia_suelos_negocio on suelos.simulaciones_ia_suelos (negocio_id, created_at);
alter table suelos.simulaciones_ia_suelos enable row level security;
revoke all on table suelos.simulaciones_ia_suelos from public, anon, authenticated;

-- La llama la Edge Function con la sesión de quien la pide. Devuelve el número y la foto del cliente.
create or replace function public.simulacion_ia_permiso_suelos(p_lead bigint, p_material text)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  y suelos.yo_suelos := privado.yo_suelos();
  v_foto text; v_id bigint;
begin
  if not privado.opcion_suelos(y.negocio_id, 'simulacion_ia') then raise exception 'OPCION_APAGADA'; end if;
  if not privado.puede_suelos(y, array['gestionar_leads', 'subir_simulaciones']) then raise exception 'SIN_PERMISO'; end if;
  if p_material is null or p_material not in ('tarima laminada', 'tarima vinílica LVT', 'tarima vinílica SPC', 'tarima multicapa',
                                              'tarima de madera maciza', 'tarima exterior WPC') then
    raise exception 'DATOS_NO_VALIDOS';
  end if;
  select l.foto_url into v_foto from suelos.leads_suelos l where l.id = p_lead and l.negocio_id = y.negocio_id;
  if not found then raise exception 'LEAD_NO_VALIDO'; end if;
  if v_foto is null then raise exception 'SIN_FOTO'; end if;
  if (select count(*) from suelos.simulaciones_ia_suelos s
       where s.negocio_id = y.negocio_id and s.created_at > now() - interval '1 day') >= 20
     or (select count(*) from suelos.simulaciones_ia_suelos s
       where s.negocio_id = y.negocio_id and s.created_at > now() - interval '31 days') >= 200 then
    raise exception 'DEMASIADAS_SIMULACIONES';
  end if;
  insert into suelos.simulaciones_ia_suelos (negocio_id, usuario_id, lead_id, material)
  values (y.negocio_id, y.usuario_id, p_lead, p_material) returning id into v_id;
  return jsonb_build_object('simulacion', v_id, 'negocio', y.negocio_id, 'foto_url', v_foto);
end $$;
revoke all on function public.simulacion_ia_permiso_suelos(bigint, text) from public, anon;
grant execute on function public.simulacion_ia_permiso_suelos(bigint, text) to authenticated;

-- Solo la Edge Function (service_role): apunta si salió bien y guarda la simulación en el lead.
create or replace function public.simulacion_ia_hecha_suelos(p_simulacion bigint, p_url text, p_token text)
returns void language plpgsql security definer set search_path = '' as $$
declare
  s suelos.simulaciones_ia_suelos;
  v_pref text := 'https://dorunbacwnkwdatfscri.supabase.co/storage/v1/object/public/suelos/simulaciones/';
begin
  select * into s from suelos.simulaciones_ia_suelos where id = p_simulacion;
  if not found then raise exception 'NO_EXISTE'; end if;
  if p_url is null then return; end if;
  if left(p_url, length(v_pref)) <> v_pref or p_url !~ '^[A-Za-z0-9:/._-]+$' or coalesce(p_token, '') !~ '^[a-z0-9]{10}$' then
    raise exception 'DATOS_NO_VALIDOS';
  end if;
  update suelos.simulaciones_ia_suelos set ok = true where id = s.id;
  update suelos.leads_suelos set foto_resultado_url = p_url, resultado_token = p_token
   where id = s.lead_id and negocio_id = s.negocio_id;
end $$;
revoke all on function public.simulacion_ia_hecha_suelos(bigint, text, text) from public, anon, authenticated;
grant execute on function public.simulacion_ia_hecha_suelos(bigint, text, text) to service_role;

-- 7) Plataforma
create or replace function public.plataforma_opciones_empresa_suelos(p_id integer)
returns jsonb language plpgsql stable security definer set search_path = '' as $function$
begin
  perform privado.exigir_plataforma_suelos();
  if not exists (select 1 from comun.negocios where id = p_id and tipo = 'suelos') then raise exception 'NO_EXISTE'; end if;
  return jsonb_build_object(
    'leer_tickets', coalesce((select a.leer_tickets from suelos.ajustes_suelos a where a.negocio_id = p_id limit 1), false),
    'almacen', coalesce((select a.almacen from suelos.ajustes_suelos a where a.negocio_id = p_id limit 1), false),
    'lecturas_mes', (select count(*) from suelos.lecturas_ticket_suelos l
                      where l.negocio_id = p_id and l.ok and l.created_at >= date_trunc('month', now())),
    'tokens_entrada_mes', (select coalesce(sum(l.tokens_entrada), 0) from suelos.lecturas_ticket_suelos l
                            where l.negocio_id = p_id and l.created_at >= date_trunc('month', now())),
    'tokens_salida_mes', (select coalesce(sum(l.tokens_salida), 0) from suelos.lecturas_ticket_suelos l
                           where l.negocio_id = p_id and l.created_at >= date_trunc('month', now())),
    'simulador', privado.opcion_suelos(p_id, 'simulador'),
    'form_presupuesto', privado.opcion_suelos(p_id, 'form_presupuesto'),
    'form_visita', privado.opcion_suelos(p_id, 'form_visita'),
    'asesor', privado.opcion_suelos(p_id, 'asesor'),
    'simulacion_ia', privado.opcion_suelos(p_id, 'simulacion_ia'),
    'simulaciones_mes', (select count(*) from suelos.simulaciones_ia_suelos s
                          where s.negocio_id = p_id and s.ok and s.created_at >= date_trunc('month', now())));
end $function$;
revoke all on function public.plataforma_opciones_empresa_suelos(int) from public, anon;
grant execute on function public.plataforma_opciones_empresa_suelos(int) to authenticated;

create or replace function public.plataforma_opcion_suelos(p_id integer, p_opcion text, p_activo boolean)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_n integer;
begin
  perform privado.exigir_plataforma_suelos();
  if p_activo is null or p_opcion is null
     or p_opcion not in ('simulador', 'form_presupuesto', 'form_visita', 'asesor', 'simulacion_ia', 'leer_tickets') then
    raise exception 'FALTAN_DATOS';
  end if;
  execute format('update suelos.ajustes_suelos set %I = $1 where negocio_id = $2', p_opcion) using p_activo, p_id;
  get diagnostics v_n = row_count;
  if v_n = 0 then raise exception 'NO_EXISTE'; end if;
  return public.plataforma_opciones_empresa_suelos(p_id);
end $$;
revoke all on function public.plataforma_opcion_suelos(int, text, boolean) from public, anon;
grant execute on function public.plataforma_opcion_suelos(int, text, boolean) to authenticated;

commit;
