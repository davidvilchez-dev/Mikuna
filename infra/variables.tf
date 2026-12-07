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
  description = "Balanceador y segunda instancia del backend. Cuesta más: activar solo para pruebas y exposición."
  type        = bool
  default     = false
}

variable "enable_read_replica" {
  description = "Réplica de lectura de RDS. La aplicación todavía no le envía consultas."
  type        = bool
  default     = false
}

variable "domain_name" {
  description = "Nombre público, por ejemplo mikuna.me. Vacío = usar la dirección de CloudFront."
  type        = string
  default     = ""
}

variable "domain_ready" {
  description = "Poner en true cuando el proveedor del dominio ya use los servidores de nombres de Route 53."
  type        = bool
  default     = false

  validation {
    condition     = !var.domain_ready || var.domain_name != ""
    error_message = "domain_ready necesita domain_name."
  }
}
