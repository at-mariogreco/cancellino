<#
    Cancellino - ricompone gli script dai file sorgente
    Copyleft 2026 Mario Greco - software libero, licenza GNU GPL v3 o successiva (vedi LICENSE).
    Codice scritto con Claude (Anthropic) su progetto, guida e prove dell'autore: vedi README.md.

    Sorgenti in sviluppo\parti:
      testa.ps1, motore.ps1, diagnostica.ps1, interfaccia.ps1  ->  Cancellino.ps1
      pulizia.ps1                                              ->  Pulizia-Utenti.ps1
      comune.ps1   funzioni condivise: inserite in motore.ps1 e in pulizia.ps1
                   al posto della riga #@COMUNE@ (una sola fonte, nessun doppione da tenere allineato)
    Gli script vengono scritti nella cartella del programma (quella sopra sviluppo), in ASCII
    con a capo di Windows, e controllati con il lettore di PowerShell.
    Uso: powershell -NoProfile -ExecutionPolicy Bypass -File sviluppo\Componi.ps1
#>
$ErrorActionPreference = 'Stop'
$parti = Join-Path $PSScriptRoot 'parti'
$dest  = Split-Path $PSScriptRoot -Parent

function Leggi([string]$Nome) { ([IO.File]::ReadAllText((Join-Path $parti $Nome))) -replace "`r`n", "`n" }
$comune = (Leggi 'comune.ps1').TrimEnd("`n")
function Inserisci-Comune([string]$Testo) {
    $righe = $Testo -split "`n"
    $n = @($righe | Where-Object { $_ -eq '#@COMUNE@' }).Count
    if ($n -ne 1) { throw "segnaposto #@COMUNE@ trovato $n volte (deve essere 1)" }
    return (($righe | ForEach-Object { if ($_ -eq '#@COMUNE@') { $comune } else { $_ } }) -join "`n")
}

$uscite = [ordered]@{
    'Cancellino.ps1'     = (Leggi 'testa.ps1') + (Inserisci-Comune (Leggi 'motore.ps1')) + (Leggi 'diagnostica.ps1') + (Leggi 'interfaccia.ps1')
    'Pulizia-Utenti.ps1' = Inserisci-Comune (Leggi 'pulizia.ps1')
}
foreach ($nome in $uscite.Keys) {
    $testo = $uscite[$nome] -replace "`n", "`r`n"
    if ($testo -match '[^\x00-\x7F]') { throw "$($nome): contiene caratteri non ASCII" }
    $tok = $null; $err = $null
    [void][System.Management.Automation.Language.Parser]::ParseInput($testo, [ref]$tok, [ref]$err)
    if ($err.Count -gt 0) {
        foreach ($e in $err) { Write-Host ("  {0} riga {1}: {2}" -f $nome, $e.Extent.StartLineNumber, $e.Message) -ForegroundColor Red }
        throw "$($nome): errori di sintassi, file non scritto"
    }
    [IO.File]::WriteAllText((Join-Path $dest $nome), $testo, (New-Object Text.ASCIIEncoding))
    Write-Host "  OK  $nome" -ForegroundColor Green
}
