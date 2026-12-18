Secure Linux Process Manager & Threat Detection System (SPM)

A modular Operating Systems and security engineering project developed on Kali Linux (`~/secure-pm`). SPM pairs a Bash-based process monitor, rule-based threat detector, access-controlled process manager, IPC/locking subsystem, and CPU scheduling simulator with a single-file interactive web dashboard (`web/index.html`).

> **Repository:** `https://github.com/mustafajaved304/secure-linux-process-manager`  
> **Target OS:** Linux (tested on Kali Linux, Bash 5.x, `/proc` filesystem)

---

## Table of Contents

1. [Features & OS Concepts](#features--os-concepts)
2. [Project Structure](#project-structure)
3. [Prerequisites](#prerequisites)
4. [Installation](#installation)
5. [Configuration Files](#configuration-files)
6. [Usage Guide (CLI & Web Dashboard)](#usage-guide-cli--web-dashboard)
7. [Threat Detection Rules & Classifications](#threat-detection-rules--classifications)
8. [Testing & Verification](#testing--verification)
9. [Publishing the Web Dashboard (GitHub Pages)](#publishing-the-web-dashboard-github-pages)
10. [Troubleshooting](#troubleshooting)
11. [Security & Ethics Notice](#security--ethics-notice)
12. [Git Workflow](#git-workflow)

---

## Features & OS Concepts

- **Process Monitoring (`lib/monitor.sh`):** Enumerates active processes (PID, PPID, user, state, `%CPU`, `%MEM`), flags `ZOMBIE`, `STOPPED`, and background processes, and inspects `/proc/<PID>` metadata.
- **Rule-Based Threat Detection (`lib/detect.sh`):** Runs six checks with configurable thresholds, tracks repeat offenders in `logs/history.log`, and classifies findings as `Suspicious` or `Needs Investigation`.
- **Controlled Process & Access Management (`lib/control.sh`):** Validates operator authorization (`authorized_users.list`) and ownership, blocks protected targets (`protected.list`), launches only approved binaries (`whitelist.list`) without `eval`, and requires explicit `YES` confirmation before `kill` or `renice`.
- **Concurrency & IPC (`lib/logger.sh`, `lib/ipc.sh`):** Uses `flock` file locking to prevent interleaved log lines under parallel writers and `mkfifo` (`logs/alerts.fifo`) with timeout protection so producers do not block if no reader is attached.
- **CPU Scheduling Simulator (`lib/sched.sh`):** Simulates First-Come, First-Served (FCFS) and Round Robin (custom quantum) scheduling with waiting time, turnaround time, averages, and ASCII Gantt charts.
- **Interactive Web Dashboard (`web/index.html`):** Single-file UI for visual demonstrations, threshold experimentation, scheduling inspection, and client-side `.TXT`/`.JSON` report exports.

---

## Project Structure

```text
secure-pm/
├── spm.sh                      # Interactive CLI entry point & menu
├── README.md                   # Project documentation
├── .gitignore                  # Excludes runtime logs, FIFOs, locks, and generated reports
├── config/
│   ├── thresholds.conf           # CPU, memory, child-count, and detection thresholds
│   ├── protected.list            # Protected PIDs/names blocked from control actions
│   ├── whitelist.list            # Approved executable paths for controlled launch
│   └── authorized_users.list     # Linux usernames permitted to run control actions
├── lib/
│   ├── logger.sh                 # flock-protected logging & report generator
│   ├── monitor.sh                # Process listing & /proc/<PID> inspection
│   ├── detect.sh                 # 6-rule threat scanner & history scoring
│   ├── control.sh                # Auth, whitelist launch, confirmed kill/renice
│   ├── ipc.sh                    # Named pipe (mkfifo) producer & listener
│   └── sched.sh                  # FCFS & Round Robin simulator with Gantt charts
├── tests/
│   ├── run_tests.sh              # Syntax, flock, /tmp binary, zombie, PID 1, sched tests
│   └── run_extended_tests.sh     # Child count, permission denial, live FIFO, CPU load
├── web/
│   └── index.html                # Responsive single-file dashboard
├── logs/                       # Runtime logs, lock files, and alerts.fifo (gitignored)
└── reports/                    # Generated security reports (gitignored)
PrerequisitesOperating System: Kali Linux or another Linux distribution with /proc mounted.Shell & Core Utilities: bash (4.3+ for local -n namerefs), awk, grep, ps, mkfifo, flock, readlink, kill, renice.Optional Tools:python3 (used in test scripts and optional http.server hosting)stress-ng (optional CPU load generator in tests/run_extended_tests.sh; falls back to a Bash loop if absent)shellcheck (optional static analysis for Bash scripts)Installation1. Clone the RepositoryBashgit clone [https://github.com/mustafajaved304/secure-linux-process-manager.git](https://github.com/mustafajaved304/secure-linux-process-manager.git) ~/secure-pm
cd ~/secure-pm
2. Set File PermissionsBashchmod 750 spm.sh lib/*.sh tests/*.sh
mkdir -p logs reports web
chmod 644 config/* web/index.html 2>/dev/null || true
3. Authorize Your Operator AccountAdd your Linux username (for example, mustafa) to config/authorized_users.list:Bashwhoami >> config/authorized_users.list
sort -u config/authorized_users.list -o config/authorized_users.list
4. Verify SyntaxBashfor f in spm.sh lib/*.sh tests/*.sh; do
    bash -n "$f" && echo "OK: $f"
done
Configuration FilesFilePurposeExample / Notesconfig/thresholds.confSets numeric cutoffs for CPU %, memory %, child count, and repeat-flag rulesTune before running stress testsconfig/protected.listPrevents kill/renice on critical PIDs or process namesKeep PID 1 and core init/system entries protectedconfig/whitelist.listAllowlist of full executable paths for menu option 7Add only verified system/lab binariesconfig/authorized_users.listControls which users pass operator authorization checksOne username per lineUsage Guide (CLI & Web Dashboard)Interactive CLI (spm.sh)Bashcd ~/secure-pm
./spm.sh
Main menu capabilities:1–3: List all processes, filter special states (ZOMBIE / STOPPED / background), and inspect /proc/<PID>.4: Run the 6-rule threat scan and log findings.5–7: Terminate a process (SIGTERM/SIGKILL), change nice priority with explicit YES confirmation, or launch a whitelisted binary.8–9: Send a test alert over logs/alerts.fifo and generate a timestamped report in reports/.10–11: Run FCFS and Round Robin simulations with Gantt charts, or tail logs/spm.log.Web Dashboard (web/index.html)Desktop browser: Open file:///home/<user>/secure-pm/web/index.html or run:Bashxdg-open ~/secure-pm/web/index.html 2>/dev/null || firefox ~/secure-pm/web/index.html &
Remote / headless VM access:Bashcd ~/secure-pm/web
python3 -m http.server 8080
Then open http://<kali-ip>:8080 in your browser.Threat Detection Rules & ClassificationsSustained High CPU: Multi-sample CPU calculation via /proc/<PID>/stat against configured thresholds.High Memory Usage: Flags processes exceeding memory limits.Suspicious / Deleted Executable Path: Inspects readlink /proc/<PID>/exe for /tmp, /dev/shm, or deleted binaries.Zombie State (Z): Detects unreaped child processes.Excessive Child Processes: Flags spawning bursts against MAX_CHILDREN.Repeated Historical Flags: Escalates processes seen repeatedly in logs/history.log.Findings are grouped into Suspicious (immediate attention/review) and Needs Investigation (contextual/secondary indicators).Testing & VerificationCore Test SuiteBashcd ~/secure-pm
./tests/run_tests.sh
Covers script syntax checks, concurrent flock logging, /tmp script detection, zombie child detection, PID 1 protection, and FCFS/Round Robin smoke checks.Extended Test SuiteBashcd ~/secure-pm
./tests/run_extended_tests.sh
Covers child-process counting, permission denial on non-owned processes, live mkfifo IPC round-trip delivery, and a short CPU load test.Generate a Report SnapshotBashcd ~/secure-pm
bash -c 'source lib/logger.sh && init_logger && generate_report'
ls -lt reports/ | head -n 5
Publishing the Web Dashboard (GitHub Pages)Open https://github.com/mustafajaved304/secure-linux-process-manager.Go to Settings → Pages.Under Build and deployment, select your branch (main) and save.Note that because the dashboard lives at web/index.html rather than the repository root, visitors will access it at /web/index.html (or you can add a root redirect/workflow if you want a root URL).TroubleshootingPermission denied on spm.sh or scripts: Re-run chmod 750 spm.sh lib/*.sh tests/*.sh.Control action rejected: Confirm your username is in config/authorized_users.list, you own the target PID (or have appropriate privileges), and the PID is not in config/protected.list.FIFO alert reports no active reader: Start a listener in a second terminal (source lib/ipc.sh && listen_ipc_alerts) before sending alerts.git push authentication error: Use a GitHub Personal Access Token (PAT) over HTTPS or configure an SSH key (git@github.com:...).Security & Ethics NoticeThis project is intended for educational Operating Systems coursework and authorized lab/VM experimentation. Do not run CPU stress tests or process-termination actions against production systems or processes you are not authorized to manage.Git WorkflowBashcd ~/secure-pm
git status
git add .
git commit -m "Describe your changes"
git push

To write this to `~/secure-pm/README.md` and push it to GitHub:

```bash
cd ~/secure-pm
cat << 'EOF' > README.md
# Secure Linux Process Manager & Threat Detection System (SPM)

A modular Operating Systems and security engineering project developed on Kali Linux (`~/secure-pm`). SPM pairs a Bash-based process monitor, rule-based threat detector, access-controlled process manager, IPC/locking subsystem, and CPU scheduling simulator with a single-file interactive web dashboard (`web/index.html`).

> **Repository:** `https://github.com/mustafajaved304/secure-linux-process-manager`  
> **Target OS:** Linux (tested on Kali Linux, Bash 5.x, `/proc` filesystem)

---

## Table of Contents

1. [Features & OS Concepts](#features--os-concepts)
2. [Project Structure](#project-structure)
3. [Prerequisites](#prerequisites)
4. [Installation](#installation)
5. [Configuration Files](#configuration-files)
6. [Usage Guide (CLI & Web Dashboard)](#usage-guide-cli--web-dashboard)
7. [Threat Detection Rules & Classifications](#threat-detection-rules--classifications)
8. [Testing & Verification](#testing--verification)
9. [Publishing the Web Dashboard (GitHub Pages)](#publishing-the-web-dashboard-github-pages)
10. [Troubleshooting](#troubleshooting)
11. [Security & Ethics Notice](#security--ethics-notice)
12. [Git Workflow](#git-workflow)

---

## Features & OS Concepts

- **Process Monitoring (`lib/monitor.sh`):** Enumerates active processes (PID, PPID, user, state, `%CPU`, `%MEM`), flags `ZOMBIE`, `STOPPED`, and background processes, and inspects `/proc/<PID>` metadata.
- **Rule-Based Threat Detection (`lib/detect.sh`):** Runs six checks with configurable thresholds, tracks repeat offenders in `logs/history.log`, and classifies findings as `Suspicious` or `Needs Investigation`.
- **Controlled Process & Access Management (`lib/control.sh`):** Validates operator authorization (`authorized_users.list`) and ownership, blocks protected targets (`protected.list`), launches only approved binaries (`whitelist.list`) without `eval`, and requires explicit `YES` confirmation before `kill` or `renice`.
- **Concurrency & IPC (`lib/logger.sh`, `lib/ipc.sh`):** Uses `flock` file locking to prevent interleaved log lines under parallel writers and `mkfifo` (`logs/alerts.fifo`) with timeout protection so producers do not block if no reader is attached.
- **CPU Scheduling Simulator (`lib/sched.sh`):** Simulates First-Come, First-Served (FCFS) and Round Robin (custom quantum) scheduling with waiting time, turnaround time, averages, and ASCII Gantt charts.
- **Interactive Web Dashboard (`web/index.html`):** Single-file UI for visual demonstrations, threshold experimentation, scheduling inspection, and client-side `.TXT`/`.JSON` report exports.

---

## Project Structure

```text
secure-pm/
├── spm.sh                      # Interactive CLI entry point & menu
├── README.md                   # Project documentation
├── .gitignore                  # Excludes runtime logs, FIFOs, locks, and generated reports
├── config/
│   ├── thresholds.conf           # CPU, memory, child-count, and detection thresholds
│   ├── protected.list            # Protected PIDs/names blocked from control actions
│   ├── whitelist.list            # Approved executable paths for controlled launch
│   └── authorized_users.list     # Linux usernames permitted to run control actions
├── lib/
│   ├── logger.sh                 # flock-protected logging & report generator
│   ├── monitor.sh                # Process listing & /proc/<PID> inspection
│   ├── detect.sh                 # 6-rule threat scanner & history scoring
│   ├── control.sh                # Auth, whitelist launch, confirmed kill/renice
│   ├── ipc.sh                    # Named pipe (mkfifo) producer & listener
│   └── sched.sh                  # FCFS & Round Robin simulator with Gantt charts
├── tests/
│   ├── run_tests.sh              # Syntax, flock, /tmp binary, zombie, PID 1, sched tests
│   └── run_extended_tests.sh     # Child count, permission denial, live FIFO, CPU load
├── web/
│   └── index.html                # Responsive single-file dashboard
├── logs/                       # Runtime logs, lock files, and alerts.fifo (gitignored)
└── reports/                    # Generated security reports (gitignored)
PrerequisitesOperating System: Kali Linux or another Linux distribution with /proc mounted.Shell & Core Utilities: bash (4.3+ for local -n namerefs), awk, grep, ps, mkfifo, flock, readlink, kill, renice.Optional Tools:python3 (used in test scripts and optional http.server hosting)stress-ng (optional CPU load generator in tests/run_extended_tests.sh; falls back to a Bash loop if absent)shellcheck (optional static analysis for Bash scripts)Installation1. Clone the RepositoryBashgit clone [https://github.com/mustafajaved304/secure-linux-process-manager.git](https://github.com/mustafajaved304/secure-linux-process-manager.git) ~/secure-pm
cd ~/secure-pm
2. Set File PermissionsBashchmod 750 spm.sh lib/*.sh tests/*.sh
mkdir -p logs reports web
chmod 644 config/* web/index.html 2>/dev/null || true
3. Authorize Your Operator AccountAdd your Linux username (for example, mustafa) to config/authorized_users.list:Bashwhoami >> config/authorized_users.list
sort -u config/authorized_users.list -o config/authorized_users.list
4. Verify SyntaxBashfor f in spm.sh lib/*.sh tests/*.sh; do
    bash -n "$f" && echo "OK: $f"
done
Configuration FilesFilePurposeExample / Notesconfig/thresholds.confSets numeric cutoffs for CPU %, memory %, child count, and repeat-flag rulesTune before running stress testsconfig/protected.listPrevents kill/renice on critical PIDs or process namesKeep PID 1 and core init/system entries protectedconfig/whitelist.listAllowlist of full executable paths for menu option 7Add only verified system/lab binariesconfig/authorized_users.listControls which users pass operator authorization checksOne username per lineUsage Guide (CLI & Web Dashboard)Interactive CLI (spm.sh)Bashcd ~/secure-pm
./spm.sh
Main menu capabilities:1–3: List all processes, filter special states (ZOMBIE / STOPPED / background), and inspect /proc/<PID>.4: Run the 6-rule threat scan and log findings.5–7: Terminate a process (SIGTERM/SIGKILL), change nice priority with explicit YES confirmation, or launch a whitelisted binary.8–9: Send a test alert over logs/alerts.fifo and generate a timestamped report in reports/.10–11: Run FCFS and Round Robin simulations with Gantt charts, or tail logs/spm.log.Web Dashboard (web/index.html)Desktop browser: Open file:///home/<user>/secure-pm/web/index.html or run:Bashxdg-open ~/secure-pm/web/index.html 2>/dev/null || firefox ~/secure-pm/web/index.html &
Remote / headless VM access:Bashcd ~/secure-pm/web
python3 -m http.server 8080
Then open http://<kali-ip>:8080 in your browser.Threat Detection Rules & ClassificationsSustained High CPU: Multi-sample CPU calculation via /proc/<PID>/stat against configured thresholds.High Memory Usage: Flags processes exceeding memory limits.Suspicious / Deleted Executable Path: Inspects readlink /proc/<PID>/exe for /tmp, /dev/shm, or deleted binaries.Zombie State (Z): Detects unreaped child processes.Excessive Child Processes: Flags spawning bursts against MAX_CHILDREN.Repeated Historical Flags: Escalates processes seen repeatedly in logs/history.log.Findings are grouped into Suspicious (immediate attention/review) and Needs Investigation (contextual/secondary indicators).Testing & VerificationCore Test SuiteBashcd ~/secure-pm
./tests/run_tests.sh
Covers script syntax checks, concurrent flock logging, /tmp script detection, zombie child detection, PID 1 protection, and FCFS/Round Robin smoke checks.Extended Test SuiteBashcd ~/secure-pm
./tests/run_extended_tests.sh
Covers child-process counting, permission denial on non-owned processes, live mkfifo IPC round-trip delivery, and a short CPU load test.Generate a Report SnapshotBashcd ~/secure-pm
bash -c 'source lib/logger.sh && init_logger && generate_report'
ls -lt reports/ | head -n 5
Publishing the Web Dashboard (GitHub Pages)Open https://github.com/mustafajaved304/secure-linux-process-manager.Go to Settings → Pages.Under Build and deployment, select your branch (main) and save.Note that because the dashboard lives at web/index.html rather than the repository root, visitors will access it at /web/index.html (or you can add a root redirect/workflow if you want a root URL).TroubleshootingPermission denied on spm.sh or scripts: Re-run chmod 750 spm.sh lib/*.sh tests/*.sh.Control action rejected: Confirm your username is in config/authorized_users.list, you own the target PID (or have appropriate privileges), and the PID is not in config/protected.list.FIFO alert reports no active reader: Start a listener in a second terminal (source lib/ipc.sh && listen_ipc_alerts) before sending alerts.git push authentication error: Use a GitHub Personal Access Token (PAT) over HTTPS or configure an SSH key (git@github.com:...).Security & Ethics NoticeThis project is intended for educational Operating Systems coursework and authorized lab/VM experimentation. Do not run CPU stress tests or process-termination actions against production systems or processes you are not authorized to manage.Git WorkflowBashcd ~/secure-pm
git status
git add .
git commit -m "Describe your changes"
git push
EOFgit add README.mdgit commit -m "Add detailed README with installation, usage, and testing guide"git push
