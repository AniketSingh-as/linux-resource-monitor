#!/bin/bash
export LC_ALL=C
set -o pipefail

# Work in the script's own folder.
CDPATH= cd -- "$(dirname -- "$0")" || exit 1
log_file="$PWD/logs/monitor.log"

# Read each setting as text. Only the five names below are allowed.
read_settings() {
    awk '
        { sub(/#.*/, "") }
        NF > 0 {
            sub(/=/, " = ")  # Split CPU_THRESHOLD=80 into three fields.
            if (NF != 3 || $2 != "=") exit 1
            name = $1
            value = $3
            if (value !~ /^[0-9]+$/ || length(value) > 9) exit 1
            if (value ~ /^0[0-9]/) exit 1
            if (name ~ /_THRESHOLD$/ && value > 100) exit 1

            if (name == "CPU_THRESHOLD") cpu = value
            else if (name == "MEMORY_THRESHOLD") memory = value
            else if (name == "DISK_THRESHOLD") disk = value
            else if (name == "MONITOR_INTERVAL") delay = value
            else if (name == "TOP_PROCESS_COUNT" && value > 0) limit = value
            else exit 1
        }
        END {
            if (cpu == "" || memory == "" || disk == "" || delay == "" || limit == "") exit 1
            print cpu, memory, disk, delay, limit
        }
    ' config/monitor.conf
}

cpu_usage() {
    # Read the combined CPU counters twice, one second apart.
    {
        grep '^cpu[[:blank:]]' /proc/stat
        sleep 1
        grep '^cpu[[:blank:]]' /proc/stat
    } | awk '
        {
            total = 0
            for (i = 2; i <= 9; i++) {
                if ($i !~ /^[0-9]+$/) exit 1
                total += $i
            }
            idle = $5 + $6  # Idle time plus waiting for I/O.
        }
        NR == 1 {
            first_total = total
            first_idle = idle
        }
        NR == 2 {
            elapsed = total - first_total
            idle_change = idle - first_idle
            busy = elapsed - idle_change
            if (elapsed > 0 && busy >= 0 && busy <= elapsed)
                print int(100 * busy / elapsed)
        }'
}

show_usage() {
    local resource=$1 usage=$2 threshold=$3
    if [[ -z "$usage" ]]; then
        echo "$resource: unavailable"
    elif (( usage >= threshold )); then
        echo "$resource: $usage% (WARNING, threshold $threshold%)"
    else
        echo "$resource: $usage% (OK, threshold $threshold%)"
    fi
}

make_report() {
    local cpu memory disk processes
    cpu=$(cpu_usage) || cpu=''
    memory=$(free -b | awk '/^Mem:/ {
        total = $2
        available = $7
        if (total !~ /^[0-9]+$/ || available !~ /^[0-9]+$/) exit 1
        if (total > 0 && available <= total)
            print int(100 * (total - available) / total)
    }') || memory=''
    # Adding zero converts the fifth column from text like 42% to the number 42.
    disk=$(df -P / | awk 'NR == 2 && $5 ~ /^[0-9]+%$/ { print $5 + 0 }') || disk=''

    echo "Linux System Resource Monitoring and Alert System"
    date '+%Y-%m-%d %H:%M:%S %Z'
    echo
    show_usage CPU "$cpu" "$CPU_THRESHOLD"
    show_usage Memory "$memory" "$MEMORY_THRESHOLD"
    show_usage Disk "$disk" "$DISK_THRESHOLD"
    echo

    # Print the heading and top rows, then count all rows except the heading.
    processes=$(ps -e -o pid,comm:24,pcpu,pmem --sort=-pcpu | awk -v limit="$TOP_PROCESS_COUNT" '
        NR <= limit + 1 { print }
        END { if (NR > 0) print "\nTotal processes:", NR - 1 }
    ') || processes=''
    if [[ -z "$processes" ]]; then
        echo "Top processes: unavailable"
        echo "Total processes: unavailable"
    else
        echo "Top $TOP_PROCESS_COUNT processes by CPU usage"
        echo "$processes"
    fi
}

if [[ ! -f config/monitor.conf ]] || ! settings=$(read_settings); then
    echo "Check the five settings in config/monitor.conf." >&2
    exit 1
fi
read -r CPU_THRESHOLD MEMORY_THRESHOLD DISK_THRESHOLD MONITOR_INTERVAL TOP_PROCESS_COUNT <<< "$settings"
mkdir -p logs || exit 1
trap 'echo "Monitoring stopped."; exit 130' INT
trap 'echo "Monitoring stopped."; exit 143' TERM

while true; do
    report=$(make_report 2>/dev/null)
    printf '%s\n\n' "$report" >> "$log_file" || exit 1
    if [[ -t 1 && -n "$TERM" && "$TERM" != dumb ]]; then
        clear 2>/dev/null
    fi
    printf '%s\n\nLog: %s\nPress Ctrl+C to stop.\n' "$report" "$log_file"
    sleep "$MONITOR_INTERVAL"
done
