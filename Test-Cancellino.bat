@echo off
rem Cancellino - prove automatiche: non installa nulla e non modifica Windows
rem Copyleft 2026 Mario Greco - software libero, licenza GNU GPL v3 o successiva (vedi LICENSE)
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Test-Cancellino.ps1"
pause
