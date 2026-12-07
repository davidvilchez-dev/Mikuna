-- RUC del restaurante; nulo solo en los registrados antes de pedirlo. Sin unicidad: las sucursales lo comparten.
alter table restaurantes add column ruc varchar(11);
