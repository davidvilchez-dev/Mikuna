resource "random_password" "jwt" {
  length  = 64
  special = false
}

# Configuración que depende de la infraestructura. Las claves de terceros van aparte, en /mikuna/secrets,
# que se crea a mano para que no pasen por Terraform.
resource "aws_ssm_parameter" "infra_env" {
  count = var.paused ? 0 : 1

  name = "/mikuna/infra-env"
  type = "SecureString"
  value = join("\n", [
    "DB_URL=jdbc:postgresql://${aws_db_instance.main[0].address}:5432/${var.load_db ? "mikuna_load_db" : "mikuna_db"}",
    "DB_USERNAME=${aws_db_instance.main[0].username}",
    "DB_PASSWORD=${random_password.database.result}",
    "SPRING_PROFILES_ACTIVE=redis",
    "REDIS_HOST=${aws_elasticache_replication_group.main[0].primary_endpoint_address}",
    "REDIS_PORT=6379",
    "SPRING_DATA_REDIS_SSL_ENABLED=true",
    "MIKUNA_JWT_SECRET=${random_password.jwt.result}",
    "DB_POOL_SIZE=${local.db_pool_size}",
    # Trazas (observability.tf). Sin el agente cargado, estas variables no tienen efecto.
    "MIKUNA_TRACING=${local.tracing}",
    "OTEL_SERVICE_NAME=mikuna-backend",
    "OTEL_TRACES_EXPORTER=otlp",
    "OTEL_EXPORTER_OTLP_PROTOCOL=http/protobuf",
    "OTEL_EXPORTER_OTLP_TRACES_ENDPOINT=http://127.0.0.1:4318/v1/traces",
    "OTEL_METRICS_EXPORTER=none",
    "OTEL_LOGS_EXPORTER=none",
  ])
}

locals {
  # Conexiones que admite cada clase de base (max_connections de RDS menos un margen para administración).
  db_connection_budget = {
    "db.t4g.micro"  = 75
    "db.t4g.small"  = 170
    "db.t4g.medium" = 380
  }
  # Instancias del backend en el peor caso x pool de cada una no debe pasar ese límite. 25 es lo medido en
  # load-tests/reports/RESUMEN.md para una instancia.
  backend_max_instances = var.enable_scaling ? var.scaling_max : 1
  db_pool_size          = min(25, floor(local.db_connection_budget[var.db_instance_class] / local.backend_max_instances))

  # En Windows el archivo puede tener finales CRLF, que romperían el script en Linux.
  backend_user_data = replace(templatefile("${path.module}/user_data.sh.tftpl", {
    region            = var.region
    artifact_bucket   = aws_s3_bucket.artifacts.bucket
    agent_config      = local.cloudwatch_agent_config
    otel_agent_key    = local.otel_agent_key
    otel_agent_sha256 = local.otel_agent_sha256
  }), "\r\n", "\n")

  # Etiqueta con la que GitHub Actions encuentra los servidores, sean fijos o del autoescalado.
  backend_tags = { MikunaBackend = "true" }
}

resource "aws_iam_role" "backend" {
  name = "mikuna-ec2"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "ec2.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

# Métricas de memoria y disco y envío de registros (agente de CloudWatch, observability.tf).
resource "aws_iam_role_policy_attachment" "cloudwatch_agent" {
  role       = aws_iam_role.backend.name
  policy_arn = "arn:aws:iam::aws:policy/CloudWatchAgentServerPolicy"
}

resource "aws_iam_role_policy_attachment" "session_manager" {
  role       = aws_iam_role.backend.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_role_policy" "backend" {
  name = "mikuna-backend"
  role = aws_iam_role.backend.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = "s3:GetObject"
        Resource = "${aws_s3_bucket.artifacts.arn}/backend/*"
      },
      {
        Effect   = "Allow"
        Action   = "ssm:GetParameter"
        Resource = "arn:aws:ssm:${var.region}:${data.aws_caller_identity.current.account_id}:parameter/mikuna/*"
      },
    ]
  })
}

resource "aws_iam_instance_profile" "backend" {
  name = "mikuna-ec2"
  role = aws_iam_role.backend.name
}

data "aws_ssm_parameter" "al2023" {
  name = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64"
}

# Servidor único cuando no hay autoescalado. Con enable_scaling = true lo reemplaza el grupo de scaling.tf.
resource "aws_instance" "backend" {
  count = var.paused || var.enable_scaling ? 0 : 1

  ami                         = data.aws_ssm_parameter.al2023.value
  instance_type               = var.backend_instance_type
  subnet_id                   = sort(data.aws_subnets.default.ids)[count.index]
  vpc_security_group_ids      = [aws_security_group.backend.id]
  iam_instance_profile        = aws_iam_instance_profile.backend.name
  associate_public_ip_address = true

  user_data = local.backend_user_data

  metadata_options {
    http_tokens = "required"
  }

  root_block_device {
    volume_size = 10
    volume_type = "gp3"
    encrypted   = true
  }

  tags = merge(local.backend_tags, { Name = "mikuna-backend-${count.index + 1}" })

  # Una imagen nueva de Amazon Linux no debe reemplazar el servidor en marcha.
  lifecycle {
    ignore_changes = [ami, user_data]
  }

  depends_on = [aws_ssm_parameter.infra_env, aws_iam_role_policy.backend, aws_cloudwatch_log_group.backend]
}

# IP fija del servidor único: su nombre es el origen de CloudFront cuando no hay balanceador.
resource "aws_eip" "backend" {
  count = var.paused || var.enable_scaling ? 0 : 1

  domain   = "vpc"
  instance = aws_instance.backend[0].id
}
