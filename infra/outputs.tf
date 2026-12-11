output "github_variables" {
  description = "Copiar en GitHub: Settings → Secrets and variables → Actions → Variables."
  value = {
    AWS_REGION                        = var.region
    AWS_DEPLOY_ROLE_ARN               = aws_iam_role.github.arn
    MIKUNA_ARTIFACT_BUCKET            = aws_s3_bucket.artifacts.bucket
    MIKUNA_SITE_BUCKET                = aws_s3_bucket.site.bucket
    MIKUNA_CLOUDFRONT_DISTRIBUTION_ID = aws_cloudfront_distribution.main.id
    MIKUNA_PUBLIC_URL                 = "https://${var.domain_ready ? var.domain_name : aws_cloudfront_distribution.main.domain_name}"
  }
}

output "name_servers" {
  description = "Servidores de nombres que hay que poner en el proveedor del dominio."
  value       = flatten(aws_route53_zone.main[*].name_servers)
}

output "read_replica_endpoint" {
  value = one(aws_db_instance.replica[*].address)
}

output "backend" {
  description = "Cómo se sirve la API: servidor único o balanceador con autoescalado."
  value = {
    modo               = var.paused ? "pausa" : (local.scaling ? "autoescalado" : "servidor unico")
    balanceador        = one(aws_lb.backend[*].dns_name)
    grupo_autoescalado = one(aws_autoscaling_group.backend[*].name)
    instancias         = local.scaling ? "${var.scaling_min} a ${var.scaling_max} (${var.backend_instance_type})" : "1 (${var.backend_instance_type})"
    pool_por_instancia = local.db_pool_size
    base               = "${var.db_instance_class} (${var.load_db ? "mikuna_load_db, pruebas" : "mikuna_db"})"
    generador_de_carga = one(aws_instance.load_runner[*].id)
  }
}

output "observabilidad" {
  description = "Dónde mirar el estado del sistema en la consola de AWS."
  value = {
    panel     = "https://${var.region}.console.aws.amazon.com/cloudwatch/home?region=${var.region}#dashboards/dashboard/Mikuna"
    alarmas   = "https://${var.region}.console.aws.amazon.com/cloudwatch/home?region=${var.region}#alarmsV2:"
    registros = "https://${var.region}.console.aws.amazon.com/cloudwatch/home?region=${var.region}#logsV2:log-groups/log-group/$252Fmikuna$252Fbackend"
    avisos    = var.alert_email != "" ? "por correo (confirmar la suscripción)" : "sin correo: poner alert_email"
  }
}
