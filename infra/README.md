# Infraestructura de Mikuna en AWS (Terraform)

```
Usuario → CloudFront ─┬→ S3 (frontend)
                      └→ /api/* → EC2 ─┬→ RDS (PostgreSQL)
                                       └→ ElastiCache (Valkey)
```

Terraform crea la infraestructura; GitHub Actions publica el código en ella.

| Archivo | Contenido |
|---------|-----------|
| `network.tf` | Grupos de seguridad sobre la VPC por defecto |
| `data.tf` | RDS, réplica opcional y ElastiCache |
| `compute.tf`, `user_data.sh.tftpl` | Servidor del backend, sus permisos y su configuración |
| `scaling.tf` | Balanceador y segunda instancia (opcional) |
| `storage.tf`, `cdn.tf`, `dns.tf` | Buckets, CloudFront y dominio |
| `github.tf` | Permiso temporal para que GitHub Actions despliegue |

## Uso

Requisitos: Terraform 1.9 o superior, AWS CLI y una sesión iniciada en la cuenta.

1. Crear a mano en *Systems Manager → Parameter Store* el parámetro `/mikuna/secrets` (tipo `SecureString`,
   región us-east-1) con las claves de terceros, una por línea y sin comillas:
   `CLOUDINARY_CLOUDNAME`, `CLOUDINARY_APIKEY`, `CLOUDINARY_APISECRET`, `STRIPE_SECRET_KEY`,
   `STRIPE_PUBLISHABLE_KEY`, `GEMINI_API_KEY`, `MIKUNA_DELIVERY_DISTRICTS`, `MIKUNA_DELIVERY_FEE` y
   `MIKUNA_COMMISSION_RATE`.
2. `terraform init`, `terraform plan -out tfplan`, revisar y `terraform apply tfplan`.
3. Copiar la salida `github_variables` en las variables del repositorio y lanzar los workflows de backend y
   frontend.

| Variable | Efecto |
|----------|--------|
| `enable_scaling=true` | Añade balanceador y segunda instancia. Actualizar después `MIKUNA_BACKEND_INSTANCE_ID` |
| `enable_read_replica=true` | Añade la réplica de lectura (la aplicación aún no la consulta) |
| `domain_name`, `domain_ready` | Dominio propio, en dos pasos |

**El archivo `terraform.tfstate` contiene contraseñas: no se sube ni se borra** mientras existan recursos.

## Pausar hasta la exposición

```powershell
.\pausa.ps1 pausar     # copia la base y borra lo que cobra por hora
.\pausa.ps1 encender   # lo vuelve a crear y restaura la base (20 a 30 minutos)
```

La dirección web y los datos se conservan. Al pausar, borrar en GitHub la variable
`MIKUNA_BACKEND_INSTANCE_ID`; al encender, ponerla con el ID nuevo y lanzar el workflow del backend.

Para retirar todo: `terraform destroy`, y borrar a mano `/mikuna/secrets` y las copias `mikuna-pausa-*` en RDS.
