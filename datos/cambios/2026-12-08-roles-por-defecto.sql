-- SueloPro v1.42 · 8 dic 2026 · Roles por defecto (Carlos)
-- Cada empresa de suelos trae ocho roles hechos: Dueño, Jefe de obra, Comercial, Administración,
-- Almacenista, Transportista, Instalador y Ayudante. El dueño los cambia, borra o crea otros en Equipo
-- (no son de sistema). El Comercial no ve el margen (sin ver_margen_interno).
-- · Empresas nuevas: al crear sus ajustes (alta desde la plataforma) un disparador les pone los roles.
-- · Empresas que ya existen: se les añaden los que no tengan; si ya hay un rol con ese nombre
--   (p. ej. «Instalador» de La Giralda o de El Roble) se deja como está.
-- Además corrige el correo de la cuenta de prueba «Instalador 1» (ver abajo).
-- Sin DELETE ni DROP. Se puede aplicar dos veces.

begin;

create or replace function privado.roles_por_defecto_suelos(p_negocio int)
returns int
language plpgsql
security definer
set search_path to ''
as $function$
declare
  v_puestos int := 0;
  r record;
begin
  for r in
    select * from (values
      (1, 'Dueño', '["editar_presupuesto","ver_margen_interno","ver_todos_proyectos","cambiar_estado_proyecto","planificar_obras","asignar_instalador","borrar_foto","gestionar_agenda","gestionar_leads","enviar_mensajes","ver_clientes","subir_simulaciones","registrar_dinero","ver_finanzas","borrar_gasto","comprar_material","editar_ajustes","gestionar_usuarios"]'::jsonb),
      (2, 'Jefe de obra', '["ver_todos_proyectos","cambiar_estado_proyecto","planificar_obras","asignar_instalador","borrar_foto","gestionar_agenda","ver_clientes","enviar_mensajes","comprar_material"]'::jsonb),
      (3, 'Comercial', '["gestionar_leads","enviar_mensajes","ver_clientes","subir_simulaciones","editar_presupuesto","gestionar_agenda","ver_todos_proyectos"]'::jsonb),
      (4, 'Administración', '["registrar_dinero","ver_finanzas","borrar_gasto","ver_todos_proyectos","ver_clientes","enviar_mensajes","gestionar_agenda","comprar_material"]'::jsonb),
      (5, 'Almacenista', '["comprar_material","ver_todos_proyectos"]'::jsonb),
      (6, 'Transportista', '["ver_todos_proyectos","planificar_obras"]'::jsonb),
      (7, 'Instalador', '["planificar_obras","borrar_foto"]'::jsonb),
      (8, 'Ayudante', '[]'::jsonb)
    ) as t(orden, nombre, permisos)
    order by orden
  loop
    if not exists (
      select 1 from suelos.roles_suelos
      where negocio_id = p_negocio
        and lower(btrim(translate(nombre, 'ÁÉÍÓÚáéíóúÑñ', 'AEIOUaeiouNn')))
          = lower(translate(r.nombre, 'ÁÉÍÓÚáéíóúÑñ', 'AEIOUaeiouNn'))
    ) then
      insert into suelos.roles_suelos (negocio_id, nombre, permisos, es_sistema)
      values (p_negocio, r.nombre, r.permisos, false);
      v_puestos := v_puestos + 1;
    end if;
  end loop;
  return v_puestos;
end $function$;

revoke all on function privado.roles_por_defecto_suelos(int) from public, anon, authenticated;

create or replace function privado.ajustes_roles_por_defecto_suelos()
returns trigger
language plpgsql
security definer
set search_path to ''
as $function$
begin
  perform privado.roles_por_defecto_suelos(new.negocio_id);
  return new;
end $function$;

revoke all on function privado.ajustes_roles_por_defecto_suelos() from public, anon, authenticated;

create or replace trigger ajustes_roles_por_defecto
  after insert on suelos.ajustes_suelos
  for each row execute function privado.ajustes_roles_por_defecto_suelos();

-- Arreglo: la cuenta de prueba «Instalador 1» de El Roble se creó con «mailto:» delante del correo
-- (el panel v1.42 ya lo quita). Los disparadores de comun.usuarios lo copian a la cuenta de Supabase.
update comun.usuarios
set email = 'carloswxht+instalador1@gmail.com'
where email = 'mailto:carloswxht+instalador1@gmail.com' and negocio_id = 21;

-- Empresas que ya existen
select a.negocio_id, privado.roles_por_defecto_suelos(a.negocio_id) as roles_nuevos
from suelos.ajustes_suelos a;

commit;
