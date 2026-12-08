-- SueloPro v1.30 · «🚚 Enviar a obra» (Carlos, 8 dic).
-- El material previsto de la obra (ajustado a mano si hace falta) se lleva a la obra: lo que es del almacén
-- sale del almacén (una salida por artículo, como «Sacar a una obra») y lo del proveedor solo queda apuntado.
-- Cada envío (un viaje) queda guardado con su fecha, quién lo hizo y sus líneas; puede haber varios viajes.
-- Lo que sobra se devuelve como siempre («↩️ Devolver sobrante»).
-- El cambio de estado («La obra empieza hoy» → «En obra») lo hace el panel con las funciones de siempre.
-- Solo añade una tabla cerrada y dos funciones nuevas: la web anterior sigue igual.
-- Quién puede: cualquiera que vea esa obra (como «Devolver sobrante»). Sin precios.
-- Se aplica con el «aplícalo» de Carlos. Sin DELETE ni DROP. Se puede aplicar dos veces.

begin;

create table if not exists suelos.envios_obra_suelos (
  id bigint generated always as identity primary key,
  negocio_id integer not null references comun.negocios(id),
  proyecto_id bigint not null references suelos.proyectos_suelos(id),
  created_at timestamptz not null default now(),
  fecha date not null default current_date,
  lineas jsonb not null check (jsonb_typeof(lineas) = 'array' and pg_column_size(lineas) < 20000),
  nota text check (nota is null or length(nota) <= 300),
  empieza boolean not null default false,   -- se marcó «La obra empieza hoy»
  autor_id integer,
  autor_nombre text
);
create index if not exists envios_obra_suelos_obra on suelos.envios_obra_suelos (negocio_id, proyecto_id);
alter table suelos.envios_obra_suelos enable row level security;
revoke all on suelos.envios_obra_suelos from public, anon, authenticated;

-- 1) Los envíos de una obra (del primero al último).
--    [{ id, created_at, fecha, autor, nota, empieza, lineas: [{ nombre, cantidad, unidad, articulo_id?, articulo?, proveedor? }] }]
create or replace function public.envios_obra_suelos(p_proyecto bigint)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  y suelos.yo_suelos := privado.yo_suelos();
begin
  perform privado.obra_visible_suelos(y, p_proyecto);
  return coalesce((
    select jsonb_agg(jsonb_build_object('id', e.id, 'created_at', e.created_at, 'fecha', e.fecha, 'autor', e.autor_nombre,
             'nota', e.nota, 'empieza', e.empieza, 'lineas', e.lineas) order by e.created_at, e.id)
      from suelos.envios_obra_suelos e
     where e.negocio_id = y.negocio_id and e.proyecto_id = p_proyecto), '[]'::jsonb);
end $$;
revoke all on function public.envios_obra_suelos(bigint) from public, anon;
grant execute on function public.envios_obra_suelos(bigint) to authenticated;

-- 2) Enviar material a la obra (un viaje). p_lineas = [{ nombre, cantidad, unidad, articulo_id?, proveedor? }] (1 a 40).
--    Con articulo_id: sale del almacén (necesita el almacén encendido; puede quedar en negativo, como al sacar).
--    Sin articulo_id: solo se apunta (material del proveedor o que no está en el almacén).
--    p_fecha: el día del móvil (hoy, ± 2 días). Devuelve { envios } con todos los envíos de la obra.
create or replace function public.enviar_obra_suelos(p_proyecto bigint, p_lineas jsonb, p_empieza boolean default false,
                                                     p_fecha date default null, p_nota text default null)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  y suelos.yo_suelos := privado.yo_suelos();
  v_obra text;
  v_fecha date := coalesce(p_fecha, current_date);
  v_nota text := left(nullif(btrim(p_nota), ''), 300);
  l jsonb;
  v_cant numeric;
  v_art bigint;
  v_nom text;
  v_uni text;
  a suelos.articulos_suelos;
  v_lineas jsonb := '[]'::jsonb;
  v_partes text[] := '{}';
  v_usu integer;
  v_autor text;
begin
  if p_proyecto is null or p_lineas is null or jsonb_typeof(p_lineas) <> 'array'
     or jsonb_array_length(p_lineas) < 1 or jsonb_array_length(p_lineas) > 40 then
    raise exception 'DATOS_NO_VALIDOS';
  end if;
  if v_fecha < current_date - 2 or v_fecha > current_date + 2 then raise exception 'DATOS_NO_VALIDOS'; end if;
  v_obra := privado.obra_visible_suelos(y, p_proyecto);

  for l in select * from jsonb_array_elements(p_lineas) loop
    if jsonb_typeof(l) <> 'object' then raise exception 'DATOS_NO_VALIDOS'; end if;
    begin
      v_cant := (l->>'cantidad')::numeric;
      v_art := (l->>'articulo_id')::bigint;
    exception when others then raise exception 'DATOS_NO_VALIDOS';
    end;
    if v_cant is null or v_cant <= 0 or v_cant > 1000000 then raise exception 'DATOS_NO_VALIDOS'; end if;
    v_nom := left(nullif(btrim(l->>'nombre'), ''), 80);
    v_uni := left(nullif(btrim(l->>'unidad'), ''), 20);
    if v_art is not null then
      if not privado.almacen_activo_suelos(y.negocio_id) then raise exception 'ALMACEN_APAGADO'; end if;
      perform privado.mover_articulo_suelos(y, v_art, 'salida', -v_cant,
        jsonb_build_object('proyecto_id', p_proyecto, 'proyecto', v_obra, 'fecha', v_fecha,
                           'nota', '🚚 Enviado a obra' || coalesce(' · ' || v_nota, '')));
      select * into a from suelos.articulos_suelos where id = v_art and negocio_id = y.negocio_id;
      v_nom := coalesce(v_nom, a.nombre);
      v_uni := coalesce(v_uni, a.unidad);
    end if;
    if v_nom is null then raise exception 'DATOS_NO_VALIDOS'; end if;
    v_lineas := v_lineas || jsonb_build_array(jsonb_strip_nulls(jsonb_build_object(
      'nombre', v_nom, 'cantidad', v_cant, 'unidad', v_uni, 'articulo_id', v_art,
      'articulo', case when v_art is not null then a.nombre end,
      'proveedor', case when v_art is null and l->>'proveedor' = 'true' then true end)));
    v_partes := v_partes || (v_nom || ' · ' || privado.num_texto_suelos(v_cant) || coalesce(' ' || v_uni, ''));
  end loop;

  select u.id, u.name into v_usu, v_autor from comun.usuarios u where u.auth_id = y.auth_id;
  insert into suelos.envios_obra_suelos (negocio_id, proyecto_id, fecha, lineas, nota, empieza, autor_id, autor_nombre)
  values (y.negocio_id, p_proyecto, v_fecha, v_lineas, v_nota, coalesce(p_empieza, false), v_usu, v_autor);

  insert into suelos.proyecto_historial_suelos (negocio_id, proyecto_id, tipo, concepto)
  values (y.negocio_id, p_proyecto, 'material', left('🚚 Enviado a obra: ' || array_to_string(v_partes, ', '), 300));
  return jsonb_build_object('envios', public.envios_obra_suelos(p_proyecto));
end $$;
revoke all on function public.enviar_obra_suelos(bigint, jsonb, boolean, date, text) from public, anon;
grant execute on function public.enviar_obra_suelos(bigint, jsonb, boolean, date, text) to authenticated;

commit;
