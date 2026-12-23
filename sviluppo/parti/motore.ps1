$Motore = {
    # ================================================================= costanti
    $Versione   = '0.8 beta'                                  # versione di questo pacchetto (anche in testa.ps1)
    $Base       = 'C:\Cancellino'
    $Dati       = Join-Path $Base 'dati'
    $FilePausa  = Join-Path $Dati 'PAUSA'
    $FileOk     = Join-Path $Dati 'PULIZIA-OK'
    $Registro   = Join-Path $Dati 'registro.txt'
    $FileDnsBak = Join-Path $Dati 'dns-originali.txt'
    $FileReqBak = Join-Path $Dati 'requisiti-originali.txt'
    $FileSisBak = Join-Path $Dati 'sistema-originali.txt'
    $FilePolBak = Join-Path $Dati 'criteri-originali.pol'
    $FileUltima = Join-Path $Dati 'ULTIMA-PULIZIA'
    $FileVersione = Join-Path $Dati 'VERSIONE'
    $FileImp    = Join-Path $Base 'impostazioni.txt'
    $FileSiti   = Join-Path $Base 'siti-bloccati.txt'
    $FileDns    = Join-Path $Base 'dns.txt'
    $FileCollegamenti = Join-Path $Base 'collegamenti.txt'
    $CartellaIconeCollegamenti = Join-Path $Base 'pubblico\icone'   # leggibile dagli studenti (l'icona del collegamento)
    $Pubblico   = Join-Path $Base 'pubblico'
    $Sfondo     = Join-Path $Pubblico 'sfondo.png'
    $Pulizia    = Join-Path $Base 'Pulizia-Utenti.ps1'
    $FileHosts  = Join-Path $env:SystemRoot 'System32\drivers\etc\hosts'
    $PsExe      = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    $GpoDir     = Join-Path $env:SystemRoot 'System32\GroupPolicy'
    $GpoScripts = Join-Path $GpoDir 'Machine\Scripts\scripts.ini'
    $GpoGpt     = Join-Path $GpoDir 'gpt.ini'
    $NonAdmDir  = Join-Path $env:SystemRoot 'System32\GroupPolicyUsers\S-1-5-32-545'
    $NonAdmPol  = Join-Path $NonAdmDir 'User\Registry.pol'
    $NonAdmGpt  = Join-Path $NonAdmDir 'gpt.ini'
    $CseScript  = '[{42B5FAAE-6536-11D2-AE5A-0000F87571E3}{40B6664F-4972-11D1-A7CA-0000F87571E3}]'
    $CseRegistro = '[{35378EAC-683F-11D2-A89A-00C04FBBCFA2}{D02B1F73-3407-48AE-BA88-E8213C6761F1}]'
    $InizioHosts = '# BEGIN CANCELLINO'
    $FineHosts   = '# END CANCELLINO'
    $ChiaveSegno = 'Software\Policies\Cancellino'
    $DominiMicrosoft = @('microsoft.com', 'windows.com', 'windowsupdate.com', 'live.com', 'office.com',
                         'office.net', 'microsoftonline.com', 'msftconnecttest.com', 'bing.com', 'msn.com')

    # ================================================================= servizio
    function Scrivi-Registro([string]$Testo) {
        try {
            if (-not (Test-Path $Dati)) { New-Item -ItemType Directory -Path $Dati -Force | Out-Null }
            Add-Content -Path $Registro -Value ('{0}  [{1}]  {2}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $env:COMPUTERNAME, $Testo) -Encoding UTF8
        } catch { }
    }
    function Passo([string]$Testo) { Write-Output "PASSO|$Testo"; Scrivi-Registro $Testo }
    function Avviso([string]$Testo) { Write-Output "AVVISO|$Testo"; Scrivi-Registro "AVVISO: $Testo" }

    function Scrivi-Nascosto([string]$Percorso, [byte[]]$Byte) {
        $dir = Split-Path $Percorso -Parent
        if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
        $nascosto = $false
        if (Test-Path -LiteralPath $Percorso) {
            $f = Get-Item -LiteralPath $Percorso -Force
            $nascosto = [bool]($f.Attributes -band [IO.FileAttributes]::Hidden)
            $f.Attributes = [IO.FileAttributes]::Normal
        }
        [IO.File]::WriteAllBytes($Percorso, $Byte)
        if ($nascosto) { (Get-Item -LiteralPath $Percorso -Force).Attributes = [IO.FileAttributes]::Hidden }
    }
    # Comando di Windows con controllo dell'esito: se fallisce, errore con il suo messaggio
    function Esegui-Nativo([string]$Exe, [string[]]$Argomenti) {
        $o = & $Exe @Argomenti 2>&1
        if ($LASTEXITCODE -ne 0) {
            throw "$([IO.Path]::GetFileNameWithoutExtension($Exe)) $($Argomenti -join ' '): $(($o | Where-Object { "$_".Trim() }) -join ' ')"
        }
    }
    # Valori del registro: lettura (o $null) e scrittura DWORD creando la chiave se manca
    function Leggi-Valore([string]$Chiave, [string]$Nome) { (Get-ItemProperty -Path $Chiave -ErrorAction SilentlyContinue).$Nome }
    function Scrivi-Valore([string]$Chiave, [string]$Nome, $Valore, [string]$Tipo = 'DWord') {
        if (-not (Test-Path $Chiave)) { New-Item -Path $Chiave -Force | Out-Null }
        New-ItemProperty -Path $Chiave -Name $Nome -Value $Valore -PropertyType $Tipo -Force | Out-Null
    }
    # Tutte le voci di un elenco @{Chiave; Nome; Valore} hanno il valore indicato
    function Test-Valori($Elenco) {
        foreach ($i in $Elenco) { if ((Leggi-Valore $i.Chiave $i.Nome) -ne $i.Valore) { return $false } }
        return $true
    }
    function Testo-Byte([string]$Testo, [Text.Encoding]$Cod) {
        $pre = $Cod.GetPreamble(); $corpo = $Cod.GetBytes($Testo)
        return [byte[]]($pre + $corpo)
    }

    # ================================================================= funzioni in comune con Pulizia-Utenti.ps1
    # Get-SidAmministratori, Test-NonSupportato, Get-ProfiliStandard, Lungo, Attributi, Elimina-Elemento
#@COMUNE@

    # ================================================================= amministratori e sessioni
    function Get-SidAmministratoriCerti {
        $a = Get-SidAmministratori
        if ($a.Count -eq 0) { throw 'impossibile riconoscere gli amministratori di questo PC: operazione annullata per sicurezza' }
        return ,$a
    }

    function Get-SessioniStandard {
        $admin = Get-SidAmministratoriCerti
        $visti = @{}
        foreach ($p in @(Get-CimInstance Win32_Process -Filter "Name='explorer.exe'" -ErrorAction SilentlyContinue)) {
            try { $sid = (Invoke-CimMethod -InputObject $p -MethodName GetOwnerSid -ErrorAction Stop).Sid } catch { continue }
            if (-not $sid -or $admin.Contains($sid) -or $sid -notmatch '^S-1-5-21-') { continue }
            if ($visti.ContainsKey($p.SessionId)) { continue }
            $nome = try { (New-Object Security.Principal.SecurityIdentifier($sid)).Translate([Security.Principal.NTAccount]).Value.Split('\')[-1] } catch { $sid }
            $visti[$p.SessionId] = [pscustomobject]@{ Sessione = $p.SessionId; Sid = $sid; Nome = $nome }
        }
        return @($visti.Values)
    }

    function Chiudi-SessioniStandard {
        $sess = Get-SessioniStandard
        foreach ($s in $sess) {
            Passo "Chiudo la sessione di $($s.Nome)"
            & logoff.exe $s.Sessione 2>&1 | Out-Null
        }
        foreach ($s in $sess) {
            for ($i = 0; $i -lt 30 -and (Test-Path "Registry::HKEY_USERS\$($s.Sid)"); $i++) { Start-Sleep -Seconds 1 }
        }
    }

    # ================================================================= Registry.pol (criteri per i non amministratori)
    # Formato: "PReg", versione 1, poi voci [chiave;nome;tipo;dimensione;dati] in UTF-16LE.
    # Cancellino tocca solo le proprie voci: quelle di altri restano dove sono.
    $ProgrammiBloccati = @('powershell.exe', 'powershell_ise.exe', 'pwsh.exe', 'wt.exe', 'WindowsTerminal.exe', 'mmc.exe')
    $ChiaveDisallow = 'Software\Microsoft\Windows\CurrentVersion\Policies\Explorer\DisallowRun'

    # Legge un Registry.pol: elenco di voci @{ Chiave; Nome; Tipo (numero); Dati (byte) }
    function Leggi-RegistryPol([string]$Percorso) {
        $voci = New-Object System.Collections.Generic.List[object]
        if (-not (Test-Path -LiteralPath $Percorso)) { return ,$voci }
        $b = [IO.File]::ReadAllBytes($Percorso)
        if ($b.Length -lt 8 -or [Text.Encoding]::ASCII.GetString($b, 0, 4) -ne 'PReg') { throw "$Percorso non e' un file di criteri valido" }
        $u = [Text.Encoding]::Unicode
        $fine = {   # posizione dello 0 finale (UTF-16) di una stringa che inizia in $args[0]
            $f = $args[0]
            while ($f + 1 -lt $b.Length -and -not ($b[$f] -eq 0 -and $b[$f + 1] -eq 0)) { $f += 2 }
            $f
        }
        $i = 8
        while ($i + 1 -lt $b.Length) {
            if ($u.GetString($b, $i, 2) -ne '[') { throw "$Percorso`: formato non riconosciuto (byte $i)" }
            $i += 2
            $f = & $fine $i; $chiave = $u.GetString($b, $i, $f - $i); $i = $f + 4      # 0 finale e ;
            $f = & $fine $i; $nome   = $u.GetString($b, $i, $f - $i); $i = $f + 4
            $tipo = [BitConverter]::ToUInt32($b, $i); $i += 6
            $dim  = [int][BitConverter]::ToUInt32($b, $i); $i += 6
            if ($i + $dim + 2 -gt $b.Length) { throw "$Percorso`: voce troncata (byte $i)" }
            $dati = New-Object byte[] $dim
            [Array]::Copy($b, $i, $dati, 0, $dim); $i += $dim
            if ($u.GetString($b, $i, 2) -ne ']') { throw "$Percorso`: formato non riconosciuto (byte $i)" }
            $i += 2
            $voci.Add(@{ Chiave = $chiave; Nome = $nome; Tipo = $tipo; Dati = $dati })
        }
        return ,$voci
    }

    function Nuovo-RegistryPol($Voci) {
        $u = [Text.Encoding]::Unicode
        $ms = New-Object IO.MemoryStream
        $w = New-Object IO.BinaryWriter($ms)
        $w.Write([byte[]](0x50, 0x52, 0x65, 0x67))   # "PReg"
        $w.Write([uint32]1)
        foreach ($v in $Voci) {
            $w.Write($u.GetBytes('['))
            $w.Write($u.GetBytes($v.Chiave + [char]0)); $w.Write($u.GetBytes(';'))
            $w.Write($u.GetBytes($v.Nome + [char]0));   $w.Write($u.GetBytes(';'))
            $w.Write([uint32]$v.Tipo);                  $w.Write($u.GetBytes(';'))
            $w.Write([uint32]$v.Dati.Length);           $w.Write($u.GetBytes(';'))
            $w.Write([byte[]]$v.Dati)
            $w.Write($u.GetBytes(']'))
        }
        $w.Flush()
        return ,$ms.ToArray()
    }

    # Voce leggibile (Tipo DWORD/SZ, Valore) -> voce del file (Tipo numerico, Dati)
    function Voce-Pol($v) {
        if ($v.Tipo -eq 'SZ') { return @{ Chiave = $v.Chiave; Nome = $v.Nome; Tipo = 1; Dati = [Text.Encoding]::Unicode.GetBytes([string]$v.Valore + [char]0) } }
        return @{ Chiave = $v.Chiave; Nome = $v.Nome; Tipo = 4; Dati = [BitConverter]::GetBytes([uint32]$v.Valore) }
    }

    # Blocchi di Cancellino (i programmi vietati sono a parte: numerati dopo quelli di altri).
    # $Tutte: comprende lo sfondo anche se l'immagine non c'e' (serve a riconoscere le proprie voci).
    function Voci-Blocchi([bool]$Tutte = $false) {
        $exp = 'Software\Microsoft\Windows\CurrentVersion\Policies\Explorer'
        $sys = 'Software\Microsoft\Windows\CurrentVersion\Policies\System'
        $v = New-Object System.Collections.Generic.List[object]
        function Voce-Dword($k, $n, $val) { $v.Add(@{ Chiave = $k; Nome = $n; Tipo = 'DWORD'; Valore = $val }) }
        function Voce-Testo($k, $n, $val) { $v.Add(@{ Chiave = $k; Nome = $n; Tipo = 'SZ'; Valore = $val }) }
        Voce-Dword $exp 'NoControlPanel' 1
        Voce-Dword $exp 'NoRun' 1
        Voce-Dword $exp 'NoThemesTab' 1
        Voce-Dword $exp 'LockTaskbar' 1
        Voce-Dword $exp 'NoPinningToTaskbar' 1
        Voce-Dword $exp 'DisallowRun' 1
        Voce-Dword $sys 'DisableRegistryTools' 1
        Voce-Dword $sys 'DisableTaskMgr' 1
        Voce-Dword $sys 'DisableChangePassword' 1
        Voce-Dword $sys 'DisableLockWorkstation' 1
        if ($Tutte -or (Test-Path $Sfondo)) { Voce-Testo $sys 'Wallpaper' $Sfondo; Voce-Testo $sys 'WallpaperStyle' '4' }
        Voce-Dword 'Software\Microsoft\Windows\CurrentVersion\Policies\ActiveDesktop' 'NoChangingWallPaper' 1
        Voce-Dword 'Software\Policies\Microsoft\Windows\System' 'DisableCMD' 2
        Voce-Dword 'Software\Policies\Microsoft\MMC' 'RestrictToPermittedSnapins' 1
        foreach ($app in 'Word', 'Excel', 'PowerPoint') { Voce-Dword "Software\Policies\Microsoft\Office\16.0\$app\Security" 'VBAWarnings' 4 }
        Voce-Dword 'Software\Policies\Microsoft\WindowsStore' 'RemoveWindowsStore' 1
        Voce-Dword $ChiaveSegno 'Attivo' 1
        return ,$v.ToArray()
    }

    function Chiave-Voce($v) { ($v.Chiave + '|' + $v.Nome).ToLower() }
    function Testo-Voce($v) { if ($v.Tipo -eq 1 -or $v.Tipo -eq 2) { [Text.Encoding]::Unicode.GetString($v.Dati).TrimEnd([char]0) } else { '' } }
    # Voce di Cancellino: stessa chiave e nome di un blocco, oppure programma vietato della lista di Cancellino
    function Test-VoceNostra($v, $Nomi) {
        if ($v.Chiave -eq $ChiaveDisallow) { return ($ProgrammiBloccati -contains (Testo-Voce $v)) }
        return $Nomi.Contains((Chiave-Voce $v))
    }
    function Nomi-Blocchi {
        $h = New-Object System.Collections.Generic.HashSet[string]
        foreach ($v in (Voci-Blocchi $true)) { [void]$h.Add((Chiave-Voce $v)) }
        return ,$h
    }

    # gpt.ini: aggiunge l'estensione indicata e incrementa la versione
    # (Version = parte utente * 65536 + parte computer)
    function Aggiorna-Gpt([string]$Percorso, [string]$Chiave, [string]$Estensione, [int]$Passo) {
        $righe = if (Test-Path -LiteralPath $Percorso) { @(Get-Content -LiteralPath $Percorso -Force) } else { @('[General]') }
        $ext = $null; $ver = 0
        foreach ($r in $righe) {
            if ($r -match "^\s*$Chiave\s*=\s*(.*)$") { $ext = $matches[1].Trim() }
            if ($r -match '^\s*Version\s*=\s*(\d+)') { $ver = [long]$matches[1] }
        }
        $gruppi = @()
        if ($ext) { $gruppi = @([regex]::Matches($ext, '\[[^\]]+\]') | ForEach-Object { $_.Value }) }
        if ($gruppi -notcontains $Estensione) { $gruppi += $Estensione }
        $ext = ($gruppi | Sort-Object -Unique) -join ''
        $ver += $Passo
        $nuove = New-Object System.Collections.Generic.List[string]
        $okE = $false; $okV = $false
        foreach ($r in $righe) {
            if ($r -match "^\s*$Chiave\s*=") { $nuove.Add("$Chiave=$ext"); $okE = $true }
            elseif ($r -match '^\s*Version\s*=') { $nuove.Add("Version=$ver"); $okV = $true }
            else { $nuove.Add($r) }
        }
        if (-not $okE) { $nuove.Add("$Chiave=$ext") }
        if (-not $okV) { $nuove.Add("Version=$ver") }
        Scrivi-Nascosto $Percorso (Testo-Byte (($nuove -join "`r`n") + "`r`n") ([Text.Encoding]::Default))
    }

    function Test-SegnoBlocchi {
        try { return [bool](@(Leggi-RegistryPol $NonAdmPol) | Where-Object { $_.Chiave -eq $ChiaveSegno }) } catch { return $false }
    }
    # Tutti i blocchi presenti con il valore giusto (l'ultima voce vince, come in Windows)
    function Test-Blocchi {
        try { $att = Leggi-RegistryPol $NonAdmPol } catch { return $false }
        if ($att.Count -eq 0) { return $false }
        $valori = @{}
        foreach ($v in $att) { $valori[(Chiave-Voce $v)] = "$($v.Tipo):" + [Convert]::ToBase64String([byte[]]$v.Dati) }
        foreach ($v in (Voci-Blocchi)) {
            $p = Voce-Pol $v
            if ($valori[(Chiave-Voce $p)] -ne ("$($p.Tipo):" + [Convert]::ToBase64String([byte[]]$p.Dati))) { return $false }
        }
        $prog = @($att | Where-Object { $_.Chiave -eq $ChiaveDisallow } | ForEach-Object { Testo-Voce $_ })
        foreach ($x in $ProgrammiBloccati) { if ($prog -notcontains $x) { return $false } }
        return $true
    }

    function Imposta-Blocchi([bool]$Attivi) {
        $nomi = Nomi-Blocchi
        $attuali = Leggi-RegistryPol $NonAdmPol    # se il file e' illeggibile si ferma qui, senza toccarlo
        if (-not $Attivi -and -not (Test-Path -LiteralPath $NonAdmPol)) { return }
        # Rimozione ripetibile: senza copia degli originali e senza il segno "Cancellino attivo"
        # le voci con i nomi di Cancellino non sono sue (es. gia' rimesse da DISATTIVA): non si toccano.
        if (-not $Attivi -and -not (Test-Path -LiteralPath $FilePolBak) -and -not (Test-SegnoBlocchi)) { return }
        if ($Attivi -and -not (Test-SegnoBlocchi)) {
            # prima attivazione: copia dei criteri attuali, per rimettere le voci che Cancellino sostituisce
            if (Test-Path -LiteralPath $NonAdmPol) { Copy-Item -LiteralPath $NonAdmPol -Destination $FilePolBak -Force }
            else { Remove-Item $FilePolBak -Force -ErrorAction SilentlyContinue }
        }
        $nuove = New-Object System.Collections.Generic.List[object]
        foreach ($v in $attuali) { if (-not (Test-VoceNostra $v $nomi)) { $nuove.Add($v) } }
        if ($Attivi) {
            foreach ($v in (Voci-Blocchi)) { $nuove.Add((Voce-Pol $v)) }
            $usati = @($nuove | Where-Object { $_.Chiave -eq $ChiaveDisallow -and $_.Nome -match '^\d+$' } | ForEach-Object { [int]$_.Nome })
            $n = if ($usati.Count -gt 0) { ($usati | Measure-Object -Maximum).Maximum + 1 } else { 1 }
            foreach ($prog in $ProgrammiBloccati) { $nuove.Add((Voce-Pol @{ Chiave = $ChiaveDisallow; Nome = "$n"; Tipo = 'SZ'; Valore = $prog })); $n++ }
        } else {
            # voci di altri che Cancellino aveva sostituito: tornano com'erano
            foreach ($v in (Leggi-RegistryPol $FilePolBak)) { if (Test-VoceNostra $v $nomi) { $nuove.Add($v) } }
        }
        Scrivi-Nascosto $NonAdmPol (Nuovo-RegistryPol $nuove)
        Aggiorna-Gpt $NonAdmGpt 'gPCUserExtensionNames' $CseRegistro 65536
        if (-not $Attivi) { Remove-Item $FilePolBak -Force -ErrorAction SilentlyContinue }
    }

    # ================================================================= impostazioni di sistema
    $ImpSistema = @(
        @{ Chiave = 'HKLM:\SOFTWARE\Microsoft\Windows Script Host\Settings'; Nome = 'Enabled'; Valore = 0 },
        @{ Chiave = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\System'; Nome = 'AllowClipboardHistory'; Valore = 0 },
        @{ Chiave = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\System'; Nome = 'PublishUserActivities'; Valore = 0 },
        @{ Chiave = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\System'; Nome = 'UploadUserActivities'; Valore = 0 },
        @{ Chiave = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\Personalization'; Nome = 'NoChangingLockScreen'; Valore = 1 }
    )
    function Test-Sistema { Test-Valori $ImpSistema }
    # ATTIVA salva i valori originali (tipo compreso, o "assente"); DISATTIVA li rimette com'erano.
    # $EraAttivo: il segno "Cancellino attivo" era presente PRIMA dell'operazione (va letto prima di
    # Imposta-Blocchi, che lo scrive o lo toglie). ATTIVA salva gli originali solo se non era gia' attivo;
    # senza copia, DISATTIVA tocca i valori solo se era attivo e solo se sono ancora quelli di Cancellino.
    function Imposta-Sistema([bool]$Attive, [bool]$EraAttivo = $false) {
        if ($Attive) {
            # gia' attivo senza copia (installazione 1.0): gli originali non si conoscono piu', non si salva nulla
            if (-not (Test-Path $FileSisBak) -and -not $EraAttivo) {
                $righe = foreach ($i in $ImpSistema) {
                    $k = Get-Item -LiteralPath $i.Chiave -ErrorAction SilentlyContinue
                    $val = if ($k) { $k.GetValue($i.Nome, $null, 'DoNotExpandEnvironmentNames') } else { $null }
                    if ($null -eq $val) { "$($i.Chiave)|$($i.Nome)|assente|" } else { "$($i.Chiave)|$($i.Nome)|$($k.GetValueKind($i.Nome))|$val" }
                }
                Set-Content -Path $FileSisBak -Value @($righe) -Encoding UTF8
            }
            foreach ($i in $ImpSistema) { Scrivi-Valore $i.Chiave $i.Nome $i.Valore }
            return
        }
        if (-not (Test-Path $FileSisBak)) {
            if (-not $EraAttivo) { return }   # gia' ripristinate (o mai attivate): nulla da fare
            foreach ($i in $ImpSistema) {
                if ((Leggi-Valore $i.Chiave $i.Nome) -eq $i.Valore) { Remove-ItemProperty -Path $i.Chiave -Name $i.Nome -ErrorAction SilentlyContinue }
            }
            return
        }
        $orig = @{}
        foreach ($r in (Get-Content $FileSisBak -Encoding UTF8)) { $p = $r.Split('|', 4); if ($p.Count -eq 4) { $orig["$($p[0])|$($p[1])"] = $p } }
        foreach ($i in $ImpSistema) {
            $o = $orig["$($i.Chiave)|$($i.Nome)"]
            if (-not $o) { continue }   # voce non salvata: non si tocca
            if ($o[2] -ne 'assente') { Scrivi-Valore $i.Chiave $i.Nome $o[3] $o[2] }
            elseif (Test-Path $i.Chiave) {
                Remove-ItemProperty -Path $i.Chiave -Name $i.Nome -ErrorAction SilentlyContinue   # originale assente
            }
        }
        Remove-Item $FileSisBak -Force -ErrorAction Stop
    }

    # ================================================================= pausa della pulizia
    function Test-Pausa { Test-Path $FilePausa }
    function Imposta-Pausa([bool]$Pausa) {
        if ($Pausa) { Set-Content -Path $FilePausa -Value "Manutenzione dal $(Get-Date -Format 'dd/MM/yyyy HH:mm')" -Encoding UTF8 }
        else { Remove-Item $FilePausa -Force -ErrorAction SilentlyContinue }
    }

    # ================================================================= script di arresto e avvio
    function Leggi-ScriptsIni {
        $sez = [ordered]@{}
        if (-not (Test-Path -LiteralPath $GpoScripts)) { return $sez }
        $corr = $null
        foreach ($riga in (Get-Content -LiteralPath $GpoScripts -Force)) {
            $r = $riga.Trim()
            if ($r -match '^\[(.+)\]$') {
                $corr = $matches[1]
                if (-not $sez.Contains($corr)) { $sez[$corr] = New-Object System.Collections.Generic.List[object] }
                continue
            }
            if (-not $corr -or $r -notmatch '^(\d+)(CmdLine|Parameters)=(.*)$') { continue }
            $i = [int]$matches[1]; $campo = $matches[2]; $valore = $matches[3]
            while ($sez[$corr].Count -le $i) { $sez[$corr].Add(@{ CmdLine = ''; Parameters = '' }) }
            $sez[$corr][$i][$campo] = $valore
        }
        return $sez
    }
    function Scrivi-ScriptsIni($Sez) {
        $cart = Split-Path $GpoScripts -Parent
        foreach ($c in @($cart, (Join-Path $cart 'Startup'), (Join-Path $cart 'Shutdown'))) {
            if (-not (Test-Path $c)) { New-Item -ItemType Directory -Path $c -Force | Out-Null }
        }
        $sb = New-Object System.Text.StringBuilder
        [void]$sb.Append("`r`n")
        foreach ($nome in $Sez.Keys) {
            [void]$sb.Append("[$nome]`r`n")
            $i = 0
            foreach ($e in $Sez[$nome]) {
                if (-not $e.CmdLine) { continue }
                [void]$sb.Append("$($i)CmdLine=$($e.CmdLine)`r`n$($i)Parameters=$($e.Parameters)`r`n")
                $i++
            }
        }
        Scrivi-Nascosto $GpoScripts (Testo-Byte $sb.ToString() ([Text.Encoding]::Unicode))
    }
    function Parametri-Pulizia([string]$Fase) { "-NoProfile -ExecutionPolicy Bypass -File `"$Pulizia`" -Fase $Fase" }
    # Voce esatta (programma, percorso e parametri) sia all'avvio sia allo spegnimento
    function Test-ScriptRegistrati {
        $s = Leggi-ScriptsIni
        foreach ($coppia in @(@('Startup', 'Avvio'), @('Shutdown', 'Arresto'))) {
            if (-not $s.Contains($coppia[0])) { return $false }
            $atteso = Parametri-Pulizia $coppia[1]
            if (-not ($s[$coppia[0]] | Where-Object { $_.CmdLine -eq $PsExe -and $_.Parameters -eq $atteso })) { return $false }
        }
        return $true
    }
    function Test-ScriptPresenti {
        $s = Leggi-ScriptsIni
        foreach ($sezione in @($s.Keys)) { if ($s[$sezione] | Where-Object { $_.Parameters -match 'Pulizia-Utenti\.ps1' }) { return $true } }
        return $false
    }
    # Voci di scripts.ini senza quelle di Cancellino (le altre, anche di altri programmi, restano)
    function Senza-Pulizia($Voci) {
        $resto = New-Object System.Collections.Generic.List[object]
        foreach ($e in $Voci) { if ($e.Parameters -notmatch 'Pulizia-Utenti\.ps1') { $resto.Add($e) } }
        return ,$resto
    }
    function Salva-ScriptsIni($Sez) {
        Scrivi-ScriptsIni $Sez
        Aggiorna-Gpt $GpoGpt 'gPCMachineExtensionNames' $CseScript 1
        & gpupdate.exe /target:computer /force 2>&1 | Out-Null
    }
    function Rimuovi-Script {
        if (-not (Test-ScriptPresenti)) { return }
        $s = Leggi-ScriptsIni
        foreach ($sezione in @($s.Keys)) { $s[$sezione] = Senza-Pulizia $s[$sezione] }
        Salva-ScriptsIni $s
        Passo 'Script di arresto e avvio di Cancellino tolti dai Criteri di gruppo locali'
    }
    function Registra-Script {
        $s = Leggi-ScriptsIni
        foreach ($coppia in @(@('Startup', 'Avvio'), @('Shutdown', 'Arresto'))) {
            $resto = Senza-Pulizia $(if ($s.Contains($coppia[0])) { $s[$coppia[0]] } else { @() })
            $resto.Add(@{ CmdLine = $PsExe; Parameters = (Parametri-Pulizia $coppia[1]) })
            $s[$coppia[0]] = $resto
        }
        Salva-ScriptsIni $s
    }

    # ================================================================= requisiti
    $ImpRequisiti = @(
        @{ Chiave = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System'; Nome = 'DisableAutomaticRestartSignOn'; Valore = 1 },
        @{ Chiave = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System'; Nome = 'RunStartupScriptSync'; Valore = 1 }
    )
    # /qh mostra anche le impostazioni nascoste (su alcuni notebook il coperchio lo e')
    # GUID invece degli alias (SUB_BUTTONS, LIDACTION): funzionano in ogni lingua e versione
    $GuidPulsanti  = '4f971e89-eebd-4455-a8de-9e59040e7347'
    $GuidCoperchio = '5ca83367-6e45-459f-a27b-476b1d01c936'
    function Get-AzioneCoperchio([string]$Schema = 'SCHEME_CURRENT') {
        $out = (& powercfg.exe /qh $Schema $GuidPulsanti $GuidCoperchio 2>&1) -join "`n"
        $m = [regex]::Matches($out, '0x([0-9a-fA-F]{8})')
        if ($m.Count -lt 2) { return $null }
        return @([Convert]::ToInt32($m[$m.Count - 2].Groups[1].Value, 16), [Convert]::ToInt32($m[$m.Count - 1].Groups[1].Value, 16))
    }
    $ChiavePower = 'HKLM:\SYSTEM\CurrentControlSet\Control\Power'
    function Test-Requisiti {
        if (-not (Test-Valori $ImpRequisiti)) { return $false }
        if ((Leggi-Valore $ChiavePower 'HibernateEnabled') -ne 0) { return $false }
        $c = Get-AzioneCoperchio
        if (-not $c) { return $true }   # PC senza coperchio (o impostazione non leggibile): requisito non applicabile
        return ($c[0] -eq 3 -and $c[1] -eq 3)
    }
    function Get-Schemi { [regex]::Matches(((& powercfg.exe /list) -join "`n"), '[0-9a-fA-F]{8}-[0-9a-fA-F-]{27}') | ForEach-Object { $_.Value } | Select-Object -Unique }
    function Powercfg { Esegui-Nativo 'powercfg.exe' $args }
    # Azione del coperchio su tutti gli schemi di alimentazione. $Valore: scriptblock che, dato il GUID
    # dello schema, restituisce @(CA, CC). Lo schema attivo viene riapplicato perche' la modifica valga subito.
    function Imposta-Coperchi([scriptblock]$Valore) {
        $attivo = [regex]::Match(((& powercfg.exe /getactivescheme) -join ' '), '[0-9a-fA-F-]{36}').Value
        foreach ($g in (Get-Schemi)) {
            $v = & $Valore $g
            Powercfg /setacvalueindex $g $GuidPulsanti $GuidCoperchio $v[0]
            Powercfg /setdcvalueindex $g $GuidPulsanti $GuidCoperchio $v[1]
        }
        if ($attivo) { Powercfg /setactive $attivo }
    }
    function Imposta-Requisiti {
        foreach ($i in $ImpRequisiti) { Scrivi-Valore $i.Chiave $i.Nome $i.Valore }
        Powercfg /h off
        Imposta-Coperchi { @(3, 3) }
    }

    # Valori originali dei requisiti, salvati alla prima installazione e rimessi alla disinstallazione.
    # $Precedente: sul PC ci sono tracce di un Cancellino precedente (cartella cancellata a mano):
    # i valori uguali a quelli di Cancellino potrebbero essere suoi e non si salvano
    # (alla disinstallazione, per quei valori, si usano i predefiniti di Windows).
    function Salva-RequisitiOriginali([bool]$Precedente) {
        if (Test-Path $FileReqBak) { return }
        $righe = New-Object System.Collections.Generic.List[string]
        foreach ($i in $ImpRequisiti) {
            $v = Leggi-Valore $i.Chiave $i.Nome
            if ($null -eq $v) { $righe.Add("$($i.Nome)=assente") } elseif (-not $Precedente -or $v -ne $i.Valore) { $righe.Add("$($i.Nome)=$v") }
        }
        $h = Leggi-Valore $ChiavePower 'HibernateEnabled'
        if ($null -ne $h -and (-not $Precedente -or $h -ne 0)) { $righe.Add("HibernateEnabled=$h") }
        foreach ($g in (Get-Schemi)) {
            $c = Get-AzioneCoperchio $g
            if ($c -and (-not $Precedente -or -not ($c[0] -eq 3 -and $c[1] -eq 3))) { $righe.Add("Coperchio-$g=$($c[0]),$($c[1])") }
        }
        Set-Content -Path $FileReqBak -Value @($righe) -Encoding UTF8
    }
    function Ripristina-Requisiti {
        $orig = @{}
        if (Test-Path $FileReqBak) {
            foreach ($r in (Get-Content $FileReqBak -Encoding UTF8)) { $k = $r.IndexOf('='); if ($k -gt 0) { $orig[$r.Substring(0, $k)] = $r.Substring($k + 1) } }
        }
        foreach ($i in $ImpRequisiti) {
            $v = $orig[$i.Nome]
            if ($v -and $v -ne 'assente') { Scrivi-Valore $i.Chiave $i.Nome ([int]$v) }
            else { Remove-ItemProperty -Path $i.Chiave -Name $i.Nome -ErrorAction SilentlyContinue }   # predefinito: valore assente
        }
        # ibernazione: valore salvato; se manca, il predefinito di Windows (attiva)
        if ($orig['HibernateEnabled'] -eq '0') { Powercfg /h off }
        else { try { Powercfg /h on } catch { Avviso "ibernazione non riattivata (il PC potrebbe non supportarla): $($_.Exception.Message)" } }
        Imposta-Coperchi {
            param($g)
            if ($orig["Coperchio-$g"] -match '^(\d+),(\d+)$') { @([int]$matches[1], [int]$matches[2]) } else { @(1, 1) }   # predefinito: sospendi
        }
        $origine = if (Test-Path $FileReqBak) { 'valori salvati all''installazione (predefiniti di Windows dove mancano)' } else { 'predefiniti di Windows' }
        Passo "Requisiti ripristinati: $origine"
    }

    # ================================================================= servizio: siti bloccati
    function Leggi-Siti {
        $r = [pscustomobject]@{ Domini = @(); Errori = @(); Vuoto = $true }
        if (-not (Test-Path $FileSiti)) { return $r }
        $dom = New-Object System.Collections.Generic.List[string]
        $err = New-Object System.Collections.Generic.List[string]
        $n = 0
        foreach ($g in (Get-Content -Path $FileSiti -Encoding UTF8)) {
            $n++; $x = $g.Trim().ToLower()
            if ($x -eq '' -or $x.StartsWith('#')) { continue }
            if ($x -notmatch '^(?=.{1,253}$)([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z][a-z0-9-]{0,62}$') {
                $err.Add("riga $($n): '$($g.Trim())' non e' un nome di dominio valido (senza http:// e senza /)"); continue
            }
            $ms = $DominiMicrosoft | Where-Object { $x -eq $_ -or $x.EndsWith(".$_") }
            if ($ms) { $err.Add("riga $($n): '$x' e' un dominio Microsoft: Defender annullerebbe la modifica"); continue }
            if (-not $dom.Contains($x)) { $dom.Add($x) }
        }
        $r.Domini = $dom.ToArray(); $r.Errori = $err.ToArray(); $r.Vuoto = ($dom.Count -eq 0 -and $err.Count -eq 0)
        return $r
    }
    # Il file hosts si riscrive nella sua codifica (UTF-8 con o senza BOM, oppure ANSI)
    # e con i suoi attributi (sola lettura compresa).
    function Codifica-Hosts([byte[]]$b) {
        if ($b.Length -ge 3 -and $b[0] -eq 0xEF -and $b[1] -eq 0xBB -and $b[2] -eq 0xBF) { return (New-Object Text.UTF8Encoding $true) }
        try { [void](New-Object Text.UTF8Encoding($false, $true)).GetString($b); return (New-Object Text.UTF8Encoding $false) }
        catch { return [Text.Encoding]::Default }
    }
    function Leggi-Hosts {
        if (-not (Test-Path $FileHosts)) { return @() }
        $b = [IO.File]::ReadAllBytes($FileHosts)
        $t = (Codifica-Hosts $b).GetString($b).TrimStart([char]0xFEFF)
        $r = @($t -split "`r?`n")
        if ($r.Count -gt 0 -and $r[-1] -eq '') { $r = @($r | Select-Object -SkipLast 1) }
        return $r
    }
    function Test-SitiApplicati { $r = @(Leggi-Hosts | ForEach-Object { $_.Trim() }); return (($r -contains $InizioHosts) -or ($r -contains $FineHosts)) }
    function Scrivi-Hosts([string[]]$Righe) {
        $cod = if (Test-Path $FileHosts) { Codifica-Hosts ([IO.File]::ReadAllBytes($FileHosts)) } else { New-Object Text.UTF8Encoding $false }
        $f = Get-Item -LiteralPath $FileHosts -Force -ErrorAction SilentlyContinue
        $attr = if ($f) { $f.Attributes } else { $null }
        if ($f -and ($attr -band [IO.FileAttributes]::ReadOnly)) { $f.Attributes = $attr -bxor [IO.FileAttributes]::ReadOnly }
        try { [IO.File]::WriteAllText($FileHosts, (($Righe -join "`r`n") + "`r`n"), $cod) }
        finally { if ($null -ne $attr) { (Get-Item -LiteralPath $FileHosts -Force).Attributes = $attr } }
        & ipconfig.exe /flushdns | Out-Null
    }
    # Righe fuori dalla sezione di Cancellino. Se la sezione e' danneggiata (manca una riga di
    # inizio o di fine, o ce n'e' piu' di una) si ferma: meglio un errore che cancellare righe d'altri.
    function Righe-SenzaSezione {
        $righe = @(Leggi-Hosts)
        $ini = @(); $fin = @()
        for ($i = 0; $i -lt $righe.Count; $i++) {
            if ($righe[$i].Trim() -eq $InizioHosts) { $ini += $i }
            if ($righe[$i].Trim() -eq $FineHosts) { $fin += $i }
        }
        if ($ini.Count -ne $fin.Count -or $ini.Count -gt 1 -or ($ini.Count -eq 1 -and $ini[0] -gt $fin[0])) {
            throw "file hosts: la sezione di Cancellino e' danneggiata ($InizioHosts / $FineHosts). Correggila a mano (Blocco note come amministratore) e riprova."
        }
        $out = New-Object System.Collections.Generic.List[string]
        for ($i = 0; $i -lt $righe.Count; $i++) {
            if ($ini.Count -eq 1 -and $i -ge $ini[0] -and $i -le $fin[0]) { continue }
            $out.Add($righe[$i])
        }
        while ($out.Count -gt 0 -and $out[$out.Count - 1].Trim() -eq '') { $out.RemoveAt($out.Count - 1) }
        return ,$out
    }
    # Domini scritti nella sezione di Cancellino
    function Domini-Hosts {
        $dentro = $false
        foreach ($r in (Leggi-Hosts)) {
            $t = $r.Trim()
            if ($t -eq $InizioHosts) { $dentro = $true; continue }
            if ($t -eq $FineHosts) { $dentro = $false; continue }
            if ($dentro -and $t -match '^0\.0\.0\.0\s+(\S+)') { $matches[1].ToLower() }
        }
    }
    function Test-SitiCorrispondono {
        $f = @((Leggi-Siti).Domini | Sort-Object -Unique)
        $h = @(Domini-Hosts | Sort-Object -Unique)
        return (($f -join ' ') -eq ($h -join ' '))
    }
    function Rimuovi-Siti {
        if (-not (Test-SitiApplicati)) { return }
        Scrivi-Hosts (Righe-SenzaSezione).ToArray()
        Passo 'Siti bloccati: sezione tolta dal file hosts'
    }
    function Applica-Siti {
        $s = Leggi-Siti
        if ($s.Errori.Count -gt 0) { throw "siti-bloccati.txt, $($s.Errori[0])" }
        if ($s.Domini.Count -eq 0) { Rimuovi-Siti; return }
        $righe = Righe-SenzaSezione
        $righe.Add(''); $righe.Add($InizioHosts)
        $righe.Add("# Sezione scritta da Cancellino il $(Get-Date -Format 'dd/MM/yyyy HH:mm'): non modificare a mano")
        foreach ($d in $s.Domini) { $righe.Add("0.0.0.0 $d") }
        foreach ($d in $s.Domini) { $righe.Add(":: $d") }          # anche IPv6, se la rete lo usa
        $righe.Add($FineHosts)
        Scrivi-Hosts $righe.ToArray()
        Passo "Siti bloccati: $($s.Domini.Count) domini nel file hosts"
    }

    # ================================================================= servizio: DNS
    function Leggi-Dns {
        $r = [pscustomobject]@{ V4 = @(); V6 = @(); Errori = @(); Vuoto = $true }
        if (-not (Test-Path $FileDns)) { return $r }
        $v = @{}; $err = New-Object System.Collections.Generic.List[string]; $n = 0
        foreach ($g in (Get-Content -Path $FileDns -Encoding UTF8)) {
            $n++; $x = $g.Trim()
            if ($x -eq '' -or $x.StartsWith('#')) { continue }
            if ($x -notmatch '^(DNS1|DNS2|DNS1_IPv6|DNS2_IPv6)\s*=\s*(.*)$') { $err.Add("riga $($n): voce sconosciuta '$x'"); continue }
            $k = $matches[1].ToUpper(); $ip = $matches[2].Trim()
            if ($ip -eq '') { continue }
            $a = $null
            $fam = if ($k -like '*IPV6') { 'InterNetworkV6' } else { 'InterNetwork' }
            if (-not [Net.IPAddress]::TryParse($ip, [ref]$a) -or "$($a.AddressFamily)" -ne $fam) {
                $err.Add("riga $($n): '$ip' non e' un indirizzo $(if ($fam -eq 'InterNetwork') { 'IPv4' } else { 'IPv6' }) valido"); continue
            }
            $v[$k] = $ip
        }
        if (-not $v['DNS1'] -and ($v['DNS2'] -or $v['DNS1_IPV6'] -or $v['DNS2_IPV6'])) { $err.Add('DNS1 e'' vuoto: senza DNS1 il servizio resta spento') }
        $r.V4 = @($v['DNS1'], $v['DNS2'] | Where-Object { $_ })
        $r.V6 = @($v['DNS1_IPV6'], $v['DNS2_IPV6'] | Where-Object { $_ })
        $r.Errori = $err.ToArray()
        $r.Vuoto = (-not $v['DNS1'] -and $err.Count -eq 0)
        return $r
    }
    function Get-SchedeRete { @(Get-NetAdapter -Physical -ErrorAction SilentlyContinue | Where-Object { $_.Status -ne 'Disabled' }) }
    function DnsStatici([string]$Guid, [string]$Ver) {
        $k = "HKLM:\SYSTEM\CurrentControlSet\Services\$Ver\Parameters\Interfaces\$Guid"
        $v = (Get-ItemProperty -Path $k -ErrorAction SilentlyContinue).NameServer
        if (-not $v) { return '' }
        return (($v -split '[,\s]+' | Where-Object { $_ }) -join ',')
    }
    function Test-DnsApplicato { Test-Path $FileDnsBak }
    # DNS di ogni scheda uguali a quelli di dns.txt
    function Test-DnsCorrisponde {
        $d = Leggi-Dns
        if ($d.Errori.Count -gt 0 -or $d.Vuoto) { return $false }
        $schede = @(Get-SchedeRete)
        if ($schede.Count -eq 0) { return $false }
        foreach ($sc in $schede) {
            $g = "$($sc.InterfaceGuid)"
            if ((DnsStatici $g 'Tcpip') -ne ($d.V4 -join ',')) { return $false }
            if ($d.V6.Count -gt 0 -and (DnsStatici $g 'Tcpip6') -ne ($d.V6 -join ',')) { return $false }
        }
        return $true
    }
    # Imposta i DNS di una famiglia (ipv4 / ipv6) su una scheda; nessun indirizzo = automatici (DHCP)
    function Imposta-DnsScheda([string]$Fam, [int]$Indice, [string[]]$Indirizzi) {
        $Indirizzi = @($Indirizzi | Where-Object { $_ })
        if ($Indirizzi.Count -eq 0) { Esegui-Nativo 'netsh.exe' @('interface', $Fam, 'set', 'dnsservers', "name=$Indice", 'source=dhcp'); return }
        Esegui-Nativo 'netsh.exe' @('interface', $Fam, 'set', 'dnsservers', "name=$Indice", 'source=static', "address=$($Indirizzi[0])", 'register=primary', 'validate=no')
        for ($k = 1; $k -lt $Indirizzi.Count; $k++) {
            Esegui-Nativo 'netsh.exe' @('interface', $Fam, 'add', 'dnsservers', "name=$Indice", "address=$($Indirizzi[$k])", "index=$($k + 1)", 'validate=no')
        }
    }
    # Ripristina IPv4 e IPv6 di ogni scheda separatamente. La copia di una scheda non presente
    # resta nel file (si ripristina quando la scheda torna); se netsh fallisce il file resta intero.
    # Nomi delle schede mancanti in $script:DnsMancanti.
    function Ripristina-Dns {
        $script:DnsMancanti = @()
        if (-not (Test-Path $FileDnsBak)) { return }
        $resto = New-Object System.Collections.Generic.List[string]
        $mancanti = New-Object System.Collections.Generic.List[string]
        foreach ($riga in (Get-Content $FileDnsBak -Encoding UTF8)) {
            $p = $riga.Split('|')
            if ($p.Count -lt 3) { continue }
            $scheda = Get-NetAdapter -ErrorAction SilentlyContinue | Where-Object { "$($_.InterfaceGuid)" -eq $p[0] } | Select-Object -First 1
            if (-not $scheda) { $resto.Add($riga); $mancanti.Add($(if ($p.Count -ge 4 -and $p[3]) { $p[3] } else { $p[0] })); continue }
            Imposta-DnsScheda 'ipv4' $scheda.ifIndex ($p[1] -split ',')
            Imposta-DnsScheda 'ipv6' $scheda.ifIndex ($p[2] -split ',')
        }
        if ($resto.Count -gt 0) { Set-Content -Path $FileDnsBak -Value @($resto) -Encoding UTF8 } else { Remove-Item $FileDnsBak -Force }
        & ipconfig.exe /flushdns | Out-Null
        $script:DnsMancanti = $mancanti.ToArray()
        Passo 'DNS: ripristinati quelli originali di ogni scheda'
        if ($mancanti.Count -gt 0) { Avviso "DNS: schede non presenti ora ($($mancanti -join ', ')): la copia dei loro DNS originali resta conservata" }
    }
    function Applica-Dns {
        $d = Leggi-Dns
        if ($d.Errori.Count -gt 0) { throw "dns.txt, $($d.Errori[0])" }
        if ($d.Vuoto) { Ripristina-Dns; return }
        $copia = [ordered]@{}
        if (Test-Path $FileDnsBak) { foreach ($r in (Get-Content $FileDnsBak -Encoding UTF8)) { if ($r) { $copia[$r.Split('|')[0]] = $r } } }
        $schede = @(Get-SchedeRete)
        if ($schede.Count -eq 0) { throw 'nessuna scheda di rete trovata' }
        foreach ($sc in $schede) {
            $g = "$($sc.InterfaceGuid)"
            if (-not $copia.Contains($g)) {
                $copia[$g] = '{0}|{1}|{2}|{3}' -f $g, (DnsStatici $g 'Tcpip'), (DnsStatici $g 'Tcpip6'), $sc.Name
            }
        }
        Set-Content -Path $FileDnsBak -Value @($copia.Values) -Encoding UTF8
        foreach ($sc in $schede) {
            Imposta-DnsScheda 'ipv4' $sc.ifIndex $d.V4
            # IPv6: quelli di dns.txt, oppure (se non indicati) gli originali della scheda
            $v6 = if ($d.V6.Count -gt 0) { $d.V6 } else { ($copia["$($sc.InterfaceGuid)"].Split('|')[2] -split ',') }
            Imposta-DnsScheda 'ipv6' $sc.ifIndex $v6
        }
        & ipconfig.exe /flushdns | Out-Null
        Passo "DNS: $(($d.V4 + $d.V6) -join ', ') su $($schede.Count) schede di rete"
    }

    # ================================================================= stato
    function Get-DimensioneDocumenti {
        $tot = 0
        $admin = Get-SidAmministratori
        if ($admin.Count -eq 0) { return 0 }
        try { $profili = @(Get-ProfiliStandard $admin) } catch { return 0 }   # solo un'informazione: mai bloccare il pannello
        foreach ($pr in $profili) {
            $d = Join-Path $pr.Percorso 'Documents'
            if (Test-Path -LiteralPath $d) {
                $tot += (Get-ChildItem -LiteralPath $d -Recurse -File -Force -ErrorAction SilentlyContinue | Measure-Object Length -Sum).Sum
            }
        }
        return $tot
    }
    function Formato-Byte([double]$b) {
        if ($b -ge 1GB) { return ('{0:N1} GB' -f ($b / 1GB)) }
        if ($b -ge 1MB) { return ('{0:N0} MB' -f ($b / 1MB)) }
        return ('{0:N0} KB' -f ($b / 1KB))
    }

    function Stato-Servizio([string]$Nome, $Lettura, [bool]$Applicato, [bool]$Corrisponde, [bool]$Protetto) {
        if ($Lettura.Errori.Count -gt 0) { return @{ Colore = 'Rosso'; Testo = "$Nome - errore: $($Lettura.Errori[0])" } }
        if ($Lettura.Vuoto) {
            if ($Applicato) { return @{ Colore = 'Rosso'; Testo = "$Nome - file vuoto ma servizio ancora applicato: premi DISATTIVA o salva di nuovo il file" } }
            return @{ Colore = 'Grigio'; Testo = "$Nome - file vuoto: servizio non usato" }
        }
        if ($Applicato -and $Corrisponde) { return @{ Colore = 'Verde'; Testo = "$Nome - attivo" } }
        if ($Applicato) { return @{ Colore = 'Rosso'; Testo = "$Nome - il file e' cambiato ma le modifiche non sono applicate: salvalo di nuovo (o DISATTIVA e ATTIVA)" } }
        if ($Protetto) { return @{ Colore = 'Rosso'; Testo = "$Nome - non applicato: premi DISATTIVA e poi ATTIVA" } }
        return @{ Colore = 'Grigio'; Testo = "$Nome - pronto: si applica con ATTIVA" }
    }

    # Controllo di impostazioni.txt con lo script installato: solo se la cartella e' protetta
    # (mai eseguire uno script che un utente potrebbe aver modificato). Serve la riga OK.
    function Verifica-Impostazioni([bool]$Permessi = (Test-Permessi)) {
        if (-not (Test-Path $Pulizia)) { return @{ Colore = 'Grigio'; Testo = 'Impostazioni - si controllano dopo l''installazione' } }
        if (-not $Permessi) { return @{ Colore = 'Rosso'; Testo = 'Impostazioni - non controllate: permessi di C:\Cancellino non corretti' } }
        try {
            $out = @(& $PsExe -NoProfile -ExecutionPolicy Bypass -File $Pulizia -Fase Verifica 2>&1 | ForEach-Object { "$_" })
            $codice = $LASTEXITCODE
        } catch { return @{ Colore = 'Rosso'; Testo = "Impostazioni - controllo non riuscito: $($_.Exception.Message)" } }
        $err = @($out | Where-Object { $_ -like 'ERRORE|*' })
        $ok  = @($out | Where-Object { $_ -like 'OK|*' })
        if ($err.Count -gt 0) { return @{ Colore = 'Rosso'; Testo = "Impostazioni - errore: $($err[0].Substring(7))" } }
        if ($codice -ne 0 -or $ok.Count -ne 1) { return @{ Colore = 'Rosso'; Testo = 'Impostazioni - controllo non riuscito' } }
        return @{ Colore = 'Verde'; Testo = "Impostazioni - $($ok[0].Substring(3))" }
    }
    function Get-VersioneInstallata { if (Test-Path $FileVersione) { "$(Get-Content $FileVersione -TotalCount 1)".Trim() } else { '' } }

    function Get-Stato([bool]$ConDocumenti) {
        $permessi = Test-Permessi   # controllo lento (ogni file della cartella): una volta sola
        $c = [ordered]@{
            'Blocchi per gli utenti standard'           = (Test-Blocchi)
            'Impostazioni di sistema'                    = (Test-Sistema)
            'Pulizia allo spegnimento'                   = ((Test-Path $Pulizia) -and -not (Test-Pausa))
            'Script di pulizia registrati e protetti'    = ((Test-ScriptRegistrati) -and $permessi)
            'Requisiti (ibernazione, coperchio, avvio)'  = (Test-Requisiti)
        }
        $v = @($c.Values)
        $installato = (Test-Path $Pulizia) -and $v[3] -and $v[4]
        $stato = if (-not $installato) { 'INSTALLAZIONE' }
                 elseif ((Get-VersioneInstallata) -ne $Versione) { 'AGGIORNAMENTO' }
                 elseif ($v[0] -and $v[1] -and $v[2]) { 'PROTETTO' }
                 elseif (-not $v[0] -and -not $v[1] -and -not $v[2]) { 'MANUTENZIONE' }
                 else { 'PARZIALE' }
        $protetto = ($stato -eq 'PROTETTO')

        $imp = Verifica-Impostazioni $permessi
        $siti = Stato-Servizio 'Siti bloccati' (Leggi-Siti) (Test-SitiApplicati) (Test-SitiCorrispondono) $protetto
        $dns  = Stato-Servizio 'DNS' (Leggi-Dns) (Test-DnsApplicato) (Test-DnsCorrisponde) $protetto
        $icone = try { Stato-Icone $protetto } catch { @{ Colore = 'Rosso'; Testo = "Icone del desktop - stato non leggibile: $($_.Exception.Message)" } }

        $ultima = if (Test-Path $FileUltima) { (Get-Content $FileUltima -TotalCount 1) } else { 'mai' }
        $installata = Get-VersioneInstallata
        $libero = (Get-PSDrive -Name ($env:SystemDrive.TrimEnd(':')) -ErrorAction SilentlyContinue).Free
        $doc = if ($ConDocumenti) { Formato-Byte (Get-DimensioneDocumenti) } else { '...' }
        $ed = (Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' -ErrorAction SilentlyContinue).ProductName
        if ($ed -and [Environment]::OSVersion.Version.Build -ge 22000) { $ed = $ed -replace 'Windows 10', 'Windows 11' }

        return [pscustomobject]@{
            Tipo = 'Stato'; Stato = $stato; Controlli = $c
            Impostazioni = $imp; Siti = $siti; Dns = $dns; Icone = $icone
            Libero = $(if ($libero) { Formato-Byte $libero } else { '?' }); Documenti = $doc; Ultima = $ultima
            Edizione = $ed; Installata = $installata
            # qualcosa da disinstallare (anche se C:\Cancellino e' stata cancellata a mano)
            Tracce = ((Test-Path $Base) -or (Test-ScriptPresenti) -or $v[0] -or $v[1] -or (Test-SitiApplicati))
        }
    }

    # ================================================================= permessi di C:\Cancellino
    # Lo script di pulizia gira come SYSTEM: nessun utente standard deve poter modificare la cartella.
    # Proprietario: Administrators; permessi: solo SYSTEM e Administrators (pubblico\ in sola lettura per Users).
    function Icacls { Esegui-Nativo 'icacls.exe' $args }
    function Proteggi-Cartella {
        Icacls $Base /setowner '*S-1-5-32-544' /T /C /Q
        Icacls $Base /reset /Q                                        # via i permessi espliciti di chiunque...
        Icacls $Base /inheritance:r /grant:r '*S-1-5-18:(OI)(CI)F' '*S-1-5-32-544:(OI)(CI)F' /Q   # ...e subito solo questi
        if (@(Get-ChildItem -LiteralPath $Base -Force).Count -gt 0) { Icacls "$Base\*" /reset /T /C /Q }   # il resto eredita dalla cartella
        Icacls $Pubblico /grant '*S-1-5-32-545:(OI)(CI)RX' /Q
    }
    # Tutti gli elementi della cartella, senza mai entrare nei collegamenti (junction, link):
    # un collegamento viene restituito ma non attraversato.
    function Get-ElementiSicuri([string]$Cartella) {
        $coda = New-Object System.Collections.Generic.Queue[string]
        $coda.Enqueue($Cartella)
        while ($coda.Count -gt 0) {
            $c = $coda.Dequeue()
            foreach ($e in @(Get-ChildItem -LiteralPath $c -Force -ErrorAction Stop)) {
                $e
                if ($e.PSIsContainer -and -not ($e.Attributes -band [IO.FileAttributes]::ReparsePoint)) { $coda.Enqueue($e.FullName) }
            }
        }
    }
    # Controllo effettivo: proprietari, permessi di scrittura e collegamenti in tutta la cartella.
    # Ammessi anche gli account amministratori (Esplora file, con "Continua", aggiunge il proprio).
    function Test-Permessi {
        if (-not (Test-Path -LiteralPath $Base)) { return $false }
        $ammessi = New-Object System.Collections.Generic.HashSet[string]
        [void]$ammessi.Add('S-1-5-18'); [void]$ammessi.Add('S-1-5-32-544')
        $adm = Get-SidAmministratori
        foreach ($x in $adm) { [void]$ammessi.Add($x) }
        $scrittura = [Security.AccessControl.FileSystemRights]'Write, Delete, DeleteSubdirectoriesAndFiles, ChangePermissions, TakeOwnership'
        try {
            $elementi = @(Get-Item -LiteralPath $Base -Force) + @(Get-ElementiSicuri $Base)
            foreach ($e in $elementi) {
                if ($e.Attributes -band [IO.FileAttributes]::ReparsePoint) { return $false }
                $acl = Get-Acl -LiteralPath $e.FullName -ErrorAction Stop
                if (-not $ammessi.Contains($acl.GetOwner([Security.Principal.SecurityIdentifier]).Value)) { return $false }
                foreach ($r in $acl.GetAccessRules($true, $true, [Security.Principal.SecurityIdentifier])) {
                    if ($r.AccessControlType -ne 'Allow' -or $ammessi.Contains($r.IdentityReference.Value)) { continue }
                    if (($r.FileSystemRights -band $scrittura) -ne 0) { return $false }
                    if (([int64]$r.FileSystemRights -band 0x50000000) -ne 0) { return $false }   # GENERIC_ALL / GENERIC_WRITE
                    $inPubblico = $e.FullName.StartsWith($Pubblico, [StringComparison]::OrdinalIgnoreCase)
                    if ($r.IdentityReference.Value -ne 'S-1-5-32-545' -or -not $inPubblico) { return $false }
                }
            }
        } catch { return $false }
        return $true
    }
    # ================================================================= installazione
    function Installa([string]$Sorgente) {
        Write-Output 'PASSO|Controlli preliminari'
        $ns = Test-NonSupportato
        if ($ns) { throw "$ns`: configurazione non supportata da Cancellino" }
        [void](Get-SidAmministratoriCerti)
        if (Test-Path -LiteralPath $Base) {
            # Cartella gia' presente (aggiornamento, o creata da qualcun altro): prima di cambiare permessi
            # si controlla che non contenga collegamenti e che non appartenga a un utente standard.
            # icacls /T entrerebbe nei collegamenti e cambierebbe i permessi anche fuori dalla cartella.
            $msg = "elimina la cartella $Base (Prompt dei comandi come amministratore: rd /s /q $Base) e premi di nuovo INSTALLA"
            $cart = Get-Item -LiteralPath $Base -Force
            if ($cart.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "$Base e' un collegamento (junction o link), non una cartella: $msg" }
            if (@(Get-ElementiSicuri $Base | Where-Object { $_.Attributes -band [IO.FileAttributes]::ReparsePoint }).Count -gt 0) {
                throw "$Base contiene collegamenti (junction o link): $msg"
            }
            $ammessi = @('S-1-5-18', 'S-1-5-32-544') + @((Get-SidAmministratoriCerti) | ForEach-Object { $_ })
            if ($ammessi -notcontains (Get-Acl -LiteralPath $Base).GetOwner([Security.Principal.SecurityIdentifier]).Value) {
                throw "$Base appartiene a un utente che non e' amministratore: $msg"
            }
        }
        # tracce di un Cancellino precedente (es. cartella cancellata a mano): servono per i valori originali
        $precedente = (Test-ScriptPresenti) -or (Test-SegnoBlocchi) -or (Test-Requisiti)
        foreach ($c in $Base, $Dati, $Pubblico, $Raccolta) { if (-not (Test-Path $c)) { New-Item -ItemType Directory -Path $c -Force | Out-Null } }
        Passo 'Permessi: cartella riservata agli amministratori (pubblico\ leggibile dagli utenti)'
        Proteggi-Cartella
        if (-not (Test-Permessi)) { throw "i permessi di $Base non risultano corretti: installazione interrotta" }
        Passo 'Copia dei file in C:\Cancellino'
        $src = (Resolve-Path $Sorgente).Path.TrimEnd('\')
        if ($src -ne $Base) {
            foreach ($f in 'Cancellino.ps1', 'Cancellino.bat', 'Cancellino-Debug.bat', 'Pulizia-Utenti.ps1', 'Cancellino.ico',
                           'LICENSE', 'LEGGIMI.txt', 'README.md', 'CHANGELOG.md') {
                if (Test-Path (Join-Path $src $f)) { Copy-Item (Join-Path $src $f) $Base -Force }
            }
            # file delle versioni di sviluppo che non esistono piu'
            foreach ($f in 'Cancellino-Classico.bat', 'Cancellino-GUI.bat') {
                if (Test-Path -LiteralPath (Join-Path $Base $f)) { Remove-Item -LiteralPath (Join-Path $Base $f) -Force }
            }
            # finestra principale (gui\)
            $gui = Join-Path $Base 'gui'
            if (-not (Test-Path $gui)) { New-Item -ItemType Directory -Path $gui -Force | Out-Null }
            foreach ($f in 'Finestra.ps1', 'Finestra.xaml') {
                if (Test-Path (Join-Path $src "gui\$f")) { Copy-Item (Join-Path $src "gui\$f") $gui -Force }
            }
            foreach ($f in 'impostazioni.txt', 'siti-bloccati.txt', 'dns.txt') {
                if (-not (Test-Path (Join-Path $Base $f)) -and (Test-Path (Join-Path $src $f))) { Copy-Item (Join-Path $src $f) $Base }
            }
            if (-not (Test-Path $Sfondo) -and (Test-Path (Join-Path $src 'pubblico\sfondo.png'))) { Copy-Item (Join-Path $src 'pubblico\sfondo.png') $Sfondo }
        }
        if (-not (Test-Path $Pulizia)) { throw "Pulizia-Utenti.ps1 non trovato in $Base" }
        # icona anche in pubblico\: Esplora file (senza diritti elevati) non puo' leggere C:\Cancellino
        if (Test-Path "$Base\Cancellino.ico") { Copy-Item "$Base\Cancellino.ico" $Pubblico -Force }
        # toglie il segno "scaricato da Internet" (Zone.Identifier) copiato con i file: niente avviso di sicurezza all'apertura
        try { Get-ChildItem $Base -Recurse -File -ErrorAction SilentlyContinue | Unblock-File -ErrorAction SilentlyContinue } catch { }
        # seconda verifica, a file copiati: se fallisce gli script automatici non vengono registrati
        if (-not (Test-Permessi)) { throw "i permessi dei file in $Base non risultano corretti: installazione interrotta" }
        if (-not (Test-Blocchi) -and -not (Test-Pausa)) { Imposta-Pausa $true }
        Salva-RequisitiOriginali $precedente
        Passo 'Script di arresto e avvio nei Criteri di gruppo locali'
        Registra-Script
        Passo 'Requisiti: ibernazione disattivata, coperchio = arresta, script prima dell''accesso'
        Imposta-Requisiti
        try {
            $lnk = Join-Path ([Environment]::GetFolderPath('Desktop')) 'Cancellino.lnk'
            $ws = New-Object -ComObject WScript.Shell
            $sc = $ws.CreateShortcut($lnk)
            $sc.TargetPath = $PsExe
            $sc.Arguments = "-NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File `"$Base\Cancellino.ps1`""
            $sc.WorkingDirectory = $Base
            if (Test-Path "$Pubblico\Cancellino.ico") { $sc.IconLocation = "$Pubblico\Cancellino.ico,0" }
            $sc.Description = 'Cancellino - protezione e pulizia degli account standard'
            $sc.Save()
            # "Esegui come amministratore" nel collegamento (LinkFlags, bit RunAsUser 0x2000):
            # PowerShell parte gia' elevato e puo' leggere C:\Cancellino, riservata agli amministratori
            $b = [IO.File]::ReadAllBytes($lnk)
            $b[0x15] = $b[0x15] -bor 0x20
            [IO.File]::WriteAllBytes($lnk, $b)
            Passo 'Collegamento "Cancellino" sul desktop'
        } catch { Avviso "collegamento sul desktop non creato: $($_.Exception.Message)" }
        Set-Content -Path $FileVersione -Value $Versione -Encoding UTF8
        Scrivi-Registro "Installazione completata (versione $Versione)"
    }

    # ================================================================= icone del desktop
    # Le funzioni sono in comune.ps1 (le usa anche la pulizia). Qui: applicazione subito (ATTIVA, o dopo
    # il salvataggio dalla finestra) e stato per il pannello. Note normali nel registro, problemi come avvisi.
    function Applica-Icone {
        $imp = Leggi-Impostazioni $FileImp
        if ($imp.Errori.Count -gt 0) { Avviso "icone del desktop non aggiornate: impostazioni.txt contiene errori ($($imp.Errori[0]))"; return }
        if (@($imp.Icone).Count -eq 0) { return }
        Passo 'Icone del desktop'
        $nota = { param($t, $problema) if ($problema) { Avviso $t } else { Scrivi-Registro $t } }
        $script:NonEliminati = 0
        $icone = Prepara-Icone $imp $nota
        foreach ($prof in @(Get-ProfiliStandard (Get-SidAmministratoriCerti))) {
            if ((Test-Percorso $prof.Percorso '') -ne 'ok') { Avviso "$($prof.Nome): cartella del profilo non valida, icone non copiate"; continue }
            Applica-IconeProfilo $prof $icone $nota
        }
        if ($script:NonEliminati -gt 0) { Avviso "icone del desktop: $script:NonEliminati elementi non aggiornati (in uso o protetti)" }
    }
    # Posizione delle icone. ATTIVA la memorizza per ogni account standard (dopo aver chiuso le sessioni:
    # Windows la scrive nel registro all'uscita); DISATTIVA la rimette, cosi' la manutenzione parte sempre
    # dalla posizione memorizzata e non da quella lasciata da uno studente. Poi la rimette ogni spegnimento.
    function Memorizza-Disposizioni {
        $imp = Leggi-Impostazioni $FileImp
        if ($imp.Errori.Count -gt 0 -or -not $imp.PosizioneIcone) { return }
        $nota = { param($t, $problema) if ($problema) { Avviso $t } else { Scrivi-Registro $t } }
        $n = 0
        foreach ($prof in @(Get-ProfiliStandard (Get-SidAmministratoriCerti))) {
            $fatto = if (Test-Path "Registry::HKEY_USERS\$($prof.Sid)") { Salva-Disposizione $prof.Sid $prof.Sid }
                     else { Usa-RegistroProfilo $prof 'Cancellino_Icone' { param($r) [void](Salva-Disposizione $r $prof.Sid) } $nota }
            if (Test-Path -LiteralPath (Get-FileDisposizione $prof.Sid)) { $n++ }
        }
        Passo "Posizione delle icone memorizzata ($n account)"
    }
    function Ripristina-Disposizioni {
        $imp = Leggi-Impostazioni $FileImp
        if ($imp.Errori.Count -gt 0 -or -not $imp.PosizioneIcone -or -not (Test-Path -LiteralPath $CartellaDisposizioni)) { return }
        $nota = { param($t, $problema) if ($problema) { Avviso $t } else { Scrivi-Registro $t } }
        foreach ($prof in @(Get-ProfiliStandard (Get-SidAmministratoriCerti))) {
            if (-not (Test-Path -LiteralPath (Get-FileDisposizione $prof.Sid))) { continue }
            if (Test-Path "Registry::HKEY_USERS\$($prof.Sid)") { Avviso "$($prof.Nome): sessione aperta, posizione delle icone non rimessa"; continue }
            [void](Usa-RegistroProfilo $prof 'Cancellino_Icone' { param($r) Ripristina-Disposizione $r $prof.Sid } $nota)
        }
        Passo 'Posizione delle icone come memorizzata'
    }
    # ================================================================= collegamenti personalizzati
    # Ricette in collegamenti.txt (le scrive la finestra), una per riga:
    #   Nome|Programma|Indirizzo|Modalita|Opzioni|Icona
    # Icona: vuota = quella del programma; sito:<file>.ico o file:<file>.ico = immagine in pubblico\icone
    # (convertita dalla finestra; nome con data e ora, cosi' Windows non mostra una vecchia copia in memoria).
    # Programma: chrome, msedge, firefox, brave oppure il percorso di un .exe.
    # Modalita: normale, anonima, finestra (senza barre), schermo (intero); per gli altri programmi solo normale.
    # Dalla ricetta si crea Nome.lnk nella raccolta delle icone; ATTIVA li ricrea tutti (se un aggiornamento
    # sposta il browser, l'icona si sistema da sola).
    $BrowserNoti = [ordered]@{
        chrome  = @{ Nome = 'Google Chrome';   Exe = 'chrome.exe';  Anonima = '--incognito';     App = $true;  Schermo = '--kiosk' }
        msedge  = @{ Nome = 'Microsoft Edge';  Exe = 'msedge.exe';  Anonima = '--inprivate';     App = $true;  Schermo = '--kiosk --edge-kiosk-type=fullscreen' }
        firefox = @{ Nome = 'Mozilla Firefox'; Exe = 'firefox.exe'; Anonima = '-private-window'; App = $false; Schermo = '--kiosk' }
        brave   = @{ Nome = 'Brave';           Exe = 'brave.exe';   Anonima = '--incognito';     App = $true;  Schermo = '--kiosk' }
    }
    $ModalitaCollegamento = 'normale', 'anonima', 'finestra', 'schermo'
    # Percorso di un browser installato per tutti (registrato da Windows in App Paths); $null se manca
    function Get-PercorsoBrowser([string]$Chiave) {
        if (-not $BrowserNoti.Contains($Chiave)) { return $null }
        foreach ($r in 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths', 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\App Paths') {
            $v = (Get-ItemProperty -LiteralPath "$r\$($BrowserNoti[$Chiave].Exe)" -ErrorAction SilentlyContinue).'(default)'
            if ($v) { $v = [Environment]::ExpandEnvironmentVariables($v.Trim().Trim('"')); if (Test-Path -LiteralPath $v) { return $v } }
        }
        return $null
    }
    # Controllo di una ricetta: testo dell'errore, oppure $null se va bene
    function Test-Collegamento($D) {
        if (-not (Test-NomeIcona "$($D.Nome).lnk")) { return "nome non valido: '$($D.Nome)' (niente \ / : * ? `" < > |)" }
        $browser = $BrowserNoti.Contains($D.Programma)
        if (-not $browser -and $D.Programma -notmatch '^[A-Za-z]:\\[^|"<>*?]+\.exe$') { return "programma non valido: scegli un browser o il percorso completo di un file .exe" }
        if ($D.Indirizzo -and $D.Indirizzo -notmatch '^https?://[^\s"|]+$') { return "indirizzo non valido: deve iniziare con https:// (o http://) e non contenere spazi" }
        if ($ModalitaCollegamento -notcontains $D.Modalita) { return "modalita' sconosciuta: $($D.Modalita)" }
        if (-not $browser -and $D.Modalita -ne 'normale') { return "le modalita' anonima, finestra e schermo intero valgono solo per i browser" }
        if ($D.Modalita -in 'finestra', 'schermo' -and -not $D.Indirizzo) { return "per la finestra senza barre e lo schermo intero serve l'indirizzo" }
        if ($D.Modalita -eq 'finestra' -and -not $BrowserNoti[$D.Programma].App) { return "$($BrowserNoti[$D.Programma].Nome) non ha la finestra senza barre: usa Schermo intero" }
        if ($D.Opzioni -match '[|\r\n]') { return "le opzioni non possono contenere il carattere |" }
        if ($D.Icona -and $D.Icona -notmatch '^(sito|file):[^\\/:*?"<>|]+\.ico$') { return "icona non valida: $($D.Icona)" }
        return $null
    }
    function Leggi-Collegamenti {
        $r = [pscustomobject]@{ Voci = @(); Errori = @() }
        if (-not (Test-Path -LiteralPath $FileCollegamenti)) { return $r }
        $voci = New-Object System.Collections.Generic.List[object]
        $err = New-Object System.Collections.Generic.List[string]
        $n = 0
        foreach ($g in (Get-Content -LiteralPath $FileCollegamenti -Encoding UTF8)) {
            $n++
            if ($g.Trim() -eq '' -or $g.Trim().StartsWith('#')) { continue }
            $p = $g.Split('|')
            if ($p.Count -notin 5, 6) { $err.Add("riga $($n): attesi 6 campi separati da | (Nome|Programma|Indirizzo|Modalita|Opzioni|Icona)"); continue }
            $d = [pscustomobject]@{ Nome = $p[0].Trim(); Programma = $p[1].Trim(); Indirizzo = $p[2].Trim(); Modalita = $p[3].Trim().ToLower(); Opzioni = $p[4].Trim()
                                    Icona = $(if ($p.Count -eq 6) { $p[5].Trim() } else { '' }) }
            if ($BrowserNoti.Contains($d.Programma.ToLower())) { $d.Programma = $d.Programma.ToLower() }
            # un'icona non valida non scarta la ricetta: si torna all'icona del programma, con un avviso
            if ($d.Icona -and $d.Icona -notmatch '^(sito|file):[^\\/:*?"<>|]+\.ico$') {
                $err.Add("riga $($n): icona non valida ($($d.Icona)): si usa quella del programma; per cambiarla premi Modifica")
                $d.Icona = ''
            }
            $e = Test-Collegamento $d
            if ($e) { $err.Add("riga $($n): $e"); continue }
            if (@($voci | Where-Object { $_.Nome -eq $d.Nome }).Count -gt 0) { $err.Add("riga $($n): nome ripetuto: $($d.Nome)"); continue }
            $voci.Add($d)
        }
        $r.Voci = $voci.ToArray(); $r.Errori = $err.ToArray()
        return $r
    }
    # Programma e argomenti di una ricetta. Ordine: opzioni libere, modalita', indirizzo.
    function Get-ComandoCollegamento($D) {
        $url = if ($D.Indirizzo) { "`"$($D.Indirizzo)`"" } else { '' }
        if ($BrowserNoti.Contains($D.Programma)) {
            $b = $BrowserNoti[$D.Programma]
            $exe = Get-PercorsoBrowser $D.Programma
            $parti = switch ($D.Modalita) {
                'anonima'  { $b.Anonima; $url }
                'finestra' { "--app=$url" }
                'schermo'  { $b.Schermo; $url }
                default    { $url }
            }
        } else { $exe = $D.Programma; $parti = @($url) }
        return @{ Exe = $exe; Argomenti = ((@($D.Opzioni) + @($parti)) | Where-Object { $_ }) -join ' ' }
    }
    # File dell'icona scelta per il collegamento; $null = icona del programma (anche se il file manca)
    function Get-FileIconaCollegamento($D) {
        if ($D.Icona -match '^(sito|file):(.+)$') {
            $f = Join-Path $CartellaIconeCollegamenti $matches[2]
            if (Test-Path -LiteralPath $f) { return $f }
        }
        return $null
    }
    # Crea (o ricrea) Nome.lnk nella cartella indicata
    function Crea-Collegamento($D, [string]$Cartella) {
        $c = Get-ComandoCollegamento $D
        if (-not $c.Exe -or -not (Test-Path -LiteralPath $c.Exe)) { throw "programma non trovato su questo PC" }
        $lnk = Join-Path $Cartella "$($D.Nome).lnk"
        if (Test-Path -LiteralPath $lnk) { Remove-Item -LiteralPath $lnk -Force }
        $sc = (New-Object -ComObject WScript.Shell).CreateShortcut($lnk)
        $sc.TargetPath = $c.Exe
        $sc.Arguments = $c.Argomenti
        $sc.WorkingDirectory = Split-Path $c.Exe -Parent
        $ico = Get-FileIconaCollegamento $D
        $sc.IconLocation = if ($ico) { "$ico,0" } else { "$($c.Exe),0" }
        $sc.Description = "Cancellino: $($D.Nome)"
        $sc.Save()
    }
    function Aggiorna-Collegamenti {
        $c = Leggi-Collegamenti
        foreach ($e in $c.Errori) { Avviso "collegamenti.txt, $e" }
        if (@($c.Voci).Count -eq 0) { return }
        if (-not (Test-Path -LiteralPath $Raccolta)) { New-Item -ItemType Directory -Path $Raccolta -Force | Out-Null }
        $n = 0
        foreach ($d in $c.Voci) {
            try { Crea-Collegamento $d $Raccolta; $n++ } catch { Avviso "collegamento '$($d.Nome)' non ricreato: $($_.Exception.Message)" }
        }
        Passo "Collegamenti personalizzati ricreati ($n)"
    }

    function Stato-Icone([bool]$Protetto) {
        if (-not (Test-Path $Pulizia)) { return @{ Colore = 'Grigio'; Testo = 'Icone del desktop - si gestiscono dopo l''installazione' } }
        $imp = Leggi-Impostazioni $FileImp
        if ($imp.Errori.Count -gt 0) { return @{ Colore = 'Rosso'; Testo = 'Icone del desktop - impostazioni.txt contiene errori' } }
        $n = @($imp.Icone).Count
        if ($n -eq 0) { return @{ Colore = 'Grigio'; Testo = 'Icone del desktop - nessuna icona assegnata: Desktop pubblico e profilo Default non vengono toccati' } }
        $tutte = @(Get-IconeRaccolta)
        $mancanti = @($imp.Icone | Where-Object { $tutte -notcontains $_.Nome })
        if ($mancanti.Count -gt 0) { return @{ Colore = 'Rosso'; Testo = "Icone del desktop - icona assegnata ma assente dalla raccolta: $($mancanti[0].Nome)" } }
        $t = if ($n -eq 1) { '1 icona assegnata' } else { "$n icone assegnate" }
        if ($Protetto) { return @{ Colore = 'Verde'; Testo = "Icone del desktop - attive: $t" } }
        return @{ Colore = 'Grigio'; Testo = "Icone del desktop - pronte ($t): si applicano con ATTIVA" }
    }

    # ================================================================= ATTIVA / DISATTIVA
    function Attiva {
        Scrivi-Registro '=== ATTIVA'
        $ns = Test-NonSupportato
        if ($ns) { throw "$ns`: configurazione non supportata da Cancellino" }
        if (-not (Test-Permessi)) { throw "i permessi di $Base non risultano corretti: premi DISATTIVA, poi reinstalla Cancellino dalla cartella scaricata" }
        $imp = Verifica-Impostazioni
        if ($imp.Colore -ne 'Verde') { Avviso "$($imp.Testo). La pulizia usera' l'ultima versione valida del file, se esiste; altrimenti verra' saltata." }
        Chiudi-SessioniStandard
        $eraAttivo = Test-SegnoBlocchi
        Passo 'Blocchi per gli utenti standard'
        Imposta-Blocchi $true
        Passo 'Impostazioni di sistema'
        Imposta-Sistema $true $eraAttivo
        try { Applica-Siti } catch { Avviso "Siti bloccati non applicati: $($_.Exception.Message)" }
        try { Applica-Dns } catch { Avviso "DNS non applicati: $($_.Exception.Message)" }
        try { Aggiorna-Collegamenti } catch { Avviso "collegamenti personalizzati non ricreati: $($_.Exception.Message)" }
        try { Applica-Icone } catch { Avviso "icone del desktop non applicate: $($_.Exception.Message)" }
        try { Memorizza-Disposizioni } catch { Avviso "posizione delle icone non memorizzata: $($_.Exception.Message)" }
        Passo 'Pulizia allo spegnimento attiva'
        Imposta-Pausa $false
        Scrivi-Registro '=== ATTIVA completata'
    }
    function Disattiva {
        Scrivi-Registro '=== DISATTIVA'
        Passo 'Pulizia allo spegnimento in pausa'
        Imposta-Pausa $true
        $eraAttivo = Test-SegnoBlocchi
        Passo 'Blocchi per gli utenti standard tolti'
        Imposta-Blocchi $false
        Passo 'Impostazioni di sistema tolte'
        Imposta-Sistema $false $eraAttivo
        try { Rimuovi-Siti } catch { Avviso "file hosts non ripristinato: $($_.Exception.Message)" }
        try { Ripristina-Dns } catch { Avviso "DNS non ripristinati: $($_.Exception.Message)" }
        try { Ripristina-Disposizioni } catch { Avviso "posizione delle icone non rimessa: $($_.Exception.Message)" }
        Scrivi-Registro '=== DISATTIVA completata'
    }

    # ================================================================= disinstallazione
    function Disinstalla {
        Scrivi-Registro '=== DISINSTALLA'
        # come DISATTIVA, ma senza creare nulla che non esista gia'. Ripetibile: cio' che DISATTIVA
        # ha gia' rimesso com'era non viene toccato di nuovo.
        $eraAttivo = Test-SegnoBlocchi
        if (Test-Path -LiteralPath $NonAdmPol) { Passo 'Blocchi per gli utenti standard tolti'; Imposta-Blocchi $false }
        Passo 'Impostazioni di sistema tolte'
        Imposta-Sistema $false $eraAttivo
        try { Rimuovi-Siti } catch { Avviso "file hosts non ripristinato: $($_.Exception.Message)" }
        # DNS: se il ripristino fallisce ci si ferma, altrimenti la copia degli originali andrebbe persa
        try { Ripristina-Dns } catch { throw "DNS non ripristinati ($($_.Exception.Message)). Disinstallazione interrotta: la copia dei DNS originali resta in $FileDnsBak" }
        if (Test-Path $FileDnsBak) {
            $copia = Join-Path ([Environment]::GetFolderPath('Desktop')) 'Cancellino-dns-originali.txt'
            Copy-Item -LiteralPath $FileDnsBak -Destination $copia -Force
            Avviso "DNS originali delle schede non presenti salvati sul desktop: $copia"
        }
        Rimuovi-Script
        Ripristina-Requisiti
        if ((Test-Path $Raccolta) -or (Test-Path $ConservaPubblico) -or (Test-Path $ConservaDefault)) {
            Passo 'Icone del desktop: Desktop pubblico e profilo Default come prima'
            try {
                $nota = { param($t, $problema) if ($problema) { Avviso $t } else { Scrivi-Registro $t } }
                Ripristina-Icone @(Get-ProfiliStandard (Get-SidAmministratoriCerti)) $nota
            } catch { Avviso "icone del desktop non ripristinate: $($_.Exception.Message). Il contenuto del Desktop pubblico era in $ConservaPubblico" }
        }
        foreach ($d in ([Environment]::GetFolderPath('Desktop')), (Join-Path $env:PUBLIC 'Desktop')) {
            $l = Join-Path $d 'Cancellino.lnk'
            if (Test-Path -LiteralPath $l) { Remove-Item -LiteralPath $l -Force -ErrorAction SilentlyContinue }
        }
        Passo 'Collegamento sul desktop tolto'
        # la cartella di lavoro del processo potrebbe essere C:\Cancellino: la si sposta prima di cancellare
        [Environment]::CurrentDirectory = $env:SystemRoot
        Set-Location $env:SystemRoot
        if (Test-Path $Base) {
            $script:NonEliminati = 0
            Elimina-Elemento $Base   # non segue i collegamenti (Remove-Item -Recurse di PowerShell 5.1 puo' farlo)
            if (Test-Path $Base) { Write-Output 'AVVISO|alcuni file di C:\Cancellino sono in uso: la cartella verra'' eliminata alla chiusura del pannello' }
            else { Write-Output 'PASSO|Cartella C:\Cancellino eliminata' }
        }
    }
}
