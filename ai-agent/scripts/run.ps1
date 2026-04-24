$ErrorActionPreference = "Stop"
$Here = Split-Path -Parent $MyInvocation.MyCommand.Path
$Root = Resolve-Path (Join-Path $Here "..")
$Venv = Join-Path $Root "backend\.venv"

if (-not (Test-Path $Venv)) {
    Write-Host "No virtualenv found. Running install first..."
    & (Join-Path $Here "install.ps1")
}

$activate = Join-Path $Venv "Scripts\Activate.ps1"
. $activate

$AgentHost = if ($env:HOST) { $env:HOST } else { "127.0.0.1" }
$AgentPort = if ($env:PORT) { $env:PORT } else { "8765" }

Set-Location $Root
Write-Host "==> Starting backend at http://$AgentHost`:$AgentPort"
python -m uvicorn backend.server:app --host $AgentHost --port $AgentPort
