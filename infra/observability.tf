# Observabilidad con CloudWatch:
#
#   Registros  /mikuna/backend: registro de Spring de cada instancia y su primer arranque (agente de CloudWatch).
#              Se conservan aunque la instancia se borre (autoescalado o pausa).
#   Métricas   las que AWS publica solo (CloudFront, EC2, ALB, autoescalado, RDS, Valkey), más memoria y disco
#              (agente) y errores del backend contados en los registros.
#   Panel      «Mikuna» en CloudWatch → Paneles: todo lo anterior en una sola vista.
#   Alarmas    9 alarmas (CloudWatch → Alarmas) que avisan al tema SNS mikuna-alertas; por correo si alert_email
#              tiene valor.
#
#   Trazas     X-Ray: cada petición al backend con sus consultas a RDS y Valkey y sus llamadas a otros servicios.
#              Agente de Java de AWS (OpenTelemetry) → agente de CloudWatch (OTLP, solo en la propia máquina) → X-Ray.

locals {
  log_group     = "/mikuna/backend"
  observability = !var.paused

  # Agente de trazas: copia de la versión 2.33.0 publicada por AWS (aws-otel-java-instrumentation), guardada en el
  # bucket de artefactos. Para cambiar de versión: subir el nuevo .jar y actualizar la ruta y la suma.
  otel_agent_key    = "backend/otel/aws-opentelemetry-agent-2.33.0.jar"
  otel_agent_sha256 = "c46fbaabf77d87c73e434ae00e671ef12d1f7a8be26bed7c5870fe97aa403292"
  # En t3.micro (1 GB) el agente deja la memoria muy justa: ahí no se activa.
  tracing = var.enable_tracing && var.backend_instance_type != "t3.micro"

  # Configuración del agente de CloudWatch de cada instancia (user_data.sh.tftpl).
  cloudwatch_agent_config = jsonencode({
    agent = { metrics_collection_interval = 60, omit_hostname = true }
    metrics = {
      namespace         = "Mikuna"
      append_dimensions = { InstanceId = "$${aws:InstanceId}" }
      # Por instancia y sumadas entre todas (sin dimensiones): las alarmas usan la serie sumada.
      aggregation_dimensions = [["InstanceId"], []]
      metrics_collected = {
        mem  = { measurement = ["mem_used_percent"] }
        disk = { measurement = ["used_percent"], resources = ["/"], drop_device = true }
      }
    }
    # Recibe las trazas del agente de Java solo desde la propia máquina y las envía a X-Ray.
    traces = {
      traces_collected = {
        otlp = { grpc_endpoint = "127.0.0.1:4317", http_endpoint = "127.0.0.1:4318" }
      }
    }
    logs = {
      logs_collected = {
        files = {
          collect_list = [
            {
              file_path       = "/var/log/mikuna/backend.log"
              log_group_name  = local.log_group
              log_stream_name = "{instance_id}"
              # Una traza de error ocupa varias líneas: cada evento empieza con la fecha.
              multi_line_start_pattern = "^\\d{4}-\\d{2}-\\d{2}"
            },
            {
              file_path       = "/var/log/cloud-init-output.log"
              log_group_name  = local.log_group
              log_stream_name = "{instance_id}-arranque"
            },
          ]
        }
      }
    }
  })

  # El backend es una instancia fija o un grupo de autoescalado: sus métricas de CPU se filtran distinto.
  backend_cpu_dimensions = !local.observability ? {} : (
    local.scaling
    ? { AutoScalingGroupName = aws_autoscaling_group.backend[0].name }
    : { InstanceId = aws_instance.backend[0].id }
  )
  valkey_node = local.observability ? tolist(aws_elasticache_replication_group.main[0].member_clusters)[0] : ""
}

# Se conserva en pausa: los registros de antes de pausar siguen consultables 7 días.
resource "aws_cloudwatch_log_group" "backend" {
  name              = local.log_group
  retention_in_days = 7
}

# Errores del backend: cada línea de nivel ERROR del registro de Spring suma 1.
resource "aws_cloudwatch_log_metric_filter" "backend_errors" {
  name           = "mikuna-errores"
  log_group_name = aws_cloudwatch_log_group.backend.name
  pattern        = "\" ERROR \""

  metric_transformation {
    namespace     = "Mikuna"
    name          = "ErroresBackend"
    value         = "1"
    default_value = "0"
  }
}

# ── Avisos ──────────────────────────────────────────────────────────────────────────────────────────────────────

resource "aws_sns_topic" "alerts" {
  name = "mikuna-alertas"
}

# AWS envía un correo de confirmación: el aviso llega solo después de aceptarlo.
resource "aws_sns_topic_subscription" "alerts_email" {
  count = var.alert_email != "" ? 1 : 0

  topic_arn = aws_sns_topic.alerts.arn
  protocol  = "email"
  endpoint  = var.alert_email
}

# ── Alarmas ─────────────────────────────────────────────────────────────────────────────────────────────────────

locals {
  # Las ramas de cada condición tienen formas distintas: se unen como texto JSON.
  alarms = jsondecode(!local.observability ? "{}" : jsonencode(merge(
    {
      "mikuna-sitio-errores-5xx" = {
        description = "Más del 10 % de las respuestas de CloudFront (sitio y API) son errores 5xx."
        namespace   = "AWS/CloudFront", metric = "5xxErrorRate", stat = "Average"
        dimensions  = { DistributionId = aws_cloudfront_distribution.main.id, Region = "Global" }
        comparison  = "GreaterThanThreshold", threshold = 10, period = 300, periods = 2
      }
      "mikuna-backend-cpu-alta" = {
        description = "CPU promedio del backend sobre 80 % durante 10 minutos."
        namespace   = "AWS/EC2", metric = "CPUUtilization", stat = "Average"
        dimensions  = local.backend_cpu_dimensions
        comparison  = "GreaterThanThreshold", threshold = 80, period = 300, periods = 2
      }
      "mikuna-backend-memoria-alta" = {
        description = "Alguna instancia del backend usa más del 90 % de la memoria durante 10 minutos."
        namespace   = "Mikuna", metric = "mem_used_percent", stat = "Maximum"
        dimensions  = {}
        comparison  = "GreaterThanThreshold", threshold = 90, period = 300, periods = 2
      }
      "mikuna-backend-errores" = {
        description = "Más de 20 líneas de nivel ERROR en el registro del backend en 5 minutos."
        namespace   = "Mikuna", metric = "ErroresBackend", stat = "Sum"
        dimensions  = {}
        comparison  = "GreaterThanThreshold", threshold = 20, period = 300, periods = 1
      }
      "mikuna-rds-cpu-alta" = {
        description = "CPU de la base sobre 80 % durante 10 minutos."
        namespace   = "AWS/RDS", metric = "CPUUtilization", stat = "Average"
        dimensions  = { DBInstanceIdentifier = aws_db_instance.main[0].identifier }
        comparison  = "GreaterThanThreshold", threshold = 80, period = 300, periods = 2
      }
      "mikuna-rds-conexiones" = {
        description = "Más de 65 conexiones a la base (db.t4g.micro admite 79): el pool del backend se agota."
        namespace   = "AWS/RDS", metric = "DatabaseConnections", stat = "Maximum"
        dimensions  = { DBInstanceIdentifier = aws_db_instance.main[0].identifier }
        comparison  = "GreaterThanThreshold", threshold = 65, period = 60, periods = 3
      }
      "mikuna-rds-disco-bajo" = {
        description = "Quedan menos de 2 GB libres en la base (crece sola hasta 100 GB)."
        namespace   = "AWS/RDS", metric = "FreeStorageSpace", stat = "Minimum"
        dimensions  = { DBInstanceIdentifier = aws_db_instance.main[0].identifier }
        comparison  = "LessThanThreshold", threshold = 2000000000, period = 300, periods = 1
      }
      "mikuna-valkey-memoria" = {
        description = "La caché Valkey usa más del 80 % de su memoria."
        namespace   = "AWS/ElastiCache", metric = "DatabaseMemoryUsagePercentage", stat = "Maximum"
        dimensions  = { CacheClusterId = local.valkey_node }
        comparison  = "GreaterThanThreshold", threshold = 80, period = 300, periods = 2
      }
    },
    # Instancia caída: con balanceador, ninguna instancia sana; con servidor único, falla su revisión de estado.
    jsondecode(local.scaling ? jsonencode({
      "mikuna-backend-sin-instancias-sanas" = {
        description = "El balanceador no tiene ninguna instancia sana: la API no responde."
        namespace   = "AWS/ApplicationELB", metric = "HealthyHostCount", stat = "Minimum"
        dimensions  = { TargetGroup = aws_lb_target_group.backend[0].arn_suffix, LoadBalancer = aws_lb.backend[0].arn_suffix }
        comparison  = "LessThanThreshold", threshold = 1, period = 60, periods = 2
      }
      }) : jsonencode({
      "mikuna-backend-caido" = {
        description = "Falla la revisión de estado del servidor del backend."
        namespace   = "AWS/EC2", metric = "StatusCheckFailed", stat = "Maximum"
        dimensions  = { InstanceId = aws_instance.backend[0].id }
        comparison  = "GreaterThanOrEqualToThreshold", threshold = 1, period = 60, periods = 2
      }
    })),
  )))
}

locals {
  # Los nombres solo dependen de variables conocidas al planificar (for_each lo exige); los valores, de recursos.
  alarm_names = !local.observability ? [] : concat(
    [
      "mikuna-sitio-errores-5xx", "mikuna-backend-cpu-alta", "mikuna-backend-memoria-alta", "mikuna-backend-errores",
      "mikuna-rds-cpu-alta", "mikuna-rds-conexiones", "mikuna-rds-disco-bajo", "mikuna-valkey-memoria",
    ],
    local.scaling ? ["mikuna-backend-sin-instancias-sanas"] : ["mikuna-backend-caido"],
  )
}

resource "aws_cloudwatch_metric_alarm" "main" {
  for_each = toset(local.alarm_names)

  alarm_name          = each.key
  alarm_description   = local.alarms[each.key].description
  namespace           = local.alarms[each.key].namespace
  metric_name         = local.alarms[each.key].metric
  statistic           = local.alarms[each.key].stat
  dimensions          = local.alarms[each.key].dimensions
  comparison_operator = local.alarms[each.key].comparison
  threshold           = local.alarms[each.key].threshold
  period              = local.alarms[each.key].period
  evaluation_periods  = local.alarms[each.key].periods
  # Sin datos (poco tráfico, instancia recién creada) no es una falla.
  treat_missing_data = "notBreaching"
  alarm_actions      = [aws_sns_topic.alerts.arn]
  ok_actions         = [aws_sns_topic.alerts.arn]
}

# ── Panel ───────────────────────────────────────────────────────────────────────────────────────────────────────

locals {
  rds_id = local.observability ? aws_db_instance.main[0].identifier : ""
  cf_dim = ["DistributionId", aws_cloudfront_distribution.main.id, "Region", "Global"]

  # Widget de métricas; CloudWatch los acomoda en la cuadrícula en este orden.
  dashboard_widgets = jsondecode(!local.observability ? "[]" : jsonencode(concat(
    [
      {
        type       = "text", width = 24, height = 2
        properties = { markdown = "# Mikuna en AWS\nSitio y API detrás de CloudFront · backend ${local.scaling ? "con balanceador y autoescalado (${var.scaling_min} a ${var.scaling_max} instancias)" : "en un servidor único"} · RDS PostgreSQL · Valkey. Registros en CloudWatch Logs `${local.log_group}`; alarmas `mikuna-*`." }
      },
      {
        type = "metric", width = 8, height = 6
        properties = {
          title   = "CloudFront: peticiones", region = var.region, view = "timeSeries", stat = "Sum", period = 60
          metrics = [concat(["AWS/CloudFront", "Requests"], local.cf_dim)]
        }
      },
      {
        type = "metric", width = 8, height = 6
        properties = {
          title = "CloudFront: errores (%)", region = var.region, view = "timeSeries", stat = "Average", period = 60
          metrics = [
            concat(["AWS/CloudFront", "4xxErrorRate"], local.cf_dim),
            concat(["AWS/CloudFront", "5xxErrorRate"], local.cf_dim),
          ]
        }
      },
      {
        type = "metric", width = 8, height = 6
        properties = {
          title   = "Backend: errores en el registro", region = var.region, view = "timeSeries", stat = "Sum", period = 60
          metrics = [["Mikuna", "ErroresBackend"]]
        }
      },
      {
        type = "metric", width = 8, height = 6
        properties = {
          title   = "Backend: CPU (%)", region = var.region, view = "timeSeries", stat = "Average", period = 60
          metrics = [concat(["AWS/EC2", "CPUUtilization"], flatten([for k, v in local.backend_cpu_dimensions : [k, v]]))]
          yAxis   = { left = { min = 0, max = 100 } }
        }
      },
      {
        type = "metric", width = 8, height = 6
        properties = {
          title   = "Backend: memoria y disco (%, máx. entre instancias)", region = var.region, view = "timeSeries", stat = "Maximum", period = 60
          metrics = [["Mikuna", "mem_used_percent"], ["Mikuna", "disk_used_percent"]]
          yAxis   = { left = { min = 0, max = 100 } }
        }
      },
    ],
    jsondecode(local.scaling ? jsonencode([
      {
        type = "metric", width = 8, height = 6
        properties = {
          title = "Autoescalado: instancias", region = var.region, view = "timeSeries", stat = "Average", period = 60
          metrics = [
            ["AWS/AutoScaling", "GroupDesiredCapacity", "AutoScalingGroupName", aws_autoscaling_group.backend[0].name],
            ["AWS/AutoScaling", "GroupInServiceInstances", "AutoScalingGroupName", aws_autoscaling_group.backend[0].name],
            ["AWS/ApplicationELB", "HealthyHostCount", "TargetGroup", aws_lb_target_group.backend[0].arn_suffix, "LoadBalancer", aws_lb.backend[0].arn_suffix],
          ]
        }
      },
      {
        type = "metric", width = 8, height = 6
        properties = {
          title = "Balanceador: peticiones y 5xx", region = var.region, view = "timeSeries", stat = "Sum", period = 60
          metrics = [
            ["AWS/ApplicationELB", "RequestCount", "LoadBalancer", aws_lb.backend[0].arn_suffix],
            ["AWS/ApplicationELB", "HTTPCode_Target_5XX_Count", "LoadBalancer", aws_lb.backend[0].arn_suffix],
          ]
        }
      },
      {
        type = "metric", width = 8, height = 6
        properties = {
          title   = "Balanceador: tiempo de respuesta p95 (s)", region = var.region, view = "timeSeries", period = 60
          metrics = [["AWS/ApplicationELB", "TargetResponseTime", "LoadBalancer", aws_lb.backend[0].arn_suffix, { stat = "p95" }]]
        }
      },
    ]) : "[]"),
    [
      {
        type = "metric", width = 8, height = 6
        properties = {
          title = "RDS: CPU (%) y conexiones", region = var.region, view = "timeSeries", stat = "Average", period = 60
          metrics = [
            ["AWS/RDS", "CPUUtilization", "DBInstanceIdentifier", local.rds_id],
            ["AWS/RDS", "DatabaseConnections", "DBInstanceIdentifier", local.rds_id, { stat = "Maximum", yAxis = "right" }],
          ]
          annotations = { horizontal = [{ value = 79, label = "máximo de conexiones", yAxis = "right" }] }
        }
      },
      {
        type = "metric", width = 8, height = 6
        properties = {
          title = "RDS: latencia de lectura y escritura (s)", region = var.region, view = "timeSeries", stat = "Average", period = 60
          metrics = [
            ["AWS/RDS", "ReadLatency", "DBInstanceIdentifier", local.rds_id],
            ["AWS/RDS", "WriteLatency", "DBInstanceIdentifier", local.rds_id],
          ]
        }
      },
      {
        type = "metric", width = 8, height = 6
        properties = {
          title = "RDS: disco y memoria libres (bytes)", region = var.region, view = "timeSeries", stat = "Minimum", period = 300
          metrics = [
            ["AWS/RDS", "FreeStorageSpace", "DBInstanceIdentifier", local.rds_id],
            ["AWS/RDS", "FreeableMemory", "DBInstanceIdentifier", local.rds_id],
          ]
        }
      },
      {
        type = "metric", width = 8, height = 6
        properties = {
          title   = "Valkey: aciertos de caché (%)", region = var.region, view = "timeSeries", stat = "Average", period = 60
          metrics = [["AWS/ElastiCache", "CacheHitRate", "CacheClusterId", local.valkey_node]]
          yAxis   = { left = { min = 0, max = 100 } }
        }
      },
      {
        type = "metric", width = 8, height = 6
        properties = {
          title = "Valkey: CPU, memoria (%) y conexiones", region = var.region, view = "timeSeries", stat = "Average", period = 60
          metrics = [
            ["AWS/ElastiCache", "EngineCPUUtilization", "CacheClusterId", local.valkey_node],
            ["AWS/ElastiCache", "DatabaseMemoryUsagePercentage", "CacheClusterId", local.valkey_node],
            ["AWS/ElastiCache", "CurrConnections", "CacheClusterId", local.valkey_node, { yAxis = "right" }],
          ]
        }
      },
      {
        type       = "alarm", width = 8, height = 6
        properties = { title = "Alarmas", alarms = [for a in aws_cloudwatch_metric_alarm.main : a.arn] }
      },
      {
        type = "log", width = 24, height = 8
        properties = {
          title  = "Últimos errores del backend"
          region = var.region
          view   = "table"
          query  = "SOURCE '${local.log_group}' | fields @timestamp, @logStream, @message | filter @message like / ERROR / | sort @timestamp desc | limit 50"
        }
      },
    ],
  )))
}

resource "aws_cloudwatch_dashboard" "main" {
  count = local.observability ? 1 : 0

  dashboard_name = "Mikuna"
  dashboard_body = jsonencode({ widgets = local.dashboard_widgets })
}
