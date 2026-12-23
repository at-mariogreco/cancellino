@echo off
rem Cancellino - avvio della finestra (chiede da solo i permessi di amministratore)
rem Copyleft 2026 Mario Greco - software libero, licenza GNU GPL v3 o successiva (vedi LICENSE)
start "" powershell.exe -NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File "%~dp0Cancellino.ps1"
