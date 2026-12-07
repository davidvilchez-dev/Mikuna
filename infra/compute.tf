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
    "DB_URL=jdbc:postgresql://${aws_db_instance.main[0].address}:5432/mikuna_db",
    "DB_USERNAME=${aws_db_instance.main[0].username}",
    "DB_PASSWORD=${random_password.database.result}",
    "SPRING_PROFILES_ACTIVE=redis",
    "REDIS_HOST=${aws_elasticache_replication_group.main[0].primary_endpoint_address}",
    "REDIS_PORT=6379",
    "SPRING_DATA_REDIS_SSL_ENABLED=true",
    "MIKUNA_JWT_SECRET=${random_password.jwt.result}",
  ])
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

resource "aws_instance" "backend" {
  count = var.paused ? 0 : (var.enable_scaling ? 2 : 1)

  ami                         = data.aws_ssm_parameter.al2023.value
  instance_type               = "t3.micro"
  subnet_id                   = sort(data.aws_subnets.default.ids)[count.index]
  vpc_security_group_ids      = [aws_security_group.backend.id]
  iam_instance_profile        = aws_iam_instance_profile.backend.name
  associate_public_ip_address = true

  # En Windows el archivo puede tener finales CRLF, que romperían el script en Linux.
  user_data = replace(templatefile("${path.module}/user_data.sh.tftpl", {
    region          = var.region
    artifact_bucket = aws_s3_bucket.artifacts.bucket
  }), "\r\n", "\n")

  metadata_options {
    http_tokens = "required"
  }

  root_block_device {
    volume_size = 10
    volume_type = "gp3"
    encrypted   = true
  }

  tags = { Name = "mikuna-backend-${count.index + 1}" }

  # Una imagen nueva de Amazon Linux no debe reemplazar el servidor en marcha.
  lifecycle {
    ignore_changes = [ami, user_data]
  }

  depends_on = [aws_ssm_parameter.infra_env, aws_iam_role_policy.backend]
}

# IP fija para la primera instancia: su nombre es el origen de CloudFront cuando no hay balanceador.
resource "aws_eip" "backend" {
  count = var.paused ? 0 : 1

  domain   = "vpc"
  instance = aws_instance.backend[0].id
}
