resource "random_password" "database" {
  length  = 32
  special = false
}

resource "aws_db_instance" "main" {
  count = var.paused ? 0 : 1

  snapshot_identifier = var.db_snapshot != "" ? var.db_snapshot : null
  identifier          = "mikuna-db"
  engine              = "postgres"
  engine_version      = "17"
  instance_class      = var.db_instance_class
  allocated_storage   = 20
  # Escalado del almacenamiento: RDS agranda el disco solo (sin cortar el servicio) cuando se llena, hasta 100 GB.
  max_allocated_storage  = 100
  storage_type           = "gp3"
  storage_encrypted      = true
  db_name                = var.db_snapshot != "" ? null : "mikuna_db"
  username               = "mikuna"
  password               = random_password.database.result
  vpc_security_group_ids = [aws_security_group.database.id]
  publicly_accessible    = false
  multi_az               = false
  # La réplica de lectura exige copias de seguridad activas.
  backup_retention_period = 1
  # Entorno temporal: al destruir no se guarda copia.
  skip_final_snapshot = true
  deletion_protection = false
  apply_immediately   = true

  # Solo cuentan al crear: cambiarlos después no debe reemplazar la base.
  lifecycle {
    ignore_changes = [snapshot_identifier, db_name]
  }
}

resource "aws_db_instance" "replica" {
  count = var.enable_read_replica && !var.paused ? 1 : 0

  identifier             = "mikuna-db-replica"
  replicate_source_db    = aws_db_instance.main[0].identifier
  instance_class         = var.db_instance_class
  vpc_security_group_ids = [aws_security_group.database.id]
  publicly_accessible    = false
  skip_final_snapshot    = true
  apply_immediately      = true
}

resource "aws_elasticache_subnet_group" "main" {
  name       = "mikuna-redis"
  subnet_ids = data.aws_subnets.default.ids
}

resource "aws_elasticache_replication_group" "main" {
  count = var.paused ? 0 : 1

  replication_group_id       = "mikuna-redis"
  description                = "Cache y contadores de Mikuna"
  engine                     = "valkey"
  engine_version             = "8.0"
  node_type                  = "cache.t4g.micro"
  num_cache_clusters         = 1
  automatic_failover_enabled = false
  subnet_group_name          = aws_elasticache_subnet_group.main.name
  security_group_ids         = [aws_security_group.redis.id]
  transit_encryption_enabled = true
  at_rest_encryption_enabled = true
  apply_immediately          = true
}
