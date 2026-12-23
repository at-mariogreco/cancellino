
# =====================================================================
#  DIAGNOSTICA (Cancellino-Debug.bat): rapporto TXT per lo sviluppo
#  Nomi degli utenti e parti dei SID vengono resi anonimi.
# =====================================================================
if ($Diagnostica) {
    . $Motore
    Add-Type -AssemblyName System.Drawing
    $ErrorActionPreference = 'Continue'
    $righe = New-Object System.Collections.Generic.List[string]
    function Riga([string]$t = '') { $righe.Add($t) }   # non 'R': in PowerShell R e' l'alias di Invoke-History
    function Titolo([string]$t) { Riga ''; Riga ('=' * 70); Riga "  $t"; Riga ('=' * 70) }
    function Prova([string]$nome, [scriptblock]$blocco) {
        Write-Host "  - $nome"
        try { & $blocco } catch { Riga "!! ERRORE in '$nome': $($_.Exception.Message)" }
    }
    Write-Host ''
    Write-Host '  CANCELLINO - DIAGNOSTICA' -ForegroundColor Cyan
    Write-Host '  Raccolta delle informazioni (qualche secondo)...'

    Titolo 'GENERALE'
    Prova 'Generale' {
        $os = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
        Riga "Data:            $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')"
        Riga "Cancellino:      $VersioneCancellino   (avviato da: $Sorgente)"
        $nomeOs = $os.ProductName; if ([Environment]::OSVersion.Version.Build -ge 22000) { $nomeOs = $nomeOs -replace 'Windows 10', 'Windows 11' }   # il registro dice ancora "Windows 10" anche su 11
        Riga "Windows:         $nomeOs - $($os.DisplayVersion) - build $($os.CurrentBuild).$($os.UBR) - EditionID $($os.EditionID)"
        Riga "PowerShell:      $($PSVersionTable.PSVersion)   .NET: $((Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\NET Framework Setup\NDP\v4\Full' -ErrorAction SilentlyContinue).Release)"
        Riga "Computer:        $env:COMPUTERNAME"
        Riga "Installato in:   $(Test-Path $Base) ($Base)   Pulizia-Utenti.ps1: $(Test-Path $Pulizia)"
        Riga "Versione installata: $(Get-VersioneInstallata)   (questo pacchetto: $Versione)"
        foreach ($cart in $Base, $Pubblico) {
            if (Test-Path $cart) {
                Riga "Permessi $($cart):"
                # la prima voce e' sulla stessa riga del percorso: lo si toglie
                & icacls.exe $cart 2>&1 | ForEach-Object { ("$_".Replace($cart, '').Trim()) -replace ('^' + [regex]::Escape($env:COMPUTERNAME) + '\\[^:]+'), 'PC\account-locale' } | Where-Object { $_ -and $_ -notmatch 'Elaborat|Successfully' } | ForEach-Object { Riga "  $_" }
            }
        }
        Riga "Permessi verificati:  $(Test-Permessi)"
        $ns = Test-NonSupportato
        Riga "Non supportato:       $(if ($ns) { $ns } else { 'no' })"
        Riga "Amministratori riconosciuti: $((Get-SidAmministratori).Count)"
        Riga "Font icone:      $((New-Object System.Drawing.Text.InstalledFontCollection).Families.Name -contains 'Segoe MDL2 Assets')"
    }

    Titolo 'STATO (come lo vede il pannello)'
    Prova 'Stato' {
        $s = Get-Stato $true
        Riga "Stato:           $($s.Stato)"
        foreach ($k in $s.Controlli.Keys) { Riga ("  [{0}] {1}" -f $(if ($s.Controlli[$k]) { 'OK' } else { 'XX' }), $k) }
        Riga "Impostazioni:    [$($s.Impostazioni.Colore)] $($s.Impostazioni.Testo)"
        Riga "Siti bloccati:   [$($s.Siti.Colore)] $($s.Siti.Testo)"
        Riga "DNS:             [$($s.Dns.Colore)] $($s.Dns.Testo)"
        Riga "Spazio C:        $($s.Libero)   Documenti utenti: $($s.Documenti)   Ultima pulizia: $($s.Ultima)"
    }

    Titolo 'LAVORO IN BACKGROUND (stessa tecnica della finestra)'
    Prova 'Runspace' {
        $rs = [runspacefactory]::CreateRunspace(); $rs.Open()
        $ps = [powershell]::Create(); $ps.Runspace = $rs
        [void]$ps.AddScript("`$ErrorActionPreference = 'Stop'`n" + $Motore.ToString() + "`nGet-Stato `$false")
        $inp = New-Object 'System.Management.Automation.PSDataCollection[psobject]'; $inp.Complete()
        $out = New-Object 'System.Management.Automation.PSDataCollection[psobject]'
        $h = $ps.BeginInvoke($inp, $out)
        $t0 = Get-Date
        while (-not $h.IsCompleted -and ((Get-Date) - $t0).TotalSeconds -lt 120) { Start-Sleep -Milliseconds 200 }
        $finito = $h.IsCompleted
        if ($finito) { try { [void]$ps.EndInvoke($h) } catch { Riga "Errore EndInvoke: $($_.Exception.InnerException.Message)" } }
        else { Riga 'TIMEOUT: lettura dello stato non conclusa in 120 s (interrotta)'; [void]$ps.BeginStop($null, $null) }
        Riga "Durata:          $([int]((Get-Date) - $t0).TotalSeconds) s   uscite: $($out.Count)   errori: $($ps.Streams.Error.Count)"
        foreach ($e in $ps.Streams.Error) { Riga "  errore: $($e.Exception.Message)" }
        foreach ($o in $out) {
            if ($null -eq $o) { Riga '  uscita nulla'; continue }
            $tipo = if ($o -is [string]) { 'testo' } else { $o.psobject.TypeNames[0] }
            Riga "  uscita ($tipo): Tipo=$($o.Tipo) Stato=$($o.Stato) Controlli=$(@($o.Controlli.Keys).Count)"
        }
        if ($finito) { $ps.Dispose(); $rs.Close() }
    }

    Titolo 'CRITERI PER I NON AMMINISTRATORI'
    Prova 'Registry.pol' {
        Riga "File:            $NonAdmPol   esiste: $(Test-Path $NonAdmPol)"
        if (Test-Path $NonAdmPol) {
            $voci = Leggi-RegistryPol $NonAdmPol
            $nomi = Nomi-Blocchi
            foreach ($v in $voci) {
                $d = if ($v.Tipo -eq 4 -and $v.Dati.Length -ge 4) { [BitConverter]::ToUInt32($v.Dati, 0) } else { Testo-Voce $v }
                $chi = if (Test-VoceNostra $v $nomi) { 'C' } else { '-' }
                Riga "  [$chi] $($v.Chiave)  |  $($v.Nome) = $d"
            }
            Riga "Voci lette: $($voci.Count)   ([C] = di Cancellino, [-] = di altri)   blocchi completi: $(Test-Blocchi)"
            Riga "Copia dei criteri originali: $(Test-Path $FilePolBak)"
        }
        Riga ''
        Riga "gpt.ini ($NonAdmGpt):"
        if (Test-Path $NonAdmGpt) { Get-Content $NonAdmGpt -Force | ForEach-Object { Riga "  $_" } } else { Riga '  (assente)' }
    }

    Titolo 'SCRIPT DI ARRESTO E AVVIO'
    Prova 'scripts.ini' {
        Riga "scripts.ini ($GpoScripts):"
        if (Test-Path $GpoScripts) { Get-Content $GpoScripts -Force | Where-Object { $_.Trim() } | ForEach-Object { Riga "  $_" } } else { Riga '  (assente)' }
        Riga "gpt.ini macchina ($GpoGpt):"
        if (Test-Path $GpoGpt) { Get-Content $GpoGpt -Force | ForEach-Object { Riga "  $_" } } else { Riga '  (assente)' }
        $k = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Group Policy\Scripts'
        foreach ($tipo in 'Startup', 'Shutdown') {
            $n = 0
            foreach ($sk in @(Get-ChildItem "$k\$tipo" -Recurse -ErrorAction SilentlyContinue)) {
                try { if ($sk.GetValue('Script')) { $n++; Riga "  $tipo applicato: $($sk.GetValue('Script')) $($sk.GetValue('Parameters'))" } } catch { }
            }
            Riga "Script $tipo applicati da Windows (registro): $n"
        }
        Riga "Script registrati (voce esatta): $(Test-ScriptRegistrati)"
        Riga "PAUSA: $(Test-Path $FilePausa)   PULIZIA-OK: $(if (Test-Path $FileOk) { Get-Content $FileOk -TotalCount 1 } else { 'assente' })   ULTIMA-PULIZIA: $(if (Test-Path $FileUltima) { Get-Content $FileUltima -TotalCount 1 } else { 'mai' })"
    }

    Titolo 'REQUISITI E IMPOSTAZIONI DI SISTEMA'
    Prova 'Requisiti' {
        Riga "HibernateEnabled:              $((Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Power' -ErrorAction SilentlyContinue).HibernateEnabled)"
        Riga "Coperchio (CA, batteria):      $((Get-AzioneCoperchio) -join ', ')   (3 = arresta)"
        Riga 'Uscita di powercfg per il coperchio:'
        & powercfg.exe /qh SCHEME_CURRENT $GuidPulsanti $GuidCoperchio 2>&1 | ForEach-Object { Riga "  $_" }
        Riga "Copia valori originali requisiti: $(Test-Path $FileReqBak)   sistema: $(Test-Path $FileSisBak)"
        foreach ($i in $ImpRequisiti + $ImpSistema) {
            Riga ("{0,-30} {1}  (atteso {2})" -f $i.Nome, (Get-ItemProperty -Path $i.Chiave -ErrorAction SilentlyContinue).($i.Nome), $i.Valore)
        }
    }

    Titolo 'SERVIZI'
    Prova 'Servizi' {
        $s = Leggi-Siti
        Riga "siti-bloccati.txt: domini $($s.Domini.Count), errori $($s.Errori.Count), vuoto $($s.Vuoto)"
        foreach ($e in $s.Errori) { Riga "  $e" }
        Riga "Sezione nel file hosts: $(Test-SitiApplicati)   domini nella sezione: $(@(Domini-Hosts).Count)   uguale al file: $(Test-SitiCorrispondono)"
        $d = Leggi-Dns
        Riga "dns.txt: IPv4 '$($d.V4 -join ', ')'  IPv6 '$($d.V6 -join ', ')'  errori $($d.Errori.Count)  vuoto $($d.Vuoto)"
        foreach ($e in $d.Errori) { Riga "  $e" }
        Riga "Copia DNS originali: $(Test-Path $FileDnsBak)"
        if (Test-Path $FileDnsBak) { Get-Content $FileDnsBak | ForEach-Object { Riga "  $_" } }
        foreach ($sc in (Get-SchedeRete)) {
            $dns = @((Get-DnsClientServerAddress -InterfaceIndex $sc.ifIndex -ErrorAction SilentlyContinue).ServerAddresses)
            Riga ("  scheda '{0}' ({1}): DNS attuali {2}  statici v4 '{3}'  v6 '{4}'" -f $sc.Name, $sc.Status, ($dns -join ', '), (DnsStatici "$($sc.InterfaceGuid)" 'Tcpip'), (DnsStatici "$($sc.InterfaceGuid)" 'Tcpip6'))
        }
    }

    Titolo 'IMPOSTAZIONI.TXT'
    Prova 'Verifica impostazioni' {
        $v = Verifica-Impostazioni
        Riga "  [$($v.Colore)] $($v.Testo)"
        Riga "  Ultima versione valida (usata se il file ha errori): $(Test-Path (Join-Path $Dati 'impostazioni-valide.txt'))"
    }

    $anonimi = @{}
    Titolo 'PROFILI DEGLI UTENTI STANDARD'
    Prova 'Profili' {
        $n = 0
        foreach ($pr in (Get-ProfiliStandard (Get-SidAmministratoriCerti))) {
            $p = $pr.Percorso; $n++; $nome = $pr.Nome; $anonimi[$nome] = "utente$n"
            $conta = { param($c) if (Test-Path -LiteralPath (Join-Path $p $c)) { @(Get-ChildItem -LiteralPath (Join-Path $p $c) -Force -ErrorAction SilentlyContinue).Count } else { '-' } }
            Riga ("  {0}: Desktop {1} el., Download {2} el., Temp {3} el., Documenti {4} el." -f $nome, (& $conta 'Desktop'), (& $conta 'Downloads'), (& $conta 'AppData\Local\Temp'), (& $conta 'Documents'))
        }
        Riga "Profili standard: $n"
        $sess = @(Get-SessioniStandard)
        Riga "Sessioni standard aperte ora: $($sess.Count)"
    }

    Titolo 'EVENTI RECENTI DEI CRITERI DI GRUPPO (avvisi ed errori)'
    Prova 'Eventi' {
        Get-WinEvent -LogName 'Microsoft-Windows-GroupPolicy/Operational' -MaxEvents 300 -ErrorAction SilentlyContinue |
            Where-Object { $_.Level -le 3 } | Select-Object -First 15 |
            ForEach-Object { Riga ("  {0}  [{1}] {2}" -f $_.TimeCreated.ToString('yyyy-MM-dd HH:mm'), $_.Id, (($_.Message -split "`n")[0]).Trim()) }
    }

    Titolo 'REGISTRO DI CANCELLINO (ultime 60 righe)'
    Prova 'Registro' {
        if (Test-Path $Registro) { Get-Content $Registro -Tail 60 -Encoding UTF8 | ForEach-Object { Riga "  $_" } } else { Riga '  (vuoto)' }
    }

    # --- anonimizzazione: nomi utente e parte centrale dei SID ---
    $testo = $righe -join "`r`n"
    try {
        $n = 0
        foreach ($m in (Get-LocalGroupMember -SID 'S-1-5-32-544' -ErrorAction Stop)) {
            $nome = "$($m.Name)".Split('\')[-1]
            if ($nome -and -not $anonimi.ContainsKey($nome)) { $n++; $anonimi[$nome] = "amministratore$n" }
        }
    } catch { }
    $testo = [regex]::Replace($testo, '(eliminato dalla radice di C:) .+', '$1 (nome omesso)')
    foreach ($nome in $anonimi.Keys) { $testo = [regex]::Replace($testo, "\b$([regex]::Escape($nome))\b", $anonimi[$nome], 'IgnoreCase') }
    $testo = [regex]::Replace($testo, 'S-1-5-21-\d+-\d+-\d+', 'S-1-5-21-x-x-x')

    $file = Join-Path ([Environment]::GetFolderPath('Desktop')) ("Cancellino-diagnostica-{0}.txt" -f (Get-Date -Format 'yyyyMMdd-HHmm'))
    [IO.File]::WriteAllText($file, $testo, (New-Object Text.UTF8Encoding $true))
    Write-Host ''
    Write-Host "  Rapporto creato sul desktop:" -ForegroundColor Green
    Write-Host "  $file"
    Write-Host '  Nomi di utenti e amministratori sostituiti (utente1, amministratore1...).'
    Write-Host '  Restano nome del PC e indirizzi di rete: rileggilo prima di inviarlo.'
    Start-Process notepad.exe "`"$file`""
    Write-Host ''
    Read-Host '  Premi INVIO per chiudere' | Out-Null
    exit
}
