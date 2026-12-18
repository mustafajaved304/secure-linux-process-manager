#!/usr/bin/env bash
# Secure Linux Process Manager - Main Entry Point

set -u

SPM_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export SPM_ROOT

# shellcheck source=/dev/null
source "${SPM_ROOT}/lib/logger.sh"
# shellcheck source=/dev/null
source "${SPM_ROOT}/lib/monitor.sh"
# shellcheck source=/dev/null
source "${SPM_ROOT}/lib/detect.sh"
# shellcheck source=/dev/null
source "${SPM_ROOT}/lib/control.sh"
# shellcheck source=/dev/null
source "${SPM_ROOT}/lib/ipc.sh"
# shellcheck source=/dev/null
source "${SPM_ROOT}/lib/sched.sh"

pause_prompt() {
    echo ""
    printf "Press Enter to continue..."
    read -r _
}

main_menu() {
    init_logger
    init_ipc_pipe
    log_event "INFO" "MAIN" "Started Secure Process Manager CLI"

    while true; do
        clear 2>/dev/null || true
        echo "=========================================================="
        echo "  Secure Linux Process Manager & Threat Detector (SPM)"
        echo "  User: $(id -un) | Host: $(hostname) | Root: ${SPM_ROOT}"
        echo "=========================================================="
        echo "  1) Monitor Processes (All)"
        echo "  2) Monitor Special Processes (Zombie / Stopped / BG)"
        echo "  3) Inspect Process Details (/proc/PID)"
        echo "  4) Run Rule-Based Threat Scan"
        echo "  5) Terminate Process (Confirmed + Protected Check)"
        echo "  6) Change Process Priority / Nice (Confirmed)"
        echo "  7) Start Whitelisted Program"
        echo "  8) Send Test Alert via Named Pipe (IPC)"
        echo "  9) Generate Security & Activity Report"
        echo " 10) CPU Scheduling Simulator (FCFS & Round Robin)"
        echo " 11) View Recent Log Entries"
        echo "  0) Exit"
        echo "=========================================================="
        printf "Select an option [0-11]: "
        read -r choice

        case "$choice" in
            1)
                list_processes all
                pause_prompt
                ;;
            2)
                list_processes special
                pause_prompt
                ;;
            3)
                printf "Enter PID: "
                read -r pid_in
                show_process_details "$pid_in"
                pause_prompt
                ;;
            4)
                run_threat_scan
                pause_prompt
                ;;
            5)
                printf "Enter target PID: "
                read -r pid_in
                printf "Signal [SIGTERM/SIGKILL] (default SIGTERM): "
                read -r sig_in
                terminate_process_confirmed "$pid_in" "${sig_in:-SIGTERM}"
                pause_prompt
                ;;
            6)
                printf "Enter target PID: "
                read -r pid_in
                printf "New nice value (-20 to 19): "
                read -r nice_in
                renice_process_confirmed "$pid_in" "$nice_in"
                pause_prompt
                ;;
            7)
                echo "Whitelisted binaries:"
                cat "${SPM_ROOT}/config/whitelist.list" 2>/dev/null || true
                printf "Enter full path to whitelisted binary: "
                read -r bin_in
                printf "Optional arguments (space-separated): "
                read -r args_in
                # Split arguments safely into an array without eval
                read -r -a arg_arr <<< "$args_in"
                start_whitelisted_program "$bin_in" "${arg_arr[@]}"
                pause_prompt
                ;;
            8)
                printf "Enter alert message to send over FIFO: "
                read -r msg_in
                if send_ipc_alert "$msg_in"; then
                    echo "Alert sent to FIFO."
                else
                    echo "No active FIFO listener; alert recorded in log."
                fi
                pause_prompt
                ;;
            9)
                out_file="$(generate_report)"
                echo "Report generated: ${out_file}"
                pause_prompt
                ;;
            10)
                run_fcfs
                echo ""
                printf "Enter Round Robin time quantum (default 2): "
                read -r q_in
                run_round_robin "${q_in:-2}"
                pause_prompt
                ;;
            11)
                tail -n 30 "${SPM_ROOT}/logs/spm.log" 2>/dev/null || true
                pause_prompt
                ;;
            0)
                log_event "INFO" "MAIN" "Exited Secure Process Manager CLI"
                echo "Goodbye."
                exit 0
                ;;
            *)
                echo "Invalid choice. Please enter a number from 0 to 11."
                pause_prompt
                ;;
        esac
    done
}

main_menu
