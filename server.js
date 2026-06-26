const express = require('express');
const { execFile } = require('child_process');
const fs = require('fs');
const path = require('path');

const app = express();
const rootDir = __dirname;
const publicDir = path.join(rootDir, 'public');
const clawdbotDir = path.join(rootDir, '.clawdbot');
const activeTasksPath = path.join(clawdbotDir, 'active-tasks.json');
const logDir = path.join(rootDir, '.agent-logs');
const workspaceRoot = path.resolve(rootDir, '..', '..');

// ───────── env ─────────
loadEnv(path.join(rootDir, '.env'));
const port = Number(process.env.PORT) || 3100;

// ───────── middleware ─────────
app.use(express.static(publicDir, {
  setHeaders: (res) => {
    res.set('Cache-Control', 'no-cache, no-store, must-revalidate');
    res.set('Pragma', 'no-cache');
    res.set('Expires', '0');
  }
}));
app.use(express.json({ limit: '1mb' }));

// ───────── API: get all tasks ─────────
app.get('/api/tasks', (_req, res) => {
  const tasks = readActiveTasks();
  const progressByTask = readProgressFiles();
  const merged = tasks.map(t => mergeProgress(t, progressByTask));
  res.json({ tasks: merged, updatedAt: new Date().toISOString() });
});

// ───────── API: get single task ─────────
app.get('/api/tasks/:id', (req, res) => {
  const tasks = readActiveTasks();
  const task = tasks.find(t => (t.id || t.task) === req.params.id);
  if (!task) return res.status(404).json({ error: 'Task not found' });
  const progressByTask = readProgressFiles();
  res.json(mergeProgress(task, progressByTask));
});

// ───────── API: create task + spawn Codex ─────────
app.post('/api/tasks', (req, res) => {
  const { task, description, repoUrl, repoName, agent, preview } = req.body;
  if (!task || !description) return res.status(400).json({ error: 'task and description required' });

  const safeTask = task.replace(/[^\w\-\\.\u4e00-\u9fff]/g, '').replace(/^-+|-+$/g, '') || task.replace(/[^\w\-\.]/g, '__');
  const ps1 = path.join(workspaceRoot, '.clawdbot', 'run-agent.ps1');
  if (!fs.existsSync(ps1)) return res.status(500).json({ error: `run-agent.ps1 not found: ${ps1}` });

  const args = ['-ExecutionPolicy', 'Bypass', '-File', ps1,
    '-TaskName', safeTask, '-Description', description];
  if (repoUrl) args.push('-RepoUrl', repoUrl);
  if (repoName) args.push('-RepoName', repoName);
  if (agent) args.push('-Agent', agent);
  if (preview === false) args.push('-Preview:$false');

  // Ensure log dir exists
  if (!fs.existsSync(logDir)) fs.mkdirSync(logDir, { recursive: true });

  // Write task to registry immediately so dashboard shows it
  const tasks = readActiveTasks();
  const now = new Date().toISOString();
  const owner = (repoUrl || '').match(/gitee\.com\/([^/]+)\/([^/]+?)(?:\.git)?$/i) || [];
  tasks.push({
    id: safeTask, task: safeTask, description: (description || '').substring(0, 200),
    agent: agent || 'codex', branch: `feature/${safeTask}`, base: 'master',
    repoUrl: repoUrl || '', repoName: repoName || 'openclaw-big',
    apiOwner: owner[1] || 'microscopic-marveler', apiRepo: owner[2] || 'openclaw-big',
    status: 'spawn', started: now, pr: null, attempts: 0, maxAttempts: 3
  });
  saveTasks(tasks);

  const child = execFile('powershell.exe', args, {
    cwd: workspaceRoot,
    maxBuffer: 64 * 1024 * 1024,
    timeout: 0
  }, (err, stdout, stderr) => {
    // Just log result
    if (err) console.warn(`[post /api/tasks] ${safeTask} exited: ${err.message}`);
    else console.log(`[post /api/tasks] ${safeTask} finished`);
  });

  console.log(`[post /api/tasks] Spawned: ${safeTask} (pid ${child.pid})`);

  res.json({
    ok: true,
    task: safeTask,
    message: `Task "${safeTask}" spawned. Dashboard will pick it up in the next poll cycle.`
  });
});

// ───────── API: cancel / delete task ─────────
app.delete('/api/tasks/:id', (req, res) => {
  const tasks = readActiveTasks();
  const idx = tasks.findIndex(t => (t.id || t.task) === req.params.id);
  if (idx === -1) return res.status(404).json({ error: 'Task not found' });

  const task = tasks[idx];
  tasks.splice(idx, 1);
  saveTasks(tasks);

  // Clean up log files
  const logPath = path.join(logDir, `${task.id || task.task}.log`);
  const progressPath = path.join(logDir, `${task.id || task.task}.progress.json`);
  try { if (fs.existsSync(logPath)) fs.unlinkSync(logPath); } catch {}
  try { if (fs.existsSync(progressPath)) fs.unlinkSync(progressPath); } catch {}

  console.log(`[delete] Removed task: ${task.id || task.task}`);
  res.json({ ok: true, task: task.id || task.task });
});

// ───────── API: retry failed task ─────────
app.post('/api/tasks/:id/retry', (req, res) => {
  const tasks = readActiveTasks();
  const task = tasks.find(t => (t.id || t.task) === req.params.id);
  if (!task) return res.status(404).json({ error: 'Task not found' });
  if (task.status !== 'failed') return res.status(400).json({ error: 'Only failed tasks can be retried' });

  task.status = 'queued';
  task.attempts = (task.attempts || 0) + 1;
  task.started = new Date().toISOString();
  task.progress = null;
  saveTasks(tasks);

  // Re-run
  const safeTask = task.id || task.task;
  const ps1 = path.join(workspaceRoot, '.clawdbot', 'run-agent.ps1');
  const args = ['-ExecutionPolicy', 'Bypass', '-File', ps1,
    '-TaskName', safeTask, '-Description', (task.description || '').replace(/"/g, '""')];
  execFile('powershell.exe', args, { cwd: workspaceRoot }, () => {});

  res.json({ ok: true, task: safeTask, status: 'queued' });
});

// ───────── API: merge PR ─────────
app.post('/api/tasks/:id/merge', (req, res) => {
  const tasks = readActiveTasks();
  const task = tasks.find(t => (t.id || t.task) === req.params.id);
  if (!task) return res.status(404).json({ error: 'Task not found' });
  if (!task.pr) return res.status(400).json({ error: 'No PR associated with this task' });

  const owner = task.apiOwner || 'microscopic-marveler';
  const repo = task.apiRepo || 'openclaw-big';
  const token = process.env.GITEE_TOKEN || '';

  // Call Gitee merge API
  const mergeUrl = `https://gitee.com/api/v5/repos/${owner}/${repo}/pulls/${task.pr}/merge`;
  const postData = new URLSearchParams({ access_token: token, merge_method: 'merge' });

  fetch(mergeUrl, { method: 'PUT', body: postData })
    .then(r => r.json().then(d => ({ status: r.status, body: d })))
    .then(result => {
      if (result.status === 200 || result.status === 201) {
        task.status = 'done';
        task.completed = new Date().toISOString();
        saveTasks(tasks);
        console.log(`[merge] PR #${task.pr} merged via API`);
        res.json({ ok: true, merged: true });
      } else {
        // Fallback: try local merge
        execMergeLocally(task, res);
      }
    })
    .catch(() => execMergeLocally(task, res));
});

// ───────── API: task logs ─────────
app.get('/api/tasks/:id/logs', (req, res) => {
  const tasks = readActiveTasks();
  const task = tasks.find(t => (t.id || t.task) === req.params.id);
  const taskId = req.params.id;
  const logPath = path.join(logDir, `${taskId}.log`);
  const progressPath = path.join(logDir, `${taskId}.progress.json`);

  let logs = [];
  let progress = null;
  try { if (fs.existsSync(logPath)) logs = fs.readFileSync(logPath, 'utf8').split(/\r?\n/).filter(Boolean); } catch {}
  try { if (fs.existsSync(progressPath)) progress = JSON.parse(fs.readFileSync(progressPath, 'utf8')); } catch {}

  res.json({
    task: mergeProgress(task || { id: taskId }, null),
    logs,
    progress: progress || (task ? task.progress : null),
    updatedAt: new Date().toISOString()
  });
});

// ───────── API: env check ─────────
app.get('/api/env', (_req, res) => {
  res.json({
    hasGiteeToken: !!process.env.GITEE_TOKEN,
    hasFeishuWebhook: !!process.env.FEISHU_WEBHOOK_URL,
    giteeOwner: process.env.GITEE_OWNER || 'microscopic-marveler',
    giteeRepo: process.env.GITEE_REPO || 'openclaw-big',
    nodeVersion: process.version,
    workspace: workspaceRoot
  });
});

// ───────── static file fallback ─────────
app.get('/', (_req, res) => res.sendFile(path.join(publicDir, 'index.html')));

app.listen(port, () => {
  console.log(`Agent Free 控制台 → http://localhost:${port}`);
  console.log(`API: http://localhost:${port}/api/tasks`);
});

// ==================== helpers ====================

function loadEnv(filePath) {
  if (!fs.existsSync(filePath)) return;
  const lines = fs.readFileSync(filePath, 'utf8').split(/\r?\n/);
  for (const line of lines) {
    const trimmed = line.trim();
    if (!trimmed || trimmed.startsWith('#')) continue;
    const idx = trimmed.indexOf('=');
    if (idx === -1) continue;
    const key = trimmed.slice(0, idx).trim();
    const val = trimmed.slice(idx + 1).trim().replace(/^['"]|['"]$/g, '');
    if (key && process.env[key] === undefined) process.env[key] = val;
  }
}

function readActiveTasks() {
  const json = readJsonFile(activeTasksPath, null);
  if (!json) return [];
  const tasks = Array.isArray(json) ? json : (json.tasks || []);
  return tasks.map(normalizeTask);
}

function saveTasks(tasks) {
  // Write both to active-tasks.json and workspace copy
  const payload = { tasks };
  const json = JSON.stringify(payload, null, 2);
  if (!fs.existsSync(clawdbotDir)) fs.mkdirSync(clawdbotDir, { recursive: true });
  fs.writeFileSync(activeTasksPath, json, 'utf8');

  // Also sync to workspace root .clawdbot/
  const wsClawdbot = path.join(workspaceRoot, '.clawdbot');
  if (fs.existsSync(wsClawdbot)) {
    try { fs.writeFileSync(path.join(wsClawdbot, 'active-tasks.json'), json, 'utf8'); } catch {}
  }
}

function readProgressFiles() {
  const map = new Map();
  if (!fs.existsSync(logDir)) return map;
  let files = [];
  try { files = fs.readdirSync(logDir).filter(f => f.endsWith('.progress.json')); } catch { return map; }
  for (const file of files) {
    const progress = readJsonFile(path.join(logDir, file), null);
    if (!progress) continue;
    const id = String(progress.task || progress.id || file.replace(/\.progress\.json$/, ''));
    map.set(id, normalizeProgress(progress, id));
  }
  return map;
}

function mergeProgress(task, progressMap) {
  const id = String(task.id || task.task || '');
  const progress = progressMap ? progressMap.get(id) || task.progress : task.progress;
  const norm = normalizeTask({ ...task, progress: normalizeProgress(progress || null, id) });
  return norm;
}

function normalizeTask(task) {
  const match = String(task.repoUrl || '').match(/gitee\.com\/([^/]+)\/([^/]+?)(?:\.git)?$/i);
  const apiOwner = task.apiOwner || (match ? match[1] : '');
  const apiRepo = task.apiRepo || (match ? match[2] : '');
  const id = task.id || task.task || '';

  return {
    ...task,
    id,
    task: task.task || task.id || '',
    status: task.status || 'unknown',
    apiOwner, apiRepo,
    prUrl: task.prUrl || (apiOwner && apiRepo && task.pr ? `https://gitee.com/${apiOwner}/${apiRepo}/pulls/${task.pr}` : ''),
    progress: normalizeProgress(task.progress, id)
  };
}

function normalizeProgress(progress, taskId) {
  const logPath = taskId ? path.join(logDir, `${taskId}.log`) : '';
  if (!progress || typeof progress !== 'object') {
    return { stage: '', message: '', percent: 0, timestamp: '', logLines: tailLog(logPath, 40) };
  }
  return {
    stage: String(progress.stage || ''),
    message: String(progress.message || ''),
    percent: clampPct(progress.percent),
    timestamp: String(progress.timestamp || ''),
    logLines: Array.isArray(progress.logLines) ? progress.logLines.slice(-40).map(String) : tailLog(logPath, 40)
  };
}

function tailLog(filePath, n) {
  try { if (!filePath || !fs.existsSync(filePath)) return []; return fs.readFileSync(filePath, 'utf8').split(/\r?\n/).filter(Boolean).slice(-n); }
  catch { return []; }
}

function readJsonFile(p, fallback) {
  try { if (!fs.existsSync(p)) return fallback; return JSON.parse(fs.readFileSync(p, 'utf8')); }
  catch (e) { console.warn(`[json] ${p}: ${e.message}`); return fallback; }
}

function clampPct(v) { const n = Number(v); return Number.isFinite(n) ? Math.max(0, Math.min(100, Math.round(n))) : 0; }

function execMergeLocally(task, res) {
  const repoDir = path.join(workspaceRoot, '.repos', task.repoName || 'openclaw-big');
  if (!fs.existsSync(path.join(repoDir, '.git'))) {
    return res.status(500).json({ error: 'Local repo not found for merge' });
  }
  execFile('git', ['fetch', 'origin'], { cwd: repoDir }, () => {
    execFile('git', ['merge', '--no-ff', `origin/${task.branch}`, '-m', `Merge PR #${task.pr}: ${task.task}`],
      { cwd: repoDir }, (err, stdout, stderr) => {
        if (err) {
          console.warn(`[merge] local merge failed: ${stderr}`);
          return res.status(500).json({ error: 'Merge failed', detail: stderr });
        }
        execFile('git', ['push', 'origin', 'master'], { cwd: repoDir }, (err2) => {
          if (err2) {
            console.warn(`[merge] push failed: ${err2.message}`);
            return res.status(200).json({ ok: true, merged: true, pushed: false, warning: 'Local merge succeeded but push failed' });
          }
          task.status = 'done';
          task.completed = new Date().toISOString();
          saveTasks([task]);
          console.log(`[merge] Locally merged & pushed PR #${task.pr}`);
          res.json({ ok: true, merged: true, pushed: true });
        });
      });
  });
}
