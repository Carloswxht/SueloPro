-- SueloPro v1.25 · Artículos del almacén con los consumibles de verdad (Carlos, 7 dic).
-- 1) Los artículos que se crean al encender el almacén por primera vez:
--    Cola de madera (botes), Adhesivo de rodapié (cartuchos), Sellador acrílico (cartuchos),
--    Masilla al agua (botes), Autonivelante (sacos), Imprimación (l), Manta aislante (m²),
--    Plástico antihumedad (m²), Rodapié (ml), Perfiles / platinas (uds).
-- 2) Suelos El Roble [Prueba] (negocio 21, la única con el almacén encendido): se renombran
--    «Pegante» (cubos) → «Adhesivo de rodapié» (cartuchos; su salida de 2 a 3 € a la obra 19
--    sigue igual) y «Silicona / masilla» → «Sellador acrílico» (cartuchos), y se añaden
--    «Cola de madera» y «Masilla al agua». No se borra nada. Se puede aplicar dos veces.
begin;

create or replace function public.activar_almacen_suelos(p_activo boolean)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare y suelos.yo_suelos := privado.yo_suelos();
begin
  if p_activo is null then raise exception 'DATOS_NO_VALIDOS'; end if;
  if not privado.puede_suelos(y, array['editar_ajustes']) then raise exception 'SIN_PERMISO'; end if;
  update suelos.ajustes_suelos set almacen = p_activo where negocio_id = y.negocio_id;
  if not found then raise exception 'DATOS_NO_VALIDOS'; end if;
  if p_activo and not exists (select 1 from suelos.articulos_suelos where negocio_id = y.negocio_id) then
    insert into suelos.articulos_suelos (negocio_id, nombre, unidad, categoria_gasto, orden)
    select y.negocio_id, x.nombre, x.unidad, x.categoria, x.orden
      from (values ('Cola de madera', 'botes', 'Pegante', 1),
                   ('Adhesivo de rodapié', 'cartuchos', 'Pegante', 2),
                   ('Sellador acrílico', 'cartuchos', 'Masilla', 3),
                   ('Masilla al agua', 'botes', 'Masilla', 4),
                   ('Autonivelante', 'sacos', 'Material', 5),
                   ('Imprimación', 'l', 'Material', 6),
                   ('Manta aislante', 'm²', 'Material', 7),
                   ('Plástico antihumedad', 'm²', 'Material', 8),
                   ('Rodapié', 'ml', 'Material', 9),
                   ('Perfiles / platinas', 'uds', 'Platinas', 10)) as x(nombre, unidad, categoria, orden);
  end if;
  return public.almacen_suelos();
end $$;
revoke all on function public.activar_almacen_suelos(boolean) from public, anon;
grant execute on function public.activar_almacen_suelos(boolean) to authenticated;

-- El Roble [Prueba] (negocio 21)
update suelos.articulos_suelos set nombre = 'Adhesivo de rodapié', unidad = 'cartuchos', orden = 2
 where negocio_id = 21 and nombre = 'Pegante' and unidad = 'cubos';
update suelos.articulos_suelos set nombre = 'Sellador acrílico', unidad = 'cartuchos', orden = 3
 where negocio_id = 21 and nombre = 'Silicona / masilla';
update suelos.articulos_suelos set orden = orden + 3
 where negocio_id = 21 and nombre in ('Autonivelante', 'Imprimación', 'Manta aislante', 'Plástico antihumedad', 'Rodapié', 'Perfiles / platinas')
   and not exists (select 1 from suelos.articulos_suelos c where c.negocio_id = 21 and c.nombre = 'Cola de madera');
insert into suelos.articulos_suelos (negocio_id, nombre, unidad, categoria_gasto, orden)
select 21, x.nombre, x.unidad, x.categoria, x.orden
  from (values ('Cola de madera', 'botes', 'Pegante', 1), ('Masilla al agua', 'botes', 'Masilla', 4)) as x(nombre, unidad, categoria, orden)
 where exists (select 1 from suelos.ajustes_suelos where negocio_id = 21 and almacen)
   and not exists (select 1 from suelos.articulos_suelos a where a.negocio_id = 21 and a.nombre = x.nombre);

commit;
