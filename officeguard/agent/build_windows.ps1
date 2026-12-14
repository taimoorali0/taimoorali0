# Builds dist\officeguard\officeguard.exe and dist\OfficeGuard-Setup-<version>.exe (run on Windows).
$ErrorActionPreference = "Stop"
Set-Location $PSScriptRoot
python -m pip install -r requirements-dev.txt
$version = (python -c "import officeguard_agent; print(officeguard_agent.__version__)").Trim()
python -m PyInstaller --noconfirm --clean --onedir --noconsole --name officeguard `
  --hidden-import pystray._win32 --hidden-import win32timezone --collect-submodules officeguard_agent `
  run_agent.py
$iscc = "${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe"
if (!(Test-Path $iscc)) { choco install innosetup -y --no-progress; }
& $iscc "/DAppVersion=$version" installer\OfficeGuard.iss
Write-Output "Built dist\OfficeGuard-Setup-$version.exe"
