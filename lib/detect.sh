#!/usr/bin/env bash
# Threat detection module implementing 6 rule-based checks

SPM_ROOT="${SPM_ROOT:-$HOME/secure-pm}"
# shellcheck source=/dev/null
source "${SPM_ROOT}/lib/logger.sh"

load_thresholds() {
    CPU_THRESHOLD=75
    CPU_SAMPLES=2
    MEM_THRESHOLD=50
    MAX_CHILDREN=15
    REPEAT_THRESHOLD=3

    local conf_file="${SPM_ROOT}/config/thresholds.conf"
    if [ -r "$conf_file" ]; then
        while IFS='=' read -r key val; do
            key="${key//[[:space:]]/}"
            val="${val//[[:space:]]/}"
            case "$key" in
                CPU_THRESHOLD|CPU_SAMPLES|MEM_THRESHOLD|MAX_CHILDREN|REPEAT_THRESHOLD)
                    if [[ "$val" =~ ^[0-9]+$ ]]; then
                        printf -v "$key" '%s' "$val"
                    fi
                    ;;
            esac
        done < "$conf_file"
    fi
}

get_proc_cpu_ticks() {
    local pid="$1"
    local stat_file="/proc/${pid}/stat"
    [ -r "$stat_file" ] || return 1

    local stat_content
    stat_content="$(cat "$stat_file" 2>/dev/null)" || return 1
    local after_comm="${stat_content##*) }"
    # Fields after comm: state(1) ppid(2) ... utime(12) stime(13)
    awk '{ print $12 + $13 }' <<< "$after_comm" 2>/dev/null
}

get_total_cpu_ticks() {
    awk '/^cpu / { sum=0; for (i=2; i<=NF; i++) sum+=$i; print sum; exit }' /proc/stat 2>/dev/null
}

sample_high_cpu_pids() {
    local samples="${1:-2}"
    local threshold="${2:-75}"
    local interval=1

    declare -A prev_proc prev_total high_hit

    for ((s=1; s<=samples; s++)); do
        local total_now
        total_now="$(get_total_cpu_ticks)"
        [ -z "$total_now" ] && continue

        for pdir in /proc/[0-9]*; do
            local pid="${pdir##*/}"
            [ -r "${pdir}/stat" ] || continue
            local proc_now
            proc_now="$(get_proc_cpu_ticks "$pid")"
            [ -z "$proc_now" ] && continue

            if [ -n "${prev_proc[$pid]:-}" ] && [ -n "${prev_total[$pid]:-}" ]; then
                local dp=$((proc_now - prev_proc[$pid]))
                local dt=$((total_now - prev_total[$pid]))
                if [ "$dt" -gt 0 ] && [ "$dp" -ge 0 ]; then
                    local pct=$(( (dp * 100) / dt ))
                    if [ "$pct" -ge "$threshold" ]; then
                        high_hit["$pid"]=$(( ${high_hit["$pid"]:-0} + 1 ))
                    fi
                fi
            fi
            prev_proc["$pid"]="$proc_now"
            prev_total["$pid"]="$total_now"
        done

        if [ "$s" -lt "$samples" ]; then
            sleep "$interval"
        fi
    done

    local needed=$((samples - 1))
    [ "$needed" -lt 1 ] && needed=1
    for pid in "${!high_hit[@]}"; do
        if [ "${high_hit[$pid]}" -ge "$needed" ]; then
            echo "$pid"
        fi
    done
}

count_children() {
    local target_pid="$1"
    ps -eo ppid= 2>/dev/null | awk -v p="$target_pid" '$1 == p { c++ } END { print c+0 }'
}

check_exe_location() {
    local pid="$1"
    local exe_link="/proc/${pid}/exe"
    [ -e "$exe_link" ] || [ -L "$exe_link" ] || return 1

    local resolved
    resolved="$(readlink "$exe_link" 2>/dev/null || true)"
    [ -z "$resolved" ] && return 1

    if [[ "$resolved" == *"(deleted)"* ]]; then
        echo "deleted executable ($resolved)"
        return 0
    fi
    if [[ "$resolved" == /tmp/* ]] || [[ "$resolved" == /dev/shm/* ]]; then
        echo "temporary/shared memory path ($resolved)"
        return 0
    fi
    if [[ "$resolved" == */.* ]]; then
        echo "hidden directory/file ($resolved)"
        return 0
    fi
    return 1
}

run_threat_scan() {
    load_thresholds
    init_logger
    touch "${SPM_ROOT}/logs/history.log"

    local -A cpu_flagged
    while read -r hpid; do
        [ -n "$hpid" ] && cpu_flagged["$hpid"]=1
    done < <(sample_high_cpu_pids "$CPU_SAMPLES" "$CPU_THRESHOLD")

    echo "=== Threat Detection Scan ($(date '+%Y-%m-%d %H:%M:%S')) ==="
    local findings=0

    while read -r pid ppid user stat mem comm; do
        [ -z "$pid" ] && continue
        local reasons=()
        local severity="Needs Investigation"

        if [ -n "${cpu_flagged[$pid]:-}" ]; then
            reasons+=("High CPU usage across ${CPU_SAMPLES} samples (>=${CPU_THRESHOLD}%)")
            severity="Suspicious"
        fi

        local mem_int="${mem%.*}"
        if [[ "$mem_int" =~ ^[0-9]+$ ]] && [ "$mem_int" -ge "$MEM_THRESHOLD" ]; then
            reasons+=("High memory usage (${mem}% >= ${MEM_THRESHOLD}%)")
            severity="Suspicious"
        fi

        local loc_reason
        if loc_reason="$(check_exe_location "$pid")"; then
            reasons+=("Suspicious executable location: ${loc_reason}")
            severity="Suspicious"
        fi

        if [ "${stat:0:1}" = "Z" ]; then
            reasons+=("Zombie process (state Z)")
        fi

        local child_count
        child_count="$(count_children "$pid")"
        if [ "$child_count" -ge "$MAX_CHILDREN" ]; then
            reasons+=("Excessive child processes (${child_count} >= ${MAX_CHILDREN})")
            severity="Suspicious"
        fi

        if [ "${#reasons[@]}" -gt 0 ]; then
            findings=$((findings + 1))
            local reason_str
            reason_str="$(IFS='; '; echo "${reasons[*]}")"

            printf '%s | %s | PID=%s PPID=%s USER=%s CMD=%s | %s\n' \
                "$(date '+%Y-%m-%d %H:%M:%S')" "$severity" "$pid" "$ppid" "$user" "$comm" "$reason_str" \
                >> "${SPM_ROOT}/logs/history.log"

            local repeat_count
            repeat_count="$(awk -v p="PID=${pid}" '$0 ~ p { c++ } END { print c+0 }' "${SPM_ROOT}/logs/history.log")"
            if [ "$repeat_count" -ge "$REPEAT_THRESHOLD" ]; then
                reason_str="${reason_str}; Repeated suspicious behaviour (${repeat_count} times)"
                severity="Suspicious"
            fi

            printf '[%s] PID=%s (%s, user=%s) -> %s\n' "$severity" "$pid" "$comm" "$user" "$reason_str"
            log_event "ALERT" "DETECT" "level=${severity} pid=${pid} cmd=${comm} reasons=${reason_str}"
        fi
    done < <(ps -eo pid=,ppid=,user=,stat=,%mem=,comm=)

    if [ "$findings" -eq 0 ]; then
        echo "No suspicious processes detected under current thresholds."
        log_event "INFO" "DETECT" "Threat scan completed with 0 findings"
    else
        log_event "WARN" "DETECT" "Threat scan completed with ${findings} flagged process(es)"
    fi
}
