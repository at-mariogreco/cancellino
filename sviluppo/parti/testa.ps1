<#
    Cancellino - un tasto per tenere puliti e protetti gli account standard di Windows
    Copyleft 2026 Mario Greco. Codice scritto con Claude (Anthropic) su progetto, guida e prove
    dell'autore: vedi README.md.

    Questo programma e' software libero: puoi ridistribuirlo e/o modificarlo secondo i termini
    della GNU General Public License pubblicata dalla Free Software Foundation, versione 3
    della licenza o (a tua scelta) qualsiasi versione successiva.
    Questo programma e' distribuito nella speranza che sia utile, ma SENZA ALCUNA GARANZIA;
    senza neppure la garanzia implicita di COMMERCIABILITA' o IDONEITA' PER UN FINE PARTICOLARE.
    Vedi il file LICENSE o <https://www.gnu.org/licenses/>.

    FILE GENERATO da sviluppo\Componi.ps1: per modificarlo cambia i file in sviluppo\parti
    e rilancia Componi.ps1 (comune.ps1 contiene le funzioni condivise con l'altro script).

    Provato su Windows 11 Pro Education 26H2 (account locali), Windows PowerShell 5.1.
    Usa solo componenti di Windows: nessuna libreria o programma di terze parti.
#>
# -Diagnostica: crea un rapporto TXT invece di aprire la finestra (Cancellino-Debug.bat)
param([switch]$Diagnostica)

$ErrorActionPreference = 'Stop'
$VersioneCancellino = '0.8 beta'

# --- Avvio come amministratore ---
$identita = [Security.Principal.WindowsIdentity]::GetCurrent()
if (-not (New-Object Security.Principal.WindowsPrincipal $identita).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    if ($Diagnostica) {
        Start-Process powershell.exe -Verb RunAs -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`" -Diagnostica"
    } else {
        Start-Process powershell.exe -Verb RunAs -WindowStyle Hidden -ArgumentList "-NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File `"$PSCommandPath`""
    }
    exit
}

$Sorgente = $PSScriptRoot
if (-not $Diagnostica) {
# --- Una sola finestra aperta alla volta ---
# attende fino a 5 secondi: dopo INSTALLA il pannello vecchio si sta ancora chiudendo
$mutex = New-Object System.Threading.Mutex($false, 'Global\Cancellino-Pannello')
$preso = $false
try { $preso = $mutex.WaitOne(5000) } catch [System.Threading.AbandonedMutexException] { $preso = $true }
if (-not $preso) { exit }

# --- Nasconde la finestra della console (se presente) ---
try {
    Add-Type -Name Console -Namespace Cancellino -MemberDefinition @'
[DllImport("kernel32.dll")] public static extern IntPtr GetConsoleWindow();
[DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);
'@
    $h = [Cancellino.Console]::GetConsoleWindow()
    if ($h -ne [IntPtr]::Zero) { [void][Cancellino.Console]::ShowWindow($h, 0) }
} catch { }
}
