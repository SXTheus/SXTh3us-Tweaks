@echo off
rem SXTh3us Tweaks - de dois cliques neste arquivo. Ele precisa ficar na mesma pasta do SXTh3us-Tweaks.ps1.
if not exist "%~dp0SXTh3us-Tweaks.ps1" (
    echo SXTh3us-Tweaks.ps1 nao encontrado nesta pasta.
    pause
    exit /b 1
)
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0SXTh3us-Tweaks.ps1"
