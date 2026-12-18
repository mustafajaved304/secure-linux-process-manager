#!/usr/bin/env bash
# Shared logging and reporting module using flock

SPM_ROOT="${SPM_ROOT:-$HOME/secure-pm}"
LOG_FILE="${SPM_ROOT}/logs/spm.log"
LOCK_FILE="${SPM_ROOT}/logs/.spm.log.lock"
REPORT_DIR="${SPM_ROOT}/reports"

init_logger() {
    mkdir -p "${SPM_ROOT}/logs" "${REPORT_DIR}"
    touch "${LOG_FILE}" "${LOCK_FILE}"
    chmod 640 "${LOG_FILE}" "${LOCK_FILE}" 2>/dev/null || true
}

log_event() {
    local level="${1:-INFO}"
    local module="${2:-CORE}"
    local message="${3:-}"
    local actor
    actor="$(id -un 2>/dev/null || echo "unknown")"
    local timestamp
    timestamp="$(date '+%Y-%m-%d %H:%M:%S')"

    init_logger
    {
        flock -x 200
        printf '%s | %-7s | %-10s | user=%s | %s\n' \
            "$timestamp" "$level" "$module" "$actor" "$message" >> "$LOG_FILE"
    } 200>"$LOCK_FILE"
}

generate_report() {
    init_logger
    local report_file="${REPORT_DIR}/spm_report_$(date '+%Y%m%d_%H%M%S').txt"
    {
        echo "=========================================="
        echo "Secure Process Manager - Security & Activity Report"
        echo "Generated: $(date '+%Y-%m-%d %H:%M:%S')"
        echo "=========================================="
        echo ""
        echo "[Alert Count by Severity]"
        awk -F'|' '/ALERT/ { gsub(/^[ \t]+|[ \t]+$/, "", $5); count[$5]++ } END { for (k in count) printf "  %s: %d\n", k, count[k] }' "$LOG_FILE" 2>/dev/null || true
        echo ""
        echo "[Recent Log Entries (Last 25)]"
        tail -n 25 "$LOG_FILE"
    } > "$report_file"
    echo "$report_file"
}
