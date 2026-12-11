# Balanceador y grupo de autoescalado del backend (enable_scaling = true).
#
#   CloudFront → /api/* → ALB → grupo de autoescalado (scaling_min..scaling_max instancias) → RDS y Valkey
#
# El grupo añade instancias cuando la CPU promedio pasa de scaling_cpu_target y las quita cuando baja, y reemplaza
# las que el balanceador marca como caídas. Cada instancia nueva arranca con backend/latest.jar, la última versión
# que publicó GitHub Actions. La aplicación no guarda estado propio (JWT, caché y contadores en Valkey, imágenes en
# Cloudinary), así que cualquier instancia atiende cualquier petición.
locals {
  scaling = var.enable_scaling && !var.paused
}

resource "aws_security_group" "balancer" {
  count = local.scaling ? 1 : 0

  name        = "mikuna-balanceador"
  description = "Balanceador de Mikuna"
  vpc_id      = data.aws_vpc.default.id
}

resource "aws_vpc_security_group_ingress_rule" "balancer_from_cloudfront" {
  count = local.scaling ? 1 : 0

  security_group_id = aws_security_group.balancer[0].id
  prefix_list_id    = data.aws_ec2_managed_prefix_list.cloudfront.id
  ip_protocol       = "tcp"
  from_port         = 80
  to_port           = 80
}

resource "aws_vpc_security_group_egress_rule" "balancer_to_backend" {
  count = local.scaling ? 1 : 0

  security_group_id            = aws_security_group.balancer[0].id
  referenced_security_group_id = aws_security_group.backend.id
  ip_protocol                  = "tcp"
  from_port                    = 8080
  to_port                      = 8080
}

resource "aws_vpc_security_group_ingress_rule" "backend_from_balancer" {
  count = local.scaling ? 1 : 0

  security_group_id            = aws_security_group.backend.id
  referenced_security_group_id = aws_security_group.balancer[0].id
  ip_protocol                  = "tcp"
  from_port                    = 8080
  to_port                      = 8080
}

resource "aws_lb" "backend" {
  count = local.scaling ? 1 : 0

  name               = "mikuna"
  load_balancer_type = "application"
  security_groups    = [aws_security_group.balancer[0].id]
  subnets            = data.aws_subnets.default.ids
}

resource "aws_lb_target_group" "backend" {
  count = local.scaling ? 1 : 0

  name                 = "mikuna-backend"
  port                 = 8080
  protocol             = "HTTP"
  vpc_id               = data.aws_vpc.default.id
  deregistration_delay = 30

  # Liveness: la aplicación responde. No se usa readiness porque consulta la base: con la base saturada (pool
  # agotado en la prueba de carga del 2026-12-08) todas las instancias fallaban a la vez y el autoescalado
  # reemplazaba instancias sanas, lo que empeoraba la sobrecarga. La base es compartida: cambiar de instancia no la
  # arregla.
  health_check {
    path                = "/actuator/health/liveness"
    interval            = 15
    healthy_threshold   = 2
    unhealthy_threshold = 2
  }
}

resource "aws_lb_listener" "backend" {
  count = local.scaling ? 1 : 0

  load_balancer_arn = aws_lb.backend[0].arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.backend[0].arn
  }
}

# Plantilla de las instancias del grupo: lo mismo que el servidor único de compute.tf.
resource "aws_launch_template" "backend" {
  count = local.scaling ? 1 : 0

  name          = "mikuna-backend"
  image_id      = data.aws_ssm_parameter.al2023.value
  instance_type = var.backend_instance_type
  user_data     = base64encode(local.backend_user_data)

  iam_instance_profile {
    name = aws_iam_instance_profile.backend.name
  }

  # Sin NAT Gateway: la instancia necesita IP pública para llegar a S3, Systems Manager y los repositorios de paquetes.
  # Solo acepta tráfico del balanceador y de CloudFront (network.tf).
  network_interfaces {
    associate_public_ip_address = true
    security_groups             = [aws_security_group.backend.id]
  }

  metadata_options {
    http_tokens = "required"
  }

  block_device_mappings {
    device_name = "/dev/xvda"
    ebs {
      volume_size = 10
      volume_type = "gp3"
      encrypted   = true
    }
  }

  # Métricas cada minuto en vez de cada cinco: el autoescalado reacciona antes.
  monitoring {
    enabled = true
  }

  tag_specifications {
    resource_type = "instance"
    tags          = merge(local.backend_tags, { Name = "mikuna-backend-asg" })
  }

  # Una imagen nueva de Amazon Linux no debe reemplazar las instancias en marcha.
  lifecycle {
    ignore_changes = [image_id]
  }
}

resource "aws_autoscaling_group" "backend" {
  count = local.scaling ? 1 : 0

  name                = "mikuna-backend"
  min_size            = var.scaling_min
  max_size            = var.scaling_max
  vpc_zone_identifier = data.aws_subnets.default.ids
  target_group_arns   = [aws_lb_target_group.backend[0].arn]

  # Una instancia que el balanceador marca como caída se reemplaza. El margen cubre el primer arranque: instalar
  # Java, descargar el jar y arrancar Spring en una t3.micro lleva unos 3 a 5 minutos.
  health_check_type         = "ELB"
  health_check_grace_period = 420
  default_instance_warmup   = 300

  # Terraform no termina hasta que scaling_min instancias estén sanas en el balanceador: CloudFront no pasa a
  # apuntar a un balanceador vacío.
  min_elb_capacity          = var.scaling_min
  wait_for_capacity_timeout = "20m"

  launch_template {
    id      = aws_launch_template.backend[0].id
    version = aws_launch_template.backend[0].latest_version
  }

  # Si cambia la plantilla (por ejemplo backend_instance_type), las instancias se reemplazan de a poco, sin corte.
  instance_refresh {
    strategy = "Rolling"
    preferences {
      min_healthy_percentage = 50
      instance_warmup        = 300
      # Si una instancia nueva no queda sana, AWS vuelve sola a la plantilla anterior.
      auto_rollback = true
    }
  }

  # Las métricas del grupo (instancias deseadas, en servicio...) aparecen en CloudWatch: sirven de evidencia.
  enabled_metrics = [
    "GroupDesiredCapacity",
    "GroupInServiceInstances",
    "GroupMinSize",
    "GroupMaxSize",
    "GroupTotalInstances",
  ]

  # El autoescalado cambia la capacidad deseada: Terraform no debe devolverla al mínimo en cada apply.
  lifecycle {
    ignore_changes = [desired_capacity]
  }

  # Cada instancia lee al arrancar la configuración (con el pool ya repartido) y necesita sus permisos.
  depends_on = [aws_ssm_parameter.infra_env, aws_iam_role_policy.backend, aws_cloudwatch_log_group.backend]
}

resource "aws_autoscaling_policy" "cpu" {
  count = local.scaling ? 1 : 0

  name                   = "mikuna-cpu"
  autoscaling_group_name = aws_autoscaling_group.backend[0].name
  policy_type            = "TargetTrackingScaling"

  target_tracking_configuration {
    predefined_metric_specification {
      predefined_metric_type = "ASGAverageCPUUtilization"
    }
    target_value = var.scaling_cpu_target
  }
}
