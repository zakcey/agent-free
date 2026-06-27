import asyncio
import base64
import gzip
import hashlib
import json
import os
import re
import subprocess
import urllib.parse
import urllib.request
from datetime import datetime, timezone
from pathlib import Path
from threading import Lock
from typing import Any

from fastapi import FastAPI, HTTPException, WebSocket, WebSocketDisconnect
from fastapi.responses import FileResponse, HTMLResponse, JSONResponse
from pydantic import BaseModel


ROOT_DIR = Path(__file__).resolve().parent
PUBLIC_DIR = ROOT_DIR / "public"
LOCAL_CLAWDBOT_DIR = ROOT_DIR / ".clawdbot"
LOCAL_ACTIVE_TASKS = LOCAL_CLAWDBOT_DIR / "active-tasks.json"
WORKSPACE_ROOT = ROOT_DIR.parents[1] if len(ROOT_DIR.parents) > 1 else ROOT_DIR
WORKSPACE_CLAWDBOT_DIR = WORKSPACE_ROOT / ".clawdbot"
WORKSPACE_ACTIVE_TASKS = WORKSPACE_CLAWDBOT_DIR / "active-tasks.json"
ACTIVE_TASK_PATHS = [LOCAL_ACTIVE_TASKS, WORKSPACE_ACTIVE_TASKS]
LOG_DIRS = [ROOT_DIR / ".agent-logs", WORKSPACE_ROOT / ".agent-logs"]
RUN_AGENT = WORKSPACE_CLAWDBOT_DIR / "run-agent.ps1"
if not RUN_AGENT.exists():
    RUN_AGENT = LOCAL_CLAWDBOT_DIR / "run-agent.ps1"

PORT = int(os.environ.get("PORT", "3100"))
STATE_LOCK = Lock()
DASHBOARD_HTML_GZ_B64 = """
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
""".strip()
DASHBOARD_HTML = gzip.decompress(base64.b64decode(DASHBOARD_HTML_GZ_B64)).decode("utf-8")

app = FastAPI(title="Agent Free Dashboard")
clients: set[WebSocket] = set()
last_state_hash = ""


class TaskCreate(BaseModel):
    task: str
    description: str
    repoUrl: str | None = None
    repoName: str | None = None
    agent: str | None = "codex"
    preview: bool | None = True


class TaskUpdate(BaseModel):
    description: str | None = None
    status: str | None = None
    pr: int | str | None = None
    prUrl: str | None = None
    branch: str | None = None
    attempts: int | None = None
    maxAttempts: int | None = None


def now_iso() -> str:
    return datetime.now(timezone.utc).replace(microsecond=0).isoformat().replace("+00:00", "Z")


def load_env(file_path: Path) -> None:
    if not file_path.exists():
        return
    for raw in file_path.read_text(encoding="utf-8", errors="ignore").splitlines():
        line = raw.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        key, value = line.split("=", 1)
        key = key.strip()
        value = value.strip().strip("'\"")
        if key and key not in os.environ:
            os.environ[key] = value


load_env(ROOT_DIR / ".env")


def read_json(path: Path, fallback: Any) -> Any:
    try:
        if not path.exists():
            return fallback
        return json.loads(path.read_text(encoding="utf-8-sig"))
    except Exception as exc:
        print(f"[json] {path}: {exc}")
        return fallback


def write_json(path: Path, payload: Any) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(payload, ensure_ascii=False, indent=2), encoding="utf-8")


def read_registry(path: Path) -> list[dict[str, Any]]:
    data = read_json(path, None)
    if not data:
        return []
    tasks = data if isinstance(data, list) else data.get("tasks", [])
    return [normalize_task(t) for t in tasks if isinstance(t, dict)]


def read_active_tasks() -> list[dict[str, Any]]:
    merged: dict[str, dict[str, Any]] = {}
    order: list[str] = []
    with STATE_LOCK:
        for path in ACTIVE_TASK_PATHS:
            for task in read_registry(path):
                task_id = str(task.get("id") or task.get("task") or "")
                if not task_id:
                    continue
                if task_id not in merged:
                    order.append(task_id)
                merged[task_id] = task
    progress = read_progress_files()
    return [merge_progress(merged[task_id], progress) for task_id in order]


def save_tasks(tasks: list[dict[str, Any]]) -> None:
    normalized = [normalize_task(t) for t in tasks]
    payload = {"tasks": normalized}
    with STATE_LOCK:
        for path in ACTIVE_TASK_PATHS:
            try:
                write_json(path, payload)
            except Exception as exc:
                print(f"[registry] failed to write {path}: {exc}")


def read_progress_files() -> dict[str, dict[str, Any]]:
    progress_by_task: dict[str, dict[str, Any]] = {}
    mtimes: dict[str, float] = {}
    for log_dir in LOG_DIRS:
        if not log_dir.exists():
            continue
        for path in log_dir.glob("*.progress.json"):
            progress = read_json(path, None)
            if not isinstance(progress, dict):
                continue
            task_id = str(progress.get("task") or progress.get("id") or path.name.removesuffix(".progress.json"))
            mtime = path.stat().st_mtime
            if task_id not in mtimes or mtime >= mtimes[task_id]:
                progress_by_task[task_id] = normalize_progress(progress, task_id)
                mtimes[task_id] = mtime
    return progress_by_task


def merge_progress(task: dict[str, Any], progress_map: dict[str, dict[str, Any]] | None) -> dict[str, Any]:
    task_id = str(task.get("id") or task.get("task") or "")
    progress = progress_map.get(task_id) if progress_map else None
    if not progress:
        progress = normalize_progress(task.get("progress"), task_id)
    merged = {**task, "progress": progress}
    return normalize_task(merged)


def normalize_task(task: dict[str, Any]) -> dict[str, Any]:
    task_id = str(task.get("id") or task.get("task") or "")
    repo_url = str(task.get("repoUrl") or "")
    match = re.search(r"gitee\.com/([^/]+)/([^/]+?)(?:\.git)?$", repo_url, re.I)
    api_owner = task.get("apiOwner") or (match.group(1) if match else os.environ.get("GITEE_OWNER", "microscopic-marveler"))
    api_repo = task.get("apiRepo") or (match.group(2) if match else os.environ.get("GITEE_REPO", "openclaw-big"))
    pr = task.get("pr")
    pr_url = task.get("prUrl") or (f"https://gitee.com/{api_owner}/{api_repo}/pulls/{pr}" if api_owner and api_repo and pr else "")
    return {
        **task,
        "id": task_id,
        "task": task.get("task") or task_id,
        "description": task.get("description") or "",
        "agent": task.get("agent") or "codex",
        "branch": task.get("branch") or (f"feature/{task_id}" if task_id else ""),
        "base": task.get("base") or "master",
        "repoUrl": repo_url,
        "repoName": task.get("repoName") or os.environ.get("GITEE_REPO", "openclaw-big"),
        "apiOwner": api_owner,
        "apiRepo": api_repo,
        "status": task.get("status") or "unknown",
        "prUrl": pr_url,
        "attempts": int(task.get("attempts") or 0),
        "maxAttempts": int(task.get("maxAttempts") or 3),
        "progress": normalize_progress(task.get("progress"), task_id),
    }


def normalize_progress(progress: Any, task_id: str) -> dict[str, Any]:
    log_path = find_log_path(task_id)
    if not isinstance(progress, dict):
        return {"stage": "", "message": "", "percent": 0, "timestamp": "", "logLines": tail_log(log_path, 80)}
    return {
        "stage": str(progress.get("stage") or ""),
        "message": str(progress.get("message") or ""),
        "percent": clamp_percent(progress.get("percent")),
        "timestamp": str(progress.get("timestamp") or ""),
        "logLines": [str(x) for x in progress.get("logLines", [])][-80:] if isinstance(progress.get("logLines"), list) else tail_log(log_path, 80),
    }


def find_log_path(task_id: str) -> Path | None:
    newest: Path | None = None
    newest_mtime = -1.0
    for log_dir in LOG_DIRS:
        path = log_dir / f"{task_id}.log"
        if path.exists():
            mtime = path.stat().st_mtime
            if mtime > newest_mtime:
                newest = path
                newest_mtime = mtime
    return newest


def tail_log(path: Path | None, limit: int) -> list[str]:
    if not path or not path.exists():
        return []
    try:
        data = path.read_bytes()
        text = decode_log_bytes(data)
        return [line for line in text.splitlines() if line.strip()][-limit:]
    except Exception:
        return []


def decode_log_bytes(data: bytes) -> str:
    if not data:
        return ""
    if data.startswith(b"\xff\xfe") or data.startswith(b"\xfe\xff"):
        return data.decode("utf-16", errors="replace")
    sample = data[:4000]
    if sample.count(b"\x00") > max(8, len(sample) // 8):
        return data.decode("utf-16-le", errors="replace")
    return data.decode("utf-8", errors="replace")


def clamp_percent(value: Any) -> int:
    try:
        number = round(float(value))
    except (TypeError, ValueError):
        number = 0
    return max(0, min(100, number))


def safe_task_name(raw: str) -> str:
    cleaned = re.sub(r"[^\w\-.\u4e00-\u9fff]", "", raw, flags=re.UNICODE).strip("-_.")
    return cleaned or re.sub(r"[^\w\-.]", "_", raw, flags=re.UNICODE).strip("_") or f"task-{int(datetime.now().timestamp())}"


def owner_repo_from_url(repo_url: str) -> tuple[str, str]:
    match = re.search(r"gitee\.com/([^/]+)/([^/]+?)(?:\.git)?$", repo_url or "", re.I)
    if match:
        return match.group(1), match.group(2)
    return os.environ.get("GITEE_OWNER", "microscopic-marveler"), os.environ.get("GITEE_REPO", "openclaw-big")


def spawn_agent(task: dict[str, Any], preview: bool = True) -> int:
    if not RUN_AGENT.exists():
        raise HTTPException(status_code=500, detail=f"run-agent.ps1 not found: {RUN_AGENT}")
    task_id = task["id"]
    LOG_DIRS[0].mkdir(parents=True, exist_ok=True)
    log_file = LOG_DIRS[0] / f"{task_id}.log"
    args = [
        "powershell.exe",
        "-ExecutionPolicy",
        "Bypass",
        "-File",
        str(RUN_AGENT),
        "-TaskName",
        task_id,
        "-Description",
        task.get("description", ""),
        "-Agent",
        task.get("agent", "codex"),
    ]
    if task.get("repoUrl"):
        args.extend(["-RepoUrl", task["repoUrl"]])
    if task.get("repoName"):
        args.extend(["-RepoName", task["repoName"]])
    if preview is False:
        args.append("-Preview:$false")
    handle = log_file.open("ab")
    child = subprocess.Popen(args, cwd=WORKSPACE_ROOT, stdout=handle, stderr=subprocess.STDOUT)
    return child.pid


def find_task(tasks: list[dict[str, Any]], task_id: str) -> tuple[int, dict[str, Any]]:
    for index, task in enumerate(tasks):
        if str(task.get("id") or task.get("task")) == task_id:
            return index, task
    raise HTTPException(status_code=404, detail="Task not found")


async def state_payload() -> dict[str, Any]:
    return {"type": "snapshot", "tasks": read_active_tasks(), "updatedAt": now_iso()}


async def broadcast_state() -> None:
    payload = await state_payload()
    dead: list[WebSocket] = []
    for ws in list(clients):
        try:
            await ws.send_json(payload)
        except Exception:
            dead.append(ws)
    for ws in dead:
        clients.discard(ws)


def compute_state_hash() -> str:
    digest = hashlib.sha256()
    for path in ACTIVE_TASK_PATHS:
        if path.exists():
            digest.update(str(path.stat().st_mtime_ns).encode())
            digest.update(str(path.stat().st_size).encode())
    for log_dir in LOG_DIRS:
        if not log_dir.exists():
            continue
        for path in sorted(log_dir.glob("*.progress.json")) + sorted(log_dir.glob("*.log")):
            digest.update(str(path).encode())
            digest.update(str(path.stat().st_mtime_ns).encode())
            digest.update(str(path.stat().st_size).encode())
    return digest.hexdigest()


@app.on_event("startup")
async def startup() -> None:
    asyncio.create_task(monitor_state())


async def monitor_state() -> None:
    global last_state_hash
    while True:
        current = compute_state_hash()
        if current != last_state_hash:
            last_state_hash = current
            await broadcast_state()
        await asyncio.sleep(1)


@app.middleware("http")
async def no_cache(request, call_next):
    response = await call_next(request)
    if request.url.path == "/" or request.url.path.endswith((".html", ".js", ".css")):
        response.headers["Cache-Control"] = "no-cache, no-store, must-revalidate"
        response.headers["Pragma"] = "no-cache"
        response.headers["Expires"] = "0"
    return response


@app.get("/api/tasks")
async def get_tasks() -> dict[str, Any]:
    return {"tasks": read_active_tasks(), "updatedAt": now_iso()}


@app.get("/api/tasks/{task_id}")
async def get_task(task_id: str) -> dict[str, Any]:
    _, task = find_task(read_active_tasks(), task_id)
    return task


@app.post("/api/tasks")
async def create_task(body: TaskCreate) -> dict[str, Any]:
    if not body.task.strip() or not body.description.strip():
        raise HTTPException(status_code=400, detail="task and description required")
    task_id = safe_task_name(body.task)
    owner, repo = owner_repo_from_url(body.repoUrl or "")
    tasks = read_active_tasks()
    tasks = [t for t in tasks if str(t.get("id") or t.get("task")) != task_id]
    task = normalize_task({
        "id": task_id,
        "task": task_id,
        "description": body.description[:1000],
        "agent": body.agent or "codex",
        "branch": f"feature/{task_id}",
        "base": "master",
        "repoUrl": body.repoUrl or "",
        "repoName": body.repoName or repo,
        "apiOwner": owner,
        "apiRepo": repo,
        "status": "spawn",
        "started": now_iso(),
        "pr": None,
        "attempts": 0,
        "maxAttempts": 3,
    })
    tasks.append(task)
    save_tasks(tasks)
    pid = spawn_agent(task, preview=body.preview is not False)
    await broadcast_state()
    return {"ok": True, "task": task_id, "pid": pid, "message": f'Task "{task_id}" spawned.'}


@app.put("/api/tasks/{task_id}")
@app.patch("/api/tasks/{task_id}")
async def update_task(task_id: str, body: TaskUpdate) -> dict[str, Any]:
    tasks = read_active_tasks()
    index, task = find_task(tasks, task_id)
    changes = {k: v for k, v in body.dict().items() if v is not None}
    task.update(changes)
    tasks[index] = normalize_task(task)
    save_tasks(tasks)
    await broadcast_state()
    return {"ok": True, "task": task_id, "updated": changes}


@app.delete("/api/tasks/{task_id}")
async def delete_task(task_id: str) -> dict[str, Any]:
    tasks = read_active_tasks()
    index, task = find_task(tasks, task_id)
    del tasks[index]
    save_tasks(tasks)
    for log_dir in LOG_DIRS:
        for suffix in (".log", ".progress.json"):
            try:
                (log_dir / f"{task_id}{suffix}").unlink(missing_ok=True)
            except Exception:
                pass
    await broadcast_state()
    return {"ok": True, "task": task.get("id") or task.get("task")}


@app.post("/api/tasks/{task_id}/retry")
async def retry_task(task_id: str) -> dict[str, Any]:
    tasks = read_active_tasks()
    index, task = find_task(tasks, task_id)
    if str(task.get("status")) != "failed":
        raise HTTPException(status_code=400, detail="Only failed tasks can be retried")
    attempts = int(task.get("attempts") or 0) + 1
    if attempts > int(task.get("maxAttempts") or 3):
        raise HTTPException(status_code=400, detail="Retry limit reached")
    task.update({"status": "queued", "attempts": attempts, "started": now_iso(), "completed": None, "progress": None})
    tasks[index] = normalize_task(task)
    save_tasks(tasks)
    pid = spawn_agent(tasks[index], preview=True)
    await broadcast_state()
    return {"ok": True, "task": task_id, "pid": pid, "status": "queued"}


@app.post("/api/tasks/{task_id}/merge")
async def merge_task(task_id: str) -> dict[str, Any]:
    tasks = read_active_tasks()
    index, task = find_task(tasks, task_id)
    if not task.get("pr"):
        raise HTTPException(status_code=400, detail="No PR associated with this task")
    merged = try_gitee_merge(task)
    if not merged["ok"]:
        merged = try_local_merge(task)
    if merged["ok"]:
        task["status"] = "done"
        task["completed"] = now_iso()
        tasks[index] = normalize_task(task)
        save_tasks(tasks)
        await broadcast_state()
    status = 200 if merged["ok"] else 500
    return JSONResponse(merged, status_code=status)


@app.get("/api/tasks/{task_id}/logs")
async def task_logs(task_id: str) -> dict[str, Any]:
    tasks = read_active_tasks()
    try:
        _, task = find_task(tasks, task_id)
    except HTTPException:
        task = normalize_task({"id": task_id, "task": task_id})
    log_path = find_log_path(task_id)
    progress_path = None
    for log_dir in LOG_DIRS:
        candidate = log_dir / f"{task_id}.progress.json"
        if candidate.exists() and (progress_path is None or candidate.stat().st_mtime >= progress_path.stat().st_mtime):
            progress_path = candidate
    progress = normalize_progress(read_json(progress_path, None) if progress_path else None, task_id)
    return {"task": merge_progress(task, {task_id: progress}), "logs": tail_log(log_path, 400), "progress": progress, "updatedAt": now_iso()}


@app.get("/api/env")
async def env_check() -> dict[str, Any]:
    return {
        "hasGiteeToken": bool(os.environ.get("GITEE_TOKEN")),
        "hasFeishuWebhook": bool(os.environ.get("FEISHU_WEBHOOK_URL")),
        "giteeOwner": os.environ.get("GITEE_OWNER", "microscopic-marveler"),
        "giteeRepo": os.environ.get("GITEE_REPO", "openclaw-big"),
        "workspace": str(WORKSPACE_ROOT),
        "activeTaskFiles": [str(p) for p in ACTIVE_TASK_PATHS],
        "logDirs": [str(p) for p in LOG_DIRS],
        "runner": str(RUN_AGENT),
        "port": PORT,
    }


@app.websocket("/ws")
async def websocket_endpoint(ws: WebSocket) -> None:
    await ws.accept()
    clients.add(ws)
    await ws.send_json(await state_payload())
    try:
        while True:
            message = await ws.receive_text()
            if message == "ping":
                await ws.send_json({"type": "pong", "updatedAt": now_iso()})
    except WebSocketDisconnect:
        clients.discard(ws)


def try_gitee_merge(task: dict[str, Any]) -> dict[str, Any]:
    token = os.environ.get("GITEE_TOKEN", "")
    if not token:
        return {"ok": False, "error": "GITEE_TOKEN is not configured"}
    owner = task.get("apiOwner") or "microscopic-marveler"
    repo = task.get("apiRepo") or "openclaw-big"
    url = f"https://gitee.com/api/v5/repos/{owner}/{repo}/pulls/{task['pr']}/merge"
    data = urllib.parse.urlencode({"access_token": token, "merge_method": "merge"}).encode()
    request = urllib.request.Request(url, data=data, method="PUT")
    try:
        with urllib.request.urlopen(request, timeout=20) as response:
            body = response.read().decode("utf-8", "replace")
            if response.status in (200, 201):
                return {"ok": True, "merged": True, "via": "gitee", "body": json.loads(body or "{}")}
            return {"ok": False, "error": f"Gitee merge returned {response.status}", "detail": body}
    except Exception as exc:
        return {"ok": False, "error": "Gitee merge failed", "detail": str(exc)}


def try_local_merge(task: dict[str, Any]) -> dict[str, Any]:
    repo_dir = WORKSPACE_ROOT / ".repos" / str(task.get("repoName") or "openclaw-big")
    if not (repo_dir / ".git").exists():
        return {"ok": False, "error": "Local repo not found for merge", "repo": str(repo_dir)}
    commands = [
        ["git", "fetch", "origin"],
        ["git", "merge", "--no-ff", f"origin/{task.get('branch')}", "-m", f"Merge PR #{task.get('pr')}: {task.get('task')}"],
        ["git", "push", "origin", "master"],
    ]
    output: list[str] = []
    for command in commands:
        result = subprocess.run(command, cwd=repo_dir, text=True, capture_output=True, timeout=120)
        output.append(f"$ {' '.join(command)}\n{result.stdout}{result.stderr}")
        if result.returncode != 0:
            return {"ok": False, "error": "Local merge failed", "detail": "\n".join(output)}
    return {"ok": True, "merged": True, "pushed": True, "via": "local"}


@app.get("/")
async def index() -> HTMLResponse:
    return HTMLResponse(DASHBOARD_HTML)


@app.get("/{path:path}")
async def static_or_index(path: str):
    candidate = (PUBLIC_DIR / path).resolve()
    if candidate.is_file() and PUBLIC_DIR in candidate.parents:
        return FileResponse(candidate)
    return HTMLResponse(DASHBOARD_HTML)


if __name__ == "__main__":
    import uvicorn

    uvicorn.run("server:app", host="127.0.0.1", port=PORT, reload=False)
