<#
    Cancellino - pulizia dei profili degli utenti standard
    Copyleft 2026 Mario Greco - software libero, licenza GNU GPL v3 o successiva (vedi LICENSE).
    Codice scritto con Claude (Anthropic) su progetto, guida e prove dell'autore: vedi README.md.

    FILE GENERATO da sviluppo\Componi.ps1: per modificarlo cambia i file in sviluppo\parti
    e rilancia Componi.ps1 (comune.ps1 contiene le funzioni condivise con l'altro script).

    Eseguito da Windows (account SYSTEM) tramite gli script dei Criteri di gruppo locali:
      -Fase Arresto   a ogni spegnimento o riavvio
      -Fase Avvio     all'accensione: pulisce solo se l'ultimo spegnimento non ha completato la pulizia
    Usato anche dal pannello:
      -Fase Verifica  controlla impostazioni.txt e stampa gli errori (non cancella e non scrive nulla)

    Segnali in dati\:
      PULIZIA-OK       pulizia completata allo spegnimento e PC non ancora riacceso
                       (l'avvio lo cancella: da quel momento il PC e' "in uso")
      ULTIMA-PULIZIA   data dell'ultima pulizia completata senza errori

    Sicurezza:
      - non tocca mai i profili degli amministratori ne' i profili speciali di Windows;
      - se non riesce a riconoscere gli amministratori non cancella nulla;
      - non attraversa mai collegamenti (junction, link simbolici): una cartella del percorso
        che e' un collegamento viene saltata e segnalata nel registro;
      - PC in un dominio o in Microsoft Entra ID (o non verificabile): nessuna pulizia;
      - impostazioni.txt mancante o con errori: si usa l'ultima versione valida, altrimenti nessuna pulizia;
      - dei file si toglie solo l'attributo "sola lettura" (se c'e'), mai gli altri;
      - icone del desktop: sul Desktop dello studente non si sovrascrive mai un file (prima si elimina,
        se e' un collegamento solo il collegamento, poi si copia dalla raccolta).
#>
param(
    [ValidateSet('Arresto', 'Avvio', 'Verifica')]
    [string]$Fase = 'Verifica'
)

$ErrorActionPreference = 'Continue'
$Base       = Split-Path -Parent $PSCommandPath
$Dati       = Join-Path $Base 'dati'
$FilePausa  = Join-Path $Dati 'PAUSA'
$FileOk     = Join-Path $Dati 'PULIZIA-OK'
$FileUltima = Join-Path $Dati 'ULTIMA-PULIZIA'
$FileValide = Join-Path $Dati 'impostazioni-valide.txt'
$Registro   = Join-Path $Dati 'registro.txt'
$FileImp    = Join-Path $Base 'impostazioni.txt'

# ------------------------------------------------------------------ elenchi fissi
# File di un profilo Chromium: cache (sempre) e dati personali (se attivo)
$ChromiumCache = @('Cache', 'Code Cache', 'GPUCache', 'Service Worker\CacheStorage', 'Service Worker\ScriptCache',
                   'DawnCache', 'DawnGraphiteCache', 'DawnWebGPUCache')
$ChromiumPersonali = @('History', 'History-journal', 'Visited Links', 'Top Sites', 'Top Sites-journal',
                       'Shortcuts', 'Shortcuts-journal', 'Login Data', 'Login Data-journal',
                       'Login Data For Account', 'Login Data For Account-journal', 'Web Data', 'Web Data-journal',
                       'Cookies', 'Cookies-journal', 'Network\Cookies', 'Network\Cookies-journal',
                       'Sessions', 'Session Storage', 'Local Storage', 'IndexedDB',
                       'Current Session', 'Current Tabs', 'Last Session', 'Last Tabs')
# Firefox (cartella del profilo in AppData\Roaming): dati personali.
# places.sqlite contiene cronologia E segnalibri (Firefox non li separa): si cancellano entrambi,
# insieme alle copie automatiche dei segnalibri (bookmarkbackups), altrimenti Firefox li ripristinerebbe.
$FirefoxPersonali = @('cookies.sqlite', 'cookies.sqlite-wal', 'cookies.sqlite-shm',
                      'logins.json', 'logins-backup.json', 'key4.db', 'formhistory.sqlite',
                      'places.sqlite', 'places.sqlite-wal', 'places.sqlite-shm', 'bookmarkbackups',
                      'favicons.sqlite', 'favicons.sqlite-wal', 'favicons.sqlite-shm',
                      'sessionstore.jsonlz4', 'sessionstore-backups', 'webappsstore.sqlite', 'storage')

# ------------------------------------------------------------------ registro
function Scrivi([string]$Testo) {
    try {
        if (-not (Test-Path $Dati)) { New-Item -ItemType Directory -Path $Dati -Force | Out-Null }
        $riga = '{0}  [{1}]  [Pulizia {2}]  {3}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $env:COMPUTERNAME, $Fase, $Testo
        Add-Content -Path $Registro -Value $riga -Encoding UTF8
    } catch { }
}

# Leggi-Impostazioni (impostazioni.txt): in comune.ps1, la usa anche la finestra di Cancellino

# ------------------------------------------------------------------ cancellazione sicura
# Regola: dalla radice (profilo, Cestino) fino alla cartella da svuotare nessun componente puo' essere
# un collegamento. Dentro una cartella vera, ogni collegamento viene cancellato senza seguirlo.
# Lungo, Attributi, Elimina-Elemento: in comune.ps1 (vedi sotto, #@COMUNE@)
# Test-Percorso: in comune.ps1

function Segnala-Collegamento([string]$Rel) {
    if ($script:Collegamenti.Add("$($script:Prof.Nome)|$Rel")) {
        Scrivi "  $($script:Prof.Nome): ATTENZIONE '$Rel' e' un collegamento (junction o link): non pulito per sicurezza. Eliminalo a mano."
    }
}

# Elimina Radice\Rel dopo aver controllato tutte le cartelle intermedie
function Elimina-Relativo([string]$Radice, [string]$Rel) {
    $padre = Split-Path $Rel -Parent
    $esito = Test-Percorso $Radice $padre
    if ($esito -eq 'collegamento') { Segnala-Collegamento $padre; return }
    if ($esito -ne 'ok') { return }
    Elimina-Elemento ($Radice.TrimEnd('\') + '\' + $Rel)
}

# Svuota una voce relativa alla radice:
#   'Cartella\*'           svuota la cartella (la cartella resta)
#   'Cartella\file_*.db'   elimina i file che corrispondono al filtro
#   'Cartella'             elimina la cartella o il file
function Pulisci-Voce([string]$Radice, [string]$Voce) {
    $foglia = Split-Path $Voce -Leaf
    $padre  = Split-Path $Voce -Parent
    if ($foglia -notmatch '[\*\?]') { Elimina-Relativo $Radice $Voce; return }
    $esito = Test-Percorso $Radice $padre
    if ($esito -eq 'collegamento') { Segnala-Collegamento $padre; return }
    if ($esito -ne 'ok') { return }
    $cartella = Lungo ($Radice.TrimEnd('\') + '\' + $padre)
    try { $elenco = @([IO.Directory]::EnumerateFileSystemEntries($cartella, $foglia)) } catch { $script:NonEliminati++; return }
    foreach ($e in $elenco) {
        if ($foglia -eq '*' -and (Split-Path $e -Leaf) -eq 'desktop.ini') { continue }
        Elimina-Elemento $e
    }
}

function Pulisci-Browser([string]$Radice, $Imp) {
    foreach ($ud in $Imp.Browser) {
        $esito = Test-Percorso $Radice $ud
        if ($esito -eq 'collegamento') { Segnala-Collegamento $ud; continue }
        if ($esito -ne 'ok') { continue }
        # profili del browser: Default, Profile N, Guest Profile; Opera usa la cartella stessa
        $profili = @(Get-ChildItem -LiteralPath (Join-Path $Radice $ud) -Directory -Force -ErrorAction SilentlyContinue |
                     Where-Object { $_.Name -eq 'Default' -or $_.Name -like 'Profile *' -or $_.Name -eq 'Guest Profile' } |
                     ForEach-Object { "$ud\$($_.Name)" })
        if ($profili.Count -eq 0) { $profili = @($ud) }
        foreach ($p in $profili) {
            foreach ($v in $ChromiumCache) { Elimina-Relativo $Radice "$p\$v" }
            if ($Imp.DatiPersonali) { foreach ($v in $ChromiumPersonali) { Elimina-Relativo $Radice "$p\$v" } }
        }
        foreach ($v in @('GrShaderCache', 'ShaderCache', 'GraphiteDawnCache')) { Elimina-Relativo $Radice "$ud\$v" }
    }
    # Firefox: la cartella in AppData\Local contiene solo cache
    Pulisci-Voce $Radice 'AppData\Local\Mozilla\Firefox\Profiles\*'
    if ($Imp.DatiPersonali) {
        $ff = 'AppData\Roaming\Mozilla\Firefox\Profiles'
        $esito = Test-Percorso $Radice $ff
        if ($esito -eq 'collegamento') { Segnala-Collegamento $ff }
        elseif ($esito -eq 'ok') {
            foreach ($p in @(Get-ChildItem -LiteralPath (Join-Path $Radice $ff) -Directory -Force -ErrorAction SilentlyContinue)) {
                foreach ($v in $FirefoxPersonali) { Elimina-Relativo $Radice "$ff\$($p.Name)\$v" }
            }
        }
    }
}

# ------------------------------------------------------------------ funzioni in comune con il pannello
#@COMUNE@

# ------------------------------------------------------------------ profili da pulire
# Registro dell'utente (NTUSER.DAT): svuota Run/RunOnce e controlla se Desktop o Download sono stati spostati.
# Restituisce $false se il registro non si puo' caricare (pulizia non completa).
function Pulisci-Registro($Prof) {
    $nota = { param($t, $problema) Scrivi $t }
    # Usa-RegistroProfilo (comune.ps1) ricontrolla subito prima di aprire il registro che il profilo non
    # sia in uso: all'avvio uno studente potrebbe aver appena fatto l'accesso.
    return (Usa-RegistroProfilo $Prof 'Cancellino_Pulizia' {
        param($tmp)
        foreach ($k in 'Run', 'RunOnce') {
            & reg.exe query "HKU\$tmp\Software\Microsoft\Windows\CurrentVersion\$k" 2>&1 | Out-Null
            if ($LASTEXITCODE -eq 0) {
                & reg.exe delete "HKU\$tmp\Software\Microsoft\Windows\CurrentVersion\$k" /va /f 2>&1 | Out-Null
                if ($LASTEXITCODE -ne 0) { Scrivi "  $($Prof.Nome): chiave $k non svuotata"; $false }
            }
        }
        # cartelle spostate (OneDrive, reindirizzamento): non supportate, si segnalano e basta.
        # Il percorso non va nel registro: potrebbe contenere il nome di un account personale.
        $sf = "HKU\$tmp\Software\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders"
        foreach ($c in @(@('Desktop', 'Desktop'), @('{374DE290-123F-4565-9164-39C4925E467B}', 'Downloads'))) {
            $out = & reg.exe query $sf /v $c[0] 2>$null
            if ($LASTEXITCODE -ne 0) { continue }
            $r = @($out | Where-Object { $_ -match 'REG_(EXPAND_)?SZ' }) | Select-Object -First 1
            if ($r -match 'REG_(?:EXPAND_)?SZ\s+(.+)$') {
                $val = $matches[1].Trim()
                if (@("%USERPROFILE%\$($c[1])", (Join-Path $Prof.Percorso $c[1])) -notcontains $val) {
                    Scrivi "  $($Prof.Nome): ATTENZIONE la cartella $($c[1]) e' stata spostata (OneDrive o altro): non pulita, configurazione non supportata"
                }
            }
        }
        # posizione delle icone memorizzata con ATTIVA
        if ($imp.PosizioneIcone -and -not (Ripristina-Disposizione $tmp $Prof.Sid)) {
            Scrivi "  $($Prof.Nome): posizione delle icone non ripristinata"; $false
        }
    } $nota)
}

# Elementi nella radice di C: di proprieta' dell'utente. Nel registro solo il numero, non i nomi
# (potrebbero contenere nomi di studenti).
function Pulisci-RadiceC($Prof) {
    $n = 0
    foreach ($e in (Get-ChildItem -LiteralPath "$env:SystemDrive\" -Force -ErrorAction SilentlyContinue)) {
        try {
            $proprietario = (Get-Acl -LiteralPath $e.FullName -ErrorAction Stop).GetOwner([Security.Principal.SecurityIdentifier]).Value
        } catch { continue }
        if ($proprietario -eq $Prof.Sid) { Elimina-Elemento $e.FullName; $n++ }
    }
    if ($n -gt 0) { Scrivi "  $($Prof.Nome): $n elementi eliminati dalla radice di C:" }
}

# ------------------------------------------------------------------ esecuzione
$imp = Leggi-Impostazioni $FileImp

if ($Fase -eq 'Verifica') {
    # sola lettura: nessun file viene scritto
    if ($imp.Errori.Count -gt 0) { foreach ($e in $imp.Errori) { Write-Output "ERRORE|$e" }; exit 1 }
    Write-Output ("OK|{0} voci, {1} browser, dati personali: {2}, radice di C: {3}, icone: {4}" -f $imp.Cartelle.Count, $imp.Browser.Count,
                  $(if ($imp.DatiPersonali) { 'si' } else { 'no' }), $(if ($imp.RadiceC) { 'si' } else { 'no' }), @($imp.Icone).Count)
    exit 0
}

if (Test-Path $FilePausa) { Scrivi 'Cancellino in manutenzione (DISATTIVA): nessuna pulizia'; exit 0 }

if ($Fase -eq 'Avvio' -and (Test-Path $FileOk)) {
    # spegnimento regolare con pulizia completata: da qui inizia un nuovo utilizzo del PC
    Remove-Item $FileOk -Force -ErrorAction SilentlyContinue
    if (Test-Path $FileOk) { Scrivi 'ATTENZIONE: segnale PULIZIA-OK non cancellabile: pulizia di riserva comunque' }
    else { exit 0 }
}
Remove-Item $FileOk -Force -ErrorAction SilentlyContinue
if ($Fase -eq 'Avvio') { Scrivi 'Pulizia di riserva: l''ultimo spegnimento non ha completato la pulizia (spegnimento forzato o errori)' }

$motivo = Test-NonSupportato
if ($motivo) { Scrivi "Pulizia annullata: $motivo (configurazione non supportata)"; exit 0 }

if ($imp.Errori.Count -gt 0) {
    $valide = Leggi-Impostazioni $FileValide
    if ($valide.Errori.Count -eq 0) {
        Scrivi "impostazioni.txt: $($imp.Errori[0]). Uso l'ultima versione valida."
        $imp = $valide
    } else {
        Scrivi "impostazioni.txt: $($imp.Errori[0]). Non esiste una versione valida: pulizia saltata."
        exit 0
    }
} else {
    # copia dell'ultima configurazione valida (scritta solo qui, come SYSTEM)
    try { Copy-Item -LiteralPath $FileImp -Destination $FileValide -Force -ErrorAction Stop } catch { }
}

$admin = Get-SidAmministratori
if ($admin.Count -eq 0) { Scrivi 'Pulizia annullata: amministratori non riconosciuti (per sicurezza non si cancella nulla)'; exit 0 }

try { $profili = @(Get-ProfiliStandard $admin) }
catch { Scrivi "Pulizia annullata: elenco dei profili illeggibile ($($_.Exception.Message))"; exit 0 }

$inizio = Get-Date
$script:NonEliminati = 0
$script:Collegamenti = New-Object System.Collections.Generic.HashSet[string]
$incompleta = $false
$puliti = 0
# icone del desktop (solo se ci sono regole): Desktop pubblico, profilo Default, poi un profilo alla volta
$nota = { param($t, $problema) Scrivi $t }
$icone = $null
try { $icone = Prepara-Icone $imp $nota }
catch { $incompleta = $true; Scrivi "Icone del desktop: errore ($($_.Exception.Message))" }
foreach ($prof in $profili) {
    $script:Prof = $prof
    $prof.Caricato = Test-Path "Registry::HKEY_USERS\$($prof.Sid)"   # di nuovo ora: la pulizia dei profili precedenti richiede tempo
    if ($prof.Caricato) { Scrivi "  $($prof.Nome): profilo in uso, saltato"; $incompleta = $true; continue }
    if ((Test-Percorso $prof.Percorso '') -ne 'ok') { Scrivi "  $($prof.Nome): cartella del profilo non valida, saltato"; $incompleta = $true; continue }
    try {
        $prima = $script:NonEliminati
        foreach ($v in $imp.Cartelle) { Pulisci-Voce $prof.Percorso $v }
        Pulisci-Browser $prof.Percorso $imp
        if (-not (Pulisci-Registro $prof)) { $incompleta = $true }
        Pulisci-Voce "$env:SystemDrive\`$Recycle.Bin" "$($prof.Sid)\*"
        if ($imp.RadiceC) { Pulisci-RadiceC $prof }
        if ($icone) { Applica-IconeProfilo $prof $icone $nota }
        $n = $script:NonEliminati - $prima
        if ($n -gt 0) { Scrivi "  $($prof.Nome): $n elementi non eliminati (in uso o protetti)" }
    } catch {
        $incompleta = $true
        Scrivi "  $($prof.Nome): errore durante la pulizia: $($_.Exception.Message)"
    }
    $puliti++
}
if ($script:NonEliminati -gt 0 -or $script:Collegamenti.Count -gt 0) { $incompleta = $true }

$sec = [int]((Get-Date) - $inizio).TotalSeconds
if ($incompleta) {
    Scrivi ("Pulizia NON completa: {0} profili in {1} s, {2} elementi non eliminabili, {3} collegamenti saltati. Si riprova alla prossima accensione." -f
            $puliti, $sec, $script:NonEliminati, $script:Collegamenti.Count)
} else {
    $ora = Get-Date -Format 'yyyy-MM-dd HH:mm'
    Set-Content -Path $FileUltima -Value $ora -Encoding UTF8
    if ($Fase -eq 'Arresto') { Set-Content -Path $FileOk -Value $ora -Encoding UTF8 }   # all'avvio non serve la pulizia di riserva
    Scrivi ("Pulizia completata: {0} profili in {1} s" -f $puliti, $sec)
}
exit 0
