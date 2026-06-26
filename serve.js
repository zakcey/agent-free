const http = require('http');
const fs = require('fs');
const path = require('path');

const root = path.resolve('C:/Users/SZ1021016/Documents/Codex/2026-06-18/files-mentioned-by-the-user-codex-2/openclaw-workspace');
const mime = { '.html': 'text/html', '.js': 'text/javascript', '.css': 'text/css', '.png': 'image/png', '.svg': 'image/svg+xml' };

const server = http.createServer((req, res) => {
  let file = req.url === '/' ? '/recycle-console.html' : req.url.split('?')[0];
  const full = path.join(root, file);
  const resolved = path.resolve(full);
  if (!resolved.startsWith(root)) { res.writeHead(403); res.end('nope'); return; }
  const ext = path.extname(resolved);
  try {
    const data = fs.readFileSync(resolved);
    res.writeHead(200, { 'Content-Type': mime[ext] || 'text/plain', 'Access-Control-Allow-Origin': '*' });
    res.end(data);
  } catch (e) {
    res.writeHead(404);
    res.end('Not found: ' + file);
  }
});

server.listen(18999, '127.0.0.1', () => {
  console.log('Static server on http://127.0.0.1:18999 root=' + root);
});
