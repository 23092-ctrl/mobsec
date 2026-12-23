import http from 'node:http';
import { readConfig, configStatus, chatCompletionsUri } from './config.js';
import { buildPrompt, parseModelAnswer, validateTutorRequest } from './validation.js';

export function createGatewayServer(config = readConfig(), fetchImpl = fetch) {
  const rate = new Map();

  function rateLimit(key) {
    const now = Date.now();
    const windowStart = now - config.rateLimitWindowMs;
    const items = (rate.get(key) || []).filter((t) => t > windowStart);
    if (items.length >= config.rateLimitMax) {
      rate.set(key, items);
      return false;
    }
    items.push(now);
    rate.set(key, items);
    return true;
  }

  async function readBody(req) {
    const chunks = [];
    let total = 0;
    for await (const chunk of req) {
      total += chunk.length;
      if (total > config.maxBodyBytes) throw Object.assign(new Error('too_large'), { code: 'too_large' });
      chunks.push(chunk);
    }
    return Buffer.concat(chunks).toString('utf8');
  }

  function send(res, status, body) {
    const text = JSON.stringify(body);
    res.writeHead(status, {
      'content-type': 'application/json; charset=utf-8',
      'cache-control': 'no-store',
      'x-content-type-options': 'nosniff',
    });
    res.end(text);
  }

  function authOk(req) {
    const auth = req.headers.authorization || '';
    return config.authToken && auth === `Bearer ${config.authToken}`;
  }

  async function handleTutor(req, res) {
    if (req.method !== 'POST') return send(res, 405, { error: 'method_not_allowed' });
    if (!authOk(req)) return send(res, 401, { error: 'unauthorized' });
    const ip = req.socket.remoteAddress || 'unknown';
    if (!rateLimit(ip)) return send(res, 429, { error: 'rate_limited' });

    let body;
    try {
      body = JSON.parse(await readBody(req));
    } catch (e) {
      if (e && e.code === 'too_large') return send(res, 413, { error: 'request_too_large' });
      return send(res, 400, { error: 'invalid_json' });
    }

    const valid = validateTutorRequest(body, config);
    if (valid.error) return send(res, 400, { error: valid.error });

    const status = configStatus(config);
    if (!status.configured) return send(res, 503, { error: status.reason });

    const prompt = buildPrompt(valid.value);
    const upstream = chatCompletionsUri(config.upstreamBaseUrl);
    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), config.requestTimeoutMs);
    let upstreamResp;
    try {
      upstreamResp = await fetchImpl(upstream, {
        method: 'POST',
        headers: {
          'authorization': `Bearer ${config.upstreamApiKey}`,
          'content-type': 'application/json',
          'accept': 'application/json',
        },
        body: JSON.stringify({
          model: config.defaultModel,
          messages: [
            { role: 'system', content: prompt.system },
            { role: 'user', content: prompt.user },
          ],
          temperature: 0.2,
          max_tokens: 700,
        }),
        signal: controller.signal,
        redirect: 'error',
      });
    } catch (e) {
      const code = e && e.name === 'AbortError' ? 504 : 502;
      return send(res, code, { error: code === 504 ? 'upstream_timeout' : 'upstream_unavailable' });
    } finally {
      clearTimeout(timer);
    }

    if (!upstreamResp.ok) {
      const code = upstreamResp.status === 401 || upstreamResp.status === 403 ? 502
        : upstreamResp.status === 429 ? 429
        : upstreamResp.status >= 500 ? 502
        : 502;
      return send(res, code, { error: code === 429 ? 'upstream_rate_limited' : 'upstream_error' });
    }

    let upstreamJson;
    try {
      upstreamJson = await upstreamResp.json();
    } catch {
      return send(res, 502, { error: 'invalid_upstream_response' });
    }
    const content = upstreamJson?.choices?.[0]?.message?.content;
    if (typeof content !== 'string' || !content.trim()) return send(res, 502, { error: 'invalid_upstream_response' });
    const parsed = parseModelAnswer(content, prompt.allowedRefs, config, prompt.allowGeneral);
    if (parsed.error) return send(res, 502, { error: parsed.error });

    return send(res, 200, {
      text: parsed.value.text,
      refs: parsed.value.refs,
      uncertain: parsed.value.uncertain,
      provider: 'mobsec-gateway',
      model: config.defaultModel,
    });
  }

  return http.createServer(async (req, res) => {
    try {
      const url = new URL(req.url || '/', `http://${req.headers.host || 'localhost'}`);
      if (req.method === 'GET' && url.pathname === '/healthz') {
        const status = configStatus(config);
        return send(res, 200, { ok: true, configured: status.configured, reason: status.reason });
      }
      if (url.pathname === '/v1/tutor') {
        return await handleTutor(req, res);
      }
      return send(res, 404, { error: 'not_found' });
    } catch {
      return send(res, 500, { error: 'internal_error' });
    }
  });
}

if (import.meta.url === `file://${process.argv[1]}`) {
  const config = readConfig();
  const server = createGatewayServer(config);
  server.listen(config.listenPort, config.listenHost, () => {
    console.log(`mobsec-ai-gateway listening on http://${config.listenHost}:${config.listenPort}`);
  });
}
