@echo off
REM Run as Administrator. Builds the agent and registers it to start at boot as SYSTEM.
cd /d %~dp0
pip install -r requirements.txt pyinstaller
pyinstaller --onefile --noconsole --name officeguard agent.py
if not exist "C:\Program Files\OfficeGuard" mkdir "C:\Program Files\OfficeGuard"
copy /Y dist\officeguard.exe "C:\Program Files\OfficeGuard\"
copy /Y config.json "C:\Program Files\OfficeGuard\"
schtasks /Create /F /TN "OfficeGuard Agent" /SC ONLOGON /RL HIGHEST /TR "\"C:\Program Files\OfficeGuard\officeguard.exe\""
schtasks /Run /TN "OfficeGuard Agent"
echo Installed.
