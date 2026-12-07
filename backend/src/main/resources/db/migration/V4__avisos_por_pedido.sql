-- La bandeja muestra el último aviso de cada pedido: este índice evita recorrer todos los del destinatario.
create index ix_avisos_destinatario_pedido
   on avisos (recipient_id, order_id, created_at, seq);
