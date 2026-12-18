#!/usr/bin/env bash
# Process monitoring module: PID, PPID, owner, state, CPU, memory, and special states

SPM_ROOT="${SPM_ROOT:-$HOME/secure-pm}"
# shellcheck source=/dev/null
source "${SPM_ROOT}/lib/logger.sh"

list_processes() {
    local filter_mode="${1:-all}"
    init_logger

    printf '%-8s %-8s %-14s %-6s %-7s %-7s %-10s %s\n' \
        "PID" "PPID" "USER" "STATE" "%CPU" "%MEM" "FLAG" "COMMAND"
    echo "--------------------------------------------------------------------------------"

    ps -eo pid=,ppid=,user:14=,stat=,%cpu=,%mem=,comm= | while read -r pid ppid user stat cpu mem comm; do
        [ -z "$pid" ] && continue
        local state_char="${stat:0:1}"
        local flag="NORMAL"

        if [ "$state_char" = "Z" ]; then
            flag="ZOMBIE"
        elif [ "$state_char" = "T" ] || [ "$state_char" = "t" ]; then
            flag="STOPPED"
        elif [[ "$stat" != *"+"* ]] && [ "$pid" -ne "$$" ] && [ "$ppid" -eq 1 ]; then
            flag="BG/ORPHAN"
        elif [[ "$stat" != *"+"* ]]; then
            flag="BACKGROUND"
        fi

        case "$filter_mode" in
            special)
                [ "$flag" = "NORMAL" ] && continue
                ;;
            zombie)
                [ "$flag" = "ZOMBIE" ] || continue
                ;;
            stopped)
                [ "$flag" = "STOPPED" ] || continue
                ;;
        esac

        printf '%-8s %-8s %-14s %-6s %-7s %-7s %-10s %s\n' \
            "$pid" "$ppid" "$user" "$stat" "$cpu" "$mem" "$flag" "$comm"
    done

    log_event "INFO" "MONITOR" "Displayed process list (mode=${filter_mode})"
}

show_process_details() {
    local target_pid="$1"
    if [ -z "$target_pid" ] || [ ! -d "/proc/${target_pid}" ]; then
        echo "Process with PID '${target_pid}' not found in /proc."
        return 1
    fi

    echo "=== /proc/${target_pid} Summary ==="
    grep -E '^(Name|State|Tgid|Pid|PPid|Uid|Gid|VmRSS|Threads):' "/proc/${target_pid}/status" 2>/dev/null || true
    if [ -r "/proc/${target_pid}/cmdline" ]; then
        local cmdline
        cmdline="$(tr '\0' ' ' < "/proc/${target_pid}/cmdline" 2>/dev/null || true)"
        echo "Cmdline : ${cmdline:-<kernel/empty>}"
    fi
    local exe_path
    exe_path="$(readlink "/proc/${target_pid}/exe" 2>/dev/null || echo "<unreadable/none>")"
    echo "Exe     : ${exe_path}"
}
