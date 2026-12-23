# =====================================================================
#  COMUNE - funzioni usate sia dal pannello (Cancellino.ps1) sia dalla pulizia (Pulizia-Utenti.ps1)
#  Unica fonte: sviluppo\parti\comune.ps1. Componi.ps1 la inserisce nei due script al posto di #@COMUNE@:
#  correggere qui, mai nelle copie dentro gli script.
#  Usa $script:NonEliminati (contatore degli elementi non eliminati).
# =====================================================================

# ------------------------------------------------------------------ cancellazione che non segue i collegamenti
function Lungo([string]$p) { if ($p.StartsWith('\\?\')) { $p } else { '\\?\' + $p } }
# $null = non esiste; 'errore' = esiste ma non si puo' leggere (conta come pulizia non completa)
function Attributi([string]$p) {
    try { return [IO.File]::GetAttributes((Lungo $p)) }
    catch {
        $e = $_.Exception; if ($e.InnerException) { $e = $e.InnerException }   # le chiamate .NET arrivano "incartate"
        if ($e -is [IO.FileNotFoundException] -or $e -is [IO.DirectoryNotFoundException]) { return $null }
        return 'errore'
    }
}

function Elimina-Elemento([string]$Percorso) {
    $p = Lungo $Percorso
    $attr = Attributi $p
    if ($null -eq $attr) { return }
    if ($attr -is [string]) { $script:NonEliminati++; return }
    $sl = [IO.FileAttributes]::ReadOnly
    try {
        # Di un elemento si toglie solo "sola lettura", che impedisce la cancellazione.
        # (Un hard link condivide gli attributi con il file originale: gli altri non si toccano mai.)
        if ($attr -band [IO.FileAttributes]::ReparsePoint) {
            # si cancella il collegamento, mai la destinazione
            if ($attr -band $sl) { [IO.File]::SetAttributes($p, ($attr -bxor $sl)) }
            if ($attr -band [IO.FileAttributes]::Directory) { [IO.Directory]::Delete($p, $false) } else { [IO.File]::Delete($p) }
            return
        }
        if ($attr -band [IO.FileAttributes]::Directory) {
            foreach ($figlio in @([IO.Directory]::EnumerateFileSystemEntries($p))) { Elimina-Elemento $figlio }
            if ($attr -band $sl) { [IO.File]::SetAttributes($p, ($attr -bxor $sl)) }
            [IO.Directory]::Delete($p, $false)
        } else {
            if ($attr -band $sl) { [IO.File]::SetAttributes($p, ($attr -bxor $sl)) }
            [IO.File]::Delete($p)
        }
    } catch {
        $script:NonEliminati++
    }
}


# Dalla radice fino a Radice\Rel nessun componente puo' essere un collegamento.
# 'ok' = tutte cartelle vere; 'collegamento' = un componente e' un collegamento; 'assente' = non esiste
function Test-Percorso([string]$Radice, [string]$Rel) {
    $p = $Radice.TrimEnd('\')
    $parti = @($Rel -split '\\' | Where-Object { $_ })
    for ($i = -1; $i -lt $parti.Count; $i++) {
        if ($i -ge 0) { $p = $p + '\' + $parti[$i] }
        $a = Attributi $p
        if ($null -eq $a) { return 'assente' }
        if ($a -is [string]) { $script:NonEliminati++; return 'errore' }
        if ($a -band [IO.FileAttributes]::ReparsePoint) { return 'collegamento' }
        if (-not ($a -band [IO.FileAttributes]::Directory)) { return 'assente' }
    }
    return 'ok'
}

# ------------------------------------------------------------------ configurazioni non supportate
function Test-NonSupportato {
    try {
        $cs = Get-CimInstance Win32_ComputerSystem -ErrorAction Stop
        if ($null -eq $cs.PartOfDomain) { return 'tipo di PC non verificabile' }
        if ($cs.PartOfDomain) { return 'PC in un dominio Active Directory' }
        $j = 'HKLM:\SYSTEM\CurrentControlSet\Control\CloudDomainJoin\JoinInfo'
        if ((Test-Path $j) -and @(Get-ChildItem $j -ErrorAction Stop).Count -gt 0) { return 'PC unito a Microsoft Entra ID' }
        return $null
    } catch { return 'tipo di PC non verificabile' }
}

# ------------------------------------------------------------------ amministratori e profili
# SID dei membri di un gruppo locale (dato il SID del gruppo), compresi i membri dei gruppi locali
# annidati. Insieme vuoto = gruppo vuoto o non leggibile.
function Get-SidMembri([string]$SidGruppo) {
    $sid = New-Object System.Collections.Generic.HashSet[string]
    try {
        foreach ($m in (Get-LocalGroupMember -SID $SidGruppo -ErrorAction Stop)) {
            [void]$sid.Add($m.SID.Value)
            if (Get-LocalGroup -SID $m.SID -ErrorAction SilentlyContinue) {
                foreach ($mm in (Get-LocalGroupMember -SID $m.SID -ErrorAction Stop)) { [void]$sid.Add($mm.SID.Value) }
            }
        }
    } catch {
        # Get-LocalGroupMember fallisce se nel gruppo c'e' un account eliminato: si usa ADSI
        $sid.Clear()
        try {
            $nome = (New-Object Security.Principal.SecurityIdentifier($SidGruppo)).Translate([Security.Principal.NTAccount]).Value.Split('\')[-1]
            # anche un solo membro non leggibile rende l'elenco incompleto: si scarta tutto
            foreach ($m in @(([ADSI]"WinNT://./$nome,group").Invoke('Members'))) {
                $b = $m.GetType().InvokeMember('objectSid', 'GetProperty', $null, $m, $null)
                [void]$sid.Add((New-Object Security.Principal.SecurityIdentifier($b, 0)).Value)
            }
        } catch { $sid.Clear() }
    }
    return ,$sid
}

# SID degli amministratori: membri del gruppo Administrators (anche tramite gruppi locali annidati).
# Insieme vuoto = riconoscimento fallito (il gruppo contiene sempre almeno l'Administrator integrato).
function Get-SidAmministratori {
    $sid = Get-SidMembri 'S-1-5-32-544'
    # l'Administrator integrato (SID ...-500) e' sempre nel gruppo: se manca, l'elenco non e' affidabile
    if (-not @($sid | Where-Object { $_ -match '^S-1-5-21-.+-500$' })) { $sid.Clear() }
    return ,$sid
}

# Profili degli utenti standard: account locali veri, esclusi amministratori e Administrator integrato.
# $Admin vuoto = amministratori non riconosciuti: errore (mai considerare "standard" un profilo incerto).
function Get-ProfiliStandard($Admin) {
    if ($null -eq $Admin -or $Admin.Count -eq 0) { throw 'amministratori non riconosciuti' }
    $elenco = @()
    foreach ($k in (Get-ChildItem 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList' -ErrorAction Stop)) {
        $sid = $k.PSChildName
        if ($sid -notmatch '^S-1-5-21-\d+-\d+-\d+-\d+$') { continue }        # solo account veri (no SYSTEM, servizi, .bak)
        if ($Admin.Contains($sid)) { continue }
        if ($sid -match '-500$') { continue }                                 # amministratore integrato
        $percorso = (Get-ItemProperty $k.PSPath -ErrorAction SilentlyContinue).ProfileImagePath
        if (-not $percorso -or -not (Test-Path -LiteralPath $percorso)) { continue }
        # nome dell'account (puo' differire dalla cartella, es. Alunno.PC01); $null se l'account non esiste piu'
        $account = try { (New-Object Security.Principal.SecurityIdentifier($sid)).Translate([Security.Principal.NTAccount]).Value.Split('\')[-1] } catch { $null }
        $elenco += [pscustomobject]@{ Sid = $sid; Percorso = $percorso; Nome = (Split-Path $percorso -Leaf); Account = $account
                                      Caricato = (Test-Path "Registry::HKEY_USERS\$sid") }
    }
    return $elenco
}

# ------------------------------------------------------------------ impostazioni.txt
# Restituisce: Cartelle, Browser, DatiPersonali, RadiceC, PosizioneIcone, Icone (Nome, Destinatari), Errori (righe con numero).
# File mancante o illeggibile = errore (mai valori predefiniti).
function Leggi-Impostazioni([string]$File) {
    $r = [pscustomobject]@{ Cartelle = @(); Browser = @(); DatiPersonali = $true; RadiceC = $true; PosizioneIcone = $true; Icone = @(); Errori = @() }
    try { $testo = @(Get-Content -LiteralPath $File -Encoding UTF8 -ErrorAction Stop) }
    catch { $r.Errori = @("file $(Split-Path $File -Leaf) mancante o illeggibile"); return $r }
    $cartelle = New-Object System.Collections.Generic.List[string]
    $browser  = New-Object System.Collections.Generic.List[string]
    $errori   = New-Object System.Collections.Generic.List[string]
    $icone    = New-Object System.Collections.Generic.List[object]
    $sezione = ''; $n = 0
    foreach ($grezza in $testo) {
        $n++
        $riga = $grezza.Trim()
        if ($riga -eq '' -or $riga.StartsWith('#')) { continue }
        if ($riga -match '^\[(.+)\]$') {
            $sezione = $matches[1].Trim().ToUpper()
            if ($sezione -notin @('CARTELLE', 'BROWSER', 'OPZIONI', 'ICONE')) { $errori.Add("riga $($n): sezione sconosciuta [$sezione]") }
            continue
        }
        switch ($sezione) {
            { $_ -in 'CARTELLE', 'BROWSER' } {
                $riga = $riga.TrimEnd('\')
                $padre = Split-Path $riga -Parent
                if ($riga -match '^[A-Za-z]:' -or $riga.StartsWith('\') -or $riga -match '\.\.' -or $riga -match '[<>"|/]') {
                    $errori.Add("riga $($n): percorso non valido (deve essere relativo al profilo): $riga")
                } elseif ($riga -match '[\*\?]' -and ($sezione -eq 'BROWSER' -or -not $padre -or $padre -match '[\*\?]')) {
                    $errori.Add("riga $($n): * e ? sono ammessi solo nell'ultima parte, dopo una cartella (es. Desktop\*): $riga")
                } elseif ($sezione -eq 'CARTELLE') { $cartelle.Add($riga) } else { $browser.Add($riga) }
            }
            'OPZIONI' {
                if ($riga -match '^DatiPersonaliBrowser\s*=\s*(si|no)$') { $r.DatiPersonali = ($matches[1] -eq 'si') }
                elseif ($riga -match '^PuliziaRadiceC\s*=\s*(si|no)$') { $r.RadiceC = ($matches[1] -eq 'si') }
                elseif ($riga -match '^PosizioneIcone\s*=\s*(si|no)$') { $r.PosizioneIcone = ($matches[1] -eq 'si') }
                else { $errori.Add("riga $($n): opzione non valida: $riga (atteso: DatiPersonaliBrowser, PuliziaRadiceC o PosizioneIcone = si oppure no)") }
            }
            'ICONE' {
                if ($riga -notmatch '^(.+?)\s*=\s*(.*)$') { $errori.Add("riga $($n): atteso Nome.lnk = destinatari: $riga"); break }
                $nome = $matches[1].Trim()
                $dest = @($matches[2].Split(',') | ForEach-Object { $_.Trim() } | Where-Object { $_ } |
                          ForEach-Object { if ($_ -eq 'nuovi') { 'nuovi' } else { $_ } })
                $errati = @($dest | Where-Object { $_ -ne '*' -and $_ -notmatch '^@?[^\\/\[\]:;|=,+*?<>"@]+$' })
                if (-not (Test-NomeIcona $nome)) { $errori.Add("riga $($n): nome di icona non valido (atteso Nome.lnk o Nome.url, senza percorso): $nome") }
                elseif ($dest.Count -eq 0) { $errori.Add("riga $($n): nessun destinatario per $nome (es. $nome = *)") }
                elseif ($errati.Count -gt 0) { $errori.Add("riga $($n): destinatario non valido per $($nome): $($errati[0])") }
                elseif (@($icone | Where-Object { $_.Nome -eq $nome }).Count -gt 0) { $errori.Add("riga $($n): icona ripetuta: $nome") }
                else { $icone.Add([pscustomobject]@{ Nome = $nome; Destinatari = $dest }) }
            }
            default { $errori.Add("riga $($n): voce fuori da una sezione: $riga") }
        }
    }
    $r.Cartelle = $cartelle.ToArray()
    $r.Browser  = $browser.ToArray()
    $r.Icone    = $icone.ToArray()
    if ($cartelle.Count -eq 0 -and $errori.Count -eq 0) { $errori.Add('nessuna cartella da pulire nella sezione [CARTELLE]') }
    $r.Errori   = $errori.ToArray()
    return $r
}

# ------------------------------------------------------------------ icone del desktop
# Raccolta (C:\Cancellino\icone): le icone (.lnk, .url) che si possono dare agli utenti standard.
# Regole in impostazioni.txt, sezione [ICONE]:  Nome.lnk = destinatari, separati da virgola:
#   *       tutti gli utenti standard
#   nuovi   profilo modello Default (account creati dopo) e account standard non citati in nessuna regola
#   Nome    un account locale;   @Nome   i membri di un gruppo locale
# Con almeno una regola: il Desktop pubblico resta vuoto (contenuto spostato in dati\desktop-pubblico,
# le icone anche nella raccolta) e il Desktop del profilo Default contiene solo le icone dei "nuovi".
# Le note vanno a $Nota: scriptblock con parametri (testo, problema).
$Raccolta         = Join-Path $Base 'icone'
$ConservaPubblico = Join-Path $Dati 'desktop-pubblico'
$ConservaDefault  = Join-Path $Dati 'desktop-default'

function Test-NomeIcona([string]$Nome) { $Nome -match '^[^\\/:*?"<>|]+\.(lnk|url)$' -and -not $Nome.StartsWith('.') }
function Get-DesktopPubblico { [Environment]::GetFolderPath('CommonDesktopDirectory') }
function Get-DesktopDefault {
    $p = (Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList' -ErrorAction Stop).Default
    if (-not $p) { throw 'cartella del profilo Default non trovata' }
    return (Join-Path ([Environment]::ExpandEnvironmentVariables($p)) 'Desktop')
}
# Nomi delle icone nella raccolta (solo file veri .lnk e .url). Da chiamare sempre come @(Get-IconeRaccolta).
function Get-IconeRaccolta {
    if (-not (Test-Path -LiteralPath $Raccolta)) { return }
    Get-ChildItem -LiteralPath $Raccolta -File -Force -ErrorAction Stop |
        Where-Object { $_.Name -match '\.(lnk|url)$' -and -not ($_.Attributes -band [IO.FileAttributes]::ReparsePoint) } |
        ForEach-Object { $_.Name }
}

# Copia di un file o di una cartella. Mai seguire i collegamenti: se $Da e' un collegamento non si
# copia ($false); i collegamenti dentro una cartella si saltano. Il nuovo file prende i permessi della
# cartella di destinazione (per questo "spostare" e' sempre copia + eliminazione).
function Copia-Elemento([string]$Da, [string]$A) {
    $attr = Attributi $Da
    if ($null -eq $attr -or $attr -is [string] -or ($attr -band [IO.FileAttributes]::ReparsePoint)) { return $false }
    try {
        if ($attr -band [IO.FileAttributes]::Directory) {
            [void][IO.Directory]::CreateDirectory((Lungo $A))
            $ok = $true
            foreach ($f in @([IO.Directory]::EnumerateFileSystemEntries((Lungo $Da)))) {
                $nome = [IO.Path]::GetFileName($f)
                $af = Attributi ($Da.TrimEnd('\') + '\' + $nome)
                if ($af -isnot [string] -and $null -ne $af -and ($af -band [IO.FileAttributes]::ReparsePoint)) { continue }
                if (-not (Copia-Elemento ($Da.TrimEnd('\') + '\' + $nome) ($A.TrimEnd('\') + '\' + $nome))) { $ok = $false }
            }
            return $ok
        }
        [IO.File]::Copy((Lungo $Da), (Lungo $A), $false)
        return $true
    } catch { return $false }
}

# Sposta un elemento in una cartella di conservazione. Un collegamento non si copia: si elimina solo il
# collegamento. Se nella conservazione c'e' gia' un elemento con lo stesso nome (es. icona ricreata
# dall'aggiornamento di un programma), l'originale si elimina e basta.
function Sposta-InConserva([string]$Src, [string]$Conserva, [string]$Dove, [scriptblock]$Nota) {
    $nome = Split-Path $Src -Leaf
    $a = Attributi $Src
    if ($null -eq $a) { return }
    if ($a -is [string]) { $script:NonEliminati++; & $Nota "$($Dove): '$nome' non leggibile" $true; return }
    if ($a -band [IO.FileAttributes]::ReparsePoint) {
        Elimina-Elemento $Src
        & $Nota "$($Dove): '$nome' era un collegamento (junction o link): eliminato senza toccare la destinazione" $false
        return
    }
    if (-not (Test-Path -LiteralPath $Conserva)) { New-Item -ItemType Directory -Path $Conserva -Force | Out-Null }
    $dst = Join-Path $Conserva $nome
    if ($null -eq (Attributi $dst)) {
        if (-not (Copia-Elemento $Src $dst)) {
            Elimina-Elemento $dst
            $script:NonEliminati++
            & $Nota "$($Dove): '$nome' non copiato in $($Conserva): lasciato al suo posto" $true
            return
        }
        & $Nota "$($Dove): '$nome' spostato in $Conserva" $false
    }
    Elimina-Elemento $Src
}

# Desktop pubblico sempre vuoto (tranne desktop.ini): tutto in dati\desktop-pubblico, le icone anche
# nella raccolta (se non ci sono gia': vince la copia della raccolta).
function Svuota-DesktopPubblico([scriptblock]$Nota) {
    $pub = Get-DesktopPubblico
    if (-not $pub) { & $Nota 'Desktop pubblico non trovato' $true; return }
    $a = Attributi $pub
    if ($null -eq $a) { return }
    if ($a -is [string] -or ($a -band [IO.FileAttributes]::ReparsePoint)) {
        $script:NonEliminati++; & $Nota "ATTENZIONE: Desktop pubblico ($pub) illeggibile o collegamento: non svuotato" $true; return
    }
    foreach ($e in @([IO.Directory]::EnumerateFileSystemEntries((Lungo $pub)))) {
        $nome = [IO.Path]::GetFileName($e)
        if ($nome -eq 'desktop.ini') { continue }
        $src = Join-Path $pub $nome
        $ae = Attributi $src
        if ($nome -match '\.(lnk|url)$' -and $ae -isnot [string] -and $null -ne $ae -and
            -not ($ae -band ([IO.FileAttributes]::ReparsePoint -bor [IO.FileAttributes]::Directory))) {
            if (-not (Test-Path -LiteralPath $Raccolta)) { New-Item -ItemType Directory -Path $Raccolta -Force | Out-Null }
            if ($null -eq (Attributi (Join-Path $Raccolta $nome))) { [void](Copia-Elemento $src (Join-Path $Raccolta $nome)) }
        }
        Sposta-InConserva $src $ConservaPubblico 'Desktop pubblico' $Nota
    }
}

# Icone per un account: regole con *, con il suo nome o con un suo gruppo; se nessuna regola lo cita
# (per nome o per gruppo), anche quelle dei "nuovi". Profilo Default: $Sid e $Account vuoti.
# $Gruppi: nome del gruppo -> SID dei membri ($null = gruppo inesistente).
function Get-IconeAccount($Regole, [string]$Sid, [string]$Account, $Gruppi) {
    $voluti = New-Object System.Collections.Generic.List[string]
    $citato = $false
    foreach ($r in $Regole) {
        foreach ($d in $r.Destinatari) {
            $si = $false
            if ($d -eq '*') { $si = $true }
            elseif ($d -eq 'nuovi') { }
            elseif ($d.StartsWith('@')) {
                $m = $Gruppi[$d.Substring(1)]
                if ($Sid -and $m -and $m.Contains($Sid)) { $si = $true; $citato = $true }
            }
            elseif ($Account -and $d -eq $Account) { $si = $true; $citato = $true }
            if ($si -and -not $voluti.Contains($r.Nome)) { $voluti.Add($r.Nome) }
        }
    }
    if (-not $citato) {
        foreach ($r in $Regole) { if ($r.Destinatari -contains 'nuovi' -and -not $voluti.Contains($r.Nome)) { $voluti.Add($r.Nome) } }
    }
    return ,$voluti.ToArray()
}
function Get-MappaGruppi($Regole) {
    $mappa = @{}
    foreach ($d in @($Regole | ForEach-Object { $_.Destinatari } | Where-Object { $_.StartsWith('@') })) {
        $g = $d.Substring(1)
        if ($mappa.ContainsKey($g)) { continue }
        $sidG = try { (Get-LocalGroup -Name $g -ErrorAction Stop).SID.Value } catch { $null }
        $mappa[$g] = if ($sidG) { Get-SidMembri $sidG } else { $null }
    }
    return $mappa
}

# In un Desktop: le icone della raccolta assegnate ci sono, le altre della raccolta no.
# Mai sovrascrivere: prima si elimina l'elemento esistente (se e' un collegamento, solo il collegamento),
# poi si copia. Cosi' un file messo dallo studente al posto di un'icona non fa scrivere altrove.
# Restituisce il numero di icone non aggiornate.
function Sync-Icone([string]$Desktop, [string[]]$Volute, [string[]]$Tutte) {
    $errori = 0
    foreach ($n in $Tutte) {
        $dst = Join-Path $Desktop $n
        $prima = $script:NonEliminati
        Elimina-Elemento $dst
        if ($script:NonEliminati -gt $prima) { $errori++; continue }
        if ($Volute -contains $n -and -not (Copia-Elemento (Join-Path $Raccolta $n) $dst)) { $errori++ }
    }
    return $errori
}

# Desktop del profilo Default: solo le icone dei "nuovi" (e di tutti); cio' che c'era prima
# di Cancellino si sposta in dati\desktop-default.
function Sync-DesktopDefault($Regole, [string[]]$Tutte, [scriptblock]$Nota) {
    try { $def = Get-DesktopDefault } catch { $script:NonEliminati++; & $Nota "profilo Default: $($_.Exception.Message)" $true; return }
    $radice = Split-Path $def -Parent
    $esito = if ((Test-Percorso $radice '') -eq 'ok') { Test-Percorso $radice 'Desktop' } else { 'errore' }
    if ($esito -eq 'assente' -and $null -eq (Attributi $def)) {
        try { New-Item -ItemType Directory -Path $def -Force -ErrorAction Stop | Out-Null; $esito = 'ok' } catch { }
    }
    if ($esito -ne 'ok') { $script:NonEliminati++; & $Nota "ATTENZIONE: Desktop del profilo Default ($def) non valido o collegamento: non aggiornato" $true; return }
    foreach ($e in @([IO.Directory]::EnumerateFileSystemEntries((Lungo $def)))) {
        $nome = [IO.Path]::GetFileName($e)
        if ($nome -eq 'desktop.ini' -or $Tutte -contains $nome) { continue }
        Sposta-InConserva (Join-Path $def $nome) $ConservaDefault 'profilo Default' $Nota
    }
    $err = Sync-Icone $def (Get-IconeAccount $Regole '' '' @{}) $Tutte
    if ($err -gt 0) { & $Nota "profilo Default: $err icone non aggiornate" $true }
}

# Prima dei profili: Desktop pubblico, controlli e profilo Default.
# Restituisce $null se la gestione delle icone non e' attiva (nessuna regola).
function Prepara-Icone($Imp, [scriptblock]$Nota) {
    if (@($Imp.Icone).Count -eq 0) { return $null }
    Svuota-DesktopPubblico $Nota
    $tutte = @(Get-IconeRaccolta)
    $mancanti = @($Imp.Icone | Where-Object { $tutte -notcontains $_.Nome } | ForEach-Object { $_.Nome })
    if ($mancanti.Count -gt 0) { & $Nota "icone assegnate ma assenti dalla raccolta ($Raccolta): $($mancanti -join ', ')" $true }
    $gruppi = Get-MappaGruppi $Imp.Icone
    foreach ($g in @($gruppi.Keys)) { if ($null -eq $gruppi[$g]) { & $Nota "gruppo locale '$g' inesistente: le sue regole sono ignorate" $true } }
    Sync-DesktopDefault $Imp.Icone $tutte $Nota
    return @{ Regole = $Imp.Icone; Gruppi = $gruppi; Tutte = $tutte }
}

# Desktop di un profilo standard ($Prof: Sid, Percorso, Nome, Account), dopo la pulizia.
function Applica-IconeProfilo($Prof, $Icone, [scriptblock]$Nota) {
    $esito = Test-Percorso $Prof.Percorso 'Desktop'
    $desk = Join-Path $Prof.Percorso 'Desktop'
    if ($esito -eq 'assente' -and (Test-Percorso $Prof.Percorso '') -eq 'ok' -and $null -eq (Attributi $desk)) {
        try { New-Item -ItemType Directory -Path $desk -Force -ErrorAction Stop | Out-Null; $esito = 'ok' } catch { }
    }
    if ($esito -ne 'ok') { & $Nota "  $($Prof.Nome): Desktop non valido o collegamento: icone non copiate" $true; return }
    $voluti = Get-IconeAccount $Icone.Regole $Prof.Sid $Prof.Account $Icone.Gruppi
    $err = Sync-Icone $desk $voluti $Icone.Tutte
    if ($err -gt 0) { & $Nota "  $($Prof.Nome): $err icone non aggiornate sul desktop" $true }
}

# Disinstallazione: via le icone della raccolta dai Desktop degli utenti standard e dal profilo
# Default; tornano al loro posto gli elementi conservati del Desktop pubblico e del profilo Default.
function Ripristina-Icone($Profili, [scriptblock]$Nota) {
    $tutte = @(Get-IconeRaccolta)
    foreach ($prof in $Profili) {
        if ((Test-Percorso $prof.Percorso 'Desktop') -eq 'ok') { [void](Sync-Icone (Join-Path $prof.Percorso 'Desktop') @() $tutte) }
    }
    $mete = @(,@($ConservaPubblico, (Get-DesktopPubblico)))
    try {
        $def = Get-DesktopDefault
        if ((Test-Percorso (Split-Path $def -Parent) 'Desktop') -eq 'ok') { [void](Sync-Icone $def @() $tutte); $mete += ,@($ConservaDefault, $def) }
    } catch { }
    foreach ($m in $mete) {
        if (-not $m[1] -or -not (Test-Path -LiteralPath $m[0])) { continue }
        foreach ($e in @(Get-ChildItem -LiteralPath $m[0] -Force)) {
            $dst = Join-Path $m[1] $e.Name
            if ($null -ne (Attributi $dst)) { continue }
            if (Copia-Elemento $e.FullName $dst) { & $Nota "'$($e.Name)' rimesso in $($m[1])" $false }
            else { & $Nota "'$($e.Name)' non rimesso in $($m[1]): resta in $($m[0])" $true }
        }
    }
}

# ------------------------------------------------------------------ registro di un profilo
# Apre il registro (NTUSER.DAT) di un profilo non in uso come HKU\$Nome, esegue $Azione (riceve $Nome;
# un $false tra i risultati = non riuscita) e lo richiude. Profilo in uso: non si tocca (aprirlo
# impedirebbe a Windows di caricarlo: lo studente riceverebbe un profilo temporaneo).
function Usa-RegistroProfilo($Prof, [string]$Nome, [scriptblock]$Azione, [scriptblock]$Nota) {
    $ErrorActionPreference = 'Continue'      # reg.exe scrive su stderr: non deve diventare un errore bloccante
    $dat = Join-Path $Prof.Percorso 'NTUSER.DAT'
    if (-not (Test-Path -LiteralPath $dat)) { return $true }
    if (Test-Path "Registry::HKEY_USERS\$($Prof.Sid)") { & $Nota "  $($Prof.Nome): accesso in corso, registro non toccato" $true; return $false }
    & reg.exe load "HKU\$Nome" "$dat" 2>&1 | Out-Null
    if ($LASTEXITCODE -ne 0) { & $Nota "  $($Prof.Nome): registro non caricabile" $true; return $false }
    $ok = $true
    try { if (@(& $Azione $Nome) -contains $false) { $ok = $false } }
    catch { & $Nota "  $($Prof.Nome): errore nel registro ($($_.Exception.Message))" $true; $ok = $false }
    finally {
        [gc]::Collect(); Start-Sleep -Milliseconds 300
        & reg.exe unload "HKU\$Nome" 2>&1 | Out-Null
        if ($LASTEXITCODE -ne 0) {
            Start-Sleep -Seconds 2
            & reg.exe unload "HKU\$Nome" 2>&1 | Out-Null
            if ($LASTEXITCODE -ne 0) { & $Nota "  $($Prof.Nome): registro dell'utente non scaricato" $true; $ok = $false }
        }
    }
    return $ok
}

# ------------------------------------------------------------------ posizione delle icone
# Windows tiene la disposizione del Desktop nel registro dell'utente (posizione delle icone, griglia,
# dimensione): HKCU\Software\Microsoft\Windows\Shell\Bags\1\Desktop. Il formato non e' documentato:
# i valori si copiano cosi' come sono, mai modificati. Copia in dati\disposizione-icone\<SID>.txt,
# una riga per valore: nome|tipo|dati (Binary e String in Base64).
$CartellaDisposizioni = Join-Path $Dati 'disposizione-icone'
$ChiaveDisposizione   = 'Software\Microsoft\Windows\Shell\Bags\1\Desktop'
function Get-FileDisposizione([string]$Sid) { Join-Path $CartellaDisposizioni "$Sid.txt" }

# Dal registro aperto in HKU\$Radice (o HKU\<SID> se il profilo e' in uso) alla copia.
# $false = nessuna disposizione da memorizzare (account mai usato o icone mai spostate).
function Salva-Disposizione([string]$Radice, [string]$Sid) {
    $k = [Microsoft.Win32.Registry]::Users.OpenSubKey("$Radice\$ChiaveDisposizione", $false)
    if (-not $k) { return $false }
    $righe = New-Object System.Collections.Generic.List[string]
    try {
        foreach ($n in $k.GetValueNames()) {
            if (-not $n -or $n.Contains('|')) { continue }
            $tipo = "$($k.GetValueKind($n))"
            $v = $k.GetValue($n, $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
            if ($tipo -eq 'Binary') { $righe.Add("$n|Binary|$([Convert]::ToBase64String([byte[]]$v))") }
            elseif ($tipo -in 'DWord', 'QWord') { $righe.Add("$n|$tipo|$v") }
            elseif ($tipo -in 'String', 'ExpandString') { $righe.Add("$n|$tipo|$([Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes([string]$v)))") }
        }
    } finally { $k.Close() }
    if (-not @($righe | Where-Object { $_.StartsWith('IconLayouts|') })) { return $false }
    if (-not (Test-Path -LiteralPath $CartellaDisposizioni)) { New-Item -ItemType Directory -Path $CartellaDisposizioni -Force | Out-Null }
    [IO.File]::WriteAllLines((Get-FileDisposizione $Sid), $righe.ToArray())
    return $true
}
# Dalla copia al registro aperto in HKU\$Radice. Nessuna copia per questo account: niente da fare.
function Ripristina-Disposizione([string]$Radice, [string]$Sid) {
    $f = Get-FileDisposizione $Sid
    if (-not (Test-Path -LiteralPath $f)) { return $true }
    $k = $null
    try {
        $k = [Microsoft.Win32.Registry]::Users.CreateSubKey("$Radice\$ChiaveDisposizione")
        foreach ($r in [IO.File]::ReadAllLines($f)) {
            $p = $r.Split('|', 3)
            if ($p.Count -ne 3) { continue }
            if ($p[1] -eq 'Binary') { $k.SetValue($p[0], [Convert]::FromBase64String($p[2]), [Microsoft.Win32.RegistryValueKind]::Binary) }
            elseif ($p[1] -eq 'DWord') { $k.SetValue($p[0], [int]$p[2], [Microsoft.Win32.RegistryValueKind]::DWord) }
            elseif ($p[1] -eq 'QWord') { $k.SetValue($p[0], [long]$p[2], [Microsoft.Win32.RegistryValueKind]::QWord) }
            elseif ($p[1] -in 'String', 'ExpandString') {
                $k.SetValue($p[0], [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($p[2])), [Microsoft.Win32.RegistryValueKind]$p[1])
            }
        }
        return $true
    } catch { return $false }
    finally { if ($k) { $k.Close() } }
}
