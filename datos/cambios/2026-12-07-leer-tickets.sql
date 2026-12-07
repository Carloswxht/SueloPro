-- SueloPro v1.27 · «✨ Leer ticket»: la IA lee la foto del ticket de una compra (Carlos, 7 dic).
-- Opción de cada empresa, APAGADA por defecto. La enciende solo la plataforma (Carlos), porque
-- cada lectura se paga con la llave de IA de autonomIA Lab (~1-2 céntimos por ticket).
-- 1) Columna ajustes_suelos.leer_tickets (false).
-- 2) Tabla cerrada lecturas_ticket_suelos: cada lectura (quién, cuándo, tokens), para saber el gasto
--    de cada empresa y poner tope: 30 al día y 300 al mes por empresa.
-- 3) public.leer_ticket_permiso_suelos(): la llama la Edge Function «leer-ticket-suelos» con la sesión
--    de quien lee. Comprueba sesión, que la empresa tenga la opción y el almacén encendidos y el
--    permiso comprar_material (el dueño siempre), y el tope; apunta la lectura y devuelve su número.
-- 4) public.ticket_leido_suelos(id, tokens): solo service_role (la Edge Function) apunta los tokens.
-- 5) almacen_suelos() devuelve además 'leer_tickets' (misma firma).
-- 6) Plataforma: plataforma_opciones_empresa_suelos(id) y plataforma_leer_tickets_suelos(id, activo).
-- Sin borrar nada. Se puede aplicar dos veces.
begin;

alter table suelos.ajustes_suelos add column if not exists leer_tickets boolean not null default false;

create table if not exists suelos.lecturas_ticket_suelos (
  id bigint generated always as identity primary key,
  negocio_id integer not null references comun.negocios(id),
  usuario_id integer,
  created_at timestamptz not null default now(),
  tokens_entrada integer,
  tokens_salida integer,
  ok boolean not null default false
);
create index if not exists lecturas_ticket_suelos_negocio on suelos.lecturas_ticket_suelos (negocio_id, created_at);
alter table suelos.lecturas_ticket_suelos enable row level security;
revoke all on table suelos.lecturas_ticket_suelos from public, anon, authenticated;

create or replace function public.leer_ticket_permiso_suelos()
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  y suelos.yo_suelos := privado.yo_suelos();
  v_id bigint;
begin
  if not exists (select 1 from suelos.ajustes_suelos a
                  where a.negocio_id = y.negocio_id and a.leer_tickets and a.almacen) then
    raise exception 'OPCION_APAGADA';
  end if;
  if not privado.puede_comprar_suelos(y) then raise exception 'SIN_PERMISO'; end if;
  if (select count(*) from suelos.lecturas_ticket_suelos l
       where l.negocio_id = y.negocio_id and l.created_at > now() - interval '1 day') >= 30
     or (select count(*) from suelos.lecturas_ticket_suelos l
       where l.negocio_id = y.negocio_id and l.created_at > now() - interval '31 days') >= 300 then
    raise exception 'DEMASIADAS_LECTURAS';
  end if;
  insert into suelos.lecturas_ticket_suelos (negocio_id, usuario_id)
  values (y.negocio_id, y.usuario_id) returning id into v_id;
  return jsonb_build_object('lectura', v_id);
end $$;
revoke all on function public.leer_ticket_permiso_suelos() from public, anon;
grant execute on function public.leer_ticket_permiso_suelos() to authenticated;

create or replace function public.ticket_leido_suelos(p_lectura bigint, p_entrada integer, p_salida integer, p_ok boolean)
returns void language sql security definer set search_path = '' as $$
  update suelos.lecturas_ticket_suelos
     set tokens_entrada = greatest(coalesce(p_entrada, 0), 0), tokens_salida = greatest(coalesce(p_salida, 0), 0),
         ok = coalesce(p_ok, false)
   where id = p_lectura;
$$;
revoke all on function public.ticket_leido_suelos(bigint, integer, integer, boolean) from public, anon, authenticated;
grant execute on function public.ticket_leido_suelos(bigint, integer, integer, boolean) to service_role;

create or replace function public.almacen_suelos()
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  y suelos.yo_suelos := privado.yo_suelos();
  v_precios boolean := privado.ve_precios_almacen_suelos(y);
  v_activo boolean := privado.almacen_activo_suelos(y.negocio_id);
begin
  return jsonb_build_object(
    'activo', v_activo,
    'puede_comprar', privado.puede_comprar_suelos(y),
    've_precios', v_precios,
    'leer_tickets', coalesce((select a.leer_tickets from suelos.ajustes_suelos a where a.negocio_id = y.negocio_id limit 1), false),
    'articulos', case when v_activo then coalesce((
       select jsonb_agg(privado.articulo_json_suelos(a, v_precios) order by a.orden, lower(a.nombre))
         from suelos.articulos_suelos a where a.negocio_id = y.negocio_id and a.activo), '[]'::jsonb)
      else '[]'::jsonb end);
end $$;
revoke all on function public.almacen_suelos() from public, anon;
grant execute on function public.almacen_suelos() to authenticated;

create or replace function public.plataforma_opciones_empresa_suelos(p_id int)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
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
                           where l.negocio_id = p_id and l.created_at >= date_trunc('month', now())));
end $$;
revoke all on function public.plataforma_opciones_empresa_suelos(int) from public, anon;
grant execute on function public.plataforma_opciones_empresa_suelos(int) to authenticated;

create or replace function public.plataforma_leer_tickets_suelos(p_id int, p_activo boolean)
returns jsonb language plpgsql security definer set search_path = '' as $$
begin
  perform privado.exigir_plataforma_suelos();
  if p_activo is null then raise exception 'FALTAN_DATOS'; end if;
  update suelos.ajustes_suelos set leer_tickets = p_activo where negocio_id = p_id;
  if not found then raise exception 'NO_EXISTE'; end if;
  return public.plataforma_opciones_empresa_suelos(p_id);
end $$;
revoke all on function public.plataforma_leer_tickets_suelos(int, boolean) from public, anon;
grant execute on function public.plataforma_leer_tickets_suelos(int, boolean) to authenticated;

commit;
