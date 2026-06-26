#!/usr/bin/env python3
"""Get git stats for the current repository.
Usage: python scripts/git_stats.py [repo-path]
"""
import subprocess
import sys
import os

def run_git(path, *args):
    try:
        result = subprocess.run(
            ["git"] + list(args),
            cwd=path,
            capture_output=True,
            text=True,
            timeout=10
        )
        return result.stdout.strip()
    except Exception as e:
        return f"Error: {e}"

def git_stats(path="."):
    print(f"Git Stats for: {os.path.abspath(path)}")
    print("=" * 40)

    # Branch info
    branch = run_git(path, "rev-parse", "--abbrev-ref", "HEAD")
    print(f"  Current branch: {branch}")

    # Commit count
    count = run_git(path, "rev-list", "--count", "HEAD")
    print(f"  Total commits:  {count}")

    # Last commit
    last = run_git(path, "log", "-1", "--format=%h — %s (%ar)")
    print(f"  Last commit:    {last}")

    # Contributors
    authors = run_git(path, "shortlog", "-sn", "--all")
    print(f"  Contributors:")
    for line in authors.split("\n")[:5]:
        print(f"    {line}")

    # Branch count
    branches = run_git(path, "branch", "-a")
    branch_count = len([b for b in branches.split("\n") if b.strip()])
    print(f"  Branches:       {branch_count}")

    # Worktrees
    wt = run_git(path, "worktree", "list")
    wt_count = len([w for w in wt.split("\n") if w.strip()]) - 0
    print(f"  Worktrees:      {wt_count}")
    print("=" * 40)

if __name__ == "__main__":
    target = sys.argv[1] if len(sys.argv) > 1 else "."
    git_stats(target)
