-- SueloPro v1.40 · 8 dic 2026 (Carlos): el instalador no ve los datos personales del cliente.
-- «Por seguridad del cliente»: siempre así, no es una opción. Quien no puede ver clientes
-- (sin gestionar_leads, enviar_mensajes, editar_presupuesto ni ver_clientes; el dueño siempre puede)
-- recibe las obras sin el teléfono del cliente (telefono_cliente y presupuesto_datos.telefonoCliente)
-- ni el PDF del presupuesto (pdf_url, que lleva el teléfono y los precios), las citas sin teléfono y el
-- historial de PDF sin el enlace. El nombre y la dirección se quedan (los necesita para ir a la obra).
-- Escribir esos campos ya pedía editar_presupuesto (no cambia).
-- listar_suelos y actualizar_suelos se rehacen con la misma firma y el mismo cuerpo, y solo añaden
-- el paso de limpieza antes de devolver. Sin DELETE ni DROP. Se puede aplicar dos veces.

begin;

create or replace function privado.ve_datos_cliente_suelos(y suelos.yo_suelos)
returns boolean language sql stable set search_path = '' as $$
  select privado.puede_suelos(y, array['gestionar_leads','enviar_mensajes','editar_presupuesto','ver_clientes']);
$$;

create or replace function privado.sin_datos_cliente_suelos(p_tabla text, j jsonb)
returns jsonb language sql immutable set search_path = '' as $$
  select case p_tabla
    when 'proyectos' then (j - 'telefono_cliente' - 'pdf_url')
      || case when jsonb_typeof(j -> 'presupuesto_datos') = 'object'
              then jsonb_build_object('presupuesto_datos', (j -> 'presupuesto_datos') - 'telefonoCliente' - 'emailCliente')
              else '{}'::jsonb end
    when 'citas' then j - 'telefono'
    when 'pdf_historial' then j - 'pdf_url'
    else j end;
$$;

revoke all on function privado.ve_datos_cliente_suelos(suelos.yo_suelos) from public, anon, authenticated;
revoke all on function privado.sin_datos_cliente_suelos(text, jsonb) from public, anon, authenticated;

CREATE OR REPLACE FUNCTION public.listar_suelos(p_tabla text, p_filtro jsonb DEFAULT '{}'::jsonb, p_orden text DEFAULT NULL::text, p_limite integer DEFAULT NULL::integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  y suelos.yo_suelos := privado.yo_suelos();
  v_real text := privado.tabla_suelos(p_tabla);
  v_cols text[] := privado.columnas_suelos(v_real);
  v_filtro jsonb := coalesce(p_filtro, '{}'::jsonb);
  v_todos boolean := privado.puede_suelos(y, array['ver_todos_proyectos']);
  v_extra text := privado.solo_mis_obras_suelos(p_tabla);
  v_x text := 'to_jsonb(t) - ''negocio_id''';
  v_res jsonb;
begin
  if jsonb_typeof(v_filtro) <> 'object' then raise exception 'FILTRO_NO_VALIDO'; end if;
  if not privado.puede_suelos(y, privado.regla_suelos(p_tabla, 'leer')) then return '[]'::jsonb; end if;
  if p_tabla = 'ajustes' then
    v_filtro := '{}'::jsonb;
    v_x := '(to_jsonb(t) - ''negocio_id'' - ''negocio_nombre'' - ''negocio_nif'' - ''negocio_telefono'' - ''negocio_web'')'
        || ' || ''{"id":1}''::jsonb || privado.datos_negocio_suelos(t.negocio_id)';
  end if;
  execute format(
    'select coalesce(jsonb_agg(s.x order by s.n), ''[]''::jsonb) from (
       select %s as x, row_number() over (%s) as n
         from suelos.%I t
        where t.negocio_id = $1 and privado.coincide_suelos(to_jsonb(t), $2) %s) s
      where $3 is null or s.n <= $3',
    v_x, privado.orden_suelos(p_orden, v_cols), v_real, v_extra)
    into v_res using y.negocio_id, v_filtro, p_limite, v_todos, y.auth_id;
  -- v1.40: sin datos personales del cliente para quien no puede ver clientes
  if p_tabla in ('proyectos','citas','pdf_historial') and not privado.ve_datos_cliente_suelos(y) then
    v_res := (select coalesce(jsonb_agg(privado.sin_datos_cliente_suelos(p_tabla, e.x) order by e.n), '[]'::jsonb)
                from jsonb_array_elements(v_res) with ordinality e(x, n));
  end if;
  return v_res;
end $function$;

CREATE OR REPLACE FUNCTION public.actualizar_suelos(p_tabla text, p_filtro jsonb, p_cambios jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  y suelos.yo_suelos := privado.yo_suelos();
  v_real text := privado.tabla_suelos(p_tabla);
  v_cols text[] := privado.columnas_suelos(v_real);
  v_filtro jsonb := coalesce(p_filtro, '{}'::jsonb);
  v_claves text[];
  v_lista text; v_sel text;
  v_extra text := privado.solo_mis_obras_suelos(p_tabla);
  v_todos boolean := privado.puede_suelos(y, array['ver_todos_proyectos']);
  v_x text := 'to_jsonb(t) - ''negocio_id''';
  v_res jsonb;
begin
  if p_cambios is null or jsonb_typeof(p_cambios) <> 'object' then raise exception 'DATOS_NO_VALIDOS'; end if;
  if jsonb_typeof(v_filtro) <> 'object' then raise exception 'FILTRO_NO_VALIDO'; end if;
  if p_tabla = 'ajustes' then
    if p_cambios ?| array['negocio_nombre','negocio_nif','negocio_telefono','negocio_web'] then
      raise exception 'CAMPO_NO_VALIDO';
    end if;
    v_filtro := '{}'::jsonb;
    v_x := '(to_jsonb(t) - ''negocio_id'' - ''negocio_nombre'' - ''negocio_nif'' - ''negocio_telefono'' - ''negocio_web'')'
        || ' || ''{"id":1}''::jsonb || privado.datos_negocio_suelos(t.negocio_id)';
  elsif v_filtro = '{}'::jsonb then
    raise exception 'FILTRO_NO_VALIDO';
  end if;
  if not privado.puede_suelos(y, privado.regla_suelos(p_tabla, 'actualizar')) then raise exception 'SIN_PERMISO'; end if;
  select array_agg(k) into v_claves from jsonb_object_keys(p_cambios) k;
  if v_claves is null then return '[]'::jsonb; end if;
  if exists (select 1 from unnest(v_claves) k where not (k = any(v_cols)) or k in ('id', 'negocio_id', 'created_at')) then
    raise exception 'CAMPO_NO_VALIDO';
  end if;
  if p_tabla = 'roles' and exists (select 1 from unnest(v_claves) k where k = 'es_sistema') then
    raise exception 'CAMPO_NO_VALIDO';
  end if;
  if p_tabla = 'proyectos' then
    if (v_claves && array['nombre','cliente','ingreso','tipo_suelo','metros_cuadrados','pdf_url','presupuesto_datos','telefono_cliente','direccion'])
       and not privado.puede_suelos(y, array['editar_presupuesto']) then raise exception 'SIN_PERMISO'; end if;
    if (v_claves && array['instalador_id','instaladores_ids'])
       and not privado.puede_suelos(y, array['asignar_instalador']) then raise exception 'SIN_PERMISO'; end if;
    if (v_claves && array['estado','finalizado_en'])
       and not privado.puede_suelos(y, array['cambiar_estado_proyecto','enviar_mensajes','editar_presupuesto']) then
      raise exception 'SIN_PERMISO';
    end if;
    if (v_claves && array['fecha_inicio','fecha_fin','proximo_paso','proximo_paso_fecha'])
       and not privado.puede_suelos(y, array['cambiar_estado_proyecto','editar_presupuesto','planificar_obras']) then
      raise exception 'SIN_PERMISO';
    end if;
  end if;
  select string_agg(format('%I', k), ', '), string_agg(format('r.%I', k), ', ') into v_lista, v_sel from unnest(v_claves) k;
  execute format(
    'with u as (
       update suelos.%I t set (%s) = (select %s from jsonb_populate_record(null::suelos.%I, $3) r)
        where t.negocio_id = $1 and privado.coincide_suelos(to_jsonb(t), $2) %s
       returning %s as x)
     select coalesce(jsonb_agg(u.x), ''[]''::jsonb) from u',
    v_real, v_lista, v_sel, v_real, v_extra, v_x)
    into v_res using y.negocio_id, v_filtro, p_cambios, v_todos, y.auth_id;
  -- v1.40: sin datos personales del cliente para quien no puede ver clientes
  if p_tabla in ('proyectos','citas','pdf_historial') and not privado.ve_datos_cliente_suelos(y) then
    v_res := (select coalesce(jsonb_agg(privado.sin_datos_cliente_suelos(p_tabla, e.x) order by e.n), '[]'::jsonb)
                from jsonb_array_elements(v_res) with ordinality e(x, n));
  end if;
  return v_res;
end $function$;

commit;
