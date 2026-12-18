# Macro Server Check for CWP

Public preparation candidate: **2.0.3-public.2**. Not approved for deployment.
Derived from the archived, validated CWP Server Check 2.0.3. This candidate has
different bytes and behavior; production validation does not validate it.

Angelo Perna — Macro Network. AI-assisted development: Sara (OpenAI ChatGPT).
Copyright (c) 2026 Macro Network. MIT License; see LICENSE.

## English

Generates a plain-text UTF-8 operational report for a CWP Linux server. It checks
systemd units, CSF/iptables, Fail2ban, kernel/packages, PHP-FPM mappings, MariaDB,
Postfix queue, memory, swap, local disks/inodes, processes, listening ports and
the last 12 hours of error-priority journal records. It compares with the last
valid baseline. External backups are **not verified** by this script.

There are no automatic repairs, service restarts or firewall changes. Normal
send mode does write its own lock/baseline files and submits a report by mail.
It also runs installed diagnostic helpers: their implementations are outside
this project and must be reviewed in the target environment.

### Modes

- No argument or `--preview`: collect and print a report; no mail or baseline
  update. Diagnostic queries still run; opt-in network probes still contact
  configured endpoints. Preview does not acquire the send-mode lock.
- `--selftest`: only three threshold checks and one record-storage check; no
  host probes, root requirement, mail or state updates. Not an integration test.
- `--send`: explicit root operation; local mail acceptance is required before
  writing a new baseline, and any NOT VERIFIED check preserves the old one.
  Mail failure also preserves it. Acceptance does not prove recipient delivery.

Example for a **separate, authorized Linux lab**, not a production command:

```sh
bash -n macro-server-check.sh
bash macro-server-check.sh --selftest
```

Then configure the variables below for that lab and review preview output before
considering send mode. Do not copy production credentials or configuration.
No installer, cron entry or service is provided. Scheduling and a tested removal
and rollback procedure remain deployment responsibilities.

### Configuration (environment variables, no sourced configuration file)

| Variable | Meaning / default |
| --- | --- |
| MSC_EXPECT_HOST | Required matching `hostname -f` for preview/send; no default |
| MSC_RECIPIENT | Required for send; one simple ASCII email address, no display name or list |
| MSC_STATE_DIR | Private state directory; default `/var/lib/macro-server-check` |
| MSC_REPORT_TZ | Report time zone; UTC by default; requires system tzdata |
| MSC_MAIL_LOCALE | UTF-8 locale for mail; en_US.UTF-8 by default, must exist on target |
| MSC_SERVICES | Space-separated unit names; default core CWP/mail/DNS/CSF units; set for target |
| MSC_PACKAGES | Space-separated RPM package names; default MariaDB/APR/glib2 names; set for target |
| MSC_PHP_VERSIONS | Space-separated PHP-FPM suffixes matching target units; required to verify mappings |
| MSC_EXPECTED_PCRE2 | Optional expected mapping path; no site-specific path preset |
| MSC_FTP_EXPECTATION | `disabled` or `active`; unset means NOT VERIFIED |
| MSC_F2B_CHAINS | Space-separated expected IPv4 chains; unset means NOT VERIFIED |
| MSC_NETWORK_CHECKS | `1` enables outbound probes; default `0` |
| MSC_PUBLIC_IP_URL | IP lookup endpoint chosen by administrator; no default |
| MSC_NETWORK_TARGET | Probe destination IP chosen by administrator; no default |

Only trusted administrators may set these values. The state directory and all
its ancestors must be trusted, on a local filesystem, with no symlink or
untrusted write access. Send mode requires directory owner root and mode 0700;
baseline must be a regular root-owned file. File/directory checks are defensive
but do not constitute a complete race-proof filesystem security model. Do not
reuse the production baseline or execute from an untrusted working tree.

### Dependencies and compatibility

Target profile for the **production reference**: CWP on AlmaLinux 8.10, systemd,
RPM and Bash associative arrays (Bash 4+). This public candidate has **not** been
executed on Linux and is not certified for any CWP/Linux version.

Commands used: bash, hostname, stat, mkdir, flock, systemctl, csf, iptables,
ip6tables, fail2ban-client, hostnamectl, uptime, uname, rpm, cat, timeout, grep,
awk, sed, sort, head, tail, paste, mysqladmin, postqueue, free, df, ps, ss,
python3, date, printf, mktemp, mv, rm and mail. Optional outbound probes use curl,
ip and ping. Some tools can be absent, yielding NOT VERIFIED or incomplete
output. Not every failed auxiliary command is exhaustively detected.

Requires procfs and, where available, `/scripts/cwpsecure_kernel status`;
PHP-FPM unit naming and package names vary. Configure lists explicitly. Mail
must support `-s`, the configured UTF-8 locale and the local delivery setup. These
interfaces have not been retested for the public candidate. Python journal
parsing has been compiled and exercised locally with synthetic input only.

### Limits and security considerations

- CSF expectations remain DROP policies for INPUT/FORWARD/OUTPUT and a linked
  LOCALINPUT chain. Different legitimate policies can cause alerts. No policy is changed.
- Fail2ban chains may be created lazily; absence can be an expected state.
  IPv6 Fail2ban protection is explicitly not independently validated.
- The journal count is a count of records, not unique attacks; only ten recent
  records are described and most message content is withheld. Journal retention
  may not cover 12 hours; this version does not prove completeness of the window.
- Baseline port comparison includes TCP and selected UDP service ports only.
- Swap thresholds are simple occupancy thresholds, unlike Macro Memory Monitor.
- Backup status is not queried or certified. First reports have no baseline.
- The mail command has no timeout, matching the original delivery path; several
  other commands also have no timeout. There is no global runtime bound. A hung
  mail process can retain the send lock and prevent subsequent reports until it
  exits. Local acceptance still does not prove recipient delivery.
- Preview reports reveal live host details such as IPs, ports, services and paths.
  Keep reports, baseline, stdout and mail recipients private and authorized.
- Baseline input is parsed as tab-separated data, never sourced as shell code;
  do not accept baseline files written by others. Further adversarial testing of
  keys and associative-array handling on target Bash versions is still required.
- No end-to-end Bash/Linux, mail, state failure or concurrency tests were run
  during preparation. See the release checklist before publication or deployment.

## Italiano

Candidata pubblica **2.0.3-public.2**, derivata dalla versione CWP 2.0.3 archiviata.
Non sostituisce lo script di produzione e non ne eredita automaticamente il collaudo.

Il report include servizi, firewall CSF, Fail2ban, kernel, pacchetti, PHP-FPM,
MariaDB, coda Postfix, memoria, dischi, processi, porte e journal. I controlli
sono diagnostici: nessuna riparazione automatica o modifica del firewall.

L'avvio senza argomenti produce un'anteprima. `--selftest` controlla soltanto
quattro condizioni interne. `--send` richiede scelta esplicita, root, hostname
configurato, destinatario valido e stato privato; invia il report e aggiorna la
baseline solo dopo accettazione locale della mail e controlli completi.

Le variabili MSC_* sono elencate sopra. Le scelte locali su servizi, PHP,
Pure-FTPd e catene Fail2ban devono essere configurate: valori mancanti non sono
convertiti in falsi esiti positivi. Le prove esterne sono disattivate per default.
Nessun dato reale dell'infrastruttura originaria e incluso nel sorgente pubblico.

Compatibilita dichiarata: riferimento storico CWP/AlmaLinux 8.10; candidata
pubblica ancora da collaudare su Linux. Non e un monitor universale.
La sintassi Bash della candidata non e stata verificata con `bash -n`: Bash
non era disponibile sul PC e non e stato installato. I test Python del solo
parser journal non sostituiscono il collaudo Bash o operativo.

Prima della pubblicazione occorrono revisione del diff, verifica sintassi,
selftest e prove Linux isolate di invio/stato/concorrenza/fallimenti, oltre al
controllo delle istruzioni operative. Non caricare dossier interni o baseline.

## License

MIT; retain the copyright and permission notice in redistributed copies or
substantial portions. No warranty. See LICENSE.

## Approved mail revision (public.2)

Default mail locale restored to `en_US.UTF-8`; `MSC_MAIL_LOCALE` remains configurable.
The added mail timeout and recipient `--` delimiter were removed. The existing
recipient validation remains mandatory before send: one simple ASCII address,
starting with an alphanumeric character, passed as one quoted argument. It cannot
start with `-` and therefore cannot be interpreted as a mail option. No display
names, recipient lists or control characters are accepted by the intended regex.
These are static properties; runtime Bash/client testing is still pending.

Locale availability and MIME/rendering for the public candidate have not been
tested on Linux. Restoring the original default avoids changing that validated
setting but does not constitute a new end-to-end mail test. No real mail sent.

Revisione posta approvata: ripristinato il default `en_US.UTF-8`, tolti timeout
aggiuntivo e `--`. La validazione e la quotatura del destinatario restano intatte.
La candidata e pronta come pacchetto da revisionare, non come release gia collaudata.
