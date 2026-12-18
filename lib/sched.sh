#!/usr/bin/env bash
# CPU scheduling simulator: FCFS and Round Robin with waiting/turnaround times and Gantt chart

SPM_ROOT="${SPM_ROOT:-$HOME/secure-pm}"
# shellcheck source=/dev/null
source "${SPM_ROOT}/lib/logger.sh"

print_gantt_chart() {
    local -n g_labels=$1
    local -n g_starts=$2
    local -n g_ends=$3

    echo ""
    echo "[Gantt Chart]"
    local bar=""
    local timeline=""
    local idx=0
    for label in "${g_labels[@]}"; do
        local s="${g_starts[$idx]}"
        local e="${g_ends[$idx]}"
        local width=$(( (e - s) * 2 ))
        [ "$width" -lt 4 ] && width=4
        local pad_left=$(( (width - ${#label}) / 2 ))
        [ "$pad_left" -lt 0 ] && pad_left=0
        local pad_right=$(( width - ${#label} - pad_left ))
        [ "$pad_right" -lt 0 ] && pad_right=0

        bar+="|$(printf '%*s' "$pad_left" '')${label}$(printf '%*s' "$pad_right" '')"
        timeline+="$(printf '%-2s' "$s")$(printf '%*s' "$((width - 1))" '')"
        idx=$((idx + 1))
    done
    bar+="|"
    timeline+="${g_ends[$((idx - 1))]}"

    echo "$bar"
    echo "$timeline"
}

run_fcfs() {
    local -a pids=("P1" "P2" "P3" "P4")
    local -a arrival=(0 1 2 4)
    local -a burst=(5 3 8 6)

    local n="${#pids[@]}"
    local time=0
    local total_wt=0
    local total_tat=0
    local -a g_labels=() g_starts=() g_ends=()

    echo "=== FCFS Scheduling Simulation ==="
    printf '%-6s %-8s %-8s %-8s %-12s %-14s\n' \
        "PROC" "ARRIVAL" "BURST" "START" "WAITING" "TURNAROUND"

    for ((i=0; i<n; i++)); do
        if [ "$time" -lt "${arrival[$i]}" ]; then
            g_labels+=("IDLE")
            g_starts+=("$time")
            time="${arrival[$i]}"
            g_ends+=("$time")
        fi

        local start="$time"
        local wait=$((start - arrival[i]))
        local finish=$((start + burst[i]))
        local tat=$((finish - arrival[i]))

        total_wt=$((total_wt + wait))
        total_tat=$((total_tat + tat))
        g_labels+=("${pids[$i]}")
        g_starts+=("$start")
        g_ends+=("$finish")
        time="$finish"

        printf '%-6s %-8s %-8s %-8s %-12s %-14s\n' \
            "${pids[$i]}" "${arrival[$i]}" "${burst[$i]}" "$start" "$wait" "$tat"
    done

    print_gantt_chart g_labels g_starts g_ends
    awk -v wt="$total_wt" -v tat="$total_tat" -v n="$n" \
        'BEGIN { printf "\nAverage Waiting Time: %.2f | Average Turnaround Time: %.2f\n", wt/n, tat/n }'
    log_event "INFO" "SCHED" "Ran FCFS simulation (processes=${n})"
}

run_round_robin() {
    local quantum="${1:-2}"
    if [[ ! "$quantum" =~ ^[1-9][0-9]*$ ]]; then
        echo "Quantum must be a positive integer. Using quantum=2."
        quantum=2
    fi

    local -a pids=("P1" "P2" "P3" "P4")
    local -a arrival=(0 1 2 4)
    local -a burst=(5 3 8 6)
    local -a rem=("${burst[@]}")
    local -a completion=()
    local n="${#pids[@]}"

    local time=0
    local done_count=0
    local -a g_labels=() g_starts=() g_ends=()

    while [ "$done_count" -lt "$n" ]; do
        local progressed=0
        for ((i=0; i<n; i++)); do
            if [ "${rem[$i]}" -gt 0 ] && [ "${arrival[$i]}" -le "$time" ]; then
                progressed=1
                local start="$time"
                local slice="$quantum"
                if [ "${rem[$i]}" -lt "$quantum" ]; then
                    slice="${rem[$i]}"
                fi
                local finish=$((start + slice))
                rem[$i]=$((rem[i] - slice))
                time="$finish"

                g_labels+=("${pids[$i]}")
                g_starts+=("$start")
                g_ends+=("$finish")

                if [ "${rem[$i]}" -eq 0 ]; then
                    completion[$i]="$finish"
                    done_count=$((done_count + 1))
                fi
            fi
        done

        if [ "$progressed" -eq 0 ]; then
            local next_arr=999999
            for ((i=0; i<n; i++)); do
                if [ "${rem[$i]}" -gt 0 ] && [ "${arrival[$i]}" -lt "$next_arr" ]; then
                    next_arr="${arrival[$i]}"
                fi
            done
            if [ "$next_arr" -lt 999999 ] && [ "$next_arr" -gt "$time" ]; then
                g_labels+=("IDLE")
                g_starts+=("$time")
                g_ends+=("$next_arr")
                time="$next_arr"
            else
                break
            fi
        fi
    done

    echo "=== Round Robin Scheduling Simulation (Quantum=${quantum}) ==="
    printf '%-6s %-8s %-8s %-12s %-14s\n' \
        "PROC" "ARRIVAL" "BURST" "WAITING" "TURNAROUND"

    local total_wt=0
    local total_tat=0
    for ((i=0; i<n; i++)); do
        local tat=$((completion[i] - arrival[i]))
        local wait=$((tat - burst[i]))
        total_wt=$((total_wt + wait))
        total_tat=$((total_tat + tat))
        printf '%-6s %-8s %-8s %-12s %-14s\n' \
            "${pids[$i]}" "${arrival[$i]}" "${burst[$i]}" "$wait" "$tat"
    done

    print_gantt_chart g_labels g_starts g_ends
    awk -v wt="$total_wt" -v tat="$total_tat" -v n="$n" \
        'BEGIN { printf "\nAverage Waiting Time: %.2f | Average Turnaround Time: %.2f\n", wt/n, tat/n }'
    log_event "INFO" "SCHED" "Ran Round Robin simulation (quantum=${quantum}, processes=${n})"
}
