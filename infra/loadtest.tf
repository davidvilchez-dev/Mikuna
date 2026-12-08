# Pruebas de carga en AWS (load-tests/README.md, sección «En AWS»). Dos interruptores, en este orden:
#
#   load_runner = true  Máquina temporal que corre k6 dentro de AWS (la red de casa no limita la prueba). También
#                       crea y siembra la base mikuna_load_db en el mismo RDS.
#   load_db     = true  El backend pasa a usar mikuna_load_db: los datos reales de mikuna_db no se tocan. Solo
#                       después de crear esa base; los servidores la toman al reiniciarse.
#
# Al terminar, los dos vuelven a false.

resource "aws_security_group" "load_runner" {
  count = var.load_runner && !var.paused ? 1 : 0

  name        = "mikuna-carga"
  description = "Generador de carga k6 de Mikuna"
  vpc_id      = data.aws_vpc.default.id
}

# Sin entrada: se maneja con Session Manager.
resource "aws_vpc_security_group_egress_rule" "load_runner_all" {
  count = var.load_runner && !var.paused ? 1 : 0

  security_group_id = aws_security_group.load_runner[0].id
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "-1"
}

# Para crear y sembrar mikuna_load_db.
resource "aws_vpc_security_group_ingress_rule" "database_from_load_runner" {
  count = var.load_runner && !var.paused ? 1 : 0

  security_group_id            = aws_security_group.database.id
  referenced_security_group_id = aws_security_group.load_runner[0].id
  ip_protocol                  = "tcp"
  from_port                    = 5432
  to_port                      = 5432
}

resource "aws_iam_role" "load_runner" {
  count = var.load_runner && !var.paused ? 1 : 0

  name = "mikuna-carga"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "ec2.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy_attachment" "load_runner_session_manager" {
  count = var.load_runner && !var.paused ? 1 : 0

  role       = aws_iam_role.load_runner[0].name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_role_policy" "load_runner" {
  count = var.load_runner && !var.paused ? 1 : 0

  name = "mikuna-carga"
  role = aws_iam_role.load_runner[0].id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      # Informes de k6.
      {
        Effect   = "Allow"
        Action   = ["s3:PutObject", "s3:GetObject"]
        Resource = "${aws_s3_bucket.artifacts.arn}/load-tests/*"
      },
      # Dirección y credenciales de la base, para crear y sembrar mikuna_load_db.
      {
        Effect   = "Allow"
        Action   = "ssm:GetParameter"
        Resource = "arn:aws:ssm:${var.region}:${data.aws_caller_identity.current.account_id}:parameter/mikuna/infra-env"
      },
    ]
  })
}

resource "aws_iam_instance_profile" "load_runner" {
  count = var.load_runner && !var.paused ? 1 : 0

  name = "mikuna-carga"
  role = aws_iam_role.load_runner[0].name
}

resource "aws_instance" "load_runner" {
  count = var.load_runner && !var.paused ? 1 : 0

  ami                         = data.aws_ssm_parameter.al2023.value
  instance_type               = "c7i-flex.large"
  subnet_id                   = sort(data.aws_subnets.default.ids)[0]
  vpc_security_group_ids      = [aws_security_group.load_runner[0].id]
  iam_instance_profile        = aws_iam_instance_profile.load_runner[0].name
  associate_public_ip_address = true

  user_data = <<-SCRIPT
    #!/bin/bash
    set -euxo pipefail
    dnf install -y git postgresql17
    tag="$(curl -fsSL https://api.github.com/repos/grafana/k6/releases/latest | sed -n 's/.*"tag_name": *"\([^"]*\)".*/\1/p')"
    curl -fsSL "https://github.com/grafana/k6/releases/download/$tag/k6-$tag-linux-amd64.tar.gz" | tar xz -C /tmp
    install "/tmp/k6-$tag-linux-amd64/k6" /usr/local/bin/k6
    # Muchas conexiones abiertas a la vez.
    echo '* - nofile 65535' > /etc/security/limits.d/k6.conf
    sysctl -w net.ipv4.ip_local_port_range="1024 65535"
  SCRIPT

  metadata_options {
    http_tokens = "required"
  }

  root_block_device {
    volume_size = 10
    volume_type = "gp3"
    encrypted   = true
  }

  tags = { Name = "mikuna-carga" }

  lifecycle {
    ignore_changes = [ami]
  }

  depends_on = [aws_iam_role_policy.load_runner, aws_iam_role_policy_attachment.load_runner_session_manager]
}
