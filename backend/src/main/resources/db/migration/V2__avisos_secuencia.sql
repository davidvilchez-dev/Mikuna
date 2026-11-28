-- Orden de inserción de los avisos: desempata los que comparten created_at para que la bandeja siga el orden
-- en que ocurrieron los cambios del pedido.
alter table avisos add column seq bigint generated always as identity;

drop index ix_avisos_destinatario_fecha;
create index ix_avisos_destinatario_fecha
   on avisos (recipient_id, created_at desc, seq desc);
