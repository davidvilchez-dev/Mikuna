-- Código de 4 dígitos que el cliente dicta al repartidor para cerrar la entrega. Los pedidos existentes
-- reciben uno al azar; los nuevos lo traen desde la aplicación.
alter table pedidos add column delivery_pin varchar(4) not null
   default lpad(floor(random() * 10000)::int::text, 4, '0');
alter table pedidos add column pin_failed_attempts integer not null default 0;
alter table pedidos add column pin_locked_until timestamp(6) with time zone;
