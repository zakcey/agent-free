#!/usr/bin/env bash
# run-agent.sh — Spawn a coding agent with git worktree isolation (multi-repo)
# Usage: ./run-agent.sh -t "countdown-timer" -d "Build a timer" [-r "https://gitee.com/owner/repo.git"] [-n "repo-name"]

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REGISTRY="$SCRIPT_DIR/active-tasks.json"

# Parse arguments
TASK_NAME=""
DESCRIPTION=""
REPO_URL=""
REPO_NAME=""
BASE="master"

while [[ $# -gt 0 ]]; do
    case "$1" in
        -t|--task) TASK_NAME="$2"; shift 2 ;;
        -d|--desc) DESCRIPTION="$2"; shift 2 ;;
        -r|--repo) REPO_URL="$2"; shift 2 ;;
        -n|--name) REPO_NAME="$2"; shift 2 ;;
        -b|--base) BASE="$2"; shift 2 ;;
        *) echo "Unknown: $1"; shift ;;
    esac
done

if [ -z "$TASK_NAME" ] || [ -z "$DESCRIPTION" ]; then
    echo "Usage: run-agent.sh -t <task> -d <description> [-r <repo-url>] [-n <repo-name>]"
    exit 1
fi

# Default repo
: "${REPO_URL:=https://gitee.com/microscopic-marveler/openclaw-big.git}"
: "${REPO_NAME:=openclaw-big}"

WORKTREE_POOL="$SCRIPT_DIR/../.worktrees"
REPOS_DIR="$SCRIPT_DIR/../.repos"
WORKTREE_DIR="$WORKTREE_POOL/${REPO_NAME}-${TASK_NAME}"
BRANCH="feature/${TASK_NAME}"
TARGET_REPO="$REPOS_DIR/$REPO_NAME"

mkdir -p "$WORKTREE_POOL" "$REPOS_DIR"

# Clone if needed
if [ ! -d "$TARGET_REPO/.git" ]; then
    echo "Cloning $REPO_URL into $TARGET_REPO ..."
    git clone "$REPO_URL" "$TARGET_REPO" 2>/dev/null
fi

git -C "$TARGET_REPO" fetch origin "$BASE" 2>/dev/null

echo "=== Agent Spawner ==="
echo "Task:       $TASK_NAME"
echo "Repo:       $REPO_NAME"
echo "Branch:     $BRANCH (from $BASE)"
echo "Worktree:   $WORKTREE_DIR"

# Create worktree
if [ -d "$WORKTREE_DIR" ]; then
    echo "Removing stale worktree..."
    git -C "$TARGET_REPO" worktree remove "$WORKTREE_DIR" --force 2>/dev/null || true
fi

git -C "$TARGET_REPO" worktree add "$WORKTREE_DIR" -b "$BRANCH" "origin/$BASE" 2>/dev/null || {
    mkdir -p "$WORKTREE_DIR"
    git -C "$TARGET_REPO" worktree add "$WORKTREE_DIR" -b "$BRANCH" "$BASE" 2>/dev/null
}

echo "Worktree created: $WORKTREE_DIR"

# Detect stack
if [ -f "$WORKTREE_DIR/package.json" ]; then STACK="Node.js"; fi
if ls "$WORKTREE_DIR"/*.py &>/dev/null; then STACK="${STACK:+$STACK, }Python"; fi
: "${STACK:=generic}"
echo "Stack: $STACK"

echo ""
echo "=== Agent Ready ==="
echo "Worktree: $WORKTREE_DIR"
echo "Branch:   $BRANCH"
echo ""
echo "Run: codex exec 'prompt' --dangerously-bypass-approvals-and-sandbox"
echo "  (in $WORKTREE_DIR)"
