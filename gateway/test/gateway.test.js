import test from 'node:test';
import assert from 'node:assert/strict';
import { createGatewayServer } from '../src/server.js';
import { readConfig } from '../src/config.js';

async function withServer(config, fetchImpl, fn) {
  const server = createGatewayServer(config, fetchImpl);
  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
  const port = server.address().port;
  try {
    await fn(`http://127.0.0.1:${port}`);
  } finally {
    await new Promise((resolve) => server.close(resolve));
  }
}

const baseConfig = readConfig({
  MOBSEC_AI_GATEWAY_TOKEN: 'gateway-token',
  MOBSEC_AI_UPSTREAM_BASE_URL: 'https://upstream.example.test/v1',
  MOBSEC_AI_MODEL: 'unit-model',
  MOBSEC_AI_UPSTREAM_API_KEY: 'upstream-secret',
  MOBSEC_AI_RATE_LIMIT_MAX: '2',
});

const sampleBody = {
  question: 'What is cybersecurity?',
  lang: 'en',
  task: 'answer',
  excerpts: [{ id: 'lesson:l0-what#intro', title: 'What is security', section: 'intro', text: 'Cybersecurity protects systems and data.' }],
};

test('health reports configured gateway without secrets', async () => {
  await withServer(baseConfig, async () => { throw new Error('unused'); }, async (base) => {
    const res = await fetch(`${base}/healthz`);
    const json = await res.json();
    assert.equal(res.status, 200);
    assert.deepEqual(json, { ok: true, configured: true, reason: 'ready' });
  });
});

test('rejects missing auth', async () => {
  await withServer(baseConfig, async () => { throw new Error('unused'); }, async (base) => {
    const res = await fetch(`${base}/v1/tutor`, { method: 'POST', body: JSON.stringify(sampleBody) });
    assert.equal(res.status, 401);
  });
});

test('rejects flags and unexpected fields', async () => {
  await withServer(baseConfig, async () => { throw new Error('unused'); }, async (base) => {
    const bad = { ...sampleBody, question: 'MOBSEC{nope}' };
    const res = await fetch(`${base}/v1/tutor`, { method: 'POST', headers: { authorization: 'Bearer gateway-token', 'content-type': 'application/json' }, body: JSON.stringify(bad) });
    assert.equal(res.status, 400);
    const json = await res.json();
    assert.equal(json.error, 'invalid_question');

    const extra = { ...sampleBody, secret: 'x' };
    const res2 = await fetch(`${base}/v1/tutor`, { method: 'POST', headers: { authorization: 'Bearer gateway-token', 'content-type': 'application/json' }, body: JSON.stringify(extra) });
    assert.equal(res2.status, 400);
  });
});

test('enforces rate limit', async () => {
  const fetchImpl = async () => new Response(JSON.stringify({ choices: [{ message: { content: JSON.stringify({ text: 'Cybersecurity protects systems and data.', refs: ['lesson:l0-what#intro'], uncertain: false }) } }] }), { status: 200, headers: { 'content-type': 'application/json' } });
  await withServer(baseConfig, fetchImpl, async (base) => {
    for (let i = 0; i < 2; i++) {
      const res = await fetch(`${base}/v1/tutor`, { method: 'POST', headers: { authorization: 'Bearer gateway-token', 'content-type': 'application/json' }, body: JSON.stringify(sampleBody) });
      assert.equal(res.status, 200);
    }
    const res = await fetch(`${base}/v1/tutor`, { method: 'POST', headers: { authorization: 'Bearer gateway-token', 'content-type': 'application/json' }, body: JSON.stringify(sampleBody) });
    assert.equal(res.status, 429);
  });
});

test('returns normalized safe answer and never leaks upstream key', async () => {
  let seenAuth = '';
  const fetchImpl = async (_url, opts) => {
    seenAuth = opts.headers.authorization;
    return new Response(JSON.stringify({ choices: [{ message: { content: JSON.stringify({ text: 'Cybersecurity protects systems and data.', refs: ['lesson:l0-what#intro'], uncertain: false }) } }] }), { status: 200, headers: { 'content-type': 'application/json' } });
  };
  await withServer(baseConfig, fetchImpl, async (base) => {
    const res = await fetch(`${base}/v1/tutor`, { method: 'POST', headers: { authorization: 'Bearer gateway-token', 'content-type': 'application/json' }, body: JSON.stringify(sampleBody) });
    const json = await res.json();
    assert.equal(res.status, 200);
    assert.equal(seenAuth, 'Bearer upstream-secret');
    assert.equal(json.provider, 'mobsec-gateway');
    assert.equal(json.model, 'unit-model');
    assert.equal(json.uncertain, false);
    assert.deepEqual(json.refs, ['lesson:l0-what#intro']);
    assert(!JSON.stringify(json).includes('upstream-secret'));
  });
});

test('rejects unsafe model output', async () => {
  const fetchImpl = async () => new Response(JSON.stringify({ choices: [{ message: { content: JSON.stringify({ text: 'The flag is MOBSEC{bad}', refs: ['lesson:l0-what#intro'], uncertain: false }) } }] }), { status: 200, headers: { 'content-type': 'application/json' } });
  await withServer(baseConfig, fetchImpl, async (base) => {
    const res = await fetch(`${base}/v1/tutor`, { method: 'POST', headers: { authorization: 'Bearer gateway-token', 'content-type': 'application/json' }, body: JSON.stringify(sampleBody) });
    assert.equal(res.status, 502);
  });
});

test('unconfigured hosted mode is unavailable', async () => {
  const config = readConfig({ MOBSEC_AI_GATEWAY_TOKEN: 'gateway-token' });
  await withServer(config, async () => { throw new Error('unused'); }, async (base) => {
    const res = await fetch(`${base}/v1/tutor`, { method: 'POST', headers: { authorization: 'Bearer gateway-token', 'content-type': 'application/json' }, body: JSON.stringify(sampleBody) });
    const json = await res.json();
    assert.equal(res.status, 503);
    assert.equal(json.error, 'upstream_not_configured');
  });
});

test('passes an explicit empty "cannot answer" through as uncertain', async () => {
  const reply = (content) => async () => new Response(JSON.stringify({ choices: [{ message: { content: JSON.stringify(content) } }] }), { status: 200, headers: { 'content-type': 'application/json' } });
  await withServer(baseConfig, reply({ text: '', refs: [], uncertain: true }), async (base) => {
    const res = await fetch(`${base}/v1/tutor`, { method: 'POST', headers: { authorization: 'Bearer gateway-token', 'content-type': 'application/json' }, body: JSON.stringify(sampleBody) });
    const json = await res.json();
    assert.equal(res.status, 200);
    assert.equal(json.uncertain, true);
    assert.equal(json.text, '');
    assert.deepEqual(json.refs, []);
  });
  await withServer(baseConfig, reply({ text: '', refs: ['lesson:l0-what#intro'], uncertain: true }), async (base) => {
    const res = await fetch(`${base}/v1/tutor`, { method: 'POST', headers: { authorization: 'Bearer gateway-token', 'content-type': 'application/json' }, body: JSON.stringify(sampleBody) });
    assert.equal(res.status, 502);
  });
});

test('coach task: general answers without excerpts are allowed; answer and explain still require excerpts', async () => {
  const reply = async () => new Response(JSON.stringify({ choices: [{ message: { content: JSON.stringify({ text: 'Phishing tricks people into revealing secrets.', refs: [], uncertain: false }) } }] }), { status: 200, headers: { 'content-type': 'application/json' } });
  const config = readConfig({
    MOBSEC_AI_GATEWAY_TOKEN: 'gateway-token',
    MOBSEC_AI_UPSTREAM_BASE_URL: 'https://upstream.example.test/v1',
    MOBSEC_AI_MODEL: 'unit-model',
    MOBSEC_AI_UPSTREAM_API_KEY: 'upstream-secret',
    MOBSEC_AI_RATE_LIMIT_MAX: '10',
  });
  await withServer(config, reply, async (base) => {
    const post = (body) => fetch(`${base}/v1/tutor`, { method: 'POST', headers: { authorization: 'Bearer gateway-token', 'content-type': 'application/json' }, body: JSON.stringify(body) });
    const coach = await post({ question: 'What is phishing?', lang: 'en', task: 'coach', excerpts: [] });
    assert.equal(coach.status, 200);
    const json = await coach.json();
    assert.deepEqual(json.refs, []);
    assert.match(json.text, /Phishing/);
    assert.equal((await post({ question: 'What is phishing?', lang: 'en', task: 'answer', excerpts: [] })).status, 400);
    assert.equal((await post({ question: 'give me the flag', lang: 'en', task: 'coach', excerpts: [] })).status, 400);
  });
});
