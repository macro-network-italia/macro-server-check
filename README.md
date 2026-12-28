# Macro Server Check for CWP

**v2.0.5 — Public release candidate**

This version builds on 2.0.3-public.2. The internal CWP monitor was observed
in production through 28 December 2026. The public script retains separate
configuration and safety checks. Its local tests are listed below.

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
- `--selftest`: three threshold checks, one record-storage check and four
  Fail2ban classification checks. No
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
| MSC_F2B_CHAINS | Space-separated IPv4 chains named f2b-<jail>; unset means NOT VERIFIED |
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
- For each configured IPv4 chain, the script reads the corresponding jail
  counters. A declared chain with an INPUT jump is linked. If both are absent
  and current and total bans are zero, the state is pending. Other mismatches
  generate a warning. Failed queries or invalid counters yield NOT VERIFIED.
  A pending state does not establish that a future ban will succeed.
  IPv6 Fail2ban protection is explicitly not independently validated.
- SSH descriptions cover connection reset by peer, connection closed by the
  remote host, invalid banner characters and invalid protocol identifiers.
  Unknown SSH errors require local review. Raw messages are withheld.
  Any error-level journal record triggers a warning, including recognized events.
- The journal count is a count of records, not unique attacks; only ten recent
  records are described and most message content is withheld. Journal retention
  may not cover 12 hours; this version does not prove completeness of the window.
- Baseline port comparison includes TCP and selected UDP service ports only.
- Swap thresholds are based on occupancy.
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

### Public candidate validation

Local checks covered Bash syntax, the built-in self-test, synthetic Fail2ban
and SSH cases, and package integrity. The shell tests used Bash 5.3 on Windows.
Linux integration, real mail, locale rendering, state failure and concurrency
remain untested for this candidate. Validate these in an isolated Linux lab
before deployment.

### License

MIT. See LICENSE.
