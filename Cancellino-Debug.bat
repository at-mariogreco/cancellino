@echo off
rem Cancellino - diagnostica: crea sul desktop un rapporto TXT per segnalare problemi (non modifica nulla)
rem Copyleft 2026 Mario Greco - software libero, licenza GNU GPL v3 o successiva (vedi LICENSE)
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Cancellino.ps1" -Diagnostica
