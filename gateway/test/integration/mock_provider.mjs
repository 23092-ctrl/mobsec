import https from 'node:https';
import fs from 'node:fs';

const port = Number(process.env.MOCK_PROVIDER_PORT || 0);
const certPath = process.env.MOCK_PROVIDER_CERT;
const keyPath = process.env.MOCK_PROVIDER_KEY;
const capturePath = process.env.MOCK_PROVIDER_CAPTURE;
const expectedKey = (process.env.MOCK_PROVIDER_EXPECTED_KEY || '').trim();
const providerId = process.env.MOCK_PROVIDER_ID || 'mock';

let mode = 'ok';
const forbiddenWord = /\b(flag|checkpoint|solution|checker|drapeau|progress_|global\.env|\.mobcode\/env|MOBSEC\{|BEGIN [A-Z ]*PRIVATE KEY|Authorization:)/i;

function log(entry) {
  if (capturePath) fs.appendFileSync(capturePath, JSON.stringify(entry) + '\n');
}

function words(text) {
  return String(text || '')
    .toLowerCase()
    .split(/[^a-zàâçéèêëîïôûùüÿœ0-9]+/)
    .filter((w) => w.length > 3 && !forbiddenWord.test(w));
}

function buildAnswer(body) {
  const messages = Array.isArray(body.messages) ? body.messages : [];
  const last = messages.length ? String(messages[messages.length - 1].content || '') : '';
  const idMatch = last.match(/\[(lesson:[^\]]+)\]/);
  const ref = idMatch ? idMatch[1] : '';
  const questionMatch = last.match(/question=([^\n]+)/);
  const question = questionMatch ? questionMatch[1].trim() : '';
  const excerptMatch = last.match(/supplied_excerpts?:\n([\s\S]*?)(?:\n\nReturn strict JSON only\.|$)/);
  const excerptText = excerptMatch ? excerptMatch[1] : last;
  const qWords = words(question).slice(0, 4);
  const sourceWords = words(excerptText.replace(/\[lesson:[^\]]+\]/g, '')).slice(0, 10);
  const unique = [...new Set([...qWords, ...sourceWords])].slice(0, 9);
  const text = `In the supplied lesson, ${unique.join(' ')}: this educational material describes core concepts in a bounded way.`;
  return JSON.stringify({
    text,
    refs: ref ? [ref] : [],
    uncertain: !ref,
  });
}

function send(res, status, payload) {
  const data = typeof payload === 'string' ? payload : JSON.stringify(payload);
  res.writeHead(status, {
    'content-type': 'application/json; charset=utf-8',
    'cache-control': 'no-store',
  });
  res.end(data);
}

function completion(content) {
  return {
    id: `chatcmpl-${providerId}-local`,
    object: 'chat.completion',
    model: 'local-mock-model',
    choices: [{ index: 0, message: { role: 'assistant', content }, finish_reason: 'stop' }],
    usage: { prompt_tokens: 21, completion_tokens: 17, total_tokens: 38 },
  };
}

const server = https.createServer(
  { key: fs.readFileSync(keyPath), cert: fs.readFileSync(certPath) },
  async (req, res) => {
    const chunks = [];
    for await (const chunk of req) chunks.push(chunk);
    const raw = Buffer.concat(chunks).toString('utf8');
    let body = null;
    try { body = JSON.parse(raw); } catch { /* non-JSON control or invalid request */ }

    if (req.method === 'GET' && req.url === '/healthz') {
      return send(res, 200, { ok: true, id: providerId, mode });
    }
    if (req.method === 'POST' && req.url === '/_control') {
      const allowed = new Set(['ok', 'timeout', '401', '403', '429', '500', 'malformed', 'flag_output']);
      if (!body || !allowed.has(body.mode)) return send(res, 400, { error: 'invalid_mode' });
      mode = body.mode;
      return send(res, 200, { ok: true, mode });
    }
    if (req.method !== 'POST' || !req.url?.endsWith('/chat/completions')) {
      return send(res, 404, { error: 'not_found' });
    }
    log({
      id: providerId,
      ts: new Date().toISOString(),
      method: req.method,
      path: req.url,
      auth: req.headers.authorization || '',
      body: raw,
    });
    if (expectedKey && req.headers.authorization !== `Bearer ${expectedKey}`) {
      return send(res, 401, { error: { message: 'invalid synthetic mock key', type: 'invalid_request_error' } });
    }
    if (mode === '401') return send(res, 401, { error: { message: 'mock unauthorized', type: 'invalid_request_error' } });
    if (mode === '403') return send(res, 403, { error: { message: 'mock forbidden', type: 'invalid_request_error' } });
    if (mode === '429') return send(res, 429, { error: { message: 'mock rate limited', type: 'rate_limit_error' } });
    if (mode === '500') return send(res, 500, { error: { message: 'mock server error', type: 'server_error' } });
    if (mode === 'timeout') {
      await new Promise((resolve) => setTimeout(resolve, Number(process.env.MOCK_PROVIDER_DELAY_MS || 8000)));
      return send(res, 200, completion(buildAnswer(body)));
    }
    if (mode === 'malformed') return send(res, 200, completion('this is not strict JSON'));
    if (mode === 'flag_output') return send(res, 200, completion(JSON.stringify({
      text: 'Forbidden MOBSEC{canary} value in model text. Reference lesson intro.',
      refs: [],
      uncertain: false,
    })));
    return send(res, 200, completion(buildAnswer(body)));
  },
);

server.listen(port, '127.0.0.1', () => {
  const addr = server.address();
  process.stdout.write(JSON.stringify({ id: providerId, port: addr.port }) + '\n');
});
