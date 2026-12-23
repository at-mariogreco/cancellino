
# =====================================================================
#  INTERFACCIA: la finestra principale e' in gui\Finestra.ps1 (WPF); qui il suo avvio
# =====================================================================
. $Motore

# ------------------------------------------------------------------ servizi per la finestra
$TestoMotore = $Motore.ToString()   # il motore come testo: si esegue nei runspace delle operazioni
# La finestra gira dalla cartella installata?
function Test-PannelloInstallato { [IO.Path]::GetFullPath($Sorgente).TrimEnd('\') -eq $Base }
# Alla chiusura: libera il blocco "una finestra alla volta"; dopo la disinstallazione elimina la
# cartella se qualche file era in uso; dopo l'installazione riapre Cancellino da C:\Cancellino
# (gia' come amministratore, quindi senza nuova richiesta UAC).
function Fine-Pannello {
    try { $mutex.ReleaseMutex() } catch { }
    try { $mutex.Dispose() } catch { }
    if ($script:Rimuovi -and (Test-Path $Base)) {
        try { Start-Process cmd.exe -WorkingDirectory $env:SystemRoot -WindowStyle Hidden -ArgumentList "/c ping -n 4 127.0.0.1 >nul & rd /s /q `"$Base`"" } catch { }
    }
    if ($script:Riapri) {
        try {
            Start-Process $PsExe -WorkingDirectory $Base -WindowStyle Hidden -ArgumentList "-NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File `"$Base\Cancellino.ps1`""
            Scrivi-Registro "Cancellino riaperto da $Base"
        } catch { Scrivi-Registro "ERRORE nella riapertura di Cancellino: $($_.Exception.Message)" }
    }
}

# ------------------------------------------------------------------ finestra principale
# gui\Finestra.ps1 (con gui\Finestra.xaml): se manca o non si apre, si spiega cosa fare e si esce.
$FileFinestra = Join-Path $Sorgente 'gui\Finestra.ps1'
$FinestraMostrata = $false
try {
    if (-not (Test-Path -LiteralPath $FileFinestra)) { throw "manca il file $FileFinestra" }
    . $FileFinestra
} catch {
    $msg = $_.Exception.Message
    Scrivi-Registro "ERRORE finestra: $msg"
    if (-not $FinestraMostrata) { Fine-Pannello }   # (a finestra aperta lo ha gia' fatto la finestra)
    Add-Type -AssemblyName PresentationFramework
    [void][System.Windows.MessageBox]::Show(("Cancellino non si e' aperto.`n`n$msg`n`n" +
        "Controlla che la cartella gui sia completa (Finestra.ps1 e Finestra.xaml), oppure scarica di nuovo il pacchetto. " +
        "Per segnalare il problema: Cancellino-Debug.bat crea un rapporto sul desktop."), 'Cancellino', 'OK', 'Error')
    exit 1
}
exit 0
