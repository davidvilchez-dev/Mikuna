data "aws_cloudfront_cache_policy" "optimized" {
  name = "Managed-CachingOptimized"
}

data "aws_cloudfront_cache_policy" "disabled" {
  name = "Managed-CachingDisabled"
}

data "aws_cloudfront_origin_request_policy" "api" {
  name = "Managed-AllViewerExceptHostHeader"
}

resource "aws_cloudfront_origin_access_control" "site" {
  name                              = "mikuna-sitio"
  origin_access_control_origin_type = "s3"
  signing_behavior                  = "always"
  signing_protocol                  = "sigv4"
}

# Las rutas de React (/restaurantes, /carrito...) devuelven index.html. No se usan respuestas de error
# personalizadas porque cambiarían también los 403 y 404 de la API.
resource "aws_cloudfront_function" "spa" {
  name    = "mikuna-rutas"
  runtime = "cloudfront-js-2.0"
  code    = <<-JS
    function handler(event) {
      var request = event.request;
      if (request.uri.indexOf('.') === -1) request.uri = '/index.html';
      return request;
    }
  JS
}

locals {
  # En pausa no hay backend: el origen queda apuntando al bucket y la API responde con error.
  api_origin_domain = var.paused ? aws_s3_bucket.site.bucket_regional_domain_name : (
    local.scaling ? aws_lb.backend[0].dns_name : aws_eip.backend[0].public_dns
  )
  api_origin_port = local.scaling || var.paused ? 80 : 8080
}

resource "aws_cloudfront_distribution" "main" {
  enabled             = true
  comment             = "Mikuna"
  default_root_object = "index.html"
  aliases             = var.domain_ready ? [var.domain_name] : []

  origin {
    origin_id                = "sitio"
    domain_name              = aws_s3_bucket.site.bucket_regional_domain_name
    origin_access_control_id = aws_cloudfront_origin_access_control.site.id
  }

  origin {
    origin_id   = "api"
    domain_name = local.api_origin_domain

    custom_origin_config {
      origin_protocol_policy = "http-only"
      http_port              = local.api_origin_port
      https_port             = 443
      origin_ssl_protocols   = ["TLSv1.2"]
      origin_read_timeout    = 60
    }
  }

  default_cache_behavior {
    target_origin_id       = "sitio"
    viewer_protocol_policy = "redirect-to-https"
    allowed_methods        = ["GET", "HEAD"]
    cached_methods         = ["GET", "HEAD"]
    cache_policy_id        = data.aws_cloudfront_cache_policy.optimized.id
    compress               = true

    function_association {
      event_type   = "viewer-request"
      function_arn = aws_cloudfront_function.spa.arn
    }
  }

  ordered_cache_behavior {
    path_pattern             = "/api/*"
    target_origin_id         = "api"
    viewer_protocol_policy   = "redirect-to-https"
    allowed_methods          = ["GET", "HEAD", "OPTIONS", "PUT", "POST", "PATCH", "DELETE"]
    cached_methods           = ["GET", "HEAD"]
    cache_policy_id          = data.aws_cloudfront_cache_policy.disabled.id
    origin_request_policy_id = data.aws_cloudfront_origin_request_policy.api.id
  }

  restrictions {
    geo_restriction {
      restriction_type = "none"
    }
  }

  viewer_certificate {
    cloudfront_default_certificate = !var.domain_ready
    acm_certificate_arn            = var.domain_ready ? aws_acm_certificate_validation.main[0].certificate_arn : null
    ssl_support_method             = var.domain_ready ? "sni-only" : null
    minimum_protocol_version       = var.domain_ready ? "TLSv1.2_2021" : null
  }

  # Al activar el autoescalado, la API pasa al balanceador solo cuando ya tiene instancias sanas.
  depends_on = [aws_autoscaling_group.backend]
}

resource "aws_s3_bucket_policy" "site" {
  bucket = aws_s3_bucket.site.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "cloudfront.amazonaws.com" }
      Action    = "s3:GetObject"
      Resource  = "${aws_s3_bucket.site.arn}/*"
      Condition = { StringEquals = { "AWS:SourceArn" = aws_cloudfront_distribution.main.arn } }
    }]
  })
}
