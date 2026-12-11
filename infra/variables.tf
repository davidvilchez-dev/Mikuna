variable "region" {
  description = "Región de AWS. CloudFront exige que el certificado esté en us-east-1."
  type        = string
  default     = "us-east-1"

  validation {
    condition     = var.region == "us-east-1"
    error_message = "Esta configuración solo admite us-east-1."
  }
}

variable "github_subject" {
  description = "Identidad de GitHub Actions autorizada a desplegar (solo la rama main de este repositorio)."
  type        = string
  default     = "repo:davidvilchez-dev@257433917/Mikuna@1456762589:ref:refs/heads/main"
}

variable "create_github_oidc_provider" {
  description = "Poner en false si la cuenta ya tiene el proveedor token.actions.githubusercontent.com."
  type        = bool
  default     = true
}

variable "paused" {
  description = "Borra lo que cobra por hora (EC2, RDS, ElastiCache e IP). Usar pausa.ps1, que guarda antes la base."
  type        = bool
  default     = false
}

variable "db_snapshot" {
  description = "Copia de la que se restaura la base al volver de una pausa. Vacío = base nueva."
  type        = string
  default     = ""
}

variable "enable_scaling" {
  description = "Balanceador y grupo de autoescalado del backend. Cuesta más: activar solo para pruebas y exposición."
  type        = bool
  default     = false
}

variable "scaling_min" {
  description = "Instancias mínimas del grupo de autoescalado (siempre en marcha)."
  type        = number
  default     = 2
}

variable "scaling_max" {
  description = "Instancias máximas del grupo de autoescalado. Limita también las conexiones a la base."
  type        = number
  default     = 4

  validation {
    condition     = var.scaling_max >= var.scaling_min && var.scaling_max <= 10
    error_message = "scaling_max debe estar entre scaling_min y 10."
  }
}

variable "scaling_cpu_target" {
  description = "CPU promedio (%) que el autoescalado intenta mantener: por encima añade instancias, por debajo las quita."
  type        = number
  default     = 50
}

variable "backend_instance_type" {
  description = "Tipo de instancia del backend. t3.small (2 GB) aguanta mejor las pruebas de carga."
  type        = string
  default     = "t3.micro"
}

variable "db_instance_class" {
  description = "Clase de la base. db.t4g.small duplica memoria y conexiones; cambiarla reinicia la base unos minutos."
  type        = string
  default     = "db.t4g.micro"

  validation {
    condition     = contains(["db.t4g.micro", "db.t4g.small", "db.t4g.medium"], var.db_instance_class)
    error_message = "Clases admitidas: db.t4g.micro, db.t4g.small, db.t4g.medium."
  }
}

variable "enable_read_replica" {
  description = "Réplica de lectura de RDS. La aplicación todavía no le envía consultas."
  type        = bool
  default     = false
}

variable "domain_name" {
  description = "Nombre público. Vacío = usar solo la dirección de CloudFront."
  type        = string
  default     = "mikuna.lostcampus.online"
}

variable "domain_ready" {
  description = "Poner en true cuando el proveedor del dominio ya use los servidores de nombres de Route 53."
  type        = bool
  default     = true

  validation {
    condition     = !var.domain_ready || var.domain_name != ""
    error_message = "domain_ready necesita domain_name."
  }
}

variable "load_runner" {
  description = "Máquina temporal que corre las pruebas k6 dentro de AWS (loadtest.tf). Unos USD 0,09 por hora."
  type        = bool
  default     = false
}

variable "load_db" {
  description = "El backend usa la base de pruebas mikuna_load_db en vez de mikuna_db. Crearla antes (loadtest.tf)."
  type        = bool
  default     = false
}

variable "alert_email" {
  description = "Correo que recibe las alarmas de CloudWatch (hay que confirmar la suscripción). Vacío = sin correo. Ponerlo en un *.auto.tfvars, que no se sube."
  type        = string
  default     = ""
}

variable "enable_tracing" {
  description = "Trazas con X-Ray (agente de Java de AWS). No se activa en t3.micro por memoria."
  type        = bool
  default     = true
}
