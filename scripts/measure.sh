#!/bin/zsh
# Measures what the release build costs while it runs, and compares it with the budgets in AGENTS.md.
# Run ./build.sh first. Takes about 40 seconds. Exits with an error when a budget is exceeded.
#
# Usage: scripts/measure.sh [--cpu <percent>] [--memory <MB>] [--seconds <n>] [-- <arguments for the app>]
#
# The default budgets are those for all 8 modules. For the 4 core modules:
#   scripts/measure.sh --cpu 0.15 --memory 18 -- -modules '(cpu, gpu, ram, ssd)'
#
# CPU is the average share of one core. Memory is the physical footprint, the figure Activity Monitor shows.
set -euo pipefail
cd "${0:A:h}/.."

CPU_BUDGET=0.25 MEMORY_BUDGET=22 SECONDS_MEASURED=30 SETTLE=6
while (( $# )); do
    case "$1" in
        --cpu) CPU_BUDGET=$2; shift 2 ;;
        --memory) MEMORY_BUDGET=$2; shift 2 ;;
        --seconds) SECONDS_MEASURED=$2; shift 2 ;;
        --) shift; break ;;
        *) echo "error: unknown option $1" >&2; exit 2 ;;
    esac
done

APP="build/Better Stats.app/Contents/MacOS/BetterStats"
[[ -x "$APP" ]] || { echo "error: run ./build.sh first" >&2; exit 2; }

"$APP" "$@" &
PID=$!
trap 'kill $PID 2>/dev/null || true' EXIT

# CPU time used so far, in seconds. ps prints it as minutes:seconds.
cpu_seconds() { ps -o time= -p $PID | awk -F: '{ total = 0; for (i = 1; i <= NF; i++) total = total * 60 + $i; print total }' }

sleep $SETTLE
BEFORE=$(cpu_seconds)
sleep $SECONDS_MEASURED
AFTER=$(cpu_seconds)
MEMORY=$(footprint -f bytes -p $PID | sed -n 's/.*Footprint: \([0-9]*\) B.*/\1/p' | head -1)
[[ -n "$BEFORE" && -n "$AFTER" && -n "$MEMORY" ]] || { echo "error: could not read the app's usage" >&2; exit 2; }

awk -v before=$BEFORE -v after=$AFTER -v seconds=$SECONDS_MEASURED -v bytes=$MEMORY \
    -v cpuBudget=$CPU_BUDGET -v memoryBudget=$MEMORY_BUDGET '
    function verdict(ok) { return ok ? "ok" : "OVER BUDGET" }
    BEGIN {
        cpu = 100 * (after - before) / seconds
        memory = bytes / 1048576
        printf "CPU     %5.2f %%   budget %s %%   %s\n", cpu, cpuBudget, verdict(cpu <= cpuBudget)
        printf "Memory  %5.1f MB  budget %s MB  %s\n", memory, memoryBudget, verdict(memory <= memoryBudget)
        exit !(cpu <= cpuBudget && memory <= memoryBudget)
    }'
