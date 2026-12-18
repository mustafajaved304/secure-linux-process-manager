#!/usr/bin/env bash
# Secure process management and access control module

SPM_ROOT="${SPM_ROOT:-$HOME/secure-pm}"
# shellcheck source=/dev/null
source "${SPM_ROOT}/lib/logger.sh"

is_authorized_operator() {
    local current_user
    current_user="$(id -un 2>/dev/null || echo "")"
    if [ "$current_user" = "root" ] || [ "$(id -u)" -eq 0 ]; then
        return 0
    fi

    local auth_file="${SPM_ROOT}/config/authorized_users.list"
    if [ -r "$auth_file" ]; then
        while IFS= read -r u; do
            u="${u//[[:space:]]/}"
            [ -z "$u" ] && continue
            if [ "$u" = "$current_user" ]; then
                return 0
            fi
        done < "$auth_file"
    fi
    return 1
}

get_proc_owner() {
    local pid="$1"
    ps -o user= -p "$pid" 2>/dev/null | awk '{$1=$1; print}'
}

get_proc_name() {
    local pid="$1"
    ps -o comm= -p "$pid" 2>/dev/null | awk '{$1=$1; print}'
}

is_protected_proc() {
    local pid="$1"
    local pname
    pname="$(get_proc_name "$pid")"
    [ -z "$pname" ] && return 1

    local prot_file="${SPM_ROOT}/config/protected.list"
    if [ -r "$prot_file" ]; then
        while IFS= read -r p; do
            p="${p//[[:space:]]/}"
            [ -z "$p" ] && continue
            if [ "$pname" = "$p" ]; then
                return 0
            fi
        done < "$prot_file"
    fi
    return 1
}

can_manage_pid() {
    local pid="$1"
    if [ -z "$pid" ] || [[ ! "$pid" =~ ^[0-9]+$ ]] || [ ! -d "/proc/${pid}" ]; then
        echo "Invalid or non-existent PID: ${pid}"
        return 1
    fi

    if is_protected_proc "$pid"; then
        local pname
        pname="$(get_proc_name "$pid")"
        echo "Blocked: PID ${pid} (${pname}) is in protected.list."
        log_event "WARN" "CONTROL" "Blocked action on protected PID=${pid} cmd=${pname}"
        return 1
    fi

    local current_user proc_owner
    current_user="$(id -un 2>/dev/null || echo "")"
    proc_owner="$(get_proc_owner "$pid")"

    if [ "$current_user" = "root" ] || [ "$(id -u)" -eq 0 ]; then
        return 0
    fi

    if ! is_authorized_operator; then
        echo "Denied: user '${current_user}' is not in authorized_users.list."
        log_event "WARN" "CONTROL" "Unauthorized operator '${current_user}' tried to manage PID=${pid}"
        return 1
    fi

    if [ -n "$proc_owner" ] && [ "$proc_owner" != "$current_user" ]; then
        echo "Denied: PID ${pid} is owned by '${proc_owner}', not '${current_user}'."
        log_event "WARN" "CONTROL" "User '${current_user}' denied managing PID=${pid} owned by '${proc_owner}'"
        return 1
    fi

    return 0
}

terminate_process_confirmed() {
    local pid="$1"
    local sig="${2:-SIGTERM}"
    can_manage_pid "$pid" || return 1

    case "$sig" in
        SIGTERM|TERM|15|SIGKILL|KILL|9) ;;
        *)
            echo "Unsupported signal '${sig}'. Use SIGTERM or SIGKILL."
            return 1
            ;;
    esac

    local pname
    pname="$(get_proc_name "$pid")"
    echo "Target: PID=${pid}, CMD=${pname}, Signal=${sig}"
    printf "Type YES to confirm terminating PID %s: " "$pid"
    local ans
    read -r ans

    if [ "$ans" != "YES" ]; then
        echo "Cancelled. Process was not terminated."
        log_event "INFO" "CONTROL" "Cancelled termination of PID=${pid} (${pname})"
        return 1
    fi

    if kill -s "$sig" "$pid" 2>/dev/null; then
        echo "Sent ${sig} to PID ${pid} (${pname})."
        log_event "INFO" "CONTROL" "Terminated PID=${pid} (${pname}) with ${sig}"
    else
        echo "Failed to send ${sig} to PID ${pid} (check permissions)."
        log_event "WARN" "CONTROL" "Failed to signal PID=${pid} (${pname}) with ${sig}"
        return 1
    fi
}

renice_process_confirmed() {
    local pid="$1"
    local new_nice="$2"
    can_manage_pid "$pid" || return 1

    if [[ ! "$new_nice" =~ ^-?[0-9]+$ ]] || [ "$new_nice" -lt -20 ] || [ "$new_nice" -gt 19 ]; then
        echo "Nice value must be an integer between -20 and 19."
        return 1
    fi

    local pname
    pname="$(get_proc_name "$pid")"
    printf "Type YES to set nice=%s on PID %s (%s): " "$new_nice" "$pid" "$pname"
    local ans
    read -r ans

    if [ "$ans" != "YES" ]; then
        echo "Cancelled. Priority unchanged."
        log_event "INFO" "CONTROL" "Cancelled renice of PID=${pid} (${pname}) to ${new_nice}"
        return 1
    fi

    if renice -n "$new_nice" -p "$pid" >/dev/null 2>&1; then
        echo "Updated nice value of PID ${pid} (${pname}) to ${new_nice}."
        log_event "INFO" "CONTROL" "Reniced PID=${pid} (${pname}) to nice=${new_nice}"
    else
        echo "Failed to renice PID ${pid} (lowering nice below 0 usually requires sudo/root)."
        log_event "WARN" "CONTROL" "Failed renice PID=${pid} (${pname}) to ${new_nice}"
        return 1
    fi
}

start_whitelisted_program() {
    local bin_path="$1"
    shift
    local args=("$@")

    if [ -z "$bin_path" ] || [ ! -x "$bin_path" ]; then
        echo "Executable not found or not executable: ${bin_path}"
        return 1
    fi

    local allowed=0
    local wl_file="${SPM_ROOT}/config/whitelist.list"
    if [ -r "$wl_file" ]; then
        while IFS= read -r entry; do
            entry="${entry//[[:space:]]/}"
            [ -z "$entry" ] && continue
            if [ "$bin_path" = "$entry" ]; then
                allowed=1
                break
            fi
        done < "$wl_file"
    fi

    if [ "$allowed" -ne 1 ]; then
        echo "Blocked: '${bin_path}' is not in config/whitelist.list."
        log_event "WARN" "CONTROL" "Blocked start of non-whitelisted program '${bin_path}'"
        return 1
    fi

    "$bin_path" "${args[@]}" &
    local new_pid=$!
    echo "Started '${bin_path}' with PID ${new_pid}."
    log_event "INFO" "CONTROL" "Started whitelisted program '${bin_path}' (PID=${new_pid})"
}
