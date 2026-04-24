$ErrorActionPreference = "Stop"
$Here = Split-Path -Parent $MyInvocation.MyCommand.Path
$Root = Resolve-Path (Join-Path $Here "..")
$Venv = Join-Path $Root "backend\.venv"

$py = "python"
if (-not (Get-Command $py -ErrorAction SilentlyContinue)) {
    Write-Error "Python 3 not found. Install Python 3.10+ and re-run."
    exit 1
}

Write-Host "==> Creating virtualenv at $Venv"
& $py -m venv $Venv

$activate = Join-Path $Venv "Scripts\Activate.ps1"
. $activate

Write-Host "==> Upgrading pip"
python -m pip install --upgrade pip wheel

Write-Host "==> Installing backend requirements"
pip install -r (Join-Path $Root "backend\requirements.txt")

New-Item -ItemType Directory -Force -Path (Join-Path $Root "logs") | Out-Null
New-Item -ItemType Directory -Force -Path (Join-Path $Root "projects") | Out-Null

Write-Host ""
Write-Host "Install complete."
Write-Host "Run the backend with: ai-agent\scripts\run.ps1"
Write-Host "Then load ai-agent\extension\ as an unpacked extension in chrome://extensions"
