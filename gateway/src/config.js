export function readConfig(env = process.env) {
  const listenHost = env.MOBSEC_AI_GATEWAY_HOST || '127.0.0.1';
  const listenPort = Number(env.MOBSEC_AI_GATEWAY_PORT || 8787);
  const authToken = (env.MOBSEC_AI_GATEWAY_TOKEN || '').trim();
  const provider = (env.MOBSEC_AI_PROVIDER || 'openai-compatible').trim();
  const upstreamBaseUrl = (env.MOBSEC_AI_UPSTREAM_BASE_URL || '').trim();
  const defaultModel = (env.MOBSEC_AI_MODEL || '').trim();
  const upstreamApiKey = (env.MOBSEC_AI_UPSTREAM_API_KEY || '').trim();
  const maxBodyBytes = Number(env.MOBSEC_AI_MAX_BODY_BYTES || 16 * 1024);
  const maxQuestionChars = Number(env.MOBSEC_AI_MAX_QUESTION_CHARS || 800);
  const maxExcerptChars = Number(env.MOBSEC_AI_MAX_EXCERPT_CHARS || 520);
  const maxExcerpts = Number(env.MOBSEC_AI_MAX_EXCERPTS || 4);
  const maxTextChars = Number(env.MOBSEC_AI_MAX_TEXT_CHARS || 2500);
  const rateLimitWindowMs = Number(env.MOBSEC_AI_RATE_LIMIT_WINDOW_MS || 60_000);
  const rateLimitMax = Number(env.MOBSEC_AI_RATE_LIMIT_MAX || 20);
  const requestTimeoutMs = Number(env.MOBSEC_AI_REQUEST_TIMEOUT_MS || 30_000);
  return {
    listenHost,
    listenPort,
    authToken,
    provider,
    upstreamBaseUrl,
    defaultModel,
    upstreamApiKey,
    maxBodyBytes,
    maxQuestionChars,
    maxExcerptChars,
    maxExcerpts,
    maxTextChars,
    rateLimitWindowMs,
    rateLimitMax,
    requestTimeoutMs,
  };
}

export function configStatus(config) {
  if (!config.authToken) return { configured: false, reason: 'gateway_auth_not_configured' };
  if (config.provider !== 'openai-compatible') return { configured: false, reason: 'provider_not_supported' };
  if (!config.upstreamBaseUrl) return { configured: false, reason: 'upstream_not_configured' };
  if (!config.defaultModel) return { configured: false, reason: 'model_not_configured' };
  if (!config.upstreamApiKey) return { configured: false, reason: 'upstream_key_not_configured' };
  const uri = safeHttps(config.upstreamBaseUrl);
  if (!uri) return { configured: false, reason: 'upstream_invalid' };
  return { configured: true, reason: 'ready' };
}

export function safeHttps(raw) {
  try {
    const uri = new URL(raw);
    if (uri.protocol !== 'https:' || uri.username || uri.password || uri.search || uri.hash) return null;
    return uri;
  } catch {
    return null;
  }
}

export function chatCompletionsUri(baseUrl) {
  const base = safeHttps(baseUrl);
  if (!base) return null;
  const path = base.pathname.replace(/\/+$/, '');
  return new URL(`${base.origin}${path}/chat/completions`);
}
