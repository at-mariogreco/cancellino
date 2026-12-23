# Registro delle modifiche

Le modifiche rilevanti di Cancellino, dalla più recente.
Formato ispirato a [Keep a Changelog](https://keepachangelog.com/it-IT/1.1.0/); numeri di versione secondo [Semantic Versioning](https://semver.org/lang/it/).

## [Non rilasciato]

## [0.8.0-beta] - 2026-12-23

Prima versione pubblica. Le versioni interne di sviluppo (numerate da 1.0 a 1.7.2) non sono state pubblicate e confluiscono qui; i PC che le hanno installate si aggiornano con **Aggiorna**.
Provata su Windows 11 Pro Education 26H2, in un Istituto Comprensivo.

### Funzioni
- **Protezione** con un tasto (ATTIVA / DISATTIVA): blocchi per gli utenti standard tramite i Criteri di gruppo locali, impostazioni di sistema, pulizia dei profili a ogni spegnimento con pulizia di riserva all'avvio.
- **Pulizia** configurabile: cartelle da svuotare, dati personali dei browser (Chromium e Firefox), elementi creati nella radice di `C:`, chiavi Run e RunOnce.
- **Icone del desktop**: raccolta di icone assegnate per account, gruppo locale, "Tutti" o "Nuovi account" (profilo modello Default); Desktop pubblico sempre vuoto, con il contenuto conservato e rimesso alla disinstallazione; posizione delle icone memorizzata con ATTIVA e ripristinata a ogni spegnimento.
- **Collegamenti personalizzati**: browser (Chrome, Edge, Firefox, Brave) o altro programma, modalità Normale / Anonima / Finestra senza barre / Schermo intero, opzioni aggiuntive, anteprima del comando; icona del programma, del sito (scaricata dal sito stesso) o da un file, ridisegnata in un `.ico` a 4 misure; ricette ricreate da ATTIVA.
- **Siti bloccati** nel file `hosts`, con righe IPv4 e IPv6 e le varianti `www.` e `m.` trovate interrogando il DNS.
- **DNS**: DNS di Windows, filtro per minori (AdGuard Family, Cloudflare for Families, CleanBrowsing Family) o indirizzi a scelta; DISATTIVA rimette quelli originali di ogni scheda.
- **Finestra** WPF in stile Windows 11 (tema chiaro e scuro, contrasto elevato, accessibilità da tastiera), con pagine Stato, Pulizia, Icone del desktop, Siti bloccati, DNS, Registro e manutenzione, Guida.
- **Installazione, aggiornamento e disinstallazione** completa, che rimette i valori originali (o quelli predefiniti di Windows).
- **Diagnostica**: rapporto TXT con i nomi degli account sostituiti.
- **Prove automatiche** (`Test-Cancellino.bat`): sintassi, funzioni comuni identiche nei due script, variabili coperte da nomi uguali a meno delle maiuscole, cancellazione sicura, icone, posizione delle icone, collegamenti, conversione delle immagini.

### Sicurezza
- La pulizia (account SYSTEM) non attraversa mai collegamenti e non sovrascrive mai un file sul Desktop di uno studente: prima elimina l'elemento (se è un collegamento, solo il collegamento), poi copia.
- `C:\Cancellino` riservata agli amministratori, con verifica di proprietario e permessi; le icone dei collegamenti stanno in `pubblico\icone`, leggibile ma non modificabile dagli studenti.
- PC in dominio, uniti a Entra ID o non verificabili: nessuna installazione e nessuna pulizia.

### Rimosso
- Il pannello classico (WinForms) delle versioni di sviluppo: la finestra principale lo sostituisce in tutto.

### Limiti noti
- Con i dati personali dei browser cancellati a ogni spegnimento, anche l'accesso agli account (per esempio Google) nel browser si perde.
- Il file `hosts` blocca solo i nomi esatti: gli altri sottodomini vanno aggiunti a parte.
- La posizione delle icone usa un formato di Windows non documentato; un cambio di risoluzione può ridisporle.

[Non rilasciato]: https://github.com/at-mariogreco/cancellino/compare/v0.8.0-beta...HEAD
[0.8.0-beta]: https://github.com/at-mariogreco/cancellino/releases/tag/v0.8.0-beta
