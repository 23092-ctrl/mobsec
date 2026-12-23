// Test-only HTTPS front for the real gateway (same handler, same config), for testing Hosted mode from an emulator.
// Certificates come from test/integration/generate_certs.sh (a short-lived local test CA); never use them in production.
import https from 'node:https';
import fs from 'node:fs';
import { createGatewayServer } from '../src/server.js';
import { readConfig } from '../src/config.js';

const dir = process.env.MOBSEC_AI_TLS_DIR;
if (!dir) {
  console.error('Set MOBSEC_AI_TLS_DIR to the folder written by test/integration/generate_certs.sh');
  process.exit(1);
}
const port = Number(process.env.MOBSEC_AI_HTTPS_PORT || 8443);
const handler = createGatewayServer(readConfig()).listeners('request')[0];
https
  .createServer({ cert: fs.readFileSync(`${dir}/server.pem`), key: fs.readFileSync(`${dir}/server.key`) }, handler)
  .listen(port, '127.0.0.1', () => console.log(`mobsec gateway (https, local test CA) on https://127.0.0.1:${port}`));
