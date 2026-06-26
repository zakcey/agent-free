const express = require('express');
const fs = require('fs');
const path = require('path');

const app = express();
const rootDir = __dirname;
const publicDir = path.join(rootDir, 'public');
const activeTasksPath = path.join(rootDir, '.clawdbot', 'active-tasks.json');
const logDir = path.join(rootDir, '.agent-logs');

const port = 3100;

app.use(express.static(publicDir));

app.get('/api/tasks', (_req, res) => {
  const tasks = readActiveTasks();
  const progressByTask = readProgressFiles();

  const mergedTasks = tasks.map((task) => {
    const taskId = String(task.id || task.task || '');
    const progress = taskId ? progressByTask.get(taskId) : null;
    return normalizeTask({
      ...task,
      progress: progress || task.progress || null,
    });
  });

  res.json({
    tasks: mergedTasks,
    updatedAt: new Date().toISOString(),
  });
});

app.get('/', (_req, res) => {
  res.sendFile(path.join(publicDir, 'index.html'));
});

app.listen(port, () => {
  console.log(`Agent Swarm Dashboard on http://localhost:${port}`);
});

function readActiveTasks() {
  const data = readJsonFile(activeTasksPath, { tasks: [] });
  const tasks = Array.isArray(data) ? data : data.tasks;
  return Array.isArray(tasks) ? tasks : [];
}

function readProgressFiles() {
  const progressByTask = new Map();
  if (!fs.existsSync(logDir)) return progressByTask;

  let files = [];
  try {
    files = fs.readdirSync(logDir).filter((file) => file.endsWith('.progress.json'));
  } catch {
    return progressByTask;
  }

  for (const file of files) {
    const filePath = path.join(logDir, file);
    const progress = readJsonFile(filePath, null);
    if (!progress || typeof progress !== 'object') continue;

    const fallbackTask = file.replace(/\.progress\.json$/, '');
    const taskId = String(progress.task || progress.id || fallbackTask);
    progressByTask.set(taskId, normalizeProgress(progress, taskId));
  }

  return progressByTask;
}

function readJsonFile(filePath, fallback) {
  try {
    if (!fs.existsSync(filePath)) return fallback;
    return JSON.parse(fs.readFileSync(filePath, 'utf8'));
  } catch (error) {
    console.warn(`[dashboard] Ignoring unreadable JSON file: ${filePath} (${error.message})`);
    return fallback;
  }
}

function normalizeTask(task) {
  const repoUrl = String(task.repoUrl || '');
  const parsedRepo = parseGiteeRepo(repoUrl);
  const apiOwner = task.apiOwner || parsedRepo.owner;
  const apiRepo = task.apiRepo || parsedRepo.repo;
  const taskId = task.id || task.task || '';

  return {
    ...task,
    id: taskId,
    task: task.task || task.id || '',
    status: task.status || 'unknown',
    apiOwner,
    apiRepo,
    prUrl: task.prUrl || buildPrUrl(apiOwner, apiRepo, task.pr),
    progress: normalizeProgress(task.progress, taskId),
  };
}

function normalizeProgress(progress, taskId) {
  const companionLog = taskId ? path.join(logDir, `${taskId}.log`) : '';
  if (!progress || typeof progress !== 'object') {
    return {
      stage: '',
      message: '',
      percent: 0,
      timestamp: '',
      logLines: readLastLines(companionLog, 30),
    };
  }

  const logLines = Array.isArray(progress.logLines)
    ? progress.logLines.map(String).slice(-30)
    : readLastLines(companionLog, 30);

  return {
    stage: String(progress.stage || ''),
    message: String(progress.message || ''),
    percent: clampPercent(progress.percent),
    timestamp: String(progress.timestamp || ''),
    logLines,
  };
}

function readLastLines(filePath, count) {
  try {
    if (!filePath || !fs.existsSync(filePath)) return [];
    return fs.readFileSync(filePath, 'utf8').split(/\r?\n/).filter(Boolean).slice(-count);
  } catch {
    return [];
  }
}

function clampPercent(value) {
  const percent = Number(value);
  if (!Number.isFinite(percent)) return 0;
  return Math.max(0, Math.min(100, Math.round(percent)));
}

function parseGiteeRepo(repoUrl) {
  const match = repoUrl.match(/gitee\.com\/([^/]+)\/([^/]+?)(?:\.git)?$/i);
  return {
    owner: match ? match[1] : '',
    repo: match ? match[2] : '',
  };
}

function buildPrUrl(owner, repo, pr) {
  if (!owner || !repo || !pr) return '';
  return `https://gitee.com/${owner}/${repo}/pulls/${pr}`;
}
