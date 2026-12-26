import http from 'node:http';
import { DECISIONS, getDecisionById } from './decision-catalog.mjs';
import { renderCanvasHtml } from './render-canvas.mjs';

const MAX_BODY_BYTES = 32 * 1024;
const VALID_VIEWS = new Set(['map', 'decisions', 'workbench']);

function sendJson(res, statusCode, data) {
  const body = JSON.stringify(data);
  res.writeHead(statusCode, {
    'Content-Type': 'application/json; charset=utf-8',
    'Cache-Control': 'no-store',
  });
  res.end(body);
}

async function readJsonBody(req) {
  const chunks = [];
  let total = 0;
  for await (const chunk of req) {
    total += chunk.length;
    if (total > MAX_BODY_BYTES) {
      throw new Error('Request body too large');
    }
    chunks.push(chunk);
  }
  if (chunks.length === 0) return {};
  const raw = Buffer.concat(chunks).toString('utf8').trim();
  if (!raw) return {};
  return JSON.parse(raw);
}

export async function createCanvasServer(controller) {
  const sseClients = new Set();

  function broadcastSnapshot() {
    const payload = `event: state\ndata: ${JSON.stringify(controller.getSnapshot())}\n\n`;
    for (const res of sseClients) {
      try {
        res.write(payload);
      } catch {
        sseClients.delete(res);
      }
    }
  }

  const server = http.createServer(async (req, res) => {
    const url = new URL(req.url || '/', 'http://127.0.0.1');

    if (req.method === 'GET' && url.pathname === '/') {
      const snap = controller.getSnapshot();
      const html = renderCanvasHtml({
        roadmap: snap.roadmap,
        decisions: DECISIONS,
        uiState: snap.uiState,
        mode: 'extension',
      });
      res.writeHead(200, {
        'Content-Type': 'text/html; charset=utf-8',
        'Cache-Control': 'no-store',
      });
      res.end(html);
      return;
    }

    if (req.method === 'GET' && url.pathname === '/api/state') {
      sendJson(res, 200, controller.getSnapshot());
      return;
    }

    if (req.method === 'GET' && url.pathname === '/api/events') {
      res.writeHead(200, {
        'Content-Type': 'text/event-stream; charset=utf-8',
        'Cache-Control': 'no-cache, no-transform',
        Connection: 'keep-alive',
      });
      res.write(`event: state\ndata: ${JSON.stringify(controller.getSnapshot())}\n\n`);
      sseClients.add(res);
      req.on('close', () => {
        sseClients.delete(res);
      });
      return;
    }

    if (req.method === 'POST' && url.pathname === '/api/select-step') {
      try {
        const body = await readJsonBody(req);
        const step = Number(body.step);
        if (!Number.isFinite(step) || step < 1 || step > 10) {
          sendJson(res, 400, { error: 'step must be a valid roadmap step number (1..10, e.g. 6.5)' });
          return;
        }
        await controller.selectStep(step);
        broadcastSnapshot();
        sendJson(res, 200, controller.getSnapshot());
      } catch (error) {
        sendJson(res, 400, { error: error.message });
      }
      return;
    }

    if (req.method === 'POST' && url.pathname === '/api/view') {
      try {
        const body = await readJsonBody(req);
        if (!VALID_VIEWS.has(body.activeView)) {
          sendJson(res, 400, { error: 'Invalid activeView' });
          return;
        }
        await controller.setActiveView(body.activeView);
        broadcastSnapshot();
        sendJson(res, 200, controller.getSnapshot());
      } catch (error) {
        sendJson(res, 400, { error: error.message });
      }
      return;
    }

    if (req.method === 'POST' && url.pathname === '/api/draft-choice') {
      try {
        const body = await readJsonBody(req);
        const dec = getDecisionById(String(body.decisionId || ''));
        if (!dec) {
          sendJson(res, 400, { error: 'Unknown decisionId' });
          return;
        }
        const opt = dec.options.find((o) => o.id === body.optionId);
        if (!opt) {
          sendJson(res, 400, { error: 'Unknown optionId for decision' });
          return;
        }
        await controller.setDraftChoice(dec.id, opt.id);
        broadcastSnapshot();
        sendJson(res, 200, controller.getSnapshot());
      } catch (error) {
        sendJson(res, 400, { error: error.message });
      }
      return;
    }

    if (req.method === 'POST' && url.pathname === '/api/refresh') {
      try {
        await controller.refreshRoadmap();
        broadcastSnapshot();
        sendJson(res, 200, controller.getSnapshot());
      } catch (error) {
        sendJson(res, 500, { error: error.message });
      }
      return;
    }

    sendJson(res, 404, { error: 'Not found' });
  });

  await new Promise((resolve, reject) => {
    server.once('error', reject);
    server.listen(0, '127.0.0.1', () => {
      server.removeListener('error', reject);
      resolve();
    });
  });

  const addr = server.address();
  const port = typeof addr === 'object' && addr ? addr.port : 0;

  return {
    url: `http://127.0.0.1:${port}/`,
    broadcastSnapshot,
    close: async () => {
      for (const res of sseClients) {
        try {
          res.end();
        } catch {}
      }
      sseClients.clear();
      await new Promise((resolve) => server.close(() => resolve()));
    },
  };
}
