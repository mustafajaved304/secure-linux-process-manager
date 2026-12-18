#!/usr/bin/env bash
# Inter-process communication module using a named pipe (mkfifo)

SPM_ROOT="${SPM_ROOT:-$HOME/secure-pm}"
FIFO_PATH="${SPM_ROOT}/logs/alerts.fifo"
# shellcheck source=/dev/null
source "${SPM_ROOT}/lib/logger.sh"

init_ipc_pipe() {
    mkdir -p "${SPM_ROOT}/logs"
    if [ ! -p "$FIFO_PATH" ]; then
        rm -f "$FIFO_PATH"
        mkfifo "$FIFO_PATH"
        chmod 660 "$FIFO_PATH" 2>/dev/null || true
        log_event "INFO" "IPC" "Created named pipe at ${FIFO_PATH}"
    fi
}

send_ipc_alert() {
    local message="$1"
    [ -z "$message" ] && return 1
    init_ipc_pipe

    # Use a short timeout in a subshell so a missing reader never hangs the caller
    (
        exec 3>"$FIFO_PATH"
        printf '%s | %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$message" >&3
        exec 3>&-
    ) 2>/dev/null &
    local writer_pid=$!
    sleep 0.2
    if kill -0 "$writer_pid" 2>/dev/null; then
        kill "$writer_pid" 2>/dev/null || true
        wait "$writer_pid" 2>/dev/null || true
        log_event "WARN" "IPC" "No active FIFO reader; alert logged directly: ${message}"
        return 1
    fi
    wait "$writer_pid" 2>/dev/null || true
    return 0
}

listen_ipc_alerts() {
    local max_messages="${1:-0}"
    init_ipc_pipe
    echo "Listening for IPC alerts on ${FIFO_PATH} (Ctrl+C to stop)..."
    log_event "INFO" "IPC" "Started FIFO alert listener"

    local count=0
    while IFS= read -r line < "$FIFO_PATH"; do
        [ -z "$line" ] && continue
        echo "[IPC ALERT] ${line}"
        log_event "ALERT" "IPC" "Received via FIFO: ${line}"
        count=$((count + 1))
        if [ "$max_messages" -gt 0 ] && [ "$count" -ge "$max_messages" ]; then
            break
        fi
    done
}
