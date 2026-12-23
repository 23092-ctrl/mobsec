import https from 'node:https';
import fs from 'node:fs';
import path from 'node:path';
import { spawn } from 'node:child_process';
import { createGatewayServer } from '../../src/server.js';
import { readConfig } from '../../src/config.js';

const dir = process.env.STACK_DIR;
const cert = fs.readFileSync(process.env.MOCK_SERVER_CERT);
const key = fs.readFileSync(process.env.MOCK_SERVER_KEY);
const tls = { cert, key };
const token = process.env.STACK_GATEWAY_TOKEN || 'MOBSEC_SYNTH_GATEWAY_TOKEN_4E10';
const upstreamKey = process.env.STACK_UPSTREAM_KEY || 'MOBSEC_SYNTH_UPSTREAM_KEY_9B42';
const byokKey = process.env.STACK_BYOK_KEY || 'MOBSEC_SYNTH_BYOK_KEY_7F21';

const captures = {
  hostedProvider: path.join(dir, 'capture-hosted-provider.jsonl'),
  byokProvider: path.join(dir, 'capture-byok-provider.jsonl'),
  gateway: path.join(dir, 'capture-gateway.jsonl'),
};
for (const f of Object.values(captures)) fs.writeFileSync(f, '');

function spawnMock(id, port, expectedKey, capturePath, delayMs) {
  return new Promise((resolve, reject) => {
    const child = spawn(process.execPath, [path.join(dir, 'mock_provider.mjs')], {
      env: {
        ...process.env,
        MOCK_PROVIDER_ID: id,
        MOCK_PROVIDER_PORT: String(port),
        MOCK_PROVIDER_CERT: process.env.MOCK_SERVER_CERT,
        MOCK_PROVIDER_KEY: process.env.MOCK_SERVER_KEY,
        MOCK_PROVIDER_CAPTURE: capturePath,
        MOCK_PROVIDER_EXPECTED_KEY: expectedKey,
        MOCK_PROVIDER_DELAY_MS: String(delayMs),
      },
      stdio: ['ignore', 'pipe', 'pipe'],
    });
    child.stderr.on('data', (d) => process.stderr.write(`[${id}] ${d}`));
    child.stdout.once('data', (d) => {
      try { resolve({ child, info: JSON.parse(String(d).trim().split('\n')[0]) }); }
      catch (e) { reject(e); }
    });
  });
}

function serveHandler(handler) {
  return https.createServer(tls, (req, res) => {
    let size = 0;
    const chunks = [];
    req.on('data', (c) => {
      size += c.length;
      chunks.push(c);
    });
    req.on('end', () => {
      fs.appendFileSync(captures.gateway, JSON.stringify({
        ts: new Date().toISOString(),
        method: req.method,
        path: req.url,
        auth: req.headers.authorization || '',
        bytes: size,
        body: Buffer.concat(chunks).toString('utf8'),
      }) + '\n');
      const replay = Object.assign(req, {
        async *[Symbol.asyncIterator]() { yield Buffer.concat(chunks); },
      });
      handler(replay, res);
    });
  });
}

function listen(server, port = 0) {
  return new Promise((resolve) => server.listen(port, '127.0.0.1', () => resolve(server.address().port)));
}

async function main() {
  fs.copyFileSync(new URL('./mock_provider.mjs', import.meta.url), path.join(dir, 'mock_provider.mjs'));

  const hosted = await spawnMock('hosted-upstream', 0, upstreamKey, captures.hostedProvider, 12000);
  const byok = await spawnMock('byok-provider', 0, byokKey, captures.byokProvider, 12000);

  const hostedBase = `https://127.0.0.1:${hosted.info.port}/v1`;
  const gatewayConfig = readConfig({
    MOBSEC_AI_GATEWAY_HOST: '127.0.0.1',
    MOBSEC_AI_GATEWAY_PORT: '0',
    MOBSEC_AI_GATEWAY_TOKEN: token,
    MOBSEC_AI_UPSTREAM_BASE_URL: hostedBase,
    MOBSEC_AI_UPSTREAM_API_KEY: upstreamKey,
    MOBSEC_AI_MODEL: 'local-mock-model',
    MOBSEC_AI_RATE_LIMIT_MAX: '200',
    MOBSEC_AI_REQUEST_TIMEOUT_MS: '2500',
  });
  const gatewayServer = createGatewayServer(gatewayConfig);
  const gatewayPort = await listen(serveHandler(gatewayServer.listeners('request')[0]));

  const unconfiguredConfig = readConfig({
    MOBSEC_AI_GATEWAY_HOST: '127.0.0.1',
    MOBSEC_AI_GATEWAY_PORT: '0',
    MOBSEC_AI_GATEWAY_TOKEN: token,
    MOBSEC_AI_RATE_LIMIT_MAX: '200',
  });
  const unconfiguredServer = createGatewayServer(unconfiguredConfig);
  const unconfiguredPort = await listen(serveHandler(unconfiguredServer.listeners('request')[0]));

  const manifest = {
    caCert: process.env.MOCK_CA_CERT,
    gateway: `https://127.0.0.1:${gatewayPort}`,
    unconfiguredGateway: `https://127.0.0.1:${unconfiguredPort}`,
    byokEndpoint: `https://127.0.0.1:${byok.info.port}/v1`,
    hostedControl: `https://127.0.0.1:${hosted.info.port}/_control`,
    byokControl: `https://127.0.0.1:${byok.info.port}/_control`,
    captures,
    tokens: { gatewayToken: token, upstreamKey, byokKey },
  };
  process.stdout.write(JSON.stringify(manifest) + '\n');

  const shutdown = () => {
    try { hosted.child.kill('SIGTERM'); } catch {}
    try { byok.child.kill('SIGTERM'); } catch {}
    try { gatewayServer.close(); } catch {}
    try { unconfiguredServer.close(); } catch {}
    process.exit(0);
  };
  process.on('SIGTERM', shutdown);
  process.on('SIGINT', shutdown);
}

main().catch((e) => { process.stderr.write(String(e) + '\n'); process.exit(1); });
