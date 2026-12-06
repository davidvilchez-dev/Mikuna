-- Cómo recibe entregas el repartidor: AUTO (se le asignan solas) o MANUAL (elige de la lista de disponibles).
alter table repartidores_disponibilidad add column assignment_mode varchar(10) not null default 'AUTO';
