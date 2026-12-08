-- SueloPro v1.47 · 8 dic 2026 · «❓ Preguntar al cliente» (Carlos)
-- El instalador anota en la obra una duda para el cliente (pendiente de categoría «Pregunta»);
-- quien puede hablar con el cliente (dueño, o gestionar_leads, enviar_mensajes, editar_presupuesto
-- o ver_clientes) le llama y apunta la respuesta; al instalador le sale «✅ El cliente dice: …».
-- · Tres columnas nuevas en pendientes_suelos: respuesta, respuesta_at y respuesta_autor
--   (crear_suelos, actualizar_suelos y listar_suelos las usan solas).
-- · Disparador: solo quien ve los datos del cliente puede escribir la respuesta; la fecha y el nombre
--   de quien responde los pone la base (no se pueden falsear).
-- Sin DELETE ni DROP. Se puede aplicar dos veces.

begin;

alter table suelos.pendientes_suelos add column if not exists respuesta text
  check (respuesta is null or char_length(respuesta) <= 2000);
alter table suelos.pendientes_suelos add column if not exists respuesta_at timestamptz;
alter table suelos.pendientes_suelos add column if not exists respuesta_autor text;

create or replace function privado.pendiente_respuesta_suelos()
returns trigger
language plpgsql
security definer
set search_path to ''
as $function$
declare
  y suelos.yo_suelos;
begin
  if tg_op = 'INSERT' then
    -- Al anotar una pregunta no se trae respuesta.
    new.respuesta := null; new.respuesta_at := null; new.respuesta_autor := null;
    return new;
  end if;
  if new.respuesta is distinct from old.respuesta then
    y := privado.yo_suelos();
    if not privado.ve_datos_cliente_suelos(y) then raise exception 'SIN_PERMISO'; end if;
    new.respuesta := nullif(btrim(new.respuesta), '');
    new.respuesta_at := case when new.respuesta is null then null else now() end;
    new.respuesta_autor := case when new.respuesta is null then null
      else (select u.name from comun.usuarios u where u.id = y.usuario_id) end;
  else
    new.respuesta_at := old.respuesta_at;
    new.respuesta_autor := old.respuesta_autor;
  end if;
  return new;
end $function$;

revoke all on function privado.pendiente_respuesta_suelos() from public, anon, authenticated;

create or replace trigger pendiente_respuesta
  before insert or update on suelos.pendientes_suelos
  for each row execute function privado.pendiente_respuesta_suelos();

commit;
