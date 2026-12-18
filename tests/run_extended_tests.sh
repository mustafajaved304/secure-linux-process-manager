#!/usr/bin/env bash
# Extended test scenarios: CPU spike, child-process count, permission check, and live mkfifo IPC

set -u

SPM_ROOT="${SPM_ROOT:-$HOME/secure-pm}"
export SPM_ROOT

# shellcheck source=/dev/null
source "${SPM_ROOT}/lib/logger.sh"
# shellcheck source=/dev/null
source "${SPM_ROOT}/lib/detect.sh"
# shellcheck source=/dev/null
source "${SPM_ROOT}/lib/control.sh"
# shellcheck source=/dev/null
source "${SPM_ROOT}/lib/ipc.sh"

CHILD_PARENT_PID=""
CPU_TEST_PID=""
LISTENER_PID=""
declare -a SPAWNED_CHILDREN=()

cleanup() {
    for cpid in "${SPAWNED_CHILDREN[@]}"; do
        kill -9 "$cpid" 2>/dev/null || true
    done
    if [ -n "$CHILD_PARENT_PID" ] && kill -0 "$CHILD_PARENT_PID" 2>/dev/null; then
        kill -9 "$CHILD_PARENT_PID" 2>/dev/null || true
        wait "$CHILD_PARENT_PID" 2>/dev/null || true
    fi
    if [ -n "$CPU_TEST_PID" ] && kill -0 "$CPU_TEST_PID" 2>/dev/null; then
        kill -9 "$CPU_TEST_PID" 2>/dev/null || true
        wait "$CPU_TEST_PID" 2>/dev/null || true
    fi
    if [ -n "$LISTENER_PID" ] && kill -0 "$LISTENER_PID" 2>/dev/null; then
        kill "$LISTENER_PID" 2>/dev/null || true
        wait "$LISTENER_PID" 2>/dev/null || true
    fi
}
trap cleanup EXIT

load_thresholds

echo "=== A. Child-Process Count Test (Threshold=${MAX_CHILDREN}) ==="
sleep 20 &
CHILD_PARENT_PID=$!
spawn_total=$((MAX_CHILDREN + 2))
for ((i=1; i<=spawn_total; i++)); do
    (sleep 20) &
    SPAWNED_CHILDREN+=("$!")
done
# Re-parenting children under PPID 1 via subshell or checking current shell children:
# Note: background jobs started in this script have PPID=$$; we verify count_children on $$
actual_kids="$(count_children "$$")"
echo "Current shell child count: ${actual_kids} (threshold=${MAX_CHILDREN})"

echo ""
echo "=== B. Permission Denial Test on Non-Owned Process ==="
other_pid="$(ps -eo pid=,user= | awk -v me="$(id -un)" '$2 != me && $1 > 1 { print $1; exit }')"
if [ -n "$other_pid" ]; then
    if ! can_manage_pid "$other_pid"; then
        echo "Passed: denied managing non-owned PID ${other_pid}"
    fi
else
    echo "Skipped: no non-owned process found for current user"
fi

echo ""
echo "=== C. Live Named Pipe (mkfifo) IPC Test ==="
init_ipc_pipe
listen_ipc_alerts 1 > /tmp/spm_ipc_out_$$.txt &
LISTENER_PID=$!
sleep 0.3
send_ipc_alert "TEST_ALERT: High CPU detected on test worker"
wait "$LISTENER_PID" 2>/dev/null || true
LISTENER_PID=""
cat "/tmp/spm_ipc_out_$$.txt"
rm -f "/tmp/spm_ipc_out_$$.txt"

echo ""
echo "=== D. Controlled CPU Load Test (Brief Run) ==="
if command -v stress-ng >/dev/null 2>&1; then
    stress-ng --cpu 1 --timeout 3s >/dev/null 2>&1 &
    CPU_TEST_PID=$!
    echo "Started stress-ng CPU worker PID=${CPU_TEST_PID} for 3 seconds..."
    wait "$CPU_TEST_PID" 2>/dev/null || true
    CPU_TEST_PID=""
    echo "stress-ng worker completed cleanly."
else
    bash -c 'end=$((SECONDS + 3)); while [ "$SECONDS" -lt "$end" ]; do :; done' &
    CPU_TEST_PID=$!
    echo "Started fallback CPU loop PID=${CPU_TEST_PID} for 3 seconds..."
    wait "$CPU_TEST_PID" 2>/dev/null || true
    CPU_TEST_PID=""
    echo "Fallback CPU loop completed cleanly."
fi
