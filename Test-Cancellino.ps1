<#
    Cancellino - prove automatiche (non installa nulla, non tocca Windows)
    Copyleft 2026 Mario Greco - software libero, licenza GNU GPL v3 o successiva (vedi LICENSE).
    Codice scritto con Claude (Anthropic) su progetto, guida e prove dell'autore: vedi README.md.

    1. Sintassi: legge Cancellino.ps1, Pulizia-Utenti.ps1, gui\Finestra.ps1 e questo file con il lettore
       di PowerShell; gui\Finestra.xaml deve essere XML valido; nessuna variabile locale con il nome
       (a meno delle maiuscole) di una variabile dello script, che in PowerShell e' la stessa.
    2. impostazioni.txt della cartella: controllo come fa il pannello; file mancante = errore.
    3. Cancellazione sicura, in una cartella temporanea con SOLI file finti:
       file normali, sola lettura, sottocartelle, junction e hard link verso una cartella "esterna"
       che NON deve essere toccata.
    4. Icone del desktop: lettura delle regole, chi riceve quali icone, copia sicura sul Desktop
       (un hard link o una junction al posto di un'icona non deve far scrivere o cancellare altrove),
       posizione delle icone memorizzata e rimessa in una chiave di prova del registro.
    5. Collegamenti personalizzati: comando costruito per ogni browser e modalita', ricette sbagliate
       rifiutate, conversione delle immagini in icone .ico (nessun file creato).
    Si puo' lanciare da utente normale. Alla fine la cartella temporanea viene eliminata.
#>
$ErrorActionPreference = 'Stop'
$qui = $PSScriptRoot
$errori = 0
function Ok([string]$t) { Write-Host "  OK      $t" -ForegroundColor Green }
function Ko([string]$t) { Write-Host "  ERRORE  $t" -ForegroundColor Red; $script:errori++ }
function Controlla([bool]$Condizione, [string]$Testo) { if ($Condizione) { Ok $Testo } else { Ko $Testo } }

Write-Host ''
Write-Host '  CANCELLINO - prove automatiche' -ForegroundColor Cyan
Write-Host ''

# ------------------------------------------------------------------ 1. sintassi
Write-Host '  1. Sintassi'
$alberi = @{}
foreach ($f in 'Cancellino.ps1', 'Pulizia-Utenti.ps1', 'Test-Cancellino.ps1', 'gui\Finestra.ps1') {
    $percorso = Join-Path $qui $f
    if (-not (Test-Path $percorso)) { Ko "$f non trovato"; continue }
    $tok = $null; $err = $null
    $alberi[$f] = [System.Management.Automation.Language.Parser]::ParseFile($percorso, [ref]$tok, [ref]$err)
    if ($err.Count -eq 0) { Ok $f }
    else { foreach ($e in $err) { Ko ("{0} riga {1}: {2}" -f $f, $e.Extent.StartLineNumber, $e.Message) } }
}

$xamlFile = Join-Path $qui 'gui\Finestra.xaml'
if (Test-Path $xamlFile) {
    try { [void]([xml](Get-Content -LiteralPath $xamlFile -Raw -Encoding UTF8)); Ok 'gui\Finestra.xaml (XML valido)' }
    catch { Ko "gui\Finestra.xaml: $($_.Exception.Message)" }
}

# Le funzioni comuni (sviluppo\parti\comune.ps1) devono essere identiche nei due script:
# se differiscono, uno dei due e' stato modificato a mano invece di usare Componi.ps1
if ($alberi.ContainsKey('Cancellino.ps1') -and $alberi.ContainsKey('Pulizia-Utenti.ps1')) {
    # tutte le funzioni presenti in entrambi gli script (sono quelle di comune.ps1)
    $diverse = @()
    $fnC = @{}; foreach ($fn in $alberi['Cancellino.ps1'].FindAll({ param($a) $a -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) { $fnC[$fn.Name] = $fn }
    $comuni = 0
    foreach ($fn in $alberi['Pulizia-Utenti.ps1'].FindAll({ param($a) $a -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) {
        if (-not $fnC.ContainsKey($fn.Name)) { continue }
        $comuni++
        $testi = foreach ($f in $fn, $fnC[$fn.Name]) { ($f.Extent.Text -split "`r?`n" | ForEach-Object { $_.Trim() }) -join "`n" }
        if ($testi[0] -ne $testi[1]) { $diverse += $fn.Name }
    }
    if ($comuni -lt 10) { $diverse += "solo $comuni funzioni in comune" }
    Controlla ($diverse.Count -eq 0) "funzioni comuni identiche nei due script$(if ($diverse) { ' (diverse: ' + ($diverse -join ', ') + ')' })"
}

# Variabili con lo stesso nome a meno delle maiuscole: in PowerShell sono la STESSA variabile, quindi
# una variabile locale ($u) copre quella dello script ($U) nel resto della funzione (errore della 1.7).
$A = [System.Management.Automation.Language.Ast]
$coperte = @()
foreach ($gruppo in @(@('Cancellino.ps1', 'gui\Finestra.ps1'), @('Pulizia-Utenti.ps1'))) {
    $alb = @($gruppo | Where-Object { $alberi.ContainsKey($_) } | ForEach-Object { $alberi[$_] })
    # variabili dello script: assegnate fuori dalle funzioni (anche dentro il blocco del motore)
    $glob = @{}
    foreach ($a in $alb) {
        foreach ($as in $a.FindAll({ param($x) $x -is [System.Management.Automation.Language.AssignmentStatementAst] }, $true)) {
            $p = $as.Parent; $inFunz = $false
            while ($p) { if ($p -is [System.Management.Automation.Language.FunctionDefinitionAst]) { $inFunz = $true; break }; $p = $p.Parent }
            if (-not $inFunz -and $as.Left -is [System.Management.Automation.Language.VariableExpressionAst]) {
                $n = $as.Left.VariablePath.UserPath; if ($n -notmatch ':') { $glob[$n.ToLower()] = $n }
            }
        }
    }
    foreach ($a in $alb) {
        foreach ($f in $a.FindAll({ param($x) $x -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) {
            $usi = @($f.Body.FindAll({ param($x) $x -is [System.Management.Automation.Language.VariableExpressionAst] }, $true) | ForEach-Object { $_.VariablePath.UserPath })
            $locali = @($f.FindAll({ param($x) $x -is [System.Management.Automation.Language.AssignmentStatementAst] -and $x.Left -is [System.Management.Automation.Language.VariableExpressionAst] }, $true) |
                        ForEach-Object { $_.Left.VariablePath.UserPath }) +
                      @($f.FindAll({ param($x) $x -is [System.Management.Automation.Language.ForEachStatementAst] }, $true) | ForEach-Object { $_.Variable.VariablePath.UserPath }) +
                      @($f.FindAll({ param($x) $x -is [System.Management.Automation.Language.ParameterAst] }, $true) | ForEach-Object { $_.Name.VariablePath.UserPath })
            foreach ($v in ($locali | Where-Object { $_ -and $_ -notmatch ':' } | Select-Object -Unique)) {
                $g = $glob[$v.ToLower()]
                if ($g -and $g -cne $v -and ($usi -ccontains $g)) { $coperte += "$($f.Name): `$$v copre `$$g" }
            }
        }
    }
}
Controlla ($coperte.Count -eq 0) "nessuna variabile coperta da una con lo stesso nome a meno delle maiuscole$(if ($coperte) { ': ' + ($coperte -join '; ') })"

# ------------------------------------------------------------------ 2. impostazioni.txt
Write-Host ''
Write-Host '  2. impostazioni.txt'
$pulizia = Join-Path $qui 'Pulizia-Utenti.ps1'
$out = @(& powershell.exe -NoProfile -ExecutionPolicy Bypass -File $pulizia -Fase Verifica 2>&1 | ForEach-Object { "$_" })
$righeOk = @($out | Where-Object { $_ -like 'OK|*' })
if ($LASTEXITCODE -eq 0 -and $righeOk.Count -eq 1) { Ok "impostazioni.txt valido: $($righeOk[0].Substring(3))" }
else { Ko "impostazioni.txt: $($out -join ' / ')" }

if (-not $alberi.ContainsKey('Pulizia-Utenti.ps1')) { Ko 'Pulizia-Utenti.ps1 non leggibile: prove 3 saltate' }
else {
    # Si caricano solo le funzioni necessarie (il resto dello script non viene eseguito)
    $nomi = 'Scrivi', 'Leggi-Impostazioni', 'Lungo', 'Attributi', 'Test-Percorso', 'Segnala-Collegamento',
            'Elimina-Elemento', 'Elimina-Relativo', 'Pulisci-Voce', 'Test-NomeIcona', 'Copia-Elemento', 'Sync-Icone', 'Get-IconeAccount',
            'Get-IconeRaccolta', 'Get-FileDisposizione', 'Salva-Disposizione', 'Ripristina-Disposizione'
    foreach ($n in $nomi) {
        $fn = @($alberi['Pulizia-Utenti.ps1'].FindAll({ param($a) $a -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $a.Name -eq $n }, $true))
        if ($fn.Count -ne 1) { Ko "funzione $n non trovata"; continue }
        . ([scriptblock]::Create($fn[0].Extent.Text))
    }
    $r = Leggi-Impostazioni (Join-Path $qui ('non-esiste-' + [guid]::NewGuid().ToString('N') + '.txt'))
    Controlla ($r.Errori.Count -gt 0) 'file mancante = errore (nessun valore predefinito)'

    # -------------------------------------------------------------- 3. cancellazione sicura
    Write-Host ''
    Write-Host '  3. Cancellazione sicura (cartella temporanea, file finti)'
    $radice  = Join-Path ([IO.Path]::GetTempPath()) ('Cancellino-Test-' + [guid]::NewGuid().ToString('N'))
    $profilo = Join-Path $radice 'profilo'
    $esterno = Join-Path $radice 'esterno'
    $esterno2 = Join-Path $radice 'esterno2'
    $desktop = Join-Path $profilo 'Desktop'
    $Dati = Join-Path $radice 'dati'; $Registro = Join-Path $Dati 'registro.txt'; $Fase = 'Test'
    $script:NonEliminati = 0
    $script:Collegamenti = New-Object System.Collections.Generic.HashSet[string]
    $script:Prof = [pscustomobject]@{ Nome = 'prova' }
    $collegamenti = @()
    try {
        foreach ($c in $desktop, (Join-Path $desktop 'sottocartella'), $esterno, $esterno2) { [void][IO.Directory]::CreateDirectory($c) }
        [IO.File]::WriteAllText((Join-Path $esterno 'sentinella.txt'), 'non cancellare')
        [IO.File]::WriteAllText((Join-Path $esterno 'bersaglio.txt'), 'non cancellare')
        [IO.File]::WriteAllText((Join-Path $esterno2 'sentinella2.txt'), 'non cancellare')
        [IO.File]::WriteAllText((Join-Path $desktop 'normale.txt'), 'x')
        [IO.File]::WriteAllText((Join-Path $desktop 'sottocartella\dentro.txt'), 'x')
        [IO.File]::WriteAllText((Join-Path $desktop 'desktop.ini'), '[.ShellClassInfo]')
        $sl = Join-Path $desktop 'sola-lettura.txt'
        [IO.File]::WriteAllText($sl, 'x'); [IO.File]::SetAttributes($sl, [IO.FileAttributes]::ReadOnly)
        # junction dentro il Desktop (va eliminato il collegamento, non la destinazione)
        $j1 = Join-Path $desktop 'link-esterno'
        New-Item -ItemType Junction -Path $j1 -Target $esterno | Out-Null; $collegamenti += $j1
        # hard link dentro il Desktop (va eliminato il nome, il file originale resta)
        New-Item -ItemType HardLink -Path (Join-Path $desktop 'hard.txt') -Target (Join-Path $esterno 'bersaglio.txt') | Out-Null
        # Download sostituito da una junction (non va attraversato)
        $j2 = Join-Path $profilo 'Downloads'
        New-Item -ItemType Junction -Path $j2 -Target $esterno2 | Out-Null; $collegamenti += $j2

        Pulisci-Voce $profilo 'Desktop\*'
        Pulisci-Voce $profilo 'Downloads\*'

        $resto = @(Get-ChildItem -LiteralPath $desktop -Force | ForEach-Object { $_.Name })
        Controlla (($resto -join ',') -eq 'desktop.ini') "Desktop svuotato (resta solo desktop.ini; trovati: $($resto -join ', '))"
        Controlla (Test-Path (Join-Path $esterno 'sentinella.txt')) 'junction nel Desktop: destinazione intatta'
        Controlla ((Test-Path (Join-Path $esterno 'bersaglio.txt')) -and ([IO.File]::ReadAllText((Join-Path $esterno 'bersaglio.txt')) -eq 'non cancellare')) 'hard link nel Desktop: file originale intatto'
        Controlla (Test-Path (Join-Path $esterno2 'sentinella2.txt')) 'Download = junction: non attraversato'
        Controlla ($script:Collegamenti.Count -eq 1) 'Download = junction: segnalato come collegamento'
        Controlla ($script:NonEliminati -eq 0) "nessun errore di cancellazione ($script:NonEliminati)"
    } catch {
        Ko "prova interrotta: $($_.Exception.Message)"
    } finally {
        # prima i collegamenti (senza seguirli), poi il resto
        foreach ($l in $collegamenti) { if (Test-Path -LiteralPath $l) { try { [IO.Directory]::Delete($l, $false) } catch { } } }
        if (Test-Path -LiteralPath $radice) { Remove-Item -LiteralPath $radice -Recurse -Force -ErrorAction SilentlyContinue }
    }
}

# ------------------------------------------------------------------ 4. icone del desktop
if ($alberi.ContainsKey('Pulizia-Utenti.ps1')) {
    Write-Host ''
    Write-Host '  4. Icone del desktop (cartella temporanea, file finti)'
    $radice = Join-Path ([IO.Path]::GetTempPath()) ('Cancellino-Test-' + [guid]::NewGuid().ToString('N'))
    $collegamenti = @()
    try {
        [void][IO.Directory]::CreateDirectory($radice)
        # regole in impostazioni.txt
        $f = Join-Path $radice 'imp.txt'
        [IO.File]::WriteAllText($f, "[CARTELLE]`r`nDesktop\*`r`n[ICONE]`r`nWord.lnk = Alunno, @Classe`r`nChrome.lnk = *`r`nCalcolatrice.lnk = nuovi`r`nRegistro.url = @Classe`r`n")
        $r = Leggi-Impostazioni $f
        Controlla ($r.Errori.Count -eq 0 -and @($r.Icone).Count -eq 4) "regole valide lette ($(@($r.Icone).Count) icone, $($r.Errori.Count) errori)"
        foreach ($riga in '..\Word.lnk = *', 'Word.exe = *', 'Word.lnk =', 'Word.lnk = Alu*no') {
            [IO.File]::WriteAllText($f, "[CARTELLE]`r`nDesktop\*`r`n[ICONE]`r`n$riga`r`n")
            Controlla ((Leggi-Impostazioni $f).Errori.Count -eq 1) "regola non valida rifiutata: $riga"
        }
        # chi riceve cosa
        $regole = $r.Icone
        $classe = New-Object System.Collections.Generic.HashSet[string]; [void]$classe.Add('S-1-5-21-1-1-1-1001')
        $gruppi = @{ Classe = $classe }
        $prova = @(
            @('S-1-5-21-1-1-1-1000', 'Alunno', 'Chrome.lnk,Word.lnk'),
            @('S-1-5-21-1-1-1-1001', 'Marco',  'Chrome.lnk,Registro.url,Word.lnk'),
            @('S-1-5-21-1-1-1-1002', 'Ospite', 'Calcolatrice.lnk,Chrome.lnk'),
            @('', '', 'Calcolatrice.lnk,Chrome.lnk'))
        foreach ($p in $prova) {
            $ric = ((Get-IconeAccount $regole $p[0] $p[1] $gruppi) | Sort-Object) -join ','
            Controlla ($ric -eq $p[2]) "$(if ($p[1]) { $p[1] } else { 'profilo Default' }): $ric"
        }
        # copia sul Desktop: mai scrivere attraverso un file messo dallo studente
        $Raccolta = Join-Path $radice 'raccolta'; $desktop = Join-Path $radice 'Desktop'; $esterno = Join-Path $radice 'esterno'
        foreach ($c in $Raccolta, $desktop, $esterno) { [void][IO.Directory]::CreateDirectory($c) }
        [IO.File]::WriteAllText((Join-Path $Raccolta 'Word.lnk'), 'icona nuova')
        [IO.File]::WriteAllText((Join-Path $Raccolta 'Chrome.lnk'), 'icona nuova')
        [IO.File]::WriteAllText((Join-Path $esterno 'bersaglio.txt'), 'non cancellare')
        [IO.File]::WriteAllText((Join-Path $esterno 'sentinella.txt'), 'non cancellare')
        New-Item -ItemType HardLink -Path (Join-Path $desktop 'Word.lnk') -Target (Join-Path $esterno 'bersaglio.txt') | Out-Null
        $j = Join-Path $desktop 'Chrome.lnk'
        New-Item -ItemType Junction -Path $j -Target $esterno | Out-Null; $collegamenti += $j
        $elenco = @(Get-IconeRaccolta)
        Controlla ($elenco.Count -eq 2 -and $elenco -contains 'Word.lnk') "elenco della raccolta: $($elenco.Count) icone ($($elenco -join ', '))"
        $script:NonEliminati = 0
        $err = Sync-Icone $desktop @('Word.lnk') @('Word.lnk', 'Chrome.lnk')
        Controlla ($err -eq 0) "icone aggiornate senza errori ($err)"
        Controlla ([IO.File]::ReadAllText((Join-Path $esterno 'bersaglio.txt')) -eq 'non cancellare') 'hard link al posto di un''icona: file esterno intatto'
        Controlla ([IO.File]::ReadAllText((Join-Path $desktop 'Word.lnk')) -eq 'icona nuova') 'icona assegnata copiata dalla raccolta'
        Controlla ((Test-Path (Join-Path $esterno 'sentinella.txt')) -and -not (Test-Path -LiteralPath $j)) 'junction al posto di un''icona non assegnata: tolta, destinazione intatta'

        # posizione delle icone: memorizzazione e ripristino in una chiave di prova (mai il Desktop vero)
        [IO.File]::WriteAllText($f, "[CARTELLE]`r`nDesktop\*`r`n[OPZIONI]`r`nPosizioneIcone = no`r`n")
        $r = Leggi-Impostazioni $f
        Controlla ($r.Errori.Count -eq 0 -and -not $r.PosizioneIcone) 'opzione PosizioneIcone letta'
        $sid = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
        $prova = 'Software\Cancellino-Test-' + [guid]::NewGuid().ToString('N')
        $ChiaveDisposizione = 'Software\Microsoft\Windows\Shell\Bags\1\Desktop'
        $CartellaDisposizioni = Join-Path $radice 'disposizione-icone'
        $radiceReg = "$sid\$prova"
        try {
            $k = [Microsoft.Win32.Registry]::Users.CreateSubKey("$radiceReg\$ChiaveDisposizione")
            $bin = [byte[]](0..255 | ForEach-Object { $_ })
            $k.SetValue('IconLayouts', $bin, 'Binary'); $k.SetValue('FFlags', 1075839525, 'DWord'); $k.SetValue('Mode', "prova $([char]0xE0)$([char]0xE8)", 'String')
            $k.Close()
            Controlla (Salva-Disposizione $radiceReg 'S-PROVA') 'posizione delle icone memorizzata'
            [Microsoft.Win32.Registry]::Users.DeleteSubKeyTree($radiceReg)
            Controlla (Ripristina-Disposizione $radiceReg 'S-PROVA') 'posizione delle icone rimessa'
            $k = [Microsoft.Win32.Registry]::Users.OpenSubKey("$radiceReg\$ChiaveDisposizione")
            $uguali = $k -and ([Convert]::ToBase64String($k.GetValue('IconLayouts')) -eq [Convert]::ToBase64String($bin)) -and
                      ($k.GetValue('FFlags') -eq 1075839525) -and ($k.GetValue('Mode') -eq "prova $([char]0xE0)$([char]0xE8)") -and ("$($k.GetValueKind('IconLayouts'))" -eq 'Binary')
            if ($k) { $k.Close() }
            Controlla $uguali 'valori rimessi identici (binario, numero, testo)'
        } finally {
            try { [Microsoft.Win32.Registry]::CurrentUser.DeleteSubKeyTree($prova, $false) } catch { }
        }
    } catch {
        Ko "prova interrotta: $($_.Exception.Message)"
    } finally {
        foreach ($l in $collegamenti) { if (Test-Path -LiteralPath $l) { try { [IO.Directory]::Delete($l, $false) } catch { } } }
        if (Test-Path -LiteralPath $radice) { Remove-Item -LiteralPath $radice -Recurse -Force -ErrorAction SilentlyContinue }
    }
}

# ------------------------------------------------------------------ 5. collegamenti personalizzati
if ($alberi.ContainsKey('Cancellino.ps1') -and $alberi.ContainsKey('Pulizia-Utenti.ps1')) {
    Write-Host ''
    Write-Host '  5. Collegamenti personalizzati (comando costruito, nessun file creato)'
    try {
        foreach ($v in 'BrowserNoti', 'ModalitaCollegamento') {
            $as = $alberi['Cancellino.ps1'].Find({ param($x) $x -is [System.Management.Automation.Language.AssignmentStatementAst] -and $x.Left.Extent.Text -eq "`$$v" }, $true)
            . ([scriptblock]::Create($as.Extent.Text))
        }
        foreach ($n in 'Get-PercorsoBrowser', 'Test-Collegamento', 'Get-ComandoCollegamento') {
            $fn = @($alberi['Cancellino.ps1'].FindAll({ param($x) $x -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $x.Name -eq $n }, $true))
            . ([scriptblock]::Create($fn[0].Extent.Text))
        }
        $u = 'https://www.esempio.it/prova'
        $casi = @(
            @('chrome',  'normale',  '',          """$u"""),
            @('chrome',  'anonima',  '',          "--incognito ""$u"""),
            @('msedge',  'anonima',  '',          "--inprivate ""$u"""),
            @('firefox', 'anonima',  '',          "-private-window ""$u"""),
            @('chrome',  'finestra', '',          "--app=""$u"""),
            @('msedge',  'schermo',  '',          "--kiosk --edge-kiosk-type=fullscreen ""$u"""),
            @('chrome',  'anonima',  '--mute-audio', "--mute-audio --incognito ""$u"""))
        foreach ($c in $casi) {
            $d = [pscustomobject]@{ Nome = 'Prova'; Programma = $c[0]; Indirizzo = $u; Modalita = $c[1]; Opzioni = $c[2] }
            $e = Test-Collegamento $d
            $arg = (Get-ComandoCollegamento $d).Argomenti
            Controlla (-not $e -and $arg -eq $c[3]) "$($c[0]) $($c[1]): $arg$(if ($e) { " (errore: $e)" })"
        }
        $sbagliati = @(
            @{ Nome = 'Pro:va'; Programma = 'chrome'; Indirizzo = $u; Modalita = 'normale'; Opzioni = '' },
            @{ Nome = 'Prova'; Programma = 'firefox'; Indirizzo = $u; Modalita = 'finestra'; Opzioni = '' },
            @{ Nome = 'Prova'; Programma = 'C:\Programmi\x.exe'; Indirizzo = ''; Modalita = 'anonima'; Opzioni = '' },
            @{ Nome = 'Prova'; Programma = 'chrome'; Indirizzo = 'www.esempio.it'; Modalita = 'normale'; Opzioni = '' },
            @{ Nome = 'Prova'; Programma = 'chrome'; Indirizzo = ''; Modalita = 'schermo'; Opzioni = '' },
            @{ Nome = 'Prova'; Programma = 'notepad'; Indirizzo = ''; Modalita = 'normale'; Opzioni = '' })
        foreach ($s in $sbagliati) {
            $e = Test-Collegamento ([pscustomobject]$s)
            Controlla ([bool]$e) "ricetta rifiutata: $e"
        }
        $d = [pscustomobject]@{ Nome = 'Prova'; Programma = 'chrome'; Indirizzo = $u; Modalita = 'normale'; Opzioni = ''; Icona = 'sito:Prova-20261223120000.ico' }
        Controlla (-not (Test-Collegamento $d)) 'icona del sito accettata'
        $d.Icona = 'sito:..\..\Windows\x.ico'
        Controlla ([bool](Test-Collegamento $d)) 'icona con percorso rifiutata'

        # icona: qualsiasi immagine ridisegnata in un .ico con 4 misure (funzione della finestra)
        if ($alberi.ContainsKey('gui\Finestra.ps1')) {
            Add-Type -AssemblyName System.Drawing, PresentationCore, WindowsBase
            $fn = @($alberi['gui\Finestra.ps1'].FindAll({ param($x) $x -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $x.Name -eq 'ConvertTo-Ico' }, $true))
            . ([scriptblock]::Create($fn[0].Extent.Text))
            $bmp = New-Object System.Drawing.Bitmap 60, 30
            $gr = [System.Drawing.Graphics]::FromImage($bmp); $gr.Clear([System.Drawing.Color]::Orange); $gr.Dispose()
            $png = [IO.MemoryStream]::new(); $bmp.Save($png, [System.Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()
            $ico = ConvertTo-Ico $png.ToArray()
            $okIco = ($ico -is [byte[]]) -and $ico[0] -eq 0 -and $ico[2] -eq 1 -and [BitConverter]::ToUInt16($ico, 4) -eq 4
            Controlla $okIco "PNG convertita in ICO con 4 misure ($(if ($ico -is [byte[]]) { $ico.Length } else { 'non e'' un file' }) byte)"
            $di = New-Object System.Drawing.Icon ([IO.MemoryStream]::new($ico)), 32, 32
            Controlla ($di.Width -eq 32) 'ICO leggibile da Windows (misura 32)'
            $di.Dispose()
            $ico2 = ConvertTo-Ico $ico
            Controlla (($ico2 -is [byte[]]) -and [BitConverter]::ToUInt16($ico2, 4) -eq 4) 'ICO con immagini PNG dentro riconvertito (come le icone di Windows 10/11)'
            # ICO "classico" (immagine BMP dentro), come molti favicon.ico
            $bmp = New-Object System.Drawing.Bitmap 32, 32
            $classico = [IO.MemoryStream]::new(); ([System.Drawing.Icon]::FromHandle($bmp.GetHicon())).Save($classico); $bmp.Dispose()
            $ico3 = ConvertTo-Ico $classico.ToArray()
            Controlla (($ico3 -is [byte[]]) -and [BitConverter]::ToUInt16($ico3, 4) -eq 4) 'ICO classico (immagine BMP dentro) riconvertito'
            $rifiutato = $false; try { [void](ConvertTo-Ico ([byte[]](1..100))) } catch { $rifiutato = $true }
            Controlla $rifiutato 'dati che non sono un''immagine rifiutati'
        }
    } catch {
        Ko "prova interrotta: $($_.Exception.Message)"
    }
}

Write-Host ''
if ($errori -eq 0) { Write-Host '  TUTTE LE PROVE SUPERATE' -ForegroundColor Green }
else { Write-Host "  PROVE NON SUPERATE: $errori" -ForegroundColor Red }
Write-Host '  (Le prove su Windows reale - INSTALLA, ATTIVA, riavvio - restano da fare a mano.)'
Write-Host ''
