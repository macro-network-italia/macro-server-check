# Changelog

## 2.0.5 — 2026-12-28 — Public release candidate

- Integrated the internal 2.0.4 IPv4 Fail2ban checks with configurable chains.
  Added four self-test cases for linked, pending and missing states. Query
  failures and invalid counters remain unverified.
- Added SSH descriptions for resets, remote closes, invalid banners and
  invalid protocol identifiers. Unrecognized SSH errors require local review.
  Journal errors retain WARNING severity.
- Preserved default preview, optional network probes, host and recipient
  checks, state protection, locking and the en_US.UTF-8 mail default.
- Production observation ended on 28 December. The public candidate was
  tested separately with Bash syntax, self-test and synthetic inputs.
  Linux integration and mail delivery remain pending.

## 2.0.3-public.2 — 2026-12-18 — Reviewed mail revision

- Restored default mail locale to en_US.UTF-8, as in the validated production reference.
- Deferred the additional mail timeout and recipient -- delimiter.
- Kept recipient validation/quoting, host matching, default preview, self-test,
  state protections and the approved environment configuration unchanged.
- Kept public.1 and the recovered production reference intact.
- Updated documentation and checksums. No Linux lab available locally;
  Bash/runtime differential tests remain explicitly not executed.

This is a public preparation package awaiting final review, not a deployed release.

## 2.0.3-public.1 — 2026-12-18 — Preparation candidate

- Recovered production reference from local historical source/patch records;
  each intermediate version matched its documented SHA256, including 2.0.3.
- Removed production hostname, recipient, private state path, PHP version
  selections, pinned PCRE2 path, FTP policy and Fail2ban-chain assumptions.
- Added environment configuration, explicit target-host matching and default
  preview. Self-test no longer needs root or a matching target hostname.
- Outbound probes opt-in, with no preset external IP or lookup service.
- Provider-neutral external-backup notice and configurable report timezone.
- Recipient validation, mail timeout and limited state-path safety checks.
- MIT license, attribution and bilingual documentation prepared for review.

This changes behavior and is not the unchanged validated production release.
No Bash/Linux runtime validation has yet been performed for this candidate.

## 2.0.3 — 2026-12-09 — Historical production reference

- Version markers changed from 2.0.2.
- en_US.UTF-8 locale applied to the mail command to address text-mail rendering.
- Historical diff and hash recovered from the local monitoring conversation.

## 2.0.2 — 2026-12-08 — Historical reference

- Status symbols restored and journal history retained using a bounded deque.

## 2.0.1 — 2026-12-08 — Historical reference

- Status reasons, journal JSON summary and selected-UDP baseline comparison.

## 2.0.0 — 2026-12-08 — Historical reference

- Separate CWP reporting candidate with preview, send, self-test and baseline.

Historical notes are reconstructed from archived code and patches; no
contemporaneous standalone changelog was found. No claims of universal support.
