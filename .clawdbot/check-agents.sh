#!/usr/bin/env bash
# check-agents.sh â€?Agent Free health check (multi-repo, Gitee native)
# Cron: every 10 minutes via OpenClaw
# This shell script mirrors check-agents.ps1 for cross-platform use

set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REGISTRY="$SCRIPT_DIR/active-tasks.json"
TIMESTAMP=$(date "+%Y-%m-%d %H:%M:%S %z")

echo "=== Agent Free Health Check â€?$TIMESTAMP ==="

if [ ! -f "$REGISTRY" ]; then
    echo "No active tasks."
    exit 0
fi

# Use jq if available, otherwise basic grep
if command -v jq &> /dev/null; then
    TASK_COUNT=$(jq '.tasks | length' "$REGISTRY")
    echo "Tasks in registry: $TASK_COUNT"

    # Show active tasks
    jq -r '.tasks[] | "  [\(.status)] \(.task) â€?\(.repoName / "")"' "$REGISTRY"

    # Count active tasks
    ACTIVE=$(jq '[.tasks[] | select(.status != "done" and .status != "merged" and .status != "completed")] | length' "$REGISTRY")
    echo ""
    echo "Active: $ACTIVE"

    # Check for DoD-ready tasks
    READY=$(jq '[.tasks[] | select(.status == "pr_created" and .pr != null)] | length' "$REGISTRY")
    if [ "$READY" -gt 0 ]; then
        echo "DoD ready: $READY"
        jq -r '.tasks[] | select(.status == "pr_created" and .pr != null) | "  PR #\(.pr) â€?\(.task)"' "$REGISTRY"
    fi
else
    echo "jq not found â€?limited check mode"
    grep -q '"status":' "$REGISTRY" && echo "Registry contains tasks" || echo "Registry empty"
fi

echo ""
echo "=== Check complete ==="
