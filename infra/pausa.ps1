# Pausa o reanuda Mikuna en AWS. Requiere haber ejecutado antes: aws login
param(
  [Parameter(Mandatory)][ValidateSet('pausar', 'encender')][string]$Accion,
  [switch]$SinPreguntar
)
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
$estado = Join-Path $PSScriptRoot 'pausa.auto.tfvars'

# El perfil "terraform" renueva solo las credenciales temporales de aws login.
aws configure set credential_process 'aws configure export-credentials --profile default --format process' --profile terraform
aws configure set region us-east-1 --profile terraform
$env:AWS_PROFILE = 'terraform'

function Save-State([bool]$paused, [string]$snapshot) {
  $texto = "paused = $($paused.ToString().ToLower())`ndb_snapshot = `"$snapshot`"`n"
  [IO.File]::WriteAllText($estado, $texto)
}

if ($Accion -eq 'pausar') {
  $copia = 'mikuna-pausa-' + (Get-Date -Format 'yyyyMMdd-HHmm')
  aws rds create-db-snapshot --db-instance-identifier mikuna-db --db-snapshot-identifier $copia --query 'DBSnapshot.Status'
  if ($LASTEXITCODE -ne 0) { throw 'No se pudo copiar la base (ya esta en pausa?). No se borro nada.' }
  aws rds wait db-snapshot-available --db-snapshot-identifier $copia
  if ($LASTEXITCODE -ne 0) { throw 'La copia no termino. No se borro nada.' }
  Save-State $true $copia
} else {
  if (-not (Test-Path $estado)) { throw 'No hay ninguna pausa registrada.' }
  $copia = [regex]::Match((Get-Content $estado -Raw), 'db_snapshot = "([^"]*)"').Groups[1].Value
  Save-State $false $copia
}

$opciones = @()
if ($SinPreguntar) { $opciones += '-auto-approve' }
terraform apply @opciones
