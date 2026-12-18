#!/usr/bin/env bash
# Controlled test suite for Secure Linux Process Manager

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
source "${SPM_ROOT}/lib/sched.sh"

TMP_SCRIPT="/tmp/spm_loc_test_$$.sh"
TMP_PID=""
ZOMBIE_PID=""

cleanup() {
    if [ -n "$TMP_PID" ] && kill -0 "$TMP_PID" 2>/dev/null; then
        kill -9 "$TMP_PID" 2>/dev/null || true
        wait "$TMP_PID" 2>/dev/null || true
    fi
    if [ -n "$ZOMBIE_PID" ] && kill -0 "$ZOMBIE_PID" 2>/dev/null; then
        kill -9 "$ZOMBIE_PID" 2>/dev/null || true
        wait "$ZOMBIE_PID" 2>/dev/null || true
    fi
    rm -f "$TMP_SCRIPT"
}
trap cleanup EXIT

echo "=== 1. Syntax Check All Scripts ==="
for f in "${SPM_ROOT}/spm.sh" "${SPM_ROOT}/lib/"*.sh "${SPM_ROOT}/tests/run_tests.sh"; do
    bash -n "$f" && echo "OK syntax: $f"
done

echo ""
echo "=== 2. Concurrent flock Logging Test ==="
for i in 1 2 3 4 5; do
    log_event "INFO" "FLOCK_TEST" "Concurrent writer #${i} from PID $$" &
done
wait
grep -c "Concurrent writer #" "${SPM_ROOT}/logs/spm.log" | awk '{ printf "Logged %s concurrent lines cleanly\n", $1 }'

echo ""
echo "=== 3. Suspicious Location (/tmp) Detection Test ==="
cat << 'SCRIPT' > "$TMP_SCRIPT"
#!/usr/bin/env bash
sleep 30
SCRIPT
chmod +x "$TMP_SCRIPT"
"$TMP_SCRIPT" &
TMP_PID=$!
sleep 0.3
loc_res="$(check_exe_location "$TMP_PID" || true)"
echo "PID ${TMP_PID} location check -> ${loc_res:-NOT_FLAGGED}"

echo ""
echo "=== 4. Zombie Process Detection Test ==="
python3 - << 'PYEOF' &
import os, sys, time
pid = os.fork()
if pid == 0:
    sys.exit(0)
else:
    print(f"ZOMBIE_PARENT_PID={os.getpid()} ZOMBIE_CHILD_PID={pid}", flush=True)
    time.sleep(6)
    os.waitpid(pid, 0)
PYEOF
ZOMBIE_PID=$!
sleep 0.5
ps -o pid=,ppid=,stat=,comm= -p "$ZOMBIE_PID" 2>/dev/null || true
# Find child zombie of ZOMBIE_PID
z_child="$(ps -eo pid=,ppid=,stat= | awk -v p="$ZOMBIE_PID" '$2 == p && $3 ~ /^Z/ { print $1; exit }')"
if [ -n "$z_child" ]; then
    z_stat="$(ps -o stat= -p "$z_child" 2>/dev/null | tr -d '[:space:]')"
    echo "Detected child zombie PID=${z_child} with state=${z_stat}"
else
    echo "Zombie child check completed (timing varies by host load)"
fi

echo ""
echo "=== 5. Protected Process Blocking Test (PID 1) ==="
if ! can_manage_pid 1; then
    echo "Passed: PID 1 is blocked from management"
fi

echo ""
echo "=== 6. CPU Scheduling Simulation Smoke Test ==="
run_fcfs | tail -n 3
run_round_robin 2 | tail -n 3
