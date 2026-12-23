<#
    Cancellino - finestra principale (WPF)
    Copyleft 2026 Mario Greco - software libero, licenza GNU GPL v3 o successiva (vedi LICENSE).
    Codice scritto con Claude (Anthropic) su progetto, guida e prove dell'autore: vedi README.md.
    Nessuna garanzia.

    gui\Finestra.ps1 non si avvia da solo: lo carica Cancellino.ps1 dopo il motore, quindi qui
    sono gia' pronti le funzioni del motore, $Sorgente (cartella del programma), $TestoMotore,
    Test-PannelloInstallato e Fine-Pannello. Se la finestra non si apre, Cancellino.ps1 lo spiega
    e si chiude.

    Questo file e' in UTF-8 con BOM (per gli accenti dei testi): va salvato sempre cosi',
    altrimenti PowerShell 5.1 lo legge come ANSI e gli accenti si rovinano.

    - Stato e operazioni (Installa, Attiva, Disattiva, Disinstalla, applicazione di siti e DNS):
      funzioni del motore eseguite in uno spazio separato (runspace), una alla volta, con
      l'avanzamento nella pagina Stato; durante un'operazione la finestra non si chiude.
    - impostazioni.txt, siti-bloccati.txt, dns.txt: quelli di C:\Cancellino se installati,
      altrimenti quelli della cartella del programma; i controlli sono quelli del motore
      (Leggi-Siti, Leggi-Dns) e della pulizia (Leggi-Impostazioni, in comune.ps1).
    - Ctrl+Maiusc+D: stati di esempio, per le prove della grafica (pulsante disattivato). F5: stato vero.

    Tecnica (dall'interfaccia di Temperino):
      - XAML caricato con XamlReader; ogni x:Name finisce in $U;
      - parti dinamiche con New-DaXaml (solo DynamicResource, testi impostati dal codice);
      - pennelli creati con BrushConverter (un oggetto di New-Object nelle risorse verrebbe rifiutato).
#>

Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Drawing

[xml]$xaml = Get-Content -LiteralPath (Join-Path $Sorgente 'gui\Finestra.xaml') -Raw -Encoding UTF8
$Finestra  = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $xaml))

# Tutti gli elementi con un nome (x:Name), per nome: $U.StatoAzione, $U.SitiElenco, ...
$U = @{}
foreach ($n in $xaml.SelectNodes("//*[@*[local-name()='Name']]")) {
    $nome = $n.GetAttribute('Name', 'http://schemas.microsoft.com/winfx/2006/xaml')
    if ($nome) { $o = $Finestra.FindName($nome); if ($o) { $U[$nome] = $o } }
}

$Pagine = 'Stato', 'Pulizia', 'Icone', 'Siti', 'Dns', 'Manutenzione', 'Guida'
$Modificabili = 'Pulizia', 'Icone', 'Siti', 'Dns'
$script:Modificato = @{ Pulizia = $false; Icone = $false; Siti = $false; Dns = $false }
$script:Pagina = 'Stato'
$script:Occupato = $false
$script:Caricamento = $false     # true mentre lo script riempie i controlli: non conta come modifica

# Pezzo di interfaccia scritto in XAML: gli elementi con x:Name si trovano con .FindName()
function New-DaXaml([string]$Xaml) {
    [Windows.Markup.XamlReader]::Parse("<StackPanel xmlns='http://schemas.microsoft.com/winfx/2006/xaml/presentation' xmlns:x='http://schemas.microsoft.com/winfx/2006/xaml'>$Xaml</StackPanel>")
}
function Show-Messaggio([string]$Testo, [string]$Pulsanti = 'OK', [string]$Icona = 'Information') {
    [System.Windows.MessageBox]::Show($Finestra, $Testo, 'Cancellino',
        [System.Windows.MessageBoxButton]$Pulsanti, [System.Windows.MessageBoxImage]$Icona)
}
# Tutte le pagine hanno la stessa larghezza: tutta quella disponibile, fino a 900
function Update-Larghezza {
    $w = [math]::Max(320, [math]::Min(900, $U.Contenuto.ActualWidth - 80 - 14))
    foreach ($p in $Pagine) { $U["Pagina$p"].Content.Width = $w }
}

# ============================== TEMA (segue Windows) ==============================
$Temi = @{
    Chiaro = @{ Sfondo = '#F3F3F3'; Pannello = '#EBEBEB'; SfondoScheda = '#FFFFFF'; Testo = '#1B1B1B'; TestoTenue = '#5F5F5F'
                Bordo = '#E0E0E0'; Passaggio = '#E1E1E1'; Selezione = '#DCDCDC'; AvvisoSfondo = '#FFF4CE'; AvvisoTesto = '#6B4E00'
                OkSfondo = '#DFF6DD'; OkIcona = '#0F7B0F'; ErroreSfondo = '#FDE7E9'; ErroreIcona = '#C42B1C'
                AttenzioneSfondo = '#FFF4CE'; AttenzioneIcona = '#9D5D00'; InfoSfondo = '#F6F6F6'; InfoIcona = '#005FB8' }
    Scuro  = @{ Sfondo = '#202020'; Pannello = '#1A1A1A'; SfondoScheda = '#2B2B2B'; Testo = '#F3F3F3'; TestoTenue = '#ABABAB'
                Bordo = '#3B3B3B'; Passaggio = '#2D2D2D'; Selezione = '#383838'; AvvisoSfondo = '#433519'; AvvisoTesto = '#F7D774'
                OkSfondo = '#393D1B'; OkIcona = '#6CCB5F'; ErroreSfondo = '#442726'; ErroreIcona = '#FF99A4'
                AttenzioneSfondo = '#433519'; AttenzioneIcona = '#FCE100'; InfoSfondo = '#2B2B2B'; InfoIcona = '#60CDFF' }
}
$Pennelli = New-Object System.Windows.Media.BrushConverter
function New-Pennello($Colore) { $Pennelli.ConvertFromString([string]$Colore) }

try {
    Add-Type -Namespace CancellinoGui -Name Dwm -MemberDefinition '[DllImport("dwmapi.dll")] public static extern int DwmSetWindowAttribute(IntPtr hwnd, int attr, ref int value, int size);'
} catch { }

function Test-TemaScuro {
    (Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize' -Name AppsUseLightTheme -ErrorAction SilentlyContinue).AppsUseLightTheme -eq 0
}
# Colore d'accento di Windows: variante scura sul tema chiaro, chiara sul tema scuro (come Windows 11)
function Get-Accento([bool]$Scuro) {
    $pal = (Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Accent' -Name AccentPalette -ErrorAction SilentlyContinue).AccentPalette
    if ($pal -is [byte[]] -and $pal.Length -ge 24) {
        $i = if ($Scuro) { 4 } else { 16 }
        return [Windows.Media.Color]::FromRgb($pal[$i], $pal[$i + 1], $pal[$i + 2])
    }
    [Windows.Media.Color]::FromRgb(0, 103, 192)
}
# Barra del titolo scura o chiara (Windows 11; altrove viene ignorato)
function Set-BarraTitolo([bool]$Scuro) {
    try {
        $h = (New-Object System.Windows.Interop.WindowInteropHelper $Finestra).Handle
        if ($h -eq [IntPtr]::Zero) { return }
        $v = [int]$Scuro
        [void][CancellinoGui.Dwm]::DwmSetWindowAttribute($h, 20, [ref]$v, 4)
    } catch { }
}
# Colori da usare: contrasto elevato (colori di sistema scelti dall'utente), oppure tema chiaro/scuro
function Get-Tavolozza {
    if ([System.Windows.SystemParameters]::HighContrast) {
        $s = [System.Windows.SystemColors]
        $fondo = $s::WindowColor; $testo = $s::WindowTextColor
        $c = @{ Accento = $s::HighlightColor; SuAccento = $s::HighlightTextColor }
        foreach ($k in $Temi.Chiaro.Keys) { $c[$k] = if ($k -match 'Sfondo$|^Pannello$|^Passaggio$|^Selezione$') { $fondo } else { $testo } }
        return @{ Scuro = (([int]$fondo.R + $fondo.G + $fondo.B) -lt 384); Colori = $c }
    }
    $scuro = Test-TemaScuro
    $colori = @{} + $Temi[$(if ($scuro) { 'Scuro' } else { 'Chiaro' })]
    $colori.Accento   = Get-Accento $scuro
    $colori.SuAccento = if ($scuro) { '#000000' } else { '#FFFFFF' }
    @{ Scuro = $scuro; Colori = $colori }
}
function Set-Tema {
    $t = Get-Tavolozza
    $firma = ($t.Colori.Keys | Sort-Object | ForEach-Object { "$_=$($t.Colori[$_])" }) -join ';'
    if ($firma -eq $script:FirmaTema) { return }
    $script:FirmaTema = $firma
    $script:Colori = $t.Colori
    foreach ($k in $t.Colori.Keys) { $Finestra.Resources[$k] = New-Pennello $t.Colori[$k] }
    Set-ColoriStato
    Set-BarraTitolo $t.Scuro
}

# ============================== STATO DEL PC ==============================
# Aspetto di ogni stato: famiglia di colori (come le InfoBar), icona, testi e pulsante
$AspettoStati = @{
    PROTETTO      = @{ Colori = 'Ok';         Icona = 0xEA18; Titolo = 'Protetto';      Sotto = 'Blocchi attivi e pulizia a ogni spegnimento.';            Pulsante = 'Disattiva' }
    MANUTENZIONE  = @{ Colori = 'Attenzione'; Icona = 0xE90F; Titolo = 'Manutenzione';  Sotto = 'Nessun blocco, pulizia in pausa. A fine lavoro premi Attiva.'; Pulsante = 'Attiva' }
    PARZIALE      = @{ Colori = 'Errore';     Icona = 0xE7BA; Titolo = 'Parziale';      Sotto = 'Un''operazione non si è completata: premi Attiva per completarla.'; Pulsante = 'Attiva' }
    INSTALLAZIONE = @{ Colori = 'Errore';     Icona = 0xE896; Titolo = 'Da installare'; Sotto = 'Mancano gli script di pulizia o i requisiti di sistema.'; Pulsante = 'Installa' }
    AGGIORNAMENTO = @{ Colori = 'Info';       Icona = 0xE895; Titolo = 'Da aggiornare'; Sotto = 'Su questo PC è installata una versione diversa da questa.'; Pulsante = 'Aggiorna' }
    LETTURA       = @{ Colori = 'Info';       Icona = 0xE712; Titolo = 'Lettura dello stato'; Sotto = 'Un momento...';                               Pulsante = '...' }
}
$script:StatoCorrente = 'LETTURA'
function Set-ColoriStato {
    if (-not $script:Colori) { return }
    $fam = $AspettoStati[$script:StatoCorrente].Colori
    $Finestra.Resources['StatoSfondo'] = New-Pennello $script:Colori["$($fam)Sfondo"]
    $Finestra.Resources['StatoIcona']  = New-Pennello $script:Colori["$($fam)Icona"]
}

$XamlControllo = @'
<DockPanel Margin='0,4'>
  <TextBlock x:Name='Icona' DockPanel.Dock='Left' Style='{DynamicResource Icona}' FontSize='14'/>
  <TextBlock x:Name='Testo' VerticalAlignment='Center' TextWrapping='Wrap'/>
</DockPanel>
'@
$XamlServizio = @'
<Border Style='{DynamicResource Riga}'>
  <DockPanel>
    <Button x:Name='Apri' DockPanel.Dock='Right' Style='{DynamicResource Secondario}' VerticalAlignment='Center' Content='Apri'/>
    <Ellipse x:Name='Pallino' DockPanel.Dock='Left' Width='10' Height='10' Margin='4,0,16,0' VerticalAlignment='Center'/>
    <StackPanel VerticalAlignment='Center' Margin='0,0,16,0'>
      <TextBlock x:Name='Nome'/>
      <TextBlock x:Name='Dettaglio' Style='{DynamicResource Didascalia}'/>
    </StackPanel>
  </DockPanel>
</Border>
'@

# Data breve: oggi 11:25 / 10/12 11:25 / mai
function Format-Ultima([string]$Valore) {
    try {
        $d = [datetime]::ParseExact($Valore, 'yyyy-MM-dd HH:mm', $null)
        if ($d.Date -eq (Get-Date).Date) { return 'oggi alle ' + $d.ToString('HH:mm') }
        return $d.ToString('dd/MM/yyyy HH:mm')
    } catch { return $Valore }
}

function Show-Stato($s) {
    $script:Stato = $s
    $script:StatoCorrente = if ($AspettoStati.ContainsKey([string]$s.Stato)) { [string]$s.Stato } else { 'LETTURA' }
    $a = $AspettoStati[$script:StatoCorrente]
    Set-ColoriStato
    $U.StatoIcona.Text  = [string][char]$a.Icona
    $U.StatoTitolo.Text = $a.Titolo
    $U.StatoSotto.Text  = $a.Sotto
    $U.StatoAzione.Content = $a.Pulsante
    $U.StatoAzione.IsEnabled = ($script:StatoCorrente -ne 'LETTURA') -and -not $script:Occupato
    $U.StatoAzione.Style = $Finestra.Resources[$(if ($script:StatoCorrente -eq 'PROTETTO') { 'Secondario' } else { 'Primario' })]
    # Disinstalla: solo se sul PC c'e' qualcosa di Cancellino (anche con C:\Cancellino cancellata a mano)
    $U.DisinstallaAvvia.Parent.Parent.Visibility = if ($s.Tracce) { 'Visible' } else { 'Collapsed' }
    $U.StatoPC.Text = if ($s.Edizione) { "$env:COMPUTERNAME   -   $($s.Edizione)" } else { $env:COMPUTERNAME }

    $U.StatoControlli.Children.Clear()
    if ($s.Controlli) {
        foreach ($k in $s.Controlli.Keys) {
            $r = New-DaXaml $XamlControllo
            $ok = [bool]$s.Controlli[$k]
            $r.FindName('Icona').Text = [string][char]$(if ($ok) { 0xE73E } else { 0xE711 })
            $r.FindName('Icona').SetResourceReference([Windows.Controls.TextBlock]::ForegroundProperty, $(if ($ok) { 'OkIcona' } else { 'ErroreIcona' }))
            $r.FindName('Testo').Text = $k
            [void]$U.StatoControlli.Children.Add($r)
        }
    }
    $U.StatoLibero.Text    = if ($s.Libero) { $s.Libero } else { '...' }
    $U.StatoDocumenti.Text = if ($s.Documenti) { $s.Documenti } else { '...' }
    $U.StatoUltima.Text    = if ($s.Ultima) { Format-Ultima $s.Ultima } else { '...' }

    $U.StatoServizi.Children.Clear()
    foreach ($v in @(@('Pulizia', 'Pulizia', $s.Impostazioni), @('Icone del desktop', 'Icone', $s.Icone), @('Siti bloccati', 'Siti', $s.Siti), @('DNS', 'Dns', $s.Dns))) {
        $r = New-DaXaml $XamlServizio
        $r.FindName('Nome').Text = $v[0]
        $dett = if ($v[2]) { Format-Accenti (([string]$v[2].Testo) -replace '^[^-]+-\s*', '') } else { '...' }
        $r.FindName('Dettaglio').Text = $dett
        $chiave = switch ([string]$v[2].Colore) { 'Verde' { 'OkIcona' } 'Rosso' { 'ErroreIcona' } default { 'TestoTenue' } }
        $r.FindName('Pallino').SetResourceReference([Windows.Shapes.Shape]::FillProperty, $chiave)
        $b = $r.FindName('Apri'); $b.Tag = $v[1]
        [System.Windows.Automation.AutomationProperties]::SetName($b, "Apri $($v[0])")
        $b.Add_Click({ Select-Pagina $this.Tag })
        [void]$U.StatoServizi.Children.Add($r)
    }
}

# ============================== LAVORI (runspace) ==============================
# Un lavoro alla volta: il motore (definizioni) + un comando, in uno spazio separato, letto ogni 200 ms.
# Le righe PASSO|testo e AVVISO|testo sono l'avanzamento e gli avvisi; gli oggetti sono i risultati.
# Se mentre si legge lo stato arriva un'operazione, parte appena finita la lettura (una sola in attesa).
$script:Lavoro = $null
$script:InAttesa = $null
function Start-Lavoro([string]$Titolo, [string]$Comando, [scriptblock]$AllaFine, [bool]$Modifica) {
    if ($script:Lavoro) {
        if ($Modifica) { $script:InAttesa = @($Titolo, $Comando, $AllaFine, $Modifica); Set-Occupato $true $Titolo }
        return
    }
    $rs = [runspacefactory]::CreateRunspace(); $rs.Open()
    $rs.SessionStateProxy.SetVariable('Sorgente', $Sorgente)
    $ps = [powershell]::Create(); $ps.Runspace = $rs
    [void]$ps.AddScript("`$ErrorActionPreference = 'Stop'`n" + $TestoMotore + "`n" + $Comando)
    $inp = New-Object 'System.Management.Automation.PSDataCollection[psobject]'; $inp.Complete()
    $out = New-Object 'System.Management.Automation.PSDataCollection[psobject]'
    $script:Lavoro = @{ PS = $ps; RS = $rs; Out = $out; Letti = 0; Fine = $AllaFine; Titolo = $Titolo; Modifica = $Modifica
                        Avvisi = New-Object System.Collections.ArrayList; Oggetti = New-Object System.Collections.ArrayList }
    $script:Lavoro.H = $ps.BeginInvoke($inp, $out)
    if ($Modifica) { Set-Occupato $true $Titolo }
    $OrologioLavoro.Start()
}
function Read-Uscite($L) {
    while ($L.Letti -lt $L.Out.Count) {
        $o = $L.Out[$L.Letti]; $L.Letti++
        if ($null -eq $o) { continue }
        # -is guarda dentro l'involucro PSObject
        if ($o -is [string]) {
            $t = [string]$o
            if ($t.StartsWith('PASSO|') -and $script:Avanzamento) { $script:Avanzamento.FindName('Passo').Text = Format-Accenti $t.Substring(6) }
            elseif ($t.StartsWith('AVVISO|')) { [void]$L.Avvisi.Add((Format-Accenti $t.Substring(7))) }
        } else { [void]$L.Oggetti.Add($o) }
    }
}
$OrologioLavoro = New-Object System.Windows.Threading.DispatcherTimer
$OrologioLavoro.Interval = [TimeSpan]::FromMilliseconds(200)
$OrologioLavoro.Add_Tick({
    $L = $script:Lavoro
    if (-not $L) { $OrologioLavoro.Stop(); return }
    Read-Uscite $L
    if (-not $L.H.IsCompleted) { return }
    $OrologioLavoro.Stop()
    $errore = $null
    try { [void]$L.PS.EndInvoke($L.H) } catch {
        $e = $_.Exception; while ($e.InnerException) { $e = $e.InnerException }; $errore = $e.Message
    }
    Read-Uscite $L
    if (-not $errore -and $L.PS.Streams.Error.Count -gt 0) { $errore = $L.PS.Streams.Error[0].Exception.Message }
    $L.PS.Dispose(); $L.RS.Close()
    $script:Lavoro = $null
    if ($script:InAttesa) {
        # un'operazione aspettava la fine della lettura: il risultato della lettura non serve piu'
        $a = $script:InAttesa; $script:InAttesa = $null
        Start-Lavoro $a[0] $a[1] $a[2] $a[3]
        return
    }
    if ($L.Modifica) { Set-Occupato $false }
    if ($L.Fine) { & $L.Fine $errore $L.Avvisi $L.Oggetti $L.Titolo }
})

# Durante un'operazione: pagina Stato con l'avanzamento, menu e pulsanti bloccati, cursore d'attesa
$XamlAvanzamento = @'
<Border Background='{DynamicResource InfoSfondo}' BorderBrush='{DynamicResource Bordo}' BorderThickness='1' CornerRadius='4' Padding='16,12' Margin='0,0,0,12'>
  <StackPanel>
    <DockPanel>
      <TextBlock DockPanel.Dock='Left' Style='{DynamicResource Icona}' Foreground='{DynamicResource InfoIcona}' VerticalAlignment='Top' Margin='0,2,0,0' Text='&#xE895;'/>
      <StackPanel>
        <TextBlock x:Name='Titolo' FontWeight='SemiBold'/>
        <TextBlock x:Name='Passo' Style='{DynamicResource Tenue}' TextWrapping='Wrap'/>
      </StackPanel>
    </DockPanel>
    <Canvas Height='4' ClipToBounds='True' Margin='0,12,0,0'>
      <Border Width='120' Height='4' CornerRadius='2' Background='{DynamicResource Accento}'>
        <Border.Triggers>
          <EventTrigger RoutedEvent='FrameworkElement.Loaded'>
            <BeginStoryboard>
              <Storyboard RepeatBehavior='Forever'>
                <DoubleAnimation Storyboard.TargetProperty='(Canvas.Left)' From='-120' To='900' Duration='0:0:1.6'/>
              </Storyboard>
            </BeginStoryboard>
          </EventTrigger>
        </Border.Triggers>
      </Border>
    </Canvas>
  </StackPanel>
</Border>
'@
$script:Avanzamento = $null
function Set-Occupato([bool]$Si, [string]$Titolo = '') {
    $script:Occupato = $Si
    $U.Menu.IsEnabled = -not $Si
    foreach ($n in 'StatoAzione', 'DisinstallaAvvia', 'DiagnosticaAvvia', 'PuliziaSalva', 'IconeSalva', 'SitiSalva', 'DnsSalva') { $U[$n].IsEnabled = -not $Si }
    $Finestra.Cursor = if ($Si) { [System.Windows.Input.Cursors]::AppStarting } else { $null }
    $U.StatoEsecuzione.Children.Clear(); $script:Avanzamento = $null
    if ($Si) {
        $script:Avanzamento = New-DaXaml $XamlAvanzamento
        $script:Avanzamento.FindName('Titolo').Text = "$Titolo in corso..."
        $script:Avanzamento.FindName('Passo').Text = 'Avvio'
        [void]$U.StatoEsecuzione.Children.Add($script:Avanzamento)
        if ($script:Pagina -ne 'Stato') { $script:SaltaLettura = $true; $U.VoceStato.IsChecked = $true; $script:SaltaLettura = $false }
        $U.PaginaStato.ScrollToTop()
    }
}

# Lettura dello stato (Get-Stato del motore); $ConDocumenti: anche la dimensione dei documenti (lenta)
$script:LetturaConDocumenti = $true
function Update-Stato([bool]$ConDocumenti = $true) {
    $script:Demo = -1
    if ($script:Lavoro) { return }      # una lettura (o un'operazione) e' gia' in corso
    $script:LetturaConDocumenti = $ConDocumenti
    if (-not $script:Stato) { Show-Stato ([pscustomobject]@{ Stato = 'LETTURA' }) }
    else { $U.StatoAzione.IsEnabled = $false }
    Start-Lavoro 'Lettura dello stato' $(if ($ConDocumenti) { 'Get-Stato $true' } else { 'Get-Stato $false' }) {
        param($errore, $avvisi, $oggetti, $titolo)
        $s = $oggetti | Where-Object { $_.Tipo -eq 'Stato' } | Select-Object -First 1
        if ($s) {
            # lettura veloce: si tiene la dimensione dei documenti gia' letta
            if (-not $script:LetturaConDocumenti -and $script:Stato -and $script:Stato.Documenti) { $s.Documenti = $script:Stato.Documenti }
            Show-Stato $s
        } else {
            Show-Stato ([pscustomobject]@{ Stato = 'LETTURA' })
            $U.StatoTitolo.Text = 'Stato non leggibile'
            $U.StatoSotto.Text = if ($errore) { Format-Accenti $errore } else { 'Nessuna risposta dal motore.' }
            $script:Stato = $null
        }
    } $false
}

# Operazione che modifica Windows. Alla fine: errore o avvisi in una finestra, poi $Poi (se c'e')
# oppure la rilettura dello stato. Un'operazione alla volta, quindi $Poi si conserva in una variabile.
function Start-Operazione([string]$Titolo, [string]$Comando, [scriptblock]$Poi = $null) {
    $script:DopoLavoro = $Poi
    Start-Lavoro $Titolo $Comando {
        param($errore, $avvisi, $oggetti, $titolo)
        $poi = $script:DopoLavoro; $script:DopoLavoro = $null
        if ($errore) {
            Scrivi-Registro "ERRORE in '$titolo': $errore"
            Show-Messaggio "$titolo non completata.`n`n$(Format-Accenti $errore)`n`nLo stato viene riletto: se risulta Parziale, premi di nuovo il pulsante." 'OK' 'Error' | Out-Null
            Update-Stato; return
        }
        if ($avvisi.Count -gt 0) { Show-Messaggio ("$titolo completata, con questi avvisi:`n`n- " + ($avvisi -join "`n- ")) 'OK' 'Warning' | Out-Null }
        if ($poi) { & $poi } else { Update-Stato }
    } $true
}

# Stati di esempio (Ctrl+Maiusc+D), per provare la grafica di tutti gli stati
$script:Demo = -1
function Show-StatoDemo {
    $nomi = 'PROTETTO', 'MANUTENZIONE', 'PARZIALE', 'INSTALLAZIONE', 'AGGIORNAMENTO'
    $script:Demo = ($script:Demo + 1) % $nomi.Count
    $n = $nomi[$script:Demo]
    $c = [ordered]@{}
    $valori = switch ($n) { 'PROTETTO' { 1,1,1,1,1 } 'MANUTENZIONE' { 0,0,0,1,1 } 'PARZIALE' { 1,0,1,1,1 } 'INSTALLAZIONE' { 0,0,0,0,0 } default { 0,0,0,1,1 } }
    $nomiC = 'Blocchi per gli utenti standard', 'Impostazioni di sistema', 'Pulizia allo spegnimento', 'Script di pulizia registrati e protetti', 'Requisiti (ibernazione, coperchio, avvio)'
    for ($i = 0; $i -lt 5; $i++) { $c[$nomiC[$i]] = [bool]$valori[$i] }
    Show-Stato ([pscustomobject]@{
        Stato = $n; Controlli = $c; Edizione = 'Windows 11 Pro Education'; Libero = '41,2 GB'; Documenti = '1,3 MB'
        Ultima = (Get-Date).ToString('yyyy-MM-dd') + ' 08:15'
        Impostazioni = @{ Colore = 'Verde'; Testo = 'Impostazioni - 7 voci, 5 browser, dati personali: si, radice di C: si' }
        Siti = @{ Colore = $(if ($n -eq 'PARZIALE') { 'Rosso' } else { 'Grigio' }); Testo = $(if ($n -eq 'PARZIALE') { 'Siti bloccati - il file è cambiato ma le modifiche non sono applicate' } else { 'Siti bloccati - file vuoto: servizio non usato' }) }
        Dns = @{ Colore = $(if ($n -eq 'PROTETTO') { 'Verde' } else { 'Grigio' }); Testo = $(if ($n -eq 'PROTETTO') { 'DNS - attivo' } else { 'DNS - file vuoto: servizio non usato' }) }
        Icone = @{ Colore = $(if ($n -eq 'PROTETTO') { 'Verde' } else { 'Grigio' }); Testo = 'Icone del desktop - attive: 6 icone assegnate' }
        Tracce = $true
    })
    $script:Stato = $null                        # nessuna operazione su uno stato finto
    $U.StatoAzione.IsEnabled = $false
    $U.StatoSotto.Text = 'Esempio per le prove della grafica: premi F5 per lo stato vero di questo PC.'
}

# ============================== OPERAZIONI ==============================
function Get-TestoConferma([string]$Azione) {
    switch ($Azione) {
        'INSTALLAZIONE' { "Installare Cancellino su questo PC?`n`n- cartella C:\Cancellino (solo amministratori)`n- script di pulizia allo spegnimento e all'avvio`n- ibernazione e avvio rapido disattivati`n- chiusura del coperchio = arresta il sistema`n`nDopo l'installazione il PC resta in Manutenzione: nulla cambia finché non premi Attiva." }
        'AGGIORNAMENTO' { "Aggiornare Cancellino alla versione $VersioneCancellino?`n`nVersione installata: $(if ($script:Stato.Installata) { $script:Stato.Installata } else { 'sconosciuta' })`n`nI file di configurazione (impostazioni, siti bloccati, DNS) e le copie dei valori originali restano. Lo stato (Protetto o Manutenzione) non cambia." }
        'PROTETTO'      { "Disattivare la protezione?`n`n- blocchi degli utenti standard tolti`n- pulizia allo spegnimento in pausa`n- file hosts e DNS ripristinati`n`nUsalo per la manutenzione; a fine lavoro premi Attiva." }
        'DISINSTALLA'   { "Disinstallare Cancellino da questo PC?`n`n- blocchi e impostazioni di sistema tolti`n- file hosts e DNS ripristinati`n- script di pulizia tolti dai Criteri di gruppo locali`n- ibernazione, coperchio e accesso automatico: valori originali (o predefiniti di Windows)`n- collegamento sul desktop e cartella C:\Cancellino eliminati, compresi impostazioni.txt, siti-bloccati.txt e dns.txt`n`nI file degli studenti non vengono toccati." }
        default {
            $t = "Attivare la protezione?`n`n- blocchi per tutti gli utenti standard`n- pulizia a ogni spegnimento`n- siti bloccati e DNS, se configurati"
            $sess = @(try { Get-SessioniStandard } catch { })
            if ($sess.Count -gt 0) { $t += "`n`nAttenzione: queste sessioni verranno chiuse (il lavoro non salvato si perde):`n- " + (($sess | ForEach-Object { $_.Nome }) -join "`n- ") }
            $t
        }
    }
}
# Prima di un'operazione le modifiche aperte nelle pagine vanno salvate o scartate
function Confirm-TutteModifiche {
    foreach ($p in $Modificabili) { if (-not (Confirm-Modifiche $p)) { return $false } }
    return $true
}
function Invoke-AzionePrincipale {
    if (-not $script:Stato -or $script:Occupato) { return }
    $azione = [string]$script:Stato.Stato
    if ($azione -eq 'LETTURA') { return }
    if (-not (Confirm-TutteModifiche)) { return }
    if ((Show-Messaggio (Get-TestoConferma $azione) 'YesNo' 'Question') -ne 'Yes') { return }
    switch ($azione) {
        { $_ -in 'INSTALLAZIONE', 'AGGIORNAMENTO' } {
            $titolo = if ($azione -eq 'AGGIORNAMENTO') { 'Aggiornamento' } else { 'Installazione' }
            Start-Operazione $titolo 'Installa $Sorgente' {
                # avviato da un'altra cartella (es. Download): si riapre la copia installata in C:\Cancellino
                if (-not (Test-PannelloInstallato)) {
                    Show-Messaggio "Operazione completata.`n`nCancellino ora si riapre da $Base (collegamento `"Cancellino`" sul desktop).`n`nLa cartella da cui l'hai avviato non serve più: puoi eliminarla." | Out-Null
                    $script:Riapri = $true
                    Scrivi-Registro "Finestra avviata da un'altra cartella: chiusura e riapertura da $Base"
                    $Finestra.Close()
                    return
                }
                Show-Editori
                Update-Stato
            }
        }
        'PROTETTO' { Start-Operazione 'Disattivazione' 'Disattiva' }
        default    { Start-Operazione 'Attivazione' 'Attiva' }
    }
}
function Invoke-Disinstalla {
    if ($script:Occupato) { return }
    if (-not (Confirm-TutteModifiche)) { return }
    if ((Show-Messaggio (Get-TestoConferma 'DISINSTALLA') 'YesNo' 'Warning') -ne 'Yes') { return }
    Start-Operazione 'Disinstallazione' 'Disinstalla' {
        Show-Messaggio "Cancellino è stato disinstallato.`n`nGli utenti standard ritrovano le impostazioni normali dal prossimo accesso." | Out-Null
        # finestra avviata da C:\Cancellino: si chiude (la cartella e' stata eliminata)
        if (Test-PannelloInstallato) { $script:Rimuovi = $true; $Finestra.Close(); return }
        Show-Editori
        Update-Stato
    }
}

# ============================== AVVISI (InfoBar) ==============================
# I messaggi del motore sono in solo ASCII (e', perche'): qui si mostrano con gli accenti
function Format-Accenti([string]$T) {
    $T = $T -replace "(?<=^|\s)e' ", 'è '
    foreach ($p in @(@("perche'", 'perché'), @("finche'", 'finché'), @("piu'", 'più'), @("gia'", 'già'), @("puo'", 'può'), @("cosi'", 'così'))) {
        $T = $T.Replace($p[0], $p[1])
    }
    return $T
}
function Show-Avvisi($Pannello, [string[]]$Testi, [string]$Tipo = 'Errore') {
    $Pannello.Children.Clear()
    foreach ($t in @($Testi | Where-Object { $_ } | ForEach-Object { Format-Accenti $_ })) {
        $glifo = switch ($Tipo) { 'Errore' { '&#xEA39;' } 'Ok' { '&#xE73E;' } default { '&#xE7BA;' } }
        $a = New-DaXaml @"
<Border Background='{DynamicResource $($Tipo)Sfondo}' CornerRadius='4' Padding='16,12' Margin='0,0,0,8'>
  <DockPanel>
    <TextBlock DockPanel.Dock='Left' Style='{DynamicResource Icona}' Foreground='{DynamicResource $($Tipo)Icona}' VerticalAlignment='Top' Margin='0,2,0,0' Text='$glifo'/>
    <TextBlock x:Name='T' TextWrapping='Wrap' LineHeight='20'/>
  </DockPanel>
</Border>
"@
        $a.FindName('T').Text = $t
        [void]$Pannello.Children.Add($a)
    }
}

# ============================== FILE DI CONFIGURAZIONE ==============================
# Lettura e scrittura conservano i commenti; i file si scrivono in UTF-8 con BOM e a capo di Windows.
# Si modificano quelli installati in C:\Cancellino; se non ci sono (Cancellino non installato),
# quelli della cartella del programma, che l'installazione copia in C:\Cancellino.
function Get-FileConfig([string]$Nome) {
    $f = Join-Path $Base $Nome
    if (Test-Path -LiteralPath $f) { return $f }
    return (Join-Path $Sorgente $Nome)
}
function Read-Righe([string]$File) { if (Test-Path -LiteralPath $File) { @(Get-Content -LiteralPath $File -Encoding UTF8) } else { @() } }
function Write-Righe([string]$File, $Righe) {
    [IO.File]::WriteAllText($File, ((@($Righe) -join "`r`n") + "`r`n"), (New-Object Text.UTF8Encoding $true))
}
function Test-Commento([string]$R) { $t = $R.Trim(); return ($t -eq '' -or $t.StartsWith('#')) }
# Controllo di un contenuto con le funzioni del motore/pulizia, su un file temporaneo
function Test-Contenuto([string]$Tipo, $Righe) {
    $tmp = [IO.Path]::GetTempFileName()
    try {
        Write-Righe $tmp $Righe
        switch ($Tipo) {
            'Imp'  { return (Leggi-Impostazioni $tmp) }
            'Siti' { $vecchio = $FileSiti; $script:FileSiti = $tmp; try { return (Leggi-Siti) } finally { $script:FileSiti = $vecchio } }
            'Dns'  { $vecchio = $FileDns;  $script:FileDns  = $tmp; try { return (Leggi-Dns) }  finally { $script:FileDns  = $vecchio } }
        }
    } finally { Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue }
}
# Dopo il salvataggio di un file installato: con il PC protetto si chiede se applicarlo subito
# altrimenti si aggiorna lo stato, e il file si applica con Attiva.
# $Applica falso: salvataggio chiesto cambiando pagina o prima di un'operazione, niente domanda.
function Invoke-DopoSalvataggio([bool]$Installato, [bool]$Applica, [string]$Titolo, [string]$Comando, [string]$Domanda) {
    if (-not $Installato) { return }
    if ($Applica -and $script:Stato -and $script:Stato.Stato -eq 'PROTETTO' -and (Show-Messaggio $Domanda 'YesNo' 'Question') -eq 'Yes') {
        Start-Operazione $Titolo $Comando
    } else { Update-Stato $false }
}
function Set-Modificato([string]$Pagina, [bool]$Valore = $true) {
    if ($script:Caricamento) { return }
    $script:Modificato[$Pagina] = $Valore
    $U["$($Pagina)StatoFile"].Text = if ($Valore) { 'Modifiche non salvate.' } else { '' }
}
function Format-Salvato([string]$File) { "Salvato alle $((Get-Date).ToString('HH:mm')) in $File" }
function Format-FileAperto([string]$File) { if ($File -like "$Base\*") { '' } else { "Cancellino non è installato: modifichi $File, che l'installazione copia in $Base." } }

# ----------------------------------------------------------------- Pulizia (impostazioni.txt)
$CartellePredefinite = 'Desktop\*', 'Downloads\*', 'AppData\Local\Temp\*', 'AppData\Local\Microsoft\Windows\INetCache\*',
                       'AppData\Local\Microsoft\Windows\Explorer\thumbcache_*.db', 'AppData\Roaming\Microsoft\Windows\Recent\*',
                       'AppData\Roaming\Microsoft\Windows\Start Menu\Programs\Startup\*'
function Show-Pulizia {
    $script:Caricamento = $true
    $script:GuiImp = Get-FileConfig 'impostazioni.txt'
    $imp = Leggi-Impostazioni $GuiImp
    $U.PuliziaCartelle.Items.Clear(); foreach ($c in $imp.Cartelle) { [void]$U.PuliziaCartelle.Items.Add($c) }
    $U.PuliziaBrowser.Items.Clear();  foreach ($b in $imp.Browser)  { [void]$U.PuliziaBrowser.Items.Add($b) }
    $U.PuliziaDatiBrowser.IsChecked = [bool]$imp.DatiPersonali
    $U.PuliziaRadiceC.IsChecked     = [bool]$imp.RadiceC
    Show-Avvisi $U.PuliziaAvvisi @($imp.Errori | ForEach-Object { "impostazioni.txt, $_" })
    $script:Caricamento = $false
    Set-Modificato 'Pulizia' $false
    $U.PuliziaStatoFile.Text = Format-FileAperto $GuiImp
}
# impostazioni.txt con alcune sezioni riscritte; commenti, righe vuote e altre sezioni restano al loro posto.
# $Liste: @{ SEZIONE = valori }: i valori nuovi prendono il posto di quelli vecchi (dove c'era il primo),
#   o vanno subito sotto il titolo della sezione se era vuota; sezione assente e senza valori: non si crea.
# $Opzioni: [ordered]@{ Chiave = valore } di [OPZIONI]: ognuna sulla sua riga; se manca, dopo l'ultima opzione.
function New-RigheImpostazioni($Liste, $Opzioni) {
    $out = New-Object System.Collections.Generic.List[string]
    $sezione = ''; $scritti = @{}; $dopo = @{}     # $dopo: indice dopo il quale inserire ciò che manca
    foreach ($r in (Read-Righe $GuiImp)) {
        if ($r.Trim() -match '^\[(.+)\]$') {
            $sezione = $matches[1].Trim().ToUpper(); $out.Add($r); $dopo[$sezione] = $out.Count; continue
        }
        if (Test-Commento $r) { $out.Add($r); continue }
        if ($Liste.ContainsKey($sezione)) {
            if (-not $scritti[$sezione]) { foreach ($v in $Liste[$sezione]) { $out.Add([string]$v) }; $scritti[$sezione] = $true }
            continue
        }
        if ($sezione -eq 'OPZIONI' -and $r.Trim() -match '^([A-Za-z]+)\s*=') {
            $nome = $matches[1]
            $k = @($Opzioni.Keys) | Where-Object { $_ -eq $nome } | Select-Object -First 1
            if ($k) { $out.Add("$k = $($Opzioni[$k])"); $scritti[$k] = $true; $dopo['OPZIONI'] = $out.Count; continue }
        }
        $out.Add($r)
    }
    # ciò che manca: dal fondo verso l'alto, così gli indici già calcolati restano validi
    $mancanti = @()
    foreach ($s in @($Liste.Keys)) {
        if (-not $scritti[$s] -and ($dopo.ContainsKey($s) -or @($Liste[$s]).Count -gt 0)) { $mancanti += ,@($s, @($Liste[$s])) }
    }
    $opzMancanti = @(@($Opzioni.Keys) | Where-Object { -not $scritti[$_] } | ForEach-Object { "$_ = $($Opzioni[$_])" })
    if ($opzMancanti.Count -gt 0) { $mancanti += ,@('OPZIONI', $opzMancanti) }
    foreach ($m in @($mancanti | Where-Object { $dopo.ContainsKey($_[0]) } | Sort-Object { $dopo[$_[0]] } -Descending)) {
        if (@($m[1]).Count -gt 0) { $out.InsertRange($dopo[$m[0]], [string[]]@($m[1])) }
    }
    foreach ($m in @($mancanti | Where-Object { -not $dopo.ContainsKey($_[0]) })) {
        $out.Add(''); $out.Add("[$($m[0])]"); foreach ($v in $m[1]) { $out.Add([string]$v) }
    }
    return ,$out
}
function Save-Pulizia([bool]$Applica = $true) {
    $opzioni = [ordered]@{
        DatiPersonaliBrowser = $(if ($U.PuliziaDatiBrowser.IsChecked) { 'si' } else { 'no' })
        PuliziaRadiceC       = $(if ($U.PuliziaRadiceC.IsChecked) { 'si' } else { 'no' })
    }
    $righe = New-RigheImpostazioni @{ CARTELLE = @($U.PuliziaCartelle.Items); BROWSER = @($U.PuliziaBrowser.Items) } $opzioni
    $esito = Test-Contenuto 'Imp' $righe
    if ($esito.Errori.Count -gt 0) { Show-Avvisi $U.PuliziaAvvisi @($esito.Errori | ForEach-Object { "Non salvato: $_" }); return $false }
    Write-Righe $GuiImp $righe
    Show-Avvisi $U.PuliziaAvvisi @()
    Set-Modificato 'Pulizia' $false
    $U.PuliziaStatoFile.Text = Format-Salvato $GuiImp
    # la pulizia legge il file allo spegnimento: nulla da applicare, si aggiorna solo lo stato
    if ($GuiImp -eq $FileImp) { Update-Stato $false }
    return $true
}
function Add-Cartella {
    $t = $U.PuliziaNuova.Text.Trim().TrimEnd('\')
    if (-not $t) { return }
    if (@($U.PuliziaCartelle.Items) -contains $t) { $U.PuliziaNuova.Clear(); return }
    $prova = Test-Contenuto 'Imp' @('[CARTELLE]', $t)
    if ($prova.Errori.Count -gt 0) { Show-Avvisi $U.PuliziaAvvisi @(($prova.Errori[0]) -replace '^riga \d+: ', ''); return }
    Show-Avvisi $U.PuliziaAvvisi @()
    [void]$U.PuliziaCartelle.Items.Add($t)
    $U.PuliziaNuova.Clear()
    Set-Modificato 'Pulizia'
}

# ----------------------------------------------------------------- Icone del desktop ([ICONE] + raccolta)
# Righe: le icone della raccolta (C:\Cancellino\icone) e quelle citate nelle regole.
# Destinatari: * (Tutti), nuovi (Nuovi account), account standard, @gruppi locali.
# Le icone aggiunte vanno subito nella raccolta; regole e icone tolte si scrivono con Salva.
$script:Icone = [ordered]@{}        # nome -> @{ Dest = insieme dei destinatari; Togli = $true/$false }
$script:IconeDest = New-Object System.Collections.Generic.List[string]
$script:IconeAccount = @()
$script:Immagini = @{}
$script:Programmi = [ordered]@{}
# Pezzi della tabella icone x destinatari (stili e colori nello XAML, testi impostati dal codice)
$XamlTabella = @{
    Intestazione = "<TextBlock FontWeight='SemiBold' TextWrapping='Wrap' TextAlignment='Center' MaxWidth='110' Margin='6,4,6,8' VerticalAlignment='Bottom' HorizontalAlignment='Center' Foreground='{DynamicResource TestoTenue}'/>"
    Prima        = "<TextBlock Text='Icona' FontWeight='SemiBold' Margin='16,4,8,8' VerticalAlignment='Bottom' Foreground='{DynamicResource TestoTenue}'/>"
    Separatore   = "<Border BorderThickness='0,1,0,0' BorderBrush='{DynamicResource Bordo}'/>"
    Tolta        = "<Border BorderThickness='0,1,0,0' BorderBrush='{DynamicResource Bordo}' Background='{DynamicResource Pannello}'/>"
    Casella      = "<CheckBox Style='{DynamicResource Casella}'/>"
    Azioni       = "<StackPanel Orientation='Horizontal' Margin='8,8,16,8' VerticalAlignment='Center'/>"
    Bottone      = "<Button Style='{DynamicResource Secondario}' Margin='8,0,0,0'/>"
    Cella        = @'
<DockPanel Margin='16,10,8,10'>
  <Image x:Name='Immagine' DockPanel.Dock='Left' Width='32' Height='32' Margin='0,0,12,0' VerticalAlignment='Center'/>
  <StackPanel VerticalAlignment='Center'>
    <TextBlock x:Name='Nome' TextWrapping='Wrap'/>
    <TextBlock x:Name='Nota' Style='{DynamicResource Didascalia}' TextWrapping='Wrap'/>
  </StackPanel>
</DockPanel>
'@
}
# Elemento creato da XAML e staccato dal contenitore (senza x:Name), da mettere dove serve
function New-ElementoXaml([string]$Xaml) {
    $sp = New-DaXaml $Xaml
    $e = $sp.Children[0]; $sp.Children.Remove($e)
    return $e
}
# Elemento creato da XAML e staccato dal contenitore, pronto per la tabella in riga/colonna date.
# (Gli x:Name si cercano con $Nomi prima di staccarlo: dopo non si trovano piu'.)
function New-CellaTabella([string]$Xaml, [int]$Riga, [int]$Colonna, [string[]]$Nomi = @()) {
    $sp = New-DaXaml $Xaml
    $trovati = @{}; foreach ($n in $Nomi) { $trovati[$n] = $sp.FindName($n) }
    $e = $sp.Children[0]; $sp.Children.Remove($e)
    [System.Windows.Controls.Grid]::SetRow($e, $Riga)
    [System.Windows.Controls.Grid]::SetColumn($e, $Colonna)
    $U.IconeTabella.Children.Add($e) | Out-Null
    return @{ Elemento = $e; Nomi = $trovati }
}
function New-InsiemeDest { ,([System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)) }
function Format-NomeFile([string]$Nome) { ($Nome -replace '[\\/:*?"<>|]', '').Trim().TrimEnd('.') }
function Format-Destinatario([string]$D) {
    if ($D -eq '*') { return 'Tutti' }
    if ($D -eq 'nuovi') { return 'Nuovi account' }
    if ($D.StartsWith('@')) { return "Gruppo $($D.Substring(1))" }
    if ($script:IconeAccount -notcontains $D) { return "$D (account non trovato)" }
    return $D
}
# Account standard attivi (esclusi amministratori e account integrati di Windows)
function Get-AccountStandard {
    $adm = Get-SidAmministratori
    if ($adm.Count -eq 0) { return @() }
    return @(Get-LocalUser -ErrorAction Stop | Where-Object { $_.Enabled -and -not $adm.Contains($_.SID.Value) -and $_.SID.Value -notmatch '-50[0-4]$' } |
             ForEach-Object { $_.Name } | Sort-Object)
}
function Get-ImmagineIcona([string]$File) {
    if ($script:Immagini.ContainsKey($File)) { return $script:Immagini[$File] }
    $img = $null
    try {
        $ico = [System.Drawing.Icon]::ExtractAssociatedIcon($File)
        $img = [System.Windows.Interop.Imaging]::CreateBitmapSourceFromHIcon($ico.Handle, [System.Windows.Int32Rect]::Empty,
                   [System.Windows.Media.Imaging.BitmapSizeOptions]::FromEmptyOptions())
        $ico.Dispose()
    } catch { }
    $script:Immagini[$File] = $img
    return $img
}
function Add-RigaIcona([string]$Nome) {
    if (-not $script:Icone.Contains($Nome)) { $script:Icone[$Nome] = @{ Dest = (New-InsiemeDest); Togli = $false } }
}
function Get-NotaIcona([string]$Nome, [bool]$Presente) {
    $i = $script:Icone[$Nome]
    if ($i.Togli) { return 'Verrà tolta dalla raccolta al salvataggio' }
    if (-not $Presente) { return 'Non è nella raccolta: aggiungila di nuovo oppure toglila' }
    $d = Get-CollegamentoDiIcona $Nome
    $testo = if ($d) { "Collegamento personalizzato: $(Format-Collegamento $d)" } elseif ($Nome -like '*.url') { 'Collegamento a un sito' } else { '' }
    if ($i.Dest.Count -eq 0) { $testo = (@($testo, 'nessuno la riceve') | Where-Object { $_ }) -join ' - ' }
    return $testo
}
function Set-NotaIcona($Testo, [string]$Nome, [bool]$Presente) {
    $Testo.Text = Get-NotaIcona $Nome $Presente
    $Testo.Visibility = if ($Testo.Text) { 'Visible' } else { 'Collapsed' }
}
# Tabella: riga 0 = intestazioni (una colonna per destinatario), poi una riga per icona
function Update-ElencoIcone {
    $t = $U.IconeTabella
    $t.Children.Clear(); $t.RowDefinitions.Clear(); $t.ColumnDefinitions.Clear()
    $nomi = @($script:Icone.Keys)
    $U.IconeVuoto.Visibility = if ($nomi.Count -eq 0) { 'Visible' } else { 'Collapsed' }
    $U.IconeTabellaBordo.Visibility = if ($nomi.Count -eq 0) { 'Collapsed' } else { 'Visible' }
    if ($nomi.Count -eq 0) { return }
    $presenti = @(Get-IconeRaccolta)
    $dest = @($script:IconeDest)
    $auto = [System.Windows.GridLength]::Auto
    $c = New-Object System.Windows.Controls.ColumnDefinition
    $c.Width = New-Object System.Windows.GridLength 1, ([System.Windows.GridUnitType]::Star); $c.MinWidth = 220
    $t.ColumnDefinitions.Add($c)
    foreach ($d in $dest) { $c = New-Object System.Windows.Controls.ColumnDefinition; $c.Width = $auto; $c.MinWidth = 72; $t.ColumnDefinitions.Add($c) }
    $c = New-Object System.Windows.Controls.ColumnDefinition; $c.Width = $auto; $t.ColumnDefinitions.Add($c)
    $ultima = $dest.Count + 1
    for ($k = 0; $k -le $nomi.Count; $k++) { $r = New-Object System.Windows.Controls.RowDefinition; $r.Height = $auto; $t.RowDefinitions.Add($r) }

    [void](New-CellaTabella $XamlTabella.Prima 0 0)
    for ($k = 0; $k -lt $dest.Count; $k++) { (New-CellaTabella $XamlTabella.Intestazione 0 ($k + 1)).Elemento.Text = Format-Destinatario $dest[$k] }

    for ($riga = 1; $riga -le $nomi.Count; $riga++) {
        $n = $nomi[$riga - 1]
        $i = $script:Icone[$n]
        $fondo = (New-CellaTabella $(if ($i.Togli) { $XamlTabella.Tolta } else { $XamlTabella.Separatore }) $riga 0).Elemento
        [System.Windows.Controls.Grid]::SetColumnSpan($fondo, $ultima + 1)
        $cella = New-CellaTabella $XamlTabella.Cella $riga 0 @('Immagine', 'Nome', 'Nota')
        $presente = $presenti -contains $n
        $cella.Nomi.Nome.Text = $n -replace '\.(lnk|url)$', ''
        if ($presente) { $cella.Nomi.Immagine.Source = Get-ImmagineIcona (Join-Path $Raccolta $n) }
        Set-NotaIcona $cella.Nomi.Nota $n $presente
        for ($k = 0; $k -lt $dest.Count; $k++) {
            $cb = (New-CellaTabella $XamlTabella.Casella $riga ($k + 1)).Elemento
            $cb.IsChecked = $i.Dest.Contains($dest[$k])
            $cb.IsEnabled = -not $i.Togli
            $cb.Tag = @($n, $dest[$k], $cella.Nomi.Nota, $presente)
            [System.Windows.Automation.AutomationProperties]::SetName($cb, "$($n -replace '\.(lnk|url)$', ''): $(Format-Destinatario $dest[$k])")
            $cb.Add_Click({
                $ic = $script:Icone[$this.Tag[0]]
                if ($this.IsChecked) { [void]$ic.Dest.Add($this.Tag[1]) } else { [void]$ic.Dest.Remove($this.Tag[1]) }
                Set-Modificato 'Icone'
                Set-NotaIcona $this.Tag[2] $this.Tag[0] $this.Tag[3]
            })
        }
        $azioni = (New-CellaTabella $XamlTabella.Azioni $riga $ultima).Elemento
        $nomeVisto = $n -replace '\.(lnk|url)$', ''
        if ((Get-CollegamentoDiIcona $n) -and -not $i.Togli) {
            $m = New-ElementoXaml $XamlTabella.Bottone
            $m.Content = 'Modifica'; $m.Tag = $n
            [System.Windows.Automation.AutomationProperties]::SetName($m, "Modifica $nomeVisto")
            $m.Add_Click({ Open-Collegamento (Get-CollegamentoDiIcona $this.Tag) })
            [void]$azioni.Children.Add($m)
        }
        $b = New-ElementoXaml $XamlTabella.Bottone
        $b.Content = if ($i.Togli) { 'Ripristina' } else { 'Togli' }
        $b.Tag = $n
        [System.Windows.Automation.AutomationProperties]::SetName($b, "$($b.Content) $nomeVisto")
        $b.Add_Click({ $ic = $script:Icone[$this.Tag]; $ic.Togli = -not $ic.Togli; Set-Modificato 'Icone'; Update-ElencoIcone })
        [void]$azioni.Children.Add($b)
    }
}
function Show-Icone {
    $script:Caricamento = $true
    $script:GuiImp = Get-FileConfig 'impostazioni.txt'
    $avvisi = @()
    $installata = Test-Path -LiteralPath $Raccolta
    $U.IconeContenuto.IsEnabled = $installata
    if (-not $installata) { $avvisi += "Le icone del desktop si gestiscono dopo l'installazione: la raccolta sta in $Raccolta." }
    $imp = Leggi-Impostazioni $GuiImp
    $avvisi += @($imp.Errori | ForEach-Object { "impostazioni.txt, $_" })
    $U.IconePosizione.IsChecked = [bool]$imp.PosizioneIcone
    $col = Leggi-Collegamenti
    $script:Collegamenti = [ordered]@{}
    foreach ($d in $col.Voci) { $script:Collegamenti[$d.Nome] = $d }
    $avvisi += @($col.Errori | ForEach-Object { "collegamenti.txt, $_" })
    if ($U.CollProgrammi.Children.Count -eq 0) { New-ScelteProgramma }
    $U.CollPannello.Visibility = 'Collapsed'
    $script:IconeAccount = @(try { Get-AccountStandard } catch { })
    $script:Icone = [ordered]@{}
    foreach ($n in @(Get-IconeRaccolta)) { Add-RigaIcona $n }
    foreach ($r in $imp.Icone) { Add-RigaIcona $r.Nome; foreach ($d in $r.Destinatari) { [void]$script:Icone[$r.Nome].Dest.Add($d) } }
    $script:IconeDest.Clear()
    foreach ($d in @('*', 'nuovi') + $script:IconeAccount) { $script:IconeDest.Add($d) }
    foreach ($d in @($imp.Icone | ForEach-Object { $_.Destinatari })) { if (-not ($script:IconeDest -contains $d)) { $script:IconeDest.Add($d) } }
    $gruppi = Get-MappaGruppi $imp.Icone
    foreach ($g in @($gruppi.Keys)) { if ($null -eq $gruppi[$g]) { $avvisi += "Il gruppo locale '$g' non esiste: le icone assegnate al gruppo non vengono date a nessuno." } }
    Update-ElencoIcone
    Show-Avvisi $U.IconeAvvisi $avvisi
    if ($script:Programmi.Count -gt 0) { Update-ElencoProgrammi }
    $script:Caricamento = $false
    Set-Modificato 'Icone' $false
    $U.IconeStatoFile.Text = Format-FileAperto $GuiImp
}
function Save-Icone([bool]$Applica = $true) {
    $regole = @(foreach ($n in @($script:Icone.Keys)) {
        $i = $script:Icone[$n]
        if ($i.Togli -or $i.Dest.Count -eq 0) { continue }
        $dest = @($script:IconeDest | Where-Object { $i.Dest.Contains($_) })
        "$n = " + ($dest -join ', ')
    })
    $righe = New-RigheImpostazioni @{ ICONE = $regole } ([ordered]@{ PosizioneIcone = $(if ($U.IconePosizione.IsChecked) { 'si' } else { 'no' }) })
    $esito = Test-Contenuto 'Imp' $righe
    if ($esito.Errori.Count -gt 0) { Show-Avvisi $U.IconeAvvisi @($esito.Errori | ForEach-Object { "Non salvato: $_" }); return $false }
    Write-Righe $GuiImp $righe
    # collegamenti personalizzati tolti: via anche la ricetta
    $tolte = @($script:Icone.Keys | Where-Object { $script:Icone[$_].Togli })
    $ricette = @($tolte | ForEach-Object { Get-CollegamentoDiIcona $_ } | Where-Object { $_ })
    if ($ricette.Count -gt 0) {
        foreach ($d in $ricette) {
            $f = Get-FileIconaCollegamento $d
            if ($f) { Remove-Item -LiteralPath $f -Force -ErrorAction SilentlyContinue }
            $script:Collegamenti.Remove($d.Nome)
        }
        Write-Collegamenti
    }
    # icone tolte: via dalla raccolta (solo file della raccolta, mai collegamenti)
    $nonTolte = @()
    foreach ($n in @($script:Icone.Keys | Where-Object { $script:Icone[$_].Togli })) {
        if (-not (Test-NomeIcona $n)) { continue }
        $f = Join-Path $Raccolta $n
        $script:NonEliminati = 0
        Elimina-Elemento $f
        if ($script:NonEliminati -gt 0) { $nonTolte += $n }
    }
    Show-Icone
    if ($nonTolte.Count -gt 0) { Show-Avvisi $U.IconeAvvisi @("Non tolte dalla raccolta (file in uso?): $($nonTolte -join ', ')") 'Attenzione' }
    $U.IconeStatoFile.Text = Format-Salvato $GuiImp
    Invoke-DopoSalvataggio ($GuiImp -eq $FileImp) $Applica 'Icone del desktop' 'Applica-Icone' 'Applicare subito le icone ai desktop degli studenti?'
    return $true
}
# Programmi installati: collegamenti del menu Start comuni a tutti gli account + app dello Store
function Get-ProgrammiInstallati {
    $elenco = @{}
    $esclusi = '(?i)(uninstall|disinstall|rimuovi|readme|leggimi|\bhelp\b|guida|manual|license|licenza|website|sito web|documentation|release notes|note sulla versione)'
    $menu = Join-Path $env:ProgramData 'Microsoft\Windows\Start Menu\Programs'
    foreach ($f in @(Get-ChildItem -LiteralPath $menu -Recurse -File -Force -ErrorAction SilentlyContinue | Where-Object { $_.Extension -in '.lnk', '.url' })) {
        $nome = [IO.Path]::GetFileNameWithoutExtension($f.Name)
        if ($nome -match $esclusi) { continue }
        $testo = if ($f.DirectoryName -eq $menu) { $nome } else { "$nome   ($(Split-Path $f.DirectoryName -Leaf))" }
        if (-not $elenco.ContainsKey($testo)) { $elenco[$testo] = @{ Tipo = 'file'; Percorso = $f.FullName; Nome = $f.Name } }
    }
    try {
        foreach ($a in @(Get-StartApps | Where-Object { $_.AppID -match '!' })) {     # app dello Store (identificativo con !)
            if ($a.Name -match $esclusi) { continue }
            $testo = "$($a.Name)   (app dello Store)"
            $nf = Format-NomeFile $a.Name
            if ($nf -and -not $elenco.ContainsKey($testo)) { $elenco[$testo] = @{ Tipo = 'app'; AppID = $a.AppID; Nome = "$nf.lnk" } }
        }
    } catch { }
    $ord = [ordered]@{}
    foreach ($k in @($elenco.Keys | Sort-Object)) { $ord[$k] = $elenco[$k] }
    return $ord
}
function Update-ElencoProgrammi {
    $filtro = $U.IconeCerca.Text.Trim()
    $scelte = @($script:Icone.Keys)
    $U.IconeProgrammiElenco.Items.Clear()
    foreach ($k in @($script:Programmi.Keys)) {
        if ($scelte -contains $script:Programmi[$k].Nome) { continue }          # gia' nella tabella
        if (-not $filtro -or $k.IndexOf($filtro, [StringComparison]::OrdinalIgnoreCase) -ge 0) { [void]$U.IconeProgrammiElenco.Items.Add($k) }
    }
}
function Read-Programmi {
    $Finestra.Cursor = [System.Windows.Input.Cursors]::Wait
    try { $script:Programmi = Get-ProgrammiInstallati } finally { $Finestra.Cursor = $null }
    Update-ElencoProgrammi
}
function Add-IconeProgrammi {
    $aggiunte = @(); $gia = @(); $errori = @()
    foreach ($t in @($U.IconeProgrammiElenco.SelectedItems)) {
        $p = $script:Programmi[[string]$t]
        $dst = Join-Path $Raccolta $p.Nome
        if (Test-Path -LiteralPath $dst) { $gia += ($p.Nome -replace '\.(lnk|url)$', ''); continue }
        try {
            if ($p.Tipo -eq 'file') { Copy-Item -LiteralPath $p.Percorso -Destination $dst -ErrorAction Stop }
            else {
                # app dello Store: collegamento che la apre dalla cartella Applicazioni di Windows
                $sc = (New-Object -ComObject WScript.Shell).CreateShortcut($dst)
                $sc.TargetPath = Join-Path $env:SystemRoot 'explorer.exe'
                $sc.Arguments = "shell:AppsFolder\$($p.AppID)"
                $sc.Save()
            }
            Add-RigaIcona $p.Nome; $aggiunte += ($p.Nome -replace '\.(lnk|url)$', '')
        } catch { $errori += "$($p.Nome -replace '\.(lnk|url)$', ''): $($_.Exception.Message)" }
    }
    $msg = @()
    if ($aggiunte.Count -gt 0) { $msg += "Aggiunte alla raccolta: $($aggiunte -join ', '). Scegli a chi darle e salva." }
    if ($gia.Count -gt 0) { $msg += "Già nella raccolta: $($gia -join ', ')." }
    Show-Avvisi $U.IconeAvvisi ($msg + @($errori | ForEach-Object { "Non aggiunta: $_" })) $(if ($errori.Count -gt 0) { 'Attenzione' } else { 'Ok' })
    if ($aggiunte.Count -gt 0) { Update-ElencoIcone; Update-ElencoProgrammi }
}
# ----------------------------------------------------------------- Collegamenti personalizzati
# Ricette in C:\Cancellino\collegamenti.txt (lette e controllate con le funzioni del motore:
# Leggi-Collegamenti, Test-Collegamento, Get-ComandoCollegamento, Crea-Collegamento).
# Salvare una ricetta crea subito l'icona nella raccolta; a chi darla si sceglie nella tabella.
$script:Collegamenti = [ordered]@{}     # nome -> ricetta
$script:CollModifica = $null            # nome della ricetta in modifica; $null = nuova
$script:CollIcona = ''                  # icona della ricetta (vuota = del programma)
$script:CollIconaDati = $null           # icona nuova non ancora salvata (byte del file .ico)
$script:CollIconaScelta = 'programma'
$IntestazioneCollegamenti = @(
    '# ============================================================',
    '#  CANCELLINO - collegamenti personalizzati (li scrive la finestra, pagina Icone del desktop)',
    '# ============================================================',
    '#  Una riga per collegamento:  Nome|Programma|Indirizzo|Modalita|Opzioni|Icona',
    '#  Programma: chrome, msedge, firefox, brave oppure il percorso completo di un .exe',
    '#  Modalita: normale, anonima, finestra (senza barre), schermo (intero)',
    '#  Icona: vuota = quella del programma; sito:file.ico o file:file.ico in C:\Cancellino\pubblico\icone',
    '#  Da ogni riga si crea Nome.lnk in C:\Cancellino\icone; ATTIVA li ricrea tutti.',
    '# ============================================================',
    '')
function Get-CollegamentoDiIcona([string]$Icona) {
    if ($Icona -notlike '*.lnk') { return $null }
    $nome = $Icona.Substring(0, $Icona.Length - 4)
    if ($script:Collegamenti.Contains($nome)) { return $script:Collegamenti[$nome] }
    return $null
}
function Format-Collegamento($D) {
    $prog = if ($BrowserNoti.Contains($D.Programma)) { $BrowserNoti[$D.Programma].Nome } else { Split-Path $D.Programma -Leaf }
    $mod = @{ normale = ''; anonima = 'anonima'; finestra = 'finestra senza barre'; schermo = 'schermo intero' }[$D.Modalita]
    return (@($prog, $mod, $D.Indirizzo) | Where-Object { $_ }) -join ', '
}
function Write-Collegamenti {
    $righe = @($IntestazioneCollegamenti) + @($script:Collegamenti.Values | ForEach-Object { "$($_.Nome)|$($_.Programma)|$($_.Indirizzo)|$($_.Modalita)|$($_.Opzioni)|$($_.Icona)" })
    Write-Righe $FileCollegamenti $righe
}
# Pastiglie dei programmi: i browser installati per tutti, poi "Altro programma"
function New-ScelteProgramma {
    $U.CollProgrammi.Children.Clear()
    foreach ($k in @($BrowserNoti.Keys) + 'altro') {
        if ($k -ne 'altro' -and -not (Get-PercorsoBrowser $k)) { continue }
        $r = New-ElementoXaml "<RadioButton Style='{DynamicResource Pastiglia}' GroupName='collprog'/>"
        $r.Content = if ($k -eq 'altro') { 'Altro programma...' } else { $BrowserNoti[$k].Nome }
        $r.Tag = $k
        $r.Add_Click({ Update-Collegamento })
        [void]$U.CollProgrammi.Children.Add($r)
    }
}
function Get-ProgrammaScelto {
    $r = @($U.CollProgrammi.Children | Where-Object { $_.IsChecked }) | Select-Object -First 1
    if (-not $r) { return '' }
    if ($r.Tag -eq 'altro') { return $U.CollPercorso.Text.Trim().Trim('"') }
    return [string]$r.Tag
}
# ----- icona del collegamento
# Qualsiasi immagine (ICO, PNG, JPG, GIF, BMP) viene ridisegnata in un .ico nuovo con quattro misure
# (256, 48, 32, 16 pixel, immagini PNG dentro l'ICO, come le icone di Windows 10/11): dal sito o dal
# file non passa mai il file originale.
function ConvertTo-Ico([byte[]]$Dati) {
    if (-not $Dati -or $Dati.Length -lt 8 -or $Dati.Length -gt 4MB) { throw 'immagine vuota o troppo grande' }
    # (se i dati non sono un'immagine, la lettura qui sotto si ferma con un errore)
    $ms = [IO.MemoryStream]::new($Dati)
    $png = $null; $originale = $null
    try {
        # Lettura con WPF: capisce anche gli ICO con immagini PNG dentro (System.Drawing.Icon no).
        # Di un ICO si prende l'immagine piu' grande; poi si passa a System.Drawing come PNG.
        $dec = [System.Windows.Media.Imaging.BitmapDecoder]::Create($ms, [System.Windows.Media.Imaging.BitmapCreateOptions]::PreservePixelFormat,
                                                                    [System.Windows.Media.Imaging.BitmapCacheOption]::OnLoad)
        $fr = @($dec.Frames | Sort-Object { $_.PixelWidth * $_.PixelHeight }, { $_.Format.BitsPerPixel } -Descending)[0]
        $enc = New-Object System.Windows.Media.Imaging.PngBitmapEncoder
        $enc.Frames.Add([System.Windows.Media.Imaging.BitmapFrame]::Create($fr))
        $png = [IO.MemoryStream]::new(); $enc.Save($png); $png.Position = 0
        $originale = [System.Drawing.Image]::FromStream($png)
        $immagini = foreach ($lato in 256, 48, 32, 16) {
            $bmp = New-Object System.Drawing.Bitmap $lato, $lato, ([System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
            $g = [System.Drawing.Graphics]::FromImage($bmp)
            $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
            $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
            $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::HighQuality
            $g.Clear([System.Drawing.Color]::Transparent)
            $scala = [math]::Min($lato / $originale.Width, $lato / $originale.Height)
            $w = [int][math]::Max(1, $originale.Width * $scala); $h = [int][math]::Max(1, $originale.Height * $scala)
            $g.DrawImage($originale, [int](($lato - $w) / 2), [int](($lato - $h) / 2), $w, $h)
            $g.Dispose()
            $out = [IO.MemoryStream]::new()
            $bmp.Save($out, [System.Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()
            ,$out.ToArray()
        }
    } finally { if ($originale) { $originale.Dispose() }; if ($png) { $png.Dispose() }; $ms.Dispose() }
    # file ICO: intestazione (6 byte), una voce da 16 byte per immagine, poi le immagini
    $ico = [IO.MemoryStream]::new()
    $bw = New-Object IO.BinaryWriter $ico
    $bw.Write([uint16]0); $bw.Write([uint16]1); $bw.Write([uint16]$immagini.Count)
    $pos = 6 + 16 * $immagini.Count
    $lati = 256, 48, 32, 16
    for ($i = 0; $i -lt $immagini.Count; $i++) {
        $lato2 = $lati[$i]
        $bw.Write([byte]$(if ($lato2 -ge 256) { 0 } else { $lato2 })); $bw.Write([byte]$(if ($lato2 -ge 256) { 0 } else { $lato2 }))
        $bw.Write([byte]0); $bw.Write([byte]0); $bw.Write([uint16]1); $bw.Write([uint16]32)
        $bw.Write([uint32]$immagini[$i].Length); $bw.Write([uint32]$pos)
        $pos += $immagini[$i].Length
    }
    foreach ($b in $immagini) { $bw.Write($b) }
    $bw.Flush()
    return ,$ico.ToArray()
}
# Icona di un sito: prima quella per i telefoni (apple-touch-icon, grande), poi le icone dichiarate nella
# pagina (dalla piu' grande; le SVG si saltano), infine /favicon.ico. Direttamente dal sito, senza servizi di terzi.
function Get-IconaSito([string]$Indirizzo) {
    try { [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12 -bor [Net.SecurityProtocolType]12288 }
    catch { [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12 }
    $paginaWeb = [uri]$Indirizzo
    $candidati = New-Object System.Collections.Generic.List[object]
    try {
        $r = Invoke-WebRequest -Uri $Indirizzo -UseBasicParsing -TimeoutSec 10 -MaximumRedirection 5 -ErrorAction Stop
        if ($r.BaseResponse.ResponseUri) { $paginaWeb = $r.BaseResponse.ResponseUri }
        foreach ($t in [regex]::Matches([string]$r.Content, '<link\b[^>]*>', 'IgnoreCase')) {
            $tag = $t.Value
            if ($tag -notmatch '\brel\s*=\s*["'']?([^"''>]+)') { continue }
            $rel = $matches[1].ToLower()
            if ($tag -notmatch '\bhref\s*=\s*["'']([^"'']+)["'']') { continue }
            $href = [System.Net.WebUtility]::HtmlDecode($matches[1])
            if ($href -match '\.svg($|\?)' -or $tag -match 'image/svg') { continue }
            $lato = if ($tag -match '\bsizes\s*=\s*["'']?(\d+)x(\d+)') { [int]$matches[1] } else { 16 }
            $punti = if ($rel -match 'apple-touch-icon') { 1000 + $lato } elseif ($rel -match '(^|\s)icon(\s|$)') { $lato } else { -1 }
            if ($punti -lt 0) { continue }
            try { $candidati.Add([pscustomobject]@{ Url = [uri]::new($paginaWeb, $href).AbsoluteUri; Punti = $punti }) } catch { }
        }
    } catch { }
    $elenco = @($candidati | Sort-Object Punti -Descending | ForEach-Object { $_.Url }) + "$($paginaWeb.GetLeftPart('Authority'))/favicon.ico"
    foreach ($url in ($elenco | Select-Object -Unique)) {
        try {
            $r = Invoke-WebRequest -Uri $url -UseBasicParsing -TimeoutSec 10 -MaximumRedirection 5 -ErrorAction Stop
            return ,(ConvertTo-Ico $r.RawContentStream.ToArray())     # la virgola: un solo oggetto, non un byte alla volta
        } catch { }
    }
    throw "il sito non fornisce un'icona utilizzabile, oppure non è raggiungibile"
}
function Get-ImmagineDaByte([byte[]]$Dati) {
    try {
        $img = New-Object System.Windows.Media.Imaging.BitmapImage
        $img.BeginInit(); $img.CacheOption = 'OnLoad'; $img.StreamSource = [IO.MemoryStream]::new($Dati); $img.EndInit()
        return $img
    } catch { return $null }
}
# Anteprima: icona nuova (non ancora salvata), file dell'icona attuale, oppure icona del programma
function Update-AnteprimaIcona {
    $img = $null
    if ($script:CollIconaDati) { $img = Get-ImmagineDaByte $script:CollIconaDati }
    elseif ($script:CollIcona -and -not $U.CollIconaProgramma.IsChecked) {
        $f = Get-FileIconaCollegamento ([pscustomobject]@{ Icona = $script:CollIcona })
        if ($f) { $img = Get-ImmagineDaByte ([IO.File]::ReadAllBytes($f)) }
    } else {
        $exe = (Get-ComandoCollegamento (Get-RicettaDalPannello)).Exe
        if ($exe -and (Test-Path -LiteralPath $exe)) { $img = Get-ImmagineIcona $exe }
    }
    $U.CollIconaAnteprima.Source = $img
}
# Scelta dell'icona. Se lo scaricamento o il file non vanno, si torna alla scelta di prima.
function Select-IconaCollegamento([string]$Scelta) {
    $prima = $script:CollIconaScelta
    $ritorna = { foreach ($r in $U.CollIconaProgramma, $U.CollIconaSito, $U.CollIconaFile) { $r.IsChecked = ($r.Tag -eq $prima) } }
    Show-Avvisi $U.CollAvvisi @()
    $letta = $null; $nota = ''
    switch ($Scelta) {
        'sito' {
            $indirizzo = $U.CollIndirizzo.Text.Trim()      # mai $u: in PowerShell $u e $U sono la stessa variabile
            if ($indirizzo -notmatch '^https?://[^\s"|]+$') { Show-Avvisi $U.CollAvvisi @("Per l'icona del sito scrivi prima l'indirizzo (https://...).") 'Attenzione'; & $ritorna; return }
            $Finestra.Cursor = [System.Windows.Input.Cursors]::Wait
            try { $letta = Get-IconaSito $indirizzo; $nota = "Icona scaricata da $(([uri]$indirizzo).Host)." }
            catch { $errore = $_.Exception.Message }
            finally { $Finestra.Cursor = $null }
            if (-not $letta) { Show-Avvisi $U.CollAvvisi @("Icona del sito non trovata: $errore.") 'Attenzione'; & $ritorna; return }
        }
        'file' {
            $d = New-Object Microsoft.Win32.OpenFileDialog
            $d.Filter = 'Immagini (*.ico;*.png;*.jpg;*.jpeg;*.gif;*.bmp)|*.ico;*.png;*.jpg;*.jpeg;*.gif;*.bmp'
            $d.Title = "Scegli l'immagine dell'icona"
            if (-not $d.ShowDialog($Finestra)) { & $ritorna; return }
            try { $letta = ConvertTo-Ico ([IO.File]::ReadAllBytes($d.FileName)); $nota = "Immagine: $(Split-Path $d.FileName -Leaf)." }
            catch { $errore = $_.Exception.Message }
            if (-not $letta) { Show-Avvisi $U.CollAvvisi @("Immagine non utilizzabile: $errore.") 'Attenzione'; & $ritorna; return }
        }
    }
    # tutto insieme, solo se l'operazione e' riuscita
    $script:CollIconaDati = $letta
    $script:CollIconaScelta = $Scelta
    if ($Scelta -eq 'programma') { $script:CollIcona = '' }
    $U.CollIconaNota.Text = $nota
    Update-AnteprimaIcona
}
function Get-RicettaDalPannello {
    $mod = @($U.CollNormale, $U.CollAnonima, $U.CollFinestra, $U.CollSchermo | Where-Object { $_.IsChecked }) | Select-Object -First 1
    [pscustomobject]@{
        Nome      = $(if ($script:CollModifica) { $script:CollModifica } else { Format-NomeFile $U.CollNome.Text })
        Programma = Get-ProgrammaScelto
        Indirizzo = $U.CollIndirizzo.Text.Trim()
        Modalita  = $(if ($mod) { [string]$mod.Tag } else { 'normale' })
        Opzioni   = $U.CollOpzioni.Text.Trim()
        Icona     = $script:CollIcona
    }
}
# Aggiorna il pannello: modalita' possibili per il programma scelto e anteprima del comando
function Update-Collegamento {
    $altro = [bool](@($U.CollProgrammi.Children | Where-Object { $_.IsChecked -and $_.Tag -eq 'altro' }).Count)
    $U.CollAltro.Visibility = if ($altro) { 'Visible' } else { 'Collapsed' }
    $U.CollModalitaBlocco.Visibility = if ($altro) { 'Collapsed' } else { 'Visible' }
    $prog = Get-ProgrammaScelto
    $U.CollFinestra.IsEnabled = -not ($BrowserNoti.Contains($prog) -and -not $BrowserNoti[$prog].App)
    if ($altro -or ($U.CollFinestra.IsChecked -and -not $U.CollFinestra.IsEnabled)) { $U.CollNormale.IsChecked = $true }
    $d = Get-RicettaDalPannello
    $U.CollAnteprima.Text = if (-not $d.Programma) { 'Scegli il programma.' } else {
        $c = Get-ComandoCollegamento $d
        $exe = if ($c.Exe) { $c.Exe } else { '(programma non trovato)' }
        ("`"$exe`" $($c.Argomenti)").Trim()
    }
    if ($U.CollIconaProgramma.IsChecked) { Update-AnteprimaIcona }
}
function Open-Collegamento($D) {
    $script:CollModifica = if ($D) { $D.Nome } else { $null }
    $U.CollNome.Text = if ($D) { $D.Nome } else { '' }
    $U.CollNome.IsReadOnly = [bool]$D
    $U.CollNomeNota.Visibility = if ($D) { 'Visible' } else { 'Collapsed' }
    $U.CollIndirizzo.Text = if ($D) { $D.Indirizzo } else { '' }
    $U.CollOpzioni.Text = if ($D) { $D.Opzioni } else { '' }
    $U.CollPercorso.Text = ''
    $scelta = if (-not $D) { $null } elseif ($BrowserNoti.Contains($D.Programma)) { $D.Programma } else { 'altro' }
    if ($scelta -eq 'altro') { $U.CollPercorso.Text = $D.Programma }
    foreach ($r in $U.CollProgrammi.Children) { $r.IsChecked = ($r.Tag -eq $scelta) }
    if (-not $D -and $U.CollProgrammi.Children.Count -gt 0) { $U.CollProgrammi.Children[0].IsChecked = $true }
    $mod = if ($D) { $D.Modalita } else { 'normale' }
    foreach ($r in $U.CollNormale, $U.CollAnonima, $U.CollFinestra, $U.CollSchermo) { $r.IsChecked = ($r.Tag -eq $mod) }
    $script:CollIconaDati = $null
    $script:CollIcona = if ($D -and (Get-FileIconaCollegamento $D)) { $D.Icona } else { '' }
    $script:CollIconaScelta = if ($script:CollIcona -match '^(sito|file):') { $matches[1] } else { 'programma' }
    foreach ($r in $U.CollIconaProgramma, $U.CollIconaSito, $U.CollIconaFile) { $r.IsChecked = ($r.Tag -eq $script:CollIconaScelta) }
    $U.CollIconaNota.Text = ''
    Show-Avvisi $U.CollAvvisi @()
    $U.CollPannello.Visibility = 'Visible'
    Update-Collegamento
    Update-AnteprimaIcona
    $U.CollPannello.BringIntoView()
    if ($D) { $U.CollIndirizzo.Focus() | Out-Null } else { $U.CollNome.Focus() | Out-Null }
}
function Save-Collegamento {
    $d = Get-RicettaDalPannello
    $errore = Test-Collegamento $d
    $nuovo = -not $script:CollModifica
    if (-not $errore -and $nuovo -and ($script:Collegamenti.Contains($d.Nome) -or (Test-Path -LiteralPath (Join-Path $Raccolta "$($d.Nome).lnk")))) {
        $errore = "Nella raccolta c'è già un'icona chiamata $($d.Nome): scegli un altro nome."
    }
    if ($errore) { Show-Avvisi $U.CollAvvisi @($errore); return }
    $vecchia = if ($script:CollModifica -and $script:Collegamenti.Contains($d.Nome)) { Get-FileIconaCollegamento $script:Collegamenti[$d.Nome] } else { $null }
    $nuovaIcona = $null
    try {
        if ($script:CollIconaDati -and $script:CollIconaScelta -in 'sito', 'file') {
            if (-not (Test-Path -LiteralPath $CartellaIconeCollegamenti)) { New-Item -ItemType Directory -Path $CartellaIconeCollegamenti -Force | Out-Null }
            $file = "$($d.Nome)-$((Get-Date).ToString('yyyyMMddHHmmss')).ico"
            $nuovaIcona = Join-Path $CartellaIconeCollegamenti $file
            [IO.File]::WriteAllBytes($nuovaIcona, $script:CollIconaDati)
            $d.Icona = "$($script:CollIconaScelta):$file"
        } elseif ($script:CollIconaScelta -eq 'programma') {
            $d.Icona = ''
        }
        Crea-Collegamento $d $Raccolta
    } catch {
        if ($nuovaIcona) { Remove-Item -LiteralPath $nuovaIcona -Force -ErrorAction SilentlyContinue }
        Show-Avvisi $U.CollAvvisi @("Collegamento non creato: $($_.Exception.Message)"); return
    }
    if ($vecchia -and $vecchia -ne (Get-FileIconaCollegamento $d)) { Remove-Item -LiteralPath $vecchia -Force -ErrorAction SilentlyContinue }
    $script:Collegamenti[$d.Nome] = $d
    Write-Collegamenti
    $icona = "$($d.Nome).lnk"
    $script:Immagini.Remove((Join-Path $Raccolta $icona))
    Add-RigaIcona $icona
    # avvisi: programma bloccato da Cancellino, sito bloccato
    $note = @()
    $exe = (Get-ComandoCollegamento $d).Exe
    if (@($ProgrammiBloccati + 'cmd.exe', 'regedit.exe', 'taskmgr.exe', 'control.exe') -contains (Split-Path $exe -Leaf)) {
        $note += "Attenzione: Cancellino blocca $(Split-Path $exe -Leaf) agli studenti, quindi l'icona non funzionerà."
    }
    if ($d.Indirizzo) {
        $sito = ([uri]$d.Indirizzo).Host.ToLower()
        if ((Leggi-Siti).Domini -contains $sito) { $note += "Attenzione: $sito è tra i siti bloccati, quindi la pagina non si aprirà." }
    }
    $U.CollPannello.Visibility = 'Collapsed'
    $script:CollModifica = $null
    Update-ElencoIcone
    $msg = if ($nuovo) { "Collegamento $($d.Nome) creato nella raccolta: scegli a chi darlo e salva." } else { "Collegamento $($d.Nome) aggiornato." }
    Show-Avvisi $U.IconeAvvisi (@($msg) + $note) $(if ($note) { 'Attenzione' } else { 'Ok' })
}
function Add-GruppoIcone {
    $g = $U.IconeGruppo.Text.Trim().TrimStart('@')
    if (-not $g) { return }
    try { $lg = Get-LocalGroup -Name $g -ErrorAction Stop } catch { Show-Avvisi $U.IconeAvvisi @("Gruppo locale non trovato: $g"); return }
    $t = '@' + $lg.Name
    if (-not ($script:IconeDest -contains $t)) { $script:IconeDest.Add($t) }
    $U.IconeGruppo.Clear()
    Show-Avvisi $U.IconeAvvisi @()
    Update-ElencoIcone
}
function Show-Editori { Show-Pulizia; Show-Icone; Show-Siti; Show-Dns }

# ----------------------------------------------------------------- Siti bloccati (siti-bloccati.txt)
# Il file contiene i nomi esatti da bloccare (il file hosts non conosce i sottodomini).
# Nell'elenco i nomi si raggruppano per sito principale: www.facebook.com e m.facebook.com stanno
# sotto facebook.com, e togliendo il sito si tolgono tutti.
$script:Siti = New-Object System.Collections.Generic.List[string]     # nomi, come nel file
$script:SitiVoci = @{}                                                   # testo nell'elenco -> nomi
$PrefissiNoti = 'www', 'm', 'mobile', 'web'
# Sito principale: il nome senza un prefisso noto (www.facebook.com -> facebook.com)
function Get-NomePrincipale([string]$Nome) {
    $parti = $Nome.Split('.')
    if ($parti.Count -gt 2 -and $PrefissiNoti -contains $parti[0]) { return ($parti[1..($parti.Count - 1)] -join '.') }
    return $Nome
}
# Nomi raggruppati per sito principale, in ordine alfabetico (il principale per primo)
function Get-GruppiSiti {
    $g = @{}
    foreach ($d in $script:Siti) {
        $p = Get-NomePrincipale $d
        if (-not $g.ContainsKey($p)) { $g[$p] = New-Object System.Collections.Generic.List[string] }
        $g[$p].Add($d)
    }
    $ord = [ordered]@{}
    foreach ($p in @($g.Keys | Sort-Object)) { $ord[$p] = @($g[$p] | Sort-Object { $_ -ne $p }, { $_ }) }
    return $ord
}
function Update-ElencoSiti {
    $filtro = $U.SitiCerca.Text.Trim().ToLower()
    $U.SitiElenco.Items.Clear()
    $script:SitiVoci = @{}
    $gruppi = Get-GruppiSiti
    foreach ($p in @($gruppi.Keys)) {
        $nomi = $gruppi[$p]
        $altri = @($nomi | Where-Object { $_ -ne $p })
        $testo = if ($nomi -contains $p) {
            if ($altri.Count -gt 0) { "$p   (anche " + (($altri | ForEach-Object { $_.Substring(0, $_.Length - $p.Length) }) -join ', ') + ')' } else { $p }
        } else { $nomi -join ', ' }
        $script:SitiVoci[$testo] = $nomi
        if (-not $filtro -or $testo.Contains($filtro)) { [void]$U.SitiElenco.Items.Add($testo) }
    }
    $U.SitiVuoto.Visibility = if ($script:Siti.Count -eq 0) { 'Visible' } else { 'Collapsed' }
}
function Show-Siti {
    $script:Caricamento = $true
    $script:GuiSiti = Get-FileConfig 'siti-bloccati.txt'
    $script:Siti.Clear()
    foreach ($r in (Read-Righe $GuiSiti)) { if (-not (Test-Commento $r)) { $d = $r.Trim().ToLower(); if (-not $script:Siti.Contains($d)) { $script:Siti.Add($d) } } }
    $U.SitiCerca.Clear()
    Update-ElencoSiti
    $vecchio = $FileSiti; $script:FileSiti = $GuiSiti
    try { $lettura = Leggi-Siti } finally { $script:FileSiti = $vecchio }
    Show-Avvisi $U.SitiAvvisi @($lettura.Errori | ForEach-Object { "siti-bloccati.txt, $_" })
    $script:Caricamento = $false
    Set-Modificato 'Siti' $false
    $U.SitiStatoFile.Text = Format-FileAperto $GuiSiti
}
# Esiste nel DNS? 'si', 'no' (il DNS risponde che il nome non esiste), '?' (nessuna risposta: rete assente)
# Senza file hosts: un nome gia' bloccato da Cancellino risulterebbe 0.0.0.0.
function Test-NomeDns([string]$Nome) {
    try { [void](Resolve-DnsName -Name $Nome -Type A -DnsOnly -NoHostsFile -QuickTimeout -ErrorAction Stop); return 'si' }
    catch {
        if ("$($_.FullyQualifiedErrorId)" -like 'DNS_ERROR_RCODE_NAME_ERROR*') { return 'no' }
        return '?'
    }
}
# Nomi da bloccare per un sito scritto dall'utente: il nome scritto, il principale e le sue varianti
# www. e m. che esistono. Senza rete: tutte. Restituisce @{ Nomi; Esiste ('si', 'no', '?') }
function Get-VariantiSito([string]$Nome) {
    $p = Get-NomePrincipale $Nome
    $trovati = New-Object System.Collections.Generic.List[string]
    $esiti = @{}
    foreach ($c in @($p, "www.$p", "m.$p", $Nome | Select-Object -Unique)) {
        $esiti[$c] = Test-NomeDns $c
        if ($esiti[$c] -eq 'si') { $trovati.Add($c) }
    }
    if ($trovati.Count -gt 0) {
        foreach ($c in @($Nome, $p)) { if (-not $trovati.Contains($c)) { $trovati.Add($c) } }   # sempre il nome scritto e il principale
        return @{ Nomi = $trovati.ToArray(); Esiste = 'si' }
    }
    if (@($esiti.Values | Where-Object { $_ -eq '?' }).Count -gt 0) {
        return @{ Nomi = @(@($Nome, $p, "www.$p", "m.$p") | Select-Object -Unique); Esiste = '?' }
    }
    return @{ Nomi = @(@($Nome, $p) | Select-Object -Unique); Esiste = 'no' }
}
# Aggiunta dalla casella: controllo del nome (regole del motore), poi varianti dal DNS
function Add-SitiScritti {
    $scritti = @(ConvertTo-Domini @($U.SitiNuovo.Text) | Select-Object -Unique)
    if ($scritti.Count -eq 0) { return }
    $controllo = Test-Contenuto 'Siti' $scritti
    $msg = @(); $problemi = @($controllo.Errori | ForEach-Object { "Non aggiunto: $($_ -replace '^riga \d+: ', '')" })
    $Finestra.Cursor = [System.Windows.Input.Cursors]::Wait
    try {
        foreach ($d in $controllo.Domini) {
            $v = Get-VariantiSito $d
            if ($v.Esiste -eq 'no') {
                $Finestra.Cursor = $null
                $r = Show-Messaggio "Il DNS risponde che $d non esiste.`n`nControlla di averlo scritto bene. Aggiungerlo comunque?" 'YesNo' 'Question'
                $Finestra.Cursor = [System.Windows.Input.Cursors]::Wait
                if ($r -ne 'Yes') { $problemi += "Non aggiunto: $d (inesistente)"; continue }
            }
            # le varianti passano anche loro dalle regole del motore (es. domini Microsoft)
            $ok = (Test-Contenuto 'Siti' $v.Nomi).Domini
            $nuovi = @($ok | Where-Object { -not $script:Siti.Contains($_) })
            foreach ($n in $nuovi) { $script:Siti.Add($n) }
            $msg += if ($nuovi.Count -eq 0) { "$d era già nell'elenco." }
                    elseif ($v.Esiste -eq '?') { "Bloccati $($nuovi -join ', ') (rete non raggiungibile: aggiunte tutte le varianti)." }
                    else { "Bloccati $($nuovi -join ', ')." }
        }
    } finally { $Finestra.Cursor = $null }
    Update-ElencoSiti
    if ($msg.Count -gt 0) { Set-Modificato 'Siti'; $U.SitiNuovo.Clear() }
    Show-Avvisi $U.SitiAvvisi ($msg + $problemi) $(if ($problemi.Count -gt 0) { 'Attenzione' } else { 'Ok' })
    if ($msg.Count -gt 0) { $U.SitiStatoFile.Text = 'Modifiche non salvate: premi Salva.' }
}
# Da un testo incollato o da un file: un dominio per riga (o separati da spazi e virgole).
# Si tolgono http(s)://, percorso e porta; dalle righe del file hosts si prende il nome.
function ConvertTo-Domini([string[]]$Righe) {
    foreach ($r in $Righe) {
        $t = $r.Trim()
        if ($t -eq '' -or $t.StartsWith('#')) { continue }
        if ($t -match '^(0\.0\.0\.0|127\.0\.0\.1|::1?)\s+(\S+)') { $t = $matches[2] }
        foreach ($x in ($t -split '[\s,;]+')) {
            $x = $x.Trim().ToLower() -replace '^[a-z][a-z0-9+.-]*://', ''
            $x = ($x -split '[/?#]')[0] -replace ':\d+$', ''
            $x = $x.TrimEnd('.')
            if ($x) { $x }
        }
    }
}
# Aggiunge i domini validi (controllati da Leggi-Siti del motore); restituisce gli scartati
function Add-Domini([string[]]$Candidati) {
    $candidati = @($Candidati | Select-Object -Unique)
    if ($candidati.Count -eq 0) { return @() }
    $esito = Test-Contenuto 'Siti' $candidati
    $aggiunti = 0
    foreach ($d in $esito.Domini) { if (-not $script:Siti.Contains($d)) { $script:Siti.Add($d); $aggiunti++ } }
    if ($aggiunti -gt 0) { Update-ElencoSiti; Set-Modificato 'Siti' }
    return @($esito.Errori)
}
function Save-Siti([bool]$Applica = $true) {
    $righe = New-Object System.Collections.Generic.List[string]
    foreach ($r in (Read-Righe $GuiSiti)) { if (Test-Commento $r) { $righe.Add($r) } }
    while ($righe.Count -gt 0 -and $righe[$righe.Count - 1].Trim() -eq '') { $righe.RemoveAt($righe.Count - 1) }
    $righe.Add('')
    $gruppi = Get-GruppiSiti
    foreach ($p in @($gruppi.Keys)) { foreach ($d in $gruppi[$p]) { $righe.Add($d) } }
    $esito = Test-Contenuto 'Siti' $righe
    if ($esito.Errori.Count -gt 0) { Show-Avvisi $U.SitiAvvisi @($esito.Errori | ForEach-Object { "Non salvato: $_" }); return $false }
    Write-Righe $GuiSiti $righe
    Show-Avvisi $U.SitiAvvisi @()
    Set-Modificato 'Siti' $false
    $U.SitiStatoFile.Text = Format-Salvato $GuiSiti
    Invoke-DopoSalvataggio ($GuiSiti -eq $FileSiti) $Applica 'Siti bloccati' 'Applica-Siti' 'Applicare subito le modifiche al file hosts di Windows?'
    return $true
}
function Remove-SitiSelezionati {
    $sel = @($U.SitiElenco.SelectedItems)
    if ($sel.Count -eq 0) { return }
    foreach ($t in $sel) { foreach ($d in @($script:SitiVoci[[string]$t])) { [void]$script:Siti.Remove($d) } }
    Update-ElencoSiti; Set-Modificato 'Siti'
}

# ----------------------------------------------------------------- DNS (dns.txt)
# Filtri per minori gratuiti (indirizzi dai siti dei servizi, verificati a dicembre 2026)
$PresetDns = @(
    @{ Nome = 'AdGuard DNS Family';          Nota = 'Blocca siti per adulti, pubblicità e siti pericolosi.';   V4 = '94.140.14.15', '94.140.15.16';   V6 = '2a10:50c0::bad1:ff', '2a10:50c0::bad2:ff' }
    @{ Nome = 'Cloudflare for Families';     Nota = 'Blocca siti per adulti e siti pericolosi (1.1.1.3).';      V4 = '1.1.1.3', '1.0.0.3';             V6 = '2606:4700:4700::1113', '2606:4700:4700::1003' }
    @{ Nome = 'CleanBrowsing Family Filter'; Nota = 'Blocca siti per adulti e pericolosi; ricerca sicura attiva.'; V4 = '185.228.168.168', '185.228.169.168'; V6 = '2a0d:2a00:1::', '2a0d:2a00:2::' }
)
$script:SceltePreset = @()
foreach ($p in $PresetDns) {
    $r = New-DaXaml @'
<RadioButton x:Name='Scelta' Style='{DynamicResource Scelta}' GroupName='preset'>
  <StackPanel>
    <TextBlock x:Name='Nome' Style='{DynamicResource TitoloRiquadro}'/>
    <TextBlock x:Name='Nota' Style='{DynamicResource Tenue}'/>
    <TextBlock x:Name='Indirizzi' Style='{DynamicResource Didascalia}' Margin='0,4,0,0'/>
  </StackPanel>
</RadioButton>
'@
    $r.FindName('Nome').Text = $p.Nome
    $r.FindName('Nota').Text = $p.Nota
    $r.FindName('Indirizzi').Text = (($p.V4 + $p.V6) -join '   ')
    $sc = $r.FindName('Scelta'); $sc.Tag = $p
    [System.Windows.Automation.AutomationProperties]::SetName($sc, $p.Nome)
    $sc.Add_Click({ Set-Modificato 'Dns' })
    [void]$U.DnsPreset.Children.Add($r)
    $script:SceltePreset += $sc
}
function Update-ModoDns {
    $U.DnsPreset.Visibility = if ($U.DnsFiltro.IsChecked) { 'Visible' } else { 'Collapsed' }
    $U.DnsCampi.Visibility  = if ($U.DnsPersonali.IsChecked) { 'Visible' } else { 'Collapsed' }
    if ($U.DnsFiltro.IsChecked -and -not ($script:SceltePreset | Where-Object { $_.IsChecked })) { $script:SceltePreset[0].IsChecked = $true }
}
function Show-Dns {
    $script:Caricamento = $true
    $script:GuiDns = Get-FileConfig 'dns.txt'
    $v = @{}
    foreach ($r in (Read-Righe $GuiDns)) { if ($r.Trim() -match '^(DNS1|DNS2|DNS1_IPv6|DNS2_IPv6)\s*=\s*(.*)$') { $v[$matches[1].ToUpper()] = $matches[2].Trim() } }
    foreach ($sc in $script:SceltePreset) { $sc.IsChecked = $false }
    $U.DnsCampo1.Text = $v['DNS1']; $U.DnsCampo2.Text = $v['DNS2']; $U.DnsCampo3.Text = $v['DNS1_IPV6']; $U.DnsCampo4.Text = $v['DNS2_IPV6']
    $preset = $script:SceltePreset | Where-Object { $_.Tag.V4[0] -eq $v['DNS1'] -and $_.Tag.V4[1] -eq $v['DNS2'] } | Select-Object -First 1
    if (-not $v['DNS1'])  { $U.DnsWindows.IsChecked = $true }
    elseif ($preset)      { $U.DnsFiltro.IsChecked = $true; $preset.IsChecked = $true }
    else                  { $U.DnsPersonali.IsChecked = $true }
    Update-ModoDns
    $vecchio = $FileDns; $script:FileDns = $GuiDns
    try { $lettura = Leggi-Dns } finally { $script:FileDns = $vecchio }
    Show-Avvisi $U.DnsAvvisi @($lettura.Errori | ForEach-Object { "dns.txt, $_" })
    $script:Caricamento = $false
    Set-Modificato 'Dns' $false
    $U.DnsStatoFile.Text = Format-FileAperto $GuiDns
}
function Save-Dns([bool]$Applica = $true) {
    $val = @{ DNS1 = ''; DNS2 = ''; DNS1_IPV6 = ''; DNS2_IPV6 = '' }
    if ($U.DnsFiltro.IsChecked) {
        $p = ($script:SceltePreset | Where-Object { $_.IsChecked } | Select-Object -First 1).Tag
        $val.DNS1 = $p.V4[0]; $val.DNS2 = $p.V4[1]; $val.DNS1_IPV6 = $p.V6[0]; $val.DNS2_IPV6 = $p.V6[1]
    } elseif ($U.DnsPersonali.IsChecked) {
        $val.DNS1 = $U.DnsCampo1.Text.Trim(); $val.DNS2 = $U.DnsCampo2.Text.Trim()
        $val.DNS1_IPV6 = $U.DnsCampo3.Text.Trim(); $val.DNS2_IPV6 = $U.DnsCampo4.Text.Trim()
        if (-not $val.DNS1) { Show-Avvisi $U.DnsAvvisi @('Non salvato: scrivi almeno il DNS primario, oppure scegli DNS di Windows.'); return $false }
    }
    $nomi = [ordered]@{ DNS1 = 'DNS1'; DNS2 = 'DNS2'; DNS1_IPV6 = 'DNS1_IPv6'; DNS2_IPV6 = 'DNS2_IPv6' }
    $righe = New-Object System.Collections.Generic.List[string]; $scritte = @{}
    foreach ($r in (Read-Righe $GuiDns)) {
        if ($r.Trim() -match '^(DNS1|DNS2|DNS1_IPv6|DNS2_IPv6)\s*=') { $k = $matches[1].ToUpper(); $righe.Add("$($nomi[$k]) = $($val[$k])"); $scritte[$k] = $true }
        else { $righe.Add($r) }
    }
    foreach ($k in $nomi.Keys) { if (-not $scritte[$k]) { $righe.Add("$($nomi[$k]) = $($val[$k])") } }
    $esito = Test-Contenuto 'Dns' $righe
    if ($esito.Errori.Count -gt 0) { Show-Avvisi $U.DnsAvvisi @($esito.Errori | ForEach-Object { "Non salvato: $_" }); return $false }
    Write-Righe $GuiDns $righe
    Show-Avvisi $U.DnsAvvisi @()
    Set-Modificato 'Dns' $false
    $U.DnsStatoFile.Text = Format-Salvato $GuiDns
    Invoke-DopoSalvataggio ($GuiDns -eq $FileDns) $Applica 'DNS' 'Applica-Dns' 'Applicare subito i nuovi DNS alle schede di rete?'
    return $true
}

# ============================== REGISTRO E MANUTENZIONE ==============================
$CarattereRegistro = $U.RegistroTesto.FontFamily
function Show-Registro {
    $righe = if (Test-Path -LiteralPath $Registro) { @(Get-Content -LiteralPath $Registro -Encoding UTF8 -Tail 300) } else { @() }
    if ($righe.Count -gt 0) {
        $U.RegistroTesto.FontFamily = $CarattereRegistro
        $U.RegistroTesto.SetResourceReference([Windows.Controls.Control]::ForegroundProperty, 'Testo')
        $U.RegistroTesto.Text = $righe -join "`r`n"
        $U.RegistroTesto.ScrollToEnd()
    } else {
        $U.RegistroTesto.FontFamily = $Finestra.FontFamily
        $U.RegistroTesto.SetResourceReference([Windows.Controls.Control]::ForegroundProperty, 'TestoTenue')
        $U.RegistroTesto.Text = 'Il registro è vuoto, oppure Cancellino non è installato su questo PC.'
    }
}

# ============================== NAVIGAZIONE ==============================
# Modifiche non salvate prima di cambiare pagina o di chiudere: Si salva, No scarta, Annulla resta
function Confirm-Modifiche([string]$Pagina) {
    if (-not $script:Modificato[$Pagina]) { return $true }
    $nomi = @{ Pulizia = 'Pulizia'; Icone = 'Icone del desktop'; Siti = 'Siti bloccati'; Dns = 'DNS' }
    $r = Show-Messaggio "Ci sono modifiche non salvate in $($nomi[$Pagina]).`n`nSalvarle adesso?" 'YesNoCancel' 'Question'
    switch ([string]$r) {
        'Yes' { return [bool](& "Save-$Pagina" $false) }
        'No'  { & "Show-$Pagina"; return $true }
        default { return $false }
    }
}
function Show-Pagina([string]$Nome) {
    foreach ($p in $Pagine) { $U["Pagina$p"].Visibility = if ($p -eq $Nome) { 'Visible' } else { 'Collapsed' } }
    $U["Pagina$Nome"].ScrollToTop()
    $script:Pagina = $Nome
    switch ($Nome) {
        'Stato'        { if (-not $script:SaltaLettura -and -not $script:Occupato) { Update-Stato } }
        'Manutenzione' { Show-Registro }
        'Icone'        { if ($script:Programmi.Count -eq 0 -and $U.IconeContenuto.IsEnabled) { Read-Programmi } }
    }
}
function Select-Pagina([string]$Nome) {
    if ($script:Occupato) { return }        # durante un'operazione si resta sulla pagina Stato
    if ($U["Voce$Nome"].IsChecked) { Show-Pagina $Nome } else { $U["Voce$Nome"].IsChecked = $true }
}
foreach ($p in $Pagine) {
    $U["Voce$p"].Add_Checked({
        if ($script:Ritorno) { return }
        $da = $script:Pagina
        if ($Modificabili -contains $da -and $da -ne $this.Tag -and -not (Confirm-Modifiche $da)) {
            $script:Ritorno = $true; $U["Voce$da"].IsChecked = $true; $script:Ritorno = $false
            return
        }
        Show-Pagina $this.Tag
    })
}

# ============================== EVENTI ==============================
$U.StatoAzione.Add_Click({ Invoke-AzionePrincipale })

$U.PuliziaDatiBrowser.Add_Click({ Set-Modificato 'Pulizia' })
$U.PuliziaRadiceC.Add_Click({ Set-Modificato 'Pulizia' })
$U.PuliziaAggiungi.Add_Click({ Add-Cartella })
$U.PuliziaNuova.Add_KeyDown({ if ($_.Key -eq 'Return') { Add-Cartella; $_.Handled = $true } })
$U.PuliziaTogli.Add_Click({
    $sel = @($U.PuliziaCartelle.SelectedItems)
    foreach ($x in $sel) { $U.PuliziaCartelle.Items.Remove($x) }
    if ($sel.Count -gt 0) { Set-Modificato 'Pulizia' }
})
$U.PuliziaCartelle.Add_KeyDown({ if ($_.Key -eq 'Delete') { foreach ($x in @($this.SelectedItems)) { $this.Items.Remove($x) }; Set-Modificato 'Pulizia' } })
$U.PuliziaPredefinite.Add_Click({
    $U.PuliziaCartelle.Items.Clear(); foreach ($c in $CartellePredefinite) { [void]$U.PuliziaCartelle.Items.Add($c) }
    Set-Modificato 'Pulizia'
})
$U.PuliziaSalva.Add_Click({ [void](Save-Pulizia) })

$U.IconeCerca.Add_TextChanged({ Update-ElencoProgrammi })
$U.IconeProgrammiElenco.Add_MouseDoubleClick({ Add-IconeProgrammi })
$U.IconeProgrammiAggiungi.Add_Click({ Add-IconeProgrammi })
$U.CollNuovo.Add_Click({ Open-Collegamento $null })
foreach ($n in 'CollNome', 'CollIndirizzo', 'CollOpzioni', 'CollPercorso') { $U[$n].Add_TextChanged({ if ($U.CollPannello.Visibility -eq 'Visible') { Update-Collegamento } }) }
foreach ($n in 'CollNormale', 'CollAnonima', 'CollFinestra', 'CollSchermo') { $U[$n].Add_Click({ Update-Collegamento }) }
$U.CollSfoglia.Add_Click({
    $d = New-Object Microsoft.Win32.OpenFileDialog
    $d.Filter = 'Programmi (*.exe)|*.exe'
    $d.Title = 'Scegli il programma'
    $d.InitialDirectory = $env:ProgramFiles
    if ($d.ShowDialog($Finestra)) { $U.CollPercorso.Text = $d.FileName }
})
foreach ($n in 'CollIconaProgramma', 'CollIconaSito', 'CollIconaFile') { $U[$n].Add_Click({ Select-IconaCollegamento $this.Tag }) }
$U.CollSalva.Add_Click({ Save-Collegamento })
$U.CollAnnulla.Add_Click({ $U.CollPannello.Visibility = 'Collapsed'; $script:CollModifica = $null })
# la tabella si allarga a tutta la pagina; la rotellina del mouse sopra la tabella scorre la pagina
$U.IconeScorri.Add_SizeChanged({ $U.IconeTabella.MinWidth = $U.IconeScorri.ViewportWidth })
$U.IconeScorri.Add_PreviewMouseWheel({
    $_.Handled = $true
    $e = New-Object System.Windows.Input.MouseWheelEventArgs $_.MouseDevice, $_.Timestamp, $_.Delta
    $e.RoutedEvent = [System.Windows.UIElement]::MouseWheelEvent
    $U.PaginaIcone.RaiseEvent($e)
})
$U.IconeGruppoAggiungi.Add_Click({ Add-GruppoIcone })
$U.IconeGruppo.Add_KeyDown({ if ($_.Key -eq 'Return') { Add-GruppoIcone; $_.Handled = $true } })
$U.IconePosizione.Add_Click({ Set-Modificato 'Icone' })
$U.IconeSalva.Add_Click({ [void](Save-Icone) })
$U.IconeScarta.Add_Click({ Show-Icone })
$U.PuliziaScarta.Add_Click({ Show-Pulizia })

$U.SitiAggiungi.Add_Click({ Add-SitiScritti })
$U.SitiNuovo.Add_KeyDown({ if ($_.Key -eq 'Return') { Add-SitiScritti; $_.Handled = $true } })
$U.SitiCerca.Add_TextChanged({ Update-ElencoSiti })
$U.SitiTogli.Add_Click({ Remove-SitiSelezionati })
$U.SitiElenco.Add_KeyDown({ if ($_.Key -eq 'Delete') { Remove-SitiSelezionati } })
$U.SitiTogliTutti.Add_Click({
    if ($script:Siti.Count -eq 0) { return }
    if ((Show-Messaggio 'Togliere tutti i siti dall''elenco?' 'YesNo' 'Question') -ne 'Yes') { return }
    $script:Siti.Clear(); Update-ElencoSiti; Set-Modificato 'Siti'
})
$U.SitiImporta.Add_Click({
    $d = New-Object Microsoft.Win32.OpenFileDialog
    $d.Filter = 'File di testo (*.txt)|*.txt|Tutti i file (*.*)|*.*'
    $d.Title = 'Importa siti da bloccare'
    if (-not $d.ShowDialog($Finestra)) { return }
    $prima = $script:Siti.Count
    $scartati = Add-Domini @(ConvertTo-Domini @(Get-Content -LiteralPath $d.FileName -Encoding UTF8))
    $n = $script:Siti.Count - $prima
    $testo = if ($n -eq 1) { '1 sito aggiunto' } else { "$n siti aggiunti" }
    if ($scartati.Count -gt 0) { $testo += ", $($scartati.Count) righe scartate (es. $($scartati[0] -replace '^riga \d+: ', ''))" }
    Show-Avvisi $U.SitiAvvisi @("Importazione: $testo. Ricorda di salvare.") $(if ($scartati.Count -gt 0) { 'Attenzione' } else { 'Ok' })
})
$U.SitiSalva.Add_Click({ [void](Save-Siti) })
$U.SitiScarta.Add_Click({ Show-Siti })

foreach ($n in 'DnsWindows', 'DnsFiltro', 'DnsPersonali') { $U[$n].Add_Click({ Update-ModoDns; Set-Modificato 'Dns' }) }
foreach ($n in 'DnsCampo1', 'DnsCampo2', 'DnsCampo3', 'DnsCampo4') { $U[$n].Add_TextChanged({ Set-Modificato 'Dns' }) }
$U.DnsSalva.Add_Click({ [void](Save-Dns) })
$U.DnsScarta.Add_Click({ Show-Dns })

$U.RegistroAggiorna.Add_Click({ Show-Registro })
$U.RegistroApri.Add_Click({ if (Test-Path -LiteralPath $Registro) { Start-Process notepad.exe $Registro } else { Show-Messaggio 'Il registro è ancora vuoto.' | Out-Null } })
$U.DiagnosticaAvvia.Add_Click({
    # la diagnostica legge e basta: si apre nella sua finestra e alla fine mostra il rapporto
    Start-Process powershell.exe -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$(Join-Path $Sorgente 'Cancellino.ps1')`" -Diagnostica"
})
$U.DisinstallaAvvia.Add_Click({ Invoke-Disinstalla })

$Finestra.Add_KeyDown({
    if ($_.Key -eq 'D' -and [System.Windows.Input.Keyboard]::Modifiers -eq ([System.Windows.Input.ModifierKeys]::Control -bor [System.Windows.Input.ModifierKeys]::Shift)) {
        if ($script:Lavoro) { return }         # aspetta la fine della lettura o dell'operazione
        if ($script:Pagina -ne 'Stato') { $script:SaltaLettura = $true; $U.VoceStato.IsChecked = $true; $script:SaltaLettura = $false }
        Show-StatoDemo; $_.Handled = $true
    }
    elseif ($_.Key -eq 'F5' -and -not $script:Occupato) {
        if ($script:Pagina -eq 'Stato') { Update-Stato } else { Select-Pagina 'Stato' }
        $_.Handled = $true
    }
})

# Il tema si ricontrolla ogni 2 secondi: se cambi chiaro/scuro in Windows, la finestra segue
$OrologioTema = New-Object System.Windows.Threading.DispatcherTimer
$OrologioTema.Interval = [TimeSpan]::FromSeconds(2)
$OrologioTema.Add_Tick({ Set-Tema })
$Finestra.Add_SourceInitialized({ $script:FirmaTema = $null; Set-Tema })
$U.Contenuto.Add_SizeChanged({ Update-Larghezza })
$Finestra.Add_Closing({
    $L = $script:Lavoro
    if ($script:Occupato -or ($L -and $L.Modifica)) {
        # un'operazione interrotta a meta' lascerebbe il PC in uno stato intermedio
        $_.Cancel = $true
        Show-Messaggio "Operazione in corso: attendi la fine prima di chiudere." | Out-Null
        return
    }
    if ($script:Riapri -or $script:Rimuovi) { return }
    if (-not (Confirm-TutteModifiche)) { $_.Cancel = $true }
})
$Finestra.Add_Closed({
    $OrologioTema.Stop(); $OrologioLavoro.Stop()
    if ($script:Lavoro) { try { $script:Lavoro.PS.Stop() } catch { } }   # puo' essere solo una lettura dello stato
})
# Un errore imprevisto in un evento non deve chiudere la finestra: si registra e si mostra
$Finestra.Dispatcher.Add_UnhandledException({
    $_.Handled = $true
    $m = $_.Exception.Message
    try { Scrivi-Registro "ERRORE finestra: $m" } catch { }
    Show-Messaggio "Errore imprevisto:`n`n$m" 'OK' 'Error' | Out-Null
})

# ============================== AVVIO ==============================
# Gli errori fin qui (XAML, risorse) arrivano a Cancellino.ps1, che li spiega e si chiude.
$Finestra.Title = 'Cancellino'
$ico = Join-Path $Sorgente 'Cancellino.ico'
if (Test-Path -LiteralPath $ico) {
    try { $Finestra.Icon = [System.Windows.Media.Imaging.BitmapFrame]::Create((New-Object Uri $ico)) } catch { }
}
$U.TestoVersione.Text = "versione $VersioneCancellino"
$U.GuidaVersione.Text = "Cancellino $VersioneCancellino. Software libero (copyleft), licenza GNU GPL v3 o successiva, senza alcuna garanzia. Ideato, progettato e provato da Mario Greco, assistente tecnico; codice scritto con Claude (Anthropic). Provato su Windows 11 Pro Education 26H2. Dettagli in README.md e LEGGIMI.txt."
Set-Tema
Show-Editori
$Finestra.Add_ContentRendered({ $script:FinestraMostrata = $true })
$U.VoceStato.IsChecked = $true
$OrologioTema.Start()
try { [void]$Finestra.ShowDialog() }
finally { Fine-Pannello }
