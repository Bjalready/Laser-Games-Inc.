@echo off
title American Laser Games - Fedora Remix Launcher
cd /d "%~dp0"

if not exist "American Laser Games.ps1" (
    echo [ERREUR] Le fichier ALG.ps1 est introuvable dans : %~dp0
    pause
    exit /b 1
)

start "" /b powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -STA -File "%~dp0American Laser Games.ps1"
exit /b 0
