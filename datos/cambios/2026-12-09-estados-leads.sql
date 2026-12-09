-- SueloPro v1.63 · 9 dic 2026 · estados de los leads automáticos (Carlos: «hazlo ya»)
-- Solo dos columnas nuevas en suelos.leads_suelos. crear_suelos, actualizar_suelos y listar_suelos las usan solas
-- (leen las columnas de la tabla). No se borra nada. Se puede aplicar dos veces.
--   motivo_perdido      por qué se perdió («No le interesa: …» o «Sin respuesta en 30 días»)
--   estado_cambiado_at  cuándo se cambió el estado a mano o solo (Ganado, Perdido, Reabierto):
--                       al reabrir, los 30 días sin respuesta vuelven a contar desde ahí.
alter table suelos.leads_suelos add column if not exists motivo_perdido text;
alter table suelos.leads_suelos add column if not exists estado_cambiado_at timestamptz;

do $$
begin
  if not exists (select 1 from pg_constraint where conname = 'leads_suelos_motivo_perdido_largo') then
    alter table suelos.leads_suelos add constraint leads_suelos_motivo_perdido_largo
      check (motivo_perdido is null or char_length(motivo_perdido) <= 300);
  end if;
end $$;
