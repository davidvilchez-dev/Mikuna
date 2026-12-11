# Infraestructura de Mikuna en AWS (Terraform)

```
Usuario → CloudFront ─┬→ S3 (frontend)
                      └→ /api/* → EC2 ─┬→ RDS (PostgreSQL)
                                       └→ ElastiCache (Valkey)

Con enable_scaling = true:
                      └→ /api/* → ALB → grupo de autoescalado (2 a 4 EC2) ─┬→ RDS
                                                                            └→ ElastiCache
```

Terraform crea la infraestructura; GitHub Actions publica el código en ella.

| Archivo | Contenido |
|---------|-----------|
| `network.tf` | Grupos de seguridad sobre la VPC por defecto |
| `data.tf` | RDS, réplica opcional y ElastiCache |
| `compute.tf`, `user_data.sh.tftpl` | Servidor del backend, sus permisos y su configuración |
| `scaling.tf` | Balanceador y grupo de autoescalado (opcional) |
| `storage.tf`, `cdn.tf`, `dns.tf` | Buckets, CloudFront y dominio |
| `github.tf` | Permiso temporal para que GitHub Actions despliegue |
| `loadtest.tf` | Máquina temporal para las pruebas de carga (opcional, `load-tests/README.md`) |
| `observability.tf` | Registros, panel, métricas de memoria y disco, y alarmas en CloudWatch |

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
| `enable_scaling=true` | Cambia el servidor único por balanceador + grupo de autoescalado |
| `scaling_min`, `scaling_max` | Instancias mínimas y máximas del grupo (2 y 4) |
| `scaling_cpu_target` | CPU promedio que mantiene el autoescalado (50 %) |
| `backend_instance_type` | Tipo de instancia del backend (`t3.micro`) |
| `db_instance_class` | Clase de la base (`db.t4g.micro`); cambiarla reinicia la base unos minutos |
| `enable_read_replica=true` | Añade la réplica de lectura (la aplicación aún no la consulta) |
| `domain_name`, `domain_ready` | Dominio propio, en dos pasos |

El pool de conexiones de cada instancia (`DB_POOL_SIZE`) se calcula para que el máximo de instancias no pase el
límite de conexiones de la base: ver la salida `backend`. El disco de RDS crece solo hasta 100 GB.

GitHub Actions encuentra los servidores por su etiqueta `MikunaBackend`: no hay que copiar IDs de instancia, ni al
activar el autoescalado ni al pausar.

### Activar el autoescalado para pruebas o la exposición

Para que `pausa.ps1` no lo apague al encender, las variables van en un archivo (no se sube al repositorio):

```powershell
# El plan gratuito de AWS no permite subir la base: se deja db.t4g.micro.
Set-Content escalado.auto.tfvars "enable_scaling = true`nbackend_instance_type = `"c7i-flex.large`""
terraform plan -out tfplan    # revisar: crea balanceador y grupo, retira el servidor único y su IP
terraform apply tfplan        # 10 a 15 minutos; termina cuando hay 2 instancias sanas
```

Para volver al servidor único, borrar `escalado.auto.tfvars` y repetir `plan` y `apply`.
El sitio se publica en `https://mikuna.lostcampus.online`: `lostcampus.online` está en Namecheap y el subdominio se
delega con 4 registros NS (host `mikuna`) a la zona de Route 53 (salida `name_servers`). Si la zona se borra y se vuelve
a crear, esos 4 valores cambian y hay que actualizarlos en Namecheap.

## Observabilidad

Todo en CloudWatch (región Norte de Virginia); la salida `observabilidad` da los enlaces.

| Qué | Dónde | Contenido |
|-----|-------|-----------|
| Panel | Paneles → `Mikuna` | CloudFront, CPU, memoria y disco del backend, errores, autoescalado y balanceador (si está activo), RDS, Valkey (incluye aciertos de caché), estado de las alarmas y últimos errores |
| Registros | Grupos de registros → `/mikuna/backend` | Registro de Spring de cada instancia (`<id>`) y su primer arranque (`<id>-arranque`), 7 días. Se conservan aunque la instancia se borre |
| Métricas propias | Métricas → `Mikuna` | `mem_used_percent` y `disk_used_percent` (agente de CloudWatch) y `ErroresBackend` (líneas ERROR del registro) |
| Trazas | X-Ray → Trazas y Mapa de rastreo (servicio `mikuna-backend`) | Cada petición al backend con sus consultas a RDS y Valkey y sus llamadas a Stripe, Cloudinary y Gemini |
| Alarmas | Alarmas → `mikuna-*` | 9: errores 5xx del sitio, CPU, memoria y errores del backend, instancia caída o sin instancias sanas, CPU, conexiones y disco de RDS, memoria de Valkey |
| Avisos | Tema SNS `mikuna-alertas` | Por correo si `alert_email` tiene valor (en un `*.auto.tfvars`, que no se sube). Hay que confirmar la suscripción desde el correo |

Consulta útil en Logs Insights: `fields @timestamp, @logStream, @message | filter @message like / ERROR / | sort @timestamp desc`.
Las métricas de la aplicación (`/actuator/metrics`) solo las ve un administrador y no se envían a CloudWatch.

**Trazas.** El agente de Java de AWS (OpenTelemetry, v2.33.0) se carga al arrancar el backend y envía las trazas al
agente de CloudWatch de la misma máquina, que las pasa a X-Ray. Una copia verificada del agente está en
`s3://<bucket de artefactos>/backend/otel/`. Si no está o su suma no coincide, el backend arranca igual, sin trazas.
No se activa en `t3.micro`. Para apagarlas sin cambiar las máquinas: `enable_tracing = false`, `terraform apply` y
reiniciar el servicio `mikuna` en cada servidor (o volver a lanzar el workflow del backend).

**El archivo `terraform.tfstate` contiene contraseñas: no se sube ni se borra** mientras existan recursos.

## Pausar hasta la exposición

```powershell
.\pausa.ps1 pausar     # copia la base y borra lo que cobra por hora
.\pausa.ps1 encender   # lo vuelve a crear y restaura la base (20 a 30 minutos)
```

La dirección web y los datos se conservan. Los servidores nuevos arrancan con la última versión publicada
(`backend/latest.jar`): no hace falta tocar GitHub.

Para retirar todo: `terraform destroy`, y borrar a mano `/mikuna/secrets` y las copias `mikuna-pausa-*` en RDS.
