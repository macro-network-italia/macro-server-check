#!/bin/bash

# Macro Network - Server Check CWP
# Version 2.0.5
# Author: Angelo Perna - Macro Network
# Copyright (c) 2026 Macro Network
# AI-assisted development: Sara (OpenAI ChatGPT)
# SPDX-License-Identifier: MIT
# Public release candidate; configuration is provided by the administrator
# Monitoring only - No automatic repairs

export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
export LC_ALL=C
umask 077
set -o pipefail

VERSION="2.0.5"
RECIPIENT="${MSC_RECIPIENT:-}"
EXPECT_HOST="${MSC_EXPECT_HOST:-}"
REPORT_TZ="${MSC_REPORT_TZ:-UTC}"
MAIL_LOCALE="${MSC_MAIL_LOCALE:-en_US.UTF-8}"
STATE_DIR="${MSC_STATE_DIR:-/var/lib/macro-server-check}"
STATE_FILE="$STATE_DIR/last-valid.state"
MODE="${1:---preview}"

case "$MODE" in
    --preview|--send|--selftest) ;;
    *) echo "Invalid mode"; exit 2 ;;
esac

declare -A CURRENT PREVIOUS
LEVEL=0
VALID=1
DETAIL=""
CHANGES=""
REASONS=""

add() {
    DETAIL+="$*"$'\n'
}

warning() {
    (( LEVEL < 1 )) && LEVEL=1
    REASONS+="⚠️ WARNING: $*"$'\n'
    add "⚠️ WARNING: $*"
}

alert() {
    LEVEL=2
    REASONS+="❌ ALERT: $*"$'\n'
    add "❌ ALERT: $*"
}

unknown() {
    VALID=0
    warning "$* - NOT VERIFIED"
}

record() {
    local key="$1" value="$2"
    value="${value//$'\n'/; }"
    CURRENT["$key"]="$value"
}

threshold() {
    local name="$1" value="$2" warn="$3" crit="$4"
    if (( value >= crit )); then
        alert "$name: ${value}%"
    elif (( value >= warn )); then
        warning "$name: ${value}%"
    fi
}

f2b_link_state() {
    if [[ "$1" == yes && "$2" == yes ]]; then
        echo linked
    elif [[ "$1" == no && "$2" == no && "$3" == 0 && "$4" == 0 ]]; then
        echo pending
    else
        echo missing
    fi
}

if [[ "$MODE" == "--selftest" ]]; then
    [[ "$(f2b_link_state yes yes 1 1)" == linked ]] || exit 1
    [[ "$(f2b_link_state no no 0 0)" == pending ]] || exit 1
    [[ "$(f2b_link_state yes no 0 0)" == missing ]] || exit 1
    [[ "$(f2b_link_state no no 0 1)" == missing ]] || exit 1

    threshold "Test normal" 40 80 90
    [[ "$LEVEL" -eq 0 ]] || exit 1
    threshold "Test warning" 80 80 90
    [[ "$LEVEL" -eq 1 ]] || exit 1
    threshold "Test alert" 90 80 90
    [[ "$LEVEL" -eq 2 ]] || exit 1
    record test_key test_value
    [[ "${CURRENT[test_key]}" == "test_value" ]] || exit 1
    echo "SELFTEST: PASS"
    echo "No email sent. No baseline modified."
    exit 0
fi

# Self-test above does not query the host or require root.
if [[ "$EUID" -ne 0 || -z "$EXPECT_HOST" || "$(hostname -f)" != "$EXPECT_HOST" ]]; then
    echo "STOP: Root and an explicitly matching MSC_EXPECT_HOST are required."
    exit 1
fi

if [[ "$STATE_DIR" != /* || "$STATE_DIR" == / || -L "$STATE_DIR" || -L "$STATE_FILE" ]]; then
    echo "STOP: Invalid state directory or symbolic link."
    exit 1
fi

if [[ "$MODE" == "--send" ]]; then
    if [[ ! "$RECIPIENT" =~ ^[[:alnum:]][[:alnum:]._%+-]*@[[:alnum:]][[:alnum:].-]*\.[[:alpha:]]{2,}$ ]]; then
        echo "STOP: Set MSC_RECIPIENT to one simple email address."
        exit 1
    fi
    mkdir -p -m 700 "$STATE_DIR" || exit 1
    if [[ "$(stat -c '%u:%a' "$STATE_DIR")" != "0:700" || -L "$STATE_DIR/report.lock" ]]; then
        echo "STOP: State directory must be root-owned mode 0700, without a symlink lock."
        exit 1
    fi
    exec 9>"$STATE_DIR/report.lock" || exit 1
    flock -n 9 || {
        echo "Another report is running"
        exit 1
    }
fi

add "=== CORE SERVICES ==="

SERVICES="${MSC_SERVICES:-cwpsrv cwp-phpfpm httpd mariadb postfix dovecot named sshd csf lfd fail2ban crond}"

for s in $SERVICES; do
    load=$(systemctl show "$s" -p LoadState --value 2>/dev/null)
    status=$(systemctl is-active "$s" 2>/dev/null)

    if [[ "$load" != "loaded" ]]; then
        unknown "$s: unit not loaded"
    elif [[ "$status" == "active" ]]; then
        add "✅ $s active"
        record "service.$s" active
    else
        alert "$s: ${status:-unknown}"
        record "service.$s" "${status:-unknown}"
    fi
done

add ""
add "=== INTENTIONALLY DISABLED SERVICES ==="

ftp_active=$(systemctl is-active pure-ftpd 2>/dev/null)
ftp_enabled=$(systemctl is-enabled pure-ftpd 2>/dev/null)

# This policy must be selected by the administrator, not inherited from a site.
add "Pure-FTPd: $ftp_active / $ftp_enabled"
record pure_ftpd "$ftp_active / $ftp_enabled"
case "${MSC_FTP_EXPECTATION:-unconfigured}" in
    disabled)
        if [[ "$ftp_active" == "active" ]]; then
            alert "Pure-FTPd unexpectedly active"
        elif [[ "$ftp_enabled" != "disabled" && "$ftp_enabled" != "masked" ]]; then
            warning "Check Pure-FTPd configuration"
        fi
        ;;
    active)
        [[ "$ftp_active" == "active" ]] || alert "Pure-FTPd expected active"
        ;;
    *) unknown "Pure-FTPd expectation is not configured" ;;
esac

add ""
add "=== FAILED SYSTEMD UNITS ==="

if failed=$(systemctl --failed --no-legend --plain --no-pager 2>/dev/null); then
    if [[ -z "$failed" ]]; then
        add "✅ No failed units"
        record failed_units none
    else
        warning "Failed systemd units detected"
        add "$failed"
        record failed_units "$(awk '{print $1}' <<< "$failed" | sort)"
    fi
else
    unknown "Failed unit check"
fi

add ""
add "=== CSF FIREWALL ==="

if csf_version=$(csf -v 2>/dev/null); then
    add "$csf_version"
    record csf_version "$csf_version"
else
    unknown "CSF version"
fi

for fw in iptables ip6tables; do
    if rules=$("$fw" -S 2>/dev/null); then
        for chain in INPUT FORWARD OUTPUT; do
            policy=$(awk -v c="$chain" '$1=="-P" && $2==c {print $3}' <<< "$rules")

            if [[ "$policy" == "DROP" ]]; then
                add "✅ $fw $chain DROP"
                record "$fw.$chain" DROP
            elif [[ -n "$policy" ]]; then
                alert "$fw $chain policy: $policy"
                record "$fw.$chain" "$policy"
            else
                unknown "$fw $chain policy"
            fi
        done

        if grep -Fxq -- "-N LOCALINPUT" <<< "$rules" &&
           grep -Eq -- '^-A INPUT .* -j LOCALINPUT( |$)|^-A INPUT -j LOCALINPUT( |$)' <<< "$rules"; then
            add "✅ $fw LOCALINPUT present and linked"
            record "$fw.LOCALINPUT" linked
        else
            alert "$fw LOCALINPUT missing or not linked"
            record "$fw.LOCALINPUT" missing
        fi
    else
        unknown "$fw rules"
    fi
done

add ""
add "=== FAIL2BAN ==="

if f2b=$(fail2ban-client status 2>/dev/null); then
    add "$f2b"
    jails=$(sed -n 's/.*Jail list:[[:space:]]*//p' <<< "$f2b")
    record fail2ban_jails "$jails"
else
    unknown "Fail2ban status"
fi

if input_rules=$(iptables -S 2>/dev/null); then
    if [[ -z "${MSC_F2B_CHAINS:-}" ]]; then
        unknown "Expected Fail2ban IPv4 chains are not configured"
    fi
    for chain in ${MSC_F2B_CHAINS:-}; do
        jail="${chain#f2b-}"

        if ! jail_status=$(fail2ban-client status "$jail" 2>/dev/null); then
            unknown "$jail status"
            continue
        fi

        banned=$(sed -nE 's/.*Currently banned:[[:space:]]*([0-9]+)[[:space:]]*$/\1/p' <<< "$jail_status")
        total=$(sed -nE 's/.*Total banned:[[:space:]]*([0-9]+)[[:space:]]*$/\1/p' <<< "$jail_status")

        if [[ ! "$banned" =~ ^[0-9]+$ || ! "$total" =~ ^[0-9]+$ ]]; then
            unknown "$jail ban counters"
            continue
        fi

        present=no
        linked=no

        grep -Fxq -- "-N $chain" <<< "$input_rules" && present=yes
        awk -v target="$chain" '$1 == "-A" && $2 == "INPUT" {
            for (i = 3; i < NF; i++) if ($i == "-j" && $(i+1) == target) found = 1
        } END { exit !found }' <<< "$input_rules" && linked=yes

        case "$(f2b_link_state "$present" "$linked" "$banned" "$total")" in
            linked)
                add "✅ $chain linked to INPUT"
                record "$chain" linked
                ;;
            pending)
                add "ℹ️ $chain not initialized yet - no bans recorded"
                record "$chain" pending
                ;;
            missing)
                warning "$chain missing or not linked"
                record "$chain" missing
                ;;
        esac
    done
else
    unknown "Fail2ban IPv4 links"
fi

add "❔ IPv6 Fail2ban protection not yet independently validated."

add ""
add "=== SYSTEM AND KERNEL ==="

add "$(hostnamectl 2>/dev/null | grep -E "Static hostname:|Virtualization:|Operating System:|Kernel:|Architecture:")"
add "$(uptime -p)"
add "$(uptime)"

running_kernel=$(uname -r)
record kernel_running "$running_kernel"

if installed_kernel=$(rpm -q --last kernel-core 2>/dev/null | awk '{print $1}' | head -n 1); then
    add "Most recently installed kernel: $installed_kernel"
    record kernel_installed "$installed_kernel"

    if [[ "$installed_kernel" != "kernel-core-$running_kernel" ]]; then
        warning "Installed and running kernel differ; review boot selection"
    fi
else
    unknown "Installed kernel"
fi

if boot_id=$(cat /proc/sys/kernel/random/boot_id 2>/dev/null); then
    record boot_id "$boot_id"
else
    unknown "Boot identifier"
fi

add ""
add "=== CWP SECURE KERNEL ==="

if [[ -x /scripts/cwpsecure_kernel ]]; then
    if sk=$(timeout 15 /scripts/cwpsecure_kernel status 2>/dev/null); then
        add "$sk"
        sk_flags=$(grep -E 'running_secure|default_secure|auto_install' <<< "$sk")

        if [[ -n "$sk_flags" ]]; then
            record secure_kernel "$sk_flags"
            if grep -Eq '(running_secure|default_secure|auto_install)[[:space:]:=]+1([[:space:]]|$)' <<< "$sk_flags"; then
                warning "Secure Kernel configuration changed"
            fi
        else
            unknown "Secure Kernel flags"
        fi
    else
        unknown "Secure Kernel status"
    fi
else
    unknown "Secure Kernel status command"
fi

add ""
add "=== SOFTWARE VERSIONS ==="

PACKAGES="${MSC_PACKAGES:-MariaDB-server MariaDB-client MariaDB-shared galera-4 apr apr-util glib2}"

for pkg in $PACKAGES; do
    if ver=$(rpm -q "$pkg" 2>/dev/null); then
        add "$ver"
        record "rpm.$pkg" "$ver"
    else
        unknown "Package $pkg"
    fi
done

add ""
add "=== PHP-FPM PCRE2 MAPPINGS ==="

if [[ -z "${MSC_PHP_VERSIONS:-}" ]]; then
    unknown "PHP-FPM versions are not configured"
fi
for v in ${MSC_PHP_VERSIONS:-}; do
    if [[ ! "$v" =~ ^[0-9]{2,3}$ ]]; then
        unknown "Invalid configured PHP-FPM version"
        continue
    fi
    pid=$(systemctl show "php-fpm$v" -p MainPID --value 2>/dev/null)

    if [[ "$pid" =~ ^[1-9][0-9]*$ ]] &&
       pcre=$(grep -o '/[^ ]*pcre2[^ ]*' "/proc/$pid/maps" 2>/dev/null | sort -u); then
        add "PHP-FPM$v: $pcre"
        record "php$v.pcre2" "$pcre"

        if [[ -n "${MSC_EXPECTED_PCRE2:-}" && "$pcre" != "$MSC_EXPECTED_PCRE2" ]]; then
            warning "PHP-FPM$v PCRE2 mapping differs from verified configuration"
        fi
    else
        unknown "PHP-FPM$v PCRE2 mapping"
    fi
done

add ""
add "=== MARIADB ==="

if db=$(timeout 10 mysqladmin --silent ping 2>/dev/null); then
    add "MariaDB ping: $db"
else
    unknown "MariaDB ping"
fi

add ""
add "=== POSTFIX QUEUE ==="

if queue=$(timeout 15 postqueue -p 2>/dev/null); then
    if grep -Fxq "Mail queue is empty" <<< "$queue"; then
        count=0
    else
        count=$(awk '/^-- .* in [0-9]+ Request/ {print $(NF-1)}' <<< "$queue")
    fi

    if [[ "$count" =~ ^[0-9]+$ ]]; then
        add "Queued messages: $count"
        if (( count >= 50 )); then
            alert "Postfix queue: $count messages"
            record postfix_queue_status ALERT
        elif (( count >= 10 )); then
            warning "Postfix queue: $count messages"
            record postfix_queue_status WARNING
        else
            record postfix_queue_status NORMAL
        fi
    else
        unknown "Postfix queue count"
    fi
else
    unknown "Postfix queue"
fi

add ""
add "=== MEMORY ==="

read -r total used available < <(free -m | awk '/^Mem:/ {print $2,$3,$7}')

if [[ "$total" =~ ^[1-9][0-9]*$ && "$available" =~ ^[0-9]+$ ]]; then
    ram_pct=$(( available * 100 / total ))
    add "RAM used: $used / $total MiB"
    add "RAM available: $available MiB ($ram_pct%)"

    if (( ram_pct <= 10 )); then
        alert "Available RAM: $ram_pct%"
        record ram_status ALERT
    elif (( ram_pct <= 20 )); then
        warning "Available RAM: $ram_pct%"
        record ram_status WARNING
    else
        record ram_status NORMAL
    fi
else
    unknown "Available RAM"
fi

read -r swap_total swap_used < <(free -m | awk '/^Swap:/ {print $2,$3}')

if [[ "$swap_total" =~ ^[0-9]+$ && "$swap_used" =~ ^[0-9]+$ ]]; then
    if (( swap_total > 0 )); then
        swap_pct=$(( swap_used * 100 / swap_total ))
        add "Swap: $swap_used / $swap_total MiB ($swap_pct%)"
        threshold "Swap usage" "$swap_pct" 50 80

        if (( swap_pct >= 80 )); then
            record swap_status ALERT
        elif (( swap_pct >= 50 )); then
            record swap_status WARNING
        else
            record swap_status NORMAL
        fi
    else
        add "ℹ️ No swap configured"
        record swap_status NOT_CONFIGURED
    fi
else
    unknown "Swap"
fi

add ""
add "=== DISK AND INODES ==="

for kind in disk inode; do
    if [[ "$kind" == "disk" ]]; then
        usage=$(df -P -l -x tmpfs -x devtmpfs 2>/dev/null)
    else
        usage=$(df -Pi -l -x tmpfs -x devtmpfs 2>/dev/null)
    fi

    if [[ $? -ne 0 || -z "$usage" ]]; then
        unknown "$kind usage"
        continue
    fi

    add "$usage"

    while read -r pct mount; do
        pct="${pct%\%}"
        [[ "$pct" =~ ^[0-9]+$ ]] || continue

        threshold "$kind $mount" "$pct" 80 90

        if (( pct >= 90 )); then
            record "$kind.$mount" ALERT
        elif (( pct >= 80 )); then
            record "$kind.$mount" WARNING
        else
            record "$kind.$mount" NORMAL
        fi
    done < <(awk 'NR>1 {print $5,$6}' <<< "$usage")
done

add ""
add "=== TOP CPU PROCESSES ==="
add "$(ps -eo pid,comm,%cpu,%mem --sort=-%cpu | sed -n '1,10p')"

add ""
add "=== NETWORK ==="

# Outbound probes are opt-in. No address or public-IP service is preset.
if [[ "${MSC_NETWORK_CHECKS:-0}" == 1 ]]; then
    if [[ -n "${MSC_PUBLIC_IP_URL:-}" ]]; then
        if public_ip=$(curl -fsS --connect-timeout 5 --max-time 10 "$MSC_PUBLIC_IP_URL" 2>/dev/null); then
            add "Public IP: $public_ip"
            record public_ip "$public_ip"
        else
            unknown "Public IP lookup"
        fi
    else
        unknown "Public IP URL is not configured"
    fi
    if [[ "${MSC_NETWORK_TARGET:-}" =~ ^[0-9A-Fa-f:.]+$ ]]; then
        if route=$(ip route get "$MSC_NETWORK_TARGET" 2>/dev/null); then
            add "$route"
        else
            unknown "Outgoing route"
        fi
        if ping_result=$(ping -c 2 -W 2 "$MSC_NETWORK_TARGET" 2>/dev/null); then
            add "$(tail -n 2 <<< "$ping_result")"
        else
            warning "ICMP connectivity test failed"
        fi
    else
        unknown "Set MSC_NETWORK_TARGET to an IP address"
    fi
else
    add "External network probes disabled by configuration."
    record external_network_checks DISABLED
fi

add ""
add "=== LISTENING PORTS ==="

if ports=$(ss -H -tuln 2>/dev/null); then
    add "$ports"
    record listening_ports "$(awk '$1=="tcp" || ($1=="udp" && $5 ~ /:(53|123|161|323|500|514|1900|4500|5353)$/) {print $1,$5}' <<< "$ports" | sort -u)"
else
    unknown "Listening ports"
fi

add ""
add "=== JOURNAL - LAST 12 HOURS ==="

if errors=$(journalctl --since "-12 hours" -p err -q --no-pager -o json 2>/dev/null); then
    if journal_summary=$(printf '%s\n' "$errors" | python3 -c '
import sys
import json
import datetime
from collections import deque

events = deque(maxlen=10)
count = 0

for line in sys.stdin:
    if line.strip():
        events.append(json.loads(line))
        count += 1

print("Error-level journal events: {}".format(count))

for event in events:
    timestamp = int(event["__REALTIME_TIMESTAMP"]) / 1000000
    date = datetime.datetime.utcfromtimestamp(timestamp)
    unit = event.get("_SYSTEMD_UNIT", event.get("SYSLOG_IDENTIFIER", "unknown"))
    unit = "".join(c for c in str(unit) if c.isalnum() or c in "._-@")[:100]
    message = event.get("MESSAGE", "")

    is_ssh = (
        event.get("SYSLOG_IDENTIFIER") == "sshd"
        or event.get("_COMM") == "sshd"
    )

    description = "Message withheld - inspect local journal"

    if is_ssh:
        description = "Unclassified SSH error - inspect local journal"

        if isinstance(message, str):
            patterns = (
                ("kex_exchange_identification: read: Connection reset by peer",
                 "SSH negotiation: connection reset by peer"),
                ("kex_exchange_identification: Connection closed by remote host",
                 "SSH negotiation: connection closed by remote host"),
                ("kex_exchange_identification: banner line contains invalid characters",
                 "SSH negotiation: invalid banner characters"),
                ("kex_exchange_identification: client sent invalid protocol identifier",
                 "SSH negotiation: invalid protocol identifier"),
            )

            for pattern, label in patterns:
                if pattern in message:
                    description = label
                    break

    print("{} UTC | {} | {}".format(
        date.strftime("%Y-%m-%d %H:%M:%S"),
        unit,
        description
    ))

if count > 10:
    print("Output limited to latest 10 events.")
'); then
        add "$journal_summary"
        error_count=$(awk 'NR==1 {print $NF}' <<< "$journal_summary")

        if [[ "$error_count" =~ ^[0-9]+$ ]]; then
            if (( error_count > 0 )); then
                warning "Journal: $error_count error-level event(s) in last 12 hours"
                record journal_errors PRESENT
            else
                record journal_errors NONE
            fi
        else
            unknown "Journal event count"
        fi
    else
        unknown "Journal event parsing"
    fi
else
    unknown "System journal"
fi

add ""
add "=== EXTERNAL BACKUP ==="
add "❔ NOT VERIFIED: Check your backup provider independently."
add "No API credentials used."

# Compare with the last valid baseline.
# Never execute or source the baseline file.

if [[ -e "$STATE_FILE" && ( ! -f "$STATE_FILE" || "$(stat -c %u "$STATE_FILE")" != 0 ) ]]; then
    echo "STOP: Baseline must be a regular root-owned file."
    exit 1
fi
if [[ -r "$STATE_FILE" ]]; then
    while IFS=$'\t' read -r key value; do
        [[ -n "$key" ]] && PREVIOUS["$key"]="$value"
    done < "$STATE_FILE"

    if [[ ${PREVIOUS[listening_ports]+exists} ]]; then
        PREVIOUS[listening_ports]=$(printf '%s\n' "${PREVIOUS[listening_ports]}" |
            sed 's/; /\n/g' |
            awk '$1=="tcp" || ($1=="udp" && $2 ~ /:(53|123|161|323|500|514|1900|4500|5353)$/)' |
            sort -u | paste -sd ';' - | sed 's/;/; /g')
    fi

    for key in "${!CURRENT[@]}"; do
        if [[ ! ${PREVIOUS[$key]+exists} ]]; then
            CHANGES+="NEW: $key = ${CURRENT[$key]}"$'\n'
        elif [[ "${CURRENT[$key]}" != "${PREVIOUS[$key]}" ]]; then
            CHANGES+="CHANGED: $key"$'\n'
            CHANGES+="  Previous: ${PREVIOUS[$key]}"$'\n'
            CHANGES+="  Current:  ${CURRENT[$key]}"$'\n'
        fi
    done

    for key in "${!PREVIOUS[@]}"; do
        if [[ ! ${CURRENT[$key]+exists} ]]; then
            CHANGES+="NOT OBSERVED: $key"$'\n'
        fi
    done

    [[ -n "$CHANGES" ]] || CHANGES="✅ No significant recorded changes."
else
    CHANGES="ℹ️ First report - No previous baseline available."
fi

case "$LEVEL" in
    0) STATUS="NORMAL"; STATUS_ICON="✅" ;;
    1) STATUS="WARNING"; STATUS_ICON="⚠️" ;;
    2) STATUS="ALERT"; STATUS_ICON="❌" ;;
esac

REPORT=$(printf '%s\n' \
    "==================================================" \
    "MACRO NETWORK - CWP SERVER STATUS REPORT" \
    "Version: $VERSION" \
    "Server: $(hostname -f)" \
    "Date UTC: $(date -u '+%F %T UTC')" \
    "Date local: $(TZ="$REPORT_TZ" date '+%F %T %Z')" \
    "$STATUS_ICON Status: $STATUS" \
    "==================================================" \
    "" \
    "=== STATUS REASONS ===" \
    "${REASONS:-✅ No warnings or alerts detected.}" \
    "" \
    "=== SIGNIFICANT CHANGES ===" \
    "$CHANGES" \
    "" \
    "=== FULL REPORT ===" \
    "$DETAIL" \
    "" \
    "Monitoring only. No automatic repairs." \
    "==================================================")

if [[ "$MODE" == "--preview" ]]; then
    printf '%s\n' "$REPORT"
    echo "PREVIEW: No email sent. No baseline modified."
    exit 0
fi

if printf '%s\n' "$REPORT" | LC_ALL="$MAIL_LOCALE" mail -s "[$STATUS] Server Status Report - $(hostname -f)" "$RECIPIENT"; then
    echo "Report accepted by local mail command."

    if (( VALID == 1 )); then
        temp_state=$(mktemp "$STATE_DIR/.state.XXXXXX") || exit 1

        if {
            for key in "${!CURRENT[@]}"; do
                printf '%s\t%s\n' "$key" "${CURRENT[$key]}"
            done
        } | sort > "$temp_state"; then
            mv -f -- "$temp_state" "$STATE_FILE" || exit 1
            echo "Baseline updated."
        else
            rm -f -- "$temp_state"
            exit 1
        fi
    else
        echo "Incomplete checks: previous baseline preserved."
    fi
else
    echo "ERROR: Mail command failed. Baseline unchanged."
    exit 1
fi
