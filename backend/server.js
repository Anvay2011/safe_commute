const express = require('express');
const cors = require('cors');
const multer = require('multer');
const fs = require('fs');
const path = require('path');
const http = require('http');
const { WebSocketServer } = require('ws');

const app = express();
const PORT = 3000;

const uploadDir = path.join(__dirname, 'uploads', 'audio');
fs.mkdirSync(uploadDir, { recursive: true });

app.use(cors());
app.use(express.json({ limit: '2mb' }));
app.use('/uploads', express.static(path.join(__dirname, 'uploads')));

const server = http.createServer(app);
const wss = new WebSocketServer({ server });
const wsClients = new Set();

const sessions = new Map();

const storage = multer.diskStorage({
  destination: (_req, _file, cb) => cb(null, uploadDir),
  filename: (req, file, cb) => {
    const sessionId = req.body?.sessionId || 'unknown';
    const ts = Date.now();
    const ext = path.extname(file.originalname || '.aac') || '.aac';
    cb(null, `${sessionId}_${ts}${ext}`);
  },
});

const upload = multer({ storage });

function broadcast(payload) {
  const body = JSON.stringify(payload);
  for (const client of wsClients) {
    if (client.readyState === client.OPEN) {
      client.send(body);
    }
  }
}

function ensureSession(sessionId) {
  if (!sessions.has(sessionId)) {
    sessions.set(sessionId, {
      sessionId,
      contacts: [],
      checkinMinutes: 15,
      startedAt: Date.now(),
      status: 'active',
      lastLocation: null,
      lastHeartbeat: null,
      audioChunks: [],
      cancelledAt: null,
      updates: [],
    });
  }
  return sessions.get(sessionId);
}

app.get('/', (_req, res) => {
  res.json({
    ok: true,
    service: 'safecommute-backend',
    endpoints: [
      'POST /api/session/start',
      'POST /api/location',
      'POST /api/heartbeat',
      'POST /api/audio',
      'POST /api/session/cancel',
      'GET /api/session/:sessionId',
      'GET /track/:sessionId',
      'WS /ws',
    ],
  });
});

app.post('/api/session/start', (req, res) => {
  const { sessionId, contacts, checkinMinutes } = req.body || {};
  if (!sessionId || !Array.isArray(contacts) || !checkinMinutes) {
    return res.status(400).json({ ok: false, error: 'Invalid payload' });
  }
  const session = ensureSession(sessionId);
  session.contacts = contacts;
  session.checkinMinutes = Number(checkinMinutes);
  session.startedAt = Date.now();
  session.status = 'active';
  session.cancelledAt = null;
  session.updates.push({ type: 'session_start', at: Date.now() });

  broadcast({ type: 'session_start', sessionId, session });
  return res.json({ ok: true, sessionId });
});

app.post('/api/location', (req, res) => {
  const { sessionId, lat, lng, timestamp } = req.body || {};
  if (!sessionId || typeof lat !== 'number' || typeof lng !== 'number') {
    return res.status(400).json({ ok: false, error: 'Invalid payload' });
  }
  const session = ensureSession(sessionId);
  const location = {
    lat,
    lng,
    timestamp: timestamp || Date.now(),
  };
  session.lastLocation = location;
  session.updates.push({ type: 'location', ...location });

  broadcast({ type: 'location', sessionId, location });
  return res.json({ ok: true });
});

app.post('/api/heartbeat', (req, res) => {
  const { sessionId, timestamp } = req.body || {};
  if (!sessionId) {
    return res.status(400).json({ ok: false, error: 'Invalid payload' });
  }
  const session = ensureSession(sessionId);
  session.lastHeartbeat = timestamp || Date.now();
  session.updates.push({ type: 'heartbeat', timestamp: session.lastHeartbeat });

  broadcast({
    type: 'heartbeat',
    sessionId,
    timestamp: session.lastHeartbeat,
  });
  return res.json({ ok: true });
});

app.post('/api/audio', upload.single('file'), (req, res) => {
  const { sessionId, timestamp } = req.body || {};
  if (!sessionId || !req.file) {
    return res.status(400).json({ ok: false, error: 'Invalid payload' });
  }
  const session = ensureSession(sessionId);
  const chunk = {
    path: `/uploads/audio/${path.basename(req.file.path)}`,
    timestamp: Number(timestamp || Date.now()),
    size: req.file.size,
  };
  session.audioChunks.push(chunk);
  session.updates.push({ type: 'audio', ...chunk });

  broadcast({ type: 'audio', sessionId, chunk });
  return res.json({ ok: true, file: chunk.path });
});

app.post('/api/session/cancel', (req, res) => {
  const { sessionId } = req.body || {};
  if (!sessionId) {
    return res.status(400).json({ ok: false, error: 'Invalid payload' });
  }
  const session = ensureSession(sessionId);
  session.status = 'cancelled';
  session.cancelledAt = Date.now();
  session.updates.push({ type: 'session_cancel', at: session.cancelledAt });

  broadcast({ type: 'session_cancel', sessionId, at: session.cancelledAt });
  return res.json({ ok: true, sessionId });
});

app.get('/api/session/:sessionId', (req, res) => {
  const session = sessions.get(req.params.sessionId);
  if (!session) {
    return res.status(404).json({ ok: false, error: 'Session not found' });
  }
  return res.json({ ok: true, session });
});

app.get('/track/:sessionId', (req, res) => {
  const html = `<!doctype html>
<html>
  <head>
    <meta charset="utf-8" />
    <meta name="viewport" content="width=device-width, initial-scale=1" />
    <title>SafeCommute Live Track</title>
    <style>
      body { font-family: Arial, sans-serif; margin: 24px; }
      .box { border: 1px solid #ddd; border-radius: 10px; padding: 16px; max-width: 600px; }
      .muted { color: #666; }
      .ok { color: #0a7c2f; font-weight: 700; }
    </style>
  </head>
  <body>
    <h2>SafeCommute Live Tracking</h2>
    <div class="box">
      <p><strong>Session:</strong> <span id="session">${req.params.sessionId}</span></p>
      <p><strong>Status:</strong> <span id="status" class="ok">waiting for updates...</span></p>
      <p><strong>Last location:</strong> <span id="location" class="muted">No location yet</span></p>
      <p><strong>Last heartbeat:</strong> <span id="heartbeat" class="muted">No heartbeat yet</span></p>
      <p><strong>Updated at:</strong> <span id="updated" class="muted">-</span></p>
    </div>
    <script>
      const sessionId = document.getElementById('session').textContent.trim();
      const protocol = location.protocol === 'https:' ? 'wss' : 'ws';
      const ws = new WebSocket(\`\${protocol}://\${location.host}/ws\`);
      const statusEl = document.getElementById('status');
      const locationEl = document.getElementById('location');
      const heartbeatEl = document.getElementById('heartbeat');
      const updatedEl = document.getElementById('updated');

      function now() {
        return new Date().toLocaleTimeString();
      }

      ws.onmessage = (e) => {
        const msg = JSON.parse(e.data);
        if (msg.sessionId !== sessionId) return;
        statusEl.textContent = msg.type.replaceAll('_', ' ');
        updatedEl.textContent = now();
        if (msg.type === 'location') {
          locationEl.textContent = msg.location.lat + ', ' + msg.location.lng;
        }
        if (msg.type === 'heartbeat') {
          heartbeatEl.textContent = new Date(msg.timestamp).toLocaleString();
        }
        if (msg.type === 'session_cancel') {
          statusEl.textContent = 'cancelled';
        }
      };

      fetch('/api/session/' + sessionId)
        .then((r) => r.json())
        .then((data) => {
          if (!data.ok) return;
          const s = data.session;
          statusEl.textContent = s.status || 'active';
          if (s.lastLocation) {
            locationEl.textContent = s.lastLocation.lat + ', ' + s.lastLocation.lng;
          }
          if (s.lastHeartbeat) {
            heartbeatEl.textContent = new Date(s.lastHeartbeat).toLocaleString();
          }
          updatedEl.textContent = now();
        })
        .catch(() => {});
    </script>
  </body>
</html>`;
  res.setHeader('Content-Type', 'text/html; charset=utf-8');
  return res.send(html);
});

wss.on('connection', (socket) => {
  wsClients.add(socket);
  socket.send(JSON.stringify({ type: 'connected', at: Date.now() }));
  socket.on('close', () => {
    wsClients.delete(socket);
  });
});

server.listen(PORT, '0.0.0.0', () => {
  console.log(`SafeCommute backend running on http://localhost:${PORT}`);
});
