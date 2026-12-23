# Cancellino

**Un tasto per tenere puliti e protetti gli account standard di Windows sui PC condivisi degli studenti.**

Versione **0.8 beta** · Licenza **GNU GPL v3 o successiva** (copyleft) · Windows PowerShell 5.1, nessun programma di terze parti

---

> [!WARNING]
> **Cancellino elimina file in modo definitivo e lo usi a tuo rischio.** È fornito "così com'è", senza alcuna garanzia.
> A ogni spegnimento svuota Desktop, Download e dati dei browser di **tutti gli account non amministratori** del PC, compresi eventuali account standard dei docenti. I file eliminati non passano dal Cestino.
> Prima di premere **Attiva** salva altrove i file importanti, fai un'immagine del disco e prova su un solo PC.
> Nei limiti consentiti dalla legge, l'autore non risponde di danni, perdita di dati o interruzioni del servizio. Valgono i punti 15, 16 e 17 della [licenza](LICENSE).
>
> Progetto personale, non ufficiale: non è un prodotto del Ministero né di un istituto scolastico.

## A chi è rivolto

![Finestra di Cancellino, pagina Stato del PC](immagini/Screenshot-Cancellino-0.8-beta.png)

Agli **assistenti tecnici (AT) delle scuole del Ministero dell'Istruzione e del Merito**, in particolare degli **Istituti Comprensivi** e degli **Istituti Superiori**: PC di laboratorio, carrelli di notebook e aule usati a turno da più classi con gli stessi account.

## Stato del progetto

Versione **beta**. Finora Cancellino è stato usato in **un solo Istituto Comprensivo**, come progetto nato da esigenze reali. Prima di usarlo su molti PC, provalo su un PC di cui hai un'immagine di ripristino del disco (per esempio con Rescuezilla).

## Compatibilità

| | |
|---|---|
| Provato su | **Windows 11 Pro Education 26H2**, account locali |
| Probabilmente compatibile, non provato | Windows 11 Pro, Education, Enterprise |
| Non supportato | Windows Home; PC in un dominio Active Directory o uniti a Microsoft Entra ID (Cancellino non si installa e non pulisce) |
| Requisiti | Windows PowerShell 5.1 (già presente in Windows), permessi di amministratore |

## Come è stato sviluppato

Cancellino è stato **ideato, progettato e provato da Mario Greco**, assistente tecnico, a partire dalle necessità reali di una scuola.
**Il codice è stato scritto con [Claude](https://www.anthropic.com/claude) (Anthropic)**, un'intelligenza artificiale: l'autore ha definito requisiti e scelte, guidato lo sviluppo e svolto le prove sui PC, ma non ha scritto il codice a mano.

Lo dichiariamo prima che tu decida di usarlo. Il codice è aperto e leggibile, e `Test-Cancellino.bat` esegue prove automatiche senza toccare Windows.

## Cosa fa

Con **ATTIVA**, per tutti gli utenti standard:

- **blocca** Impostazioni, Pannello di controllo, sfondo e temi, prompt dei comandi, PowerShell, editor del registro, Gestione attività e altro;
- **a ogni spegnimento cancella** Desktop, Download, file temporanei, Cestino, cache e dati personali dei browser, programmi in avvio automatico e ciò che lo studente ha creato nella radice di `C:`;
- **icone del desktop** per account o gruppo, collegamenti personalizzati (per esempio Chrome in anonimo su un sito, o un sito in una finestra senza barre), con l'icona del programma, del sito o un'immagine a scelta; la posizione delle icone viene ripristinata a ogni spegnimento;
- **siti bloccati** tramite il file `hosts` (con le varianti `www.` e `m.` trovate interrogando il DNS) e **filtro DNS** per minori (AdGuard, Cloudflare for Families, CleanBrowsing o server a scelta).

I profili degli amministratori non vengono mai puliti né bloccati. **DISATTIVA** mette il PC in manutenzione e rimette tutto com'era; la **disinstallazione** toglie ogni traccia, rimettendo anche le impostazioni originali.

Il percorso di lavoro è sempre lo stesso:

```
DISATTIVA (Manutenzione)  >  modifichi quello che serve  >  ATTIVA
```

## Installazione

1. Scarica lo zip dalla pagina [Releases](https://github.com/at-mariogreco/cancellino/releases), alla voce **Assets**. Prima di estrarlo: tasto destro > Proprietà > **Annulla blocco** > OK.
2. Estrai la cartella e fai doppio clic su **`Cancellino.bat`** (chiede i permessi di amministratore).
3. Premi **Installa**: Cancellino si copia in `C:\Cancellino`, crea il collegamento sul desktop e lascia il PC in Manutenzione.
4. Configura dalla finestra, poi premi **Attiva**.

Prima di installare puoi lanciare **`Test-Cancellino.bat`**: controlla gli script e prova cancellazione sicura, icone e collegamenti su file finti, senza installare nulla.

La guida completa (uso, limiti, disinstallazione, diagnostica) è in [`LEGGIMI.txt`](LEGGIMI.txt).

## Sicurezza e limiti

- La pulizia gira come SYSTEM e **non attraversa mai collegamenti** (junction, link simbolici, hard link): un collegamento messo da uno studente viene tolto, la destinazione non viene toccata.
- `C:\Cancellino` è riservata agli amministratori; i permessi vengono verificati prima di ogni operazione.
- Se `impostazioni.txt` contiene un errore, la pulizia usa l'ultima versione valida, altrimenti non cancella nulla (mai valori predefiniti).
- Cancellino **agevola la riservatezza ma non la garantisce**: la pulizia avviene allo spegnimento, e le restrizioni rendono difficili le manomissioni comuni ma non sono un muro assoluto.

## Segnalare un problema

Apri una **Issue** descrivendo cosa hai fatto e cosa è successo. Se puoi, allega il rapporto creato da **`Cancellino-Debug.bat`** (o dalla pagina *Registro e manutenzione*): i nomi degli account vengono sostituiti, ma restano il nome del PC e gli indirizzi di rete, quindi **rileggilo prima di pubblicarlo**.

## Struttura

| Percorso | Contenuto |
|---|---|
| `Cancellino.bat`, `Cancellino.ps1` | avvio e motore (generato) |
| `gui\Finestra.ps1`, `gui\Finestra.xaml` | finestra principale (WPF) |
| `Pulizia-Utenti.ps1` | pulizia allo spegnimento e all'avvio (generato) |
| `Test-Cancellino.bat`, `Test-Cancellino.ps1` | prove automatiche |
| `Cancellino-Debug.bat` | rapporto di diagnostica |
| `impostazioni.txt`, `siti-bloccati.txt`, `dns.txt` | configurazione di partenza |
| `sviluppo\parti\` | sorgenti da cui `sviluppo\Componi.ps1` genera i due script |
| `CHANGELOG.md` | modifiche di ogni versione |

## Licenza

Software libero (**copyleft**): [GNU General Public License v3](LICENSE) o successiva. Puoi usarlo, studiarlo, modificarlo e ridistribuirlo, anche modificato, alle stesse condizioni. **Nessuna garanzia.**
