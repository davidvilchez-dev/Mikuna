# Balanceador y reparto entre dos instancias (enable_scaling = true).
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

  health_check {
    path                = "/actuator/health/readiness"
    interval            = 15
    healthy_threshold   = 2
    unhealthy_threshold = 2
  }
}

resource "aws_lb_target_group_attachment" "backend" {
  count = local.scaling ? 2 : 0

  target_group_arn = aws_lb_target_group.backend[0].arn
  target_id        = aws_instance.backend[count.index].id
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
