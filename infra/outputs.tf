output "github_variables" {
  description = "Copiar en GitHub: Settings → Secrets and variables → Actions → Variables."
  value = {
    AWS_REGION                        = var.region
    AWS_DEPLOY_ROLE_ARN               = aws_iam_role.github.arn
    MIKUNA_ARTIFACT_BUCKET            = aws_s3_bucket.artifacts.bucket
    MIKUNA_BACKEND_INSTANCE_ID        = join(" ", aws_instance.backend[*].id)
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
