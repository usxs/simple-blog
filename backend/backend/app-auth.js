'use strict';

/**
 * App 登录中转（给 iOS 原生 App 用）。
 *
 * 原生 App 无法直接对任意用户域名使用通行密钥（WebAuthn 要求域名写进 App 的
 * Associated Domains），所以这里提供一个同源登录页：
 *
 *   GET  /app-login               登录页（密码 + TOTP 或通行密钥，WebAuthn 在这里完成）
 *   GET  /api/auth/app/status     探测后端是否支持（App 用）
 *   POST /api/auth/app/code       已登录会话换取一次性 code（需登录，同源）
 *   POST /api/auth/app/exchange   用 code 换回会话 token（公开，一次性，60 秒）
 *
 * 登录页完成后把 `code` 拼到 `simpleblog://auth?code=...&state=...` 回跳，
 * App 用 ASWebAuthenticationSession 接住，再调用 exchange 换 token。
 * 这样 App 不需要 WebView，也不会把密码交给原生代码。
 */

const crypto = require('crypto');
const auth = require('./auth');

const CODE_TTL_MS = 60 * 1000;
const MAX_PENDING_CODES = 500;
const RATE_WINDOW_MS = 60 * 1000;
const MAX_CODES_PER_WINDOW = 20;
const MAX_EXCHANGES_PER_WINDOW = 40;
const DEFAULT_REDIRECT = 'simpleblog://auth';
const CALLBACK_PREFIX = 'simpleblog://';

/** code -> { token, username, expiresAt, redirect, state } */
const pendingCodes = new Map();
/** ip -> [timestamp] */
const codeHits = new Map();
const exchangeHits = new Map();

// ---------------- 工具 ----------------

function clientIp(req) {
  const forwarded = String(req.headers['x-forwarded-for'] || '').split(',')[0].trim();
  if (forwarded) return forwarded;
  return (req.socket && req.socket.remoteAddress) || 'unknown';
}

function readCookie(req, name) {
  const header = String(req.headers.cookie || '');
  for (const part of header.split(';')) {
    const index = part.indexOf('=');
    if (index === -1) continue;
    if (part.slice(0, index).trim() !== name) continue;
    try {
      return decodeURIComponent(part.slice(index + 1).trim());
    } catch (e) {
      return part.slice(index + 1).trim();
    }
  }
  return '';
}

function readJson(req, limit) {
  const max = limit || 16 * 1024;
  return new Promise((resolve, reject) => {
    let total = 0;
    const chunks = [];
    req.on('data', (chunk) => {
      total += chunk.length;
      if (total > max) {
        req.destroy();
        reject(Object.assign(new Error('请求体过大'), { status: 413 }));
        return;
      }
      chunks.push(chunk);
    });
    req.on('end', () => {
      if (!chunks.length) return resolve({});
      try {
        resolve(JSON.parse(Buffer.concat(chunks).toString('utf8')));
      } catch (e) {
        reject(Object.assign(new Error('请求格式错误'), { status: 400 }));
      }
    });
    req.on('error', reject);
  });
}

function allow(map, ip, max) {
  const now = Date.now();
  const list = (map.get(ip) || []).filter((time) => now - time < RATE_WINDOW_MS);
  if (list.length >= max) {
    map.set(ip, list);
    return false;
  }
  list.push(now);
  map.set(ip, list);
  if (map.size > 5000) {
    for (const [key, times] of map) {
      if (!times.length || now - times[times.length - 1] > RATE_WINDOW_MS * 2) map.delete(key);
    }
  }
  return true;
}

function cleanup() {
  const now = Date.now();
  for (const [code, record] of pendingCodes) {
    if (record.expiresAt <= now) pendingCodes.delete(code);
  }
  while (pendingCodes.size > MAX_PENDING_CODES) {
    const oldest = pendingCodes.keys().next().value;
    pendingCodes.delete(oldest);
  }
}

function sanitizeState(value) {
  return String(value || '')
    .replace(/[\u0000-\u001f\u007f]/g, '')
    .slice(0, 128);
}

function allowedRedirects() {
  const configured = String(process.env.APP_AUTH_REDIRECTS || '')
    .split(',')
    .map((item) => item.trim())
    .filter(Boolean);
  return configured.length ? configured : [DEFAULT_REDIRECT];
}

/** 只允许白名单地址，或 `simpleblog://` 自定义协议；其他一律拒绝，避免开放重定向。 */
function normalizeRedirect(raw) {
  const text = String(raw || '').trim();
  if (!text) return DEFAULT_REDIRECT;
  if (text.length > 200) return null;
  if (/[\s"'<>]/.test(text)) return null;
  if (allowedRedirects().includes(text)) return text;
  if (text.startsWith(CALLBACK_PREFIX)) return text;
  return null;
}

function json(res, status, payload) {
  res.writeHead(status, {
    'Content-Type': 'application/json; charset=utf-8',
    'Cache-Control': 'no-store',
    'X-Content-Type-Options': 'nosniff',
    'Referrer-Policy': 'no-referrer',
  });
  res.end(JSON.stringify(payload));
}

function html(res, status, body) {
  res.writeHead(status, {
    'Content-Type': 'text/html; charset=utf-8',
    'Cache-Control': 'no-store',
    'X-Content-Type-Options': 'nosniff',
    'Referrer-Policy': 'no-referrer',
    'X-Frame-Options': 'DENY',
    'Content-Security-Policy':
      "default-src 'none'; style-src 'unsafe-inline'; script-src 'unsafe-inline'; " +
      "connect-src 'self'; img-src 'self' data:; base-uri 'none'; form-action 'self'; frame-ancestors 'none'",
  });
  res.end(body);
}

function escapeHtml(text) {
  return String(text || '')
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&#39;');
}

// ---------------- 页面 ----------------

function errorPage(title, detail) {
  return `<!doctype html>
<html lang="zh-CN"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>${escapeHtml(title)}</title>
<style>
  :root { color-scheme: light dark; }
  body { margin: 0; min-height: 100vh; display: grid; place-items: center;
         font: 16px/1.6 -apple-system, BlinkMacSystemFont, "Segoe UI", "PingFang SC", "Hiragino Sans GB", sans-serif;
         background: Canvas; color: CanvasText; padding: 24px; }
  .card { max-width: 380px; width: 100%; border: 1px solid color-mix(in srgb, CanvasText 14%, transparent);
          border-radius: 18px; padding: 28px; text-align: center; }
  h1 { font-size: 20px; margin: 0 0 8px; }
  p { margin: 0; opacity: .72; }
</style></head>
<body><main class="card"><h1>${escapeHtml(title)}</h1><p>${escapeHtml(detail)}</p></main></body></html>`;
}

function renderPage(options) {
  const siteName = escapeHtml(options.siteName || 'Nook');
  const redirect = JSON.stringify(options.redirect);
  const state = JSON.stringify(options.state || '');

  return `<!doctype html>
<html lang="zh-CN">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
<meta name="robots" content="noindex, nofollow">
<meta name="color-scheme" content="light dark">
<title>登录 · ${siteName}</title>
<style>
  :root {
    color-scheme: light dark;
    --accent: #d97757;
    --accent-press: #c2613f;
    --border: color-mix(in srgb, CanvasText 14%, transparent);
    --muted: color-mix(in srgb, CanvasText 62%, transparent);
    --field: color-mix(in srgb, CanvasText 5%, transparent);
  }
  * { box-sizing: border-box; }
  body {
    margin: 0; min-height: 100vh; padding: 28px 20px;
    display: grid; place-items: center;
    background: Canvas; color: CanvasText;
    font: 16px/1.55 -apple-system, BlinkMacSystemFont, "Segoe UI", "PingFang SC", "Hiragino Sans GB", "Microsoft YaHei", sans-serif;
    -webkit-font-smoothing: antialiased;
  }
  .card { width: 100%; max-width: 380px; }
  .brand { display: flex; align-items: center; gap: 9px; font-weight: 650; letter-spacing: .01em; margin-bottom: 22px; }
  .dot { width: 26px; height: 26px; border-radius: 9px; background: linear-gradient(145deg, #e8946f, var(--accent)); display: inline-block; }
  h1 { font-size: 26px; line-height: 1.2; letter-spacing: -.02em; margin: 0 0 8px; }
  .hint { margin: 0 0 22px; color: var(--muted); font-size: 14.5px; }
  form { display: grid; gap: 14px; }
  label { display: grid; gap: 6px; font-size: 13px; font-weight: 600; color: var(--muted); }
  input {
    width: 100%; padding: 12px 13px; font: inherit; font-size: 16px;
    color: inherit; background: var(--field);
    border: 1px solid var(--border); border-radius: 12px; outline: none;
    transition: border-color .15s ease, box-shadow .15s ease;
  }
  input:focus { border-color: var(--accent); box-shadow: 0 0 0 3px color-mix(in srgb, var(--accent) 22%, transparent); }
  button {
    font: inherit; font-weight: 650; padding: 13px 16px; border-radius: 12px;
    border: 1px solid transparent; cursor: pointer; transition: transform .06s ease, opacity .15s ease, background .15s ease;
  }
  button:active { transform: scale(.985); }
  button:disabled { opacity: .55; cursor: default; }
  #login-btn { background: var(--accent); color: #fff; margin-top: 4px; }
  #login-btn:hover:not(:disabled) { background: var(--accent-press); }
  .secondary { background: transparent; color: inherit; border-color: var(--border); width: 100%; }
  .secondary:hover:not(:disabled) { background: var(--field); }
  .divider { display: flex; align-items: center; gap: 12px; margin: 20px 0; color: var(--muted); font-size: 12.5px; }
  .divider::before, .divider::after { content: ""; flex: 1; height: 1px; background: var(--border); }
  .status { min-height: 22px; margin: 16px 0 0; font-size: 13.5px; color: var(--muted); text-align: center; }
  .status.error { color: #d0453a; }
  .status.ok { color: #2f8a52; }
  .foot { margin: 22px 0 0; font-size: 12px; color: var(--muted); text-align: center; }
  .hidden { display: none; }
  @media (prefers-reduced-motion: reduce) { * { transition: none; } }
</style>
</head>
<body>
<main class="card">
  <div class="brand"><span class="dot" aria-hidden="true"></span>${siteName}</div>
  <h1>登录到 App</h1>
  <p class="hint" id="hint">使用本站账号登录，完成后会自动返回「Nook」App。</p>

  <form id="login-form" novalidate>
    <label>用户名<input id="username" name="username" autocomplete="username" autocapitalize="none" autocorrect="off" spellcheck="false" required></label>
    <label>密码<input id="password" name="password" type="password" autocomplete="current-password" required></label>
    <label id="totp-row" class="hidden">两步验证码<input id="totp" name="totp" inputmode="numeric" autocomplete="one-time-code" maxlength="8"></label>
    <button type="submit" id="login-btn">登录</button>
  </form>

  <div class="divider"><span>或</span></div>
  <button type="button" id="passkey-btn" class="secondary">使用通行密钥</button>

  <p class="status" id="status" role="status" aria-live="polite"></p>
  <p class="foot">登录后 App 会获得独立会话，可随时在后台「会话管理」中下线。</p>
</main>

<script>
(function () {
  'use strict';
  var REDIRECT = ${redirect};
  var STATE = ${state};

  var $ = function (id) { return document.getElementById(id); };
  var form = $('login-form');
  var loginBtn = $('login-btn');
  var passkeyBtn = $('passkey-btn');
  var statusEl = $('status');
  var totpRow = $('totp-row');

  function setStatus(text, kind) {
    statusEl.textContent = text || '';
    statusEl.className = 'status' + (kind ? ' ' + kind : '');
  }

  function setBusy(busy) {
    loginBtn.disabled = busy;
    passkeyBtn.disabled = busy;
  }

  function post(url, body) {
    return fetch(url, {
      method: 'POST',
      credentials: 'same-origin',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(body || {})
    }).then(function (res) {
      return res.json().catch(function () { return {}; }).then(function (data) {
        if (!res.ok || data.ok === false) {
          var error = new Error(data.error || ('请求失败（HTTP ' + res.status + '）'));
          error.status = res.status;
          error.data = data;
          throw error;
        }
        return data;
      });
    });
  }

  function callbackURL(code) {
    var separator = REDIRECT.indexOf('?') === -1 ? '?' : '&';
    return REDIRECT + separator + 'code=' + encodeURIComponent(code) + '&state=' + encodeURIComponent(STATE);
  }

  function returnToApp() {
    return post('/api/auth/app/code', { redirect: REDIRECT, state: STATE }).then(function (data) {
      setStatus('登录成功，正在返回 App…', 'ok');
      window.location.replace(callbackURL(data.code));
    });
  }

  function checkAlreadyAuthed() {
    return fetch('/api/auth/status', { credentials: 'same-origin' })
      .then(function (res) { return res.json(); })
      .then(function (data) {
        if (data && data.authed) {
          setBusy(true);
          setStatus('检测到已登录，正在返回 App…', 'ok');
          return returnToApp();
        }
        return null;
      })
      .catch(function () { return null; });
  }

  // ---- 密码 + TOTP ----

  form.addEventListener('submit', function (event) {
    event.preventDefault();
    var username = $('username').value.trim();
    var password = $('password').value;
    var totp = $('totp').value.trim();
    if (!username || !password) {
      setStatus('请填写用户名和密码', 'error');
      return;
    }
    setBusy(true);
    setStatus('正在登录…');
    post('/api/auth/login', { username: username, password: password, totpCode: totp || undefined })
      .then(function () {
        setStatus('登录成功，正在返回 App…', 'ok');
        return returnToApp();
      })
      .catch(function (error) {
        if (error.data && error.data.needTotp) {
          totpRow.classList.remove('hidden');
          $('totp').focus();
          setStatus('请输入两步验证码', 'error');
        } else {
          setStatus(error.message || '登录失败，请检查账号密码', 'error');
        }
        setBusy(false);
      });
  });

  // ---- 通行密钥 ----

  function toBase64URL(buffer) {
    var bytes = new Uint8Array(buffer);
    var text = '';
    for (var i = 0; i < bytes.length; i += 1) text += String.fromCharCode(bytes[i]);
    return btoa(text).replace(/\\+/g, '-').replace(/\\//g, '_').replace(/=+$/, '');
  }

  function fromBase64URL(value) {
    var text = String(value).replace(/-/g, '+').replace(/_/g, '/');
    var raw = atob(text);
    var bytes = new Uint8Array(raw.length);
    for (var i = 0; i < raw.length; i += 1) bytes[i] = raw.charCodeAt(i);
    return bytes.buffer;
  }

  passkeyBtn.addEventListener('click', function () {
    if (!window.PublicKeyCredential || !navigator.credentials) {
      setStatus('当前浏览器不支持通行密钥', 'error');
      return;
    }
    setBusy(true);
    setStatus('正在唤起通行密钥…');
    post('/api/auth/passkey/login-options', {})
      .then(function (data) {
        var publicKey = data.publicKey || data.options;
        if (!publicKey) throw new Error('服务器没有返回通行密钥参数');
        publicKey.challenge = fromBase64URL(publicKey.challenge);
        (publicKey.allowCredentials || []).forEach(function (item) {
          item.id = fromBase64URL(item.id);
        });
        return navigator.credentials.get({ publicKey: publicKey });
      })
      .then(function (credential) {
        return post('/api/auth/passkey/login', {
          credentialId: credential.id,
          clientDataJSON: toBase64URL(credential.response.clientDataJSON),
          authenticatorData: toBase64URL(credential.response.authenticatorData),
          signature: toBase64URL(credential.response.signature)
        });
      })
      .then(function () {
        setStatus('登录成功，正在返回 App…', 'ok');
        return returnToApp();
      })
      .catch(function (error) {
        var message = error && error.message ? error.message : '通行密钥登录失败';
        if (error && error.name === 'NotAllowedError') message = '已取消通行密钥验证';
        setStatus(message, 'error');
        setBusy(false);
      });
  });

  checkAlreadyAuthed();
})();
</script>
</body>
</html>`;
}

// ---------------- 路由处理 ----------------

function handleLoginPage(req, res) {
  const parsed = new URL(req.url || '/app-login', 'http://localhost');
  const redirect = normalizeRedirect(parsed.searchParams.get('redirect'));
  if (!redirect) {
    return html(res, 400, errorPage('回调地址不受信任', '请从「Nook」App 内重新打开登录页面。'));
  }
  let siteName = 'Nook';
  try {
    const info = auth.getSiteInfo();
    if (info && (info.name || info.title)) siteName = info.name || info.title;
  } catch (e) { /* 读取站点信息失败时用默认名 */ }
  return html(res, 200, renderPage({
    redirect,
    state: sanitizeState(parsed.searchParams.get('state')),
    siteName,
  }));
}

function handleStatus(req, res) {
  return json(res, 200, { ok: true, enabled: true });
}

async function handleCreateCode(req, res) {
  const ip = clientIp(req);
  if (!allow(codeHits, ip, MAX_CODES_PER_WINDOW)) {
    return json(res, 429, { ok: false, error: '请求过于频繁，请稍后再试' });
  }
  if (!auth.isAuthenticated(req)) {
    return json(res, 401, { ok: false, error: '请先登录' });
  }

  let body;
  try {
    body = await readJson(req);
  } catch (e) {
    return json(res, e.status || 400, { ok: false, error: e.message });
  }

  const redirect = normalizeRedirect(body.redirect);
  if (!redirect) {
    return json(res, 400, { ok: false, error: '回调地址不受信任' });
  }

  const session = auth.getSession(req);
  const token = readCookie(req, auth.SESSION_COOKIE);
  if (!session || !token || token.length !== 64) {
    return json(res, 401, { ok: false, error: '登录状态已失效，请重新登录' });
  }

  cleanup();
  const code = crypto.randomBytes(24).toString('base64url');
  pendingCodes.set(code, {
    token,
    username: session.username || '',
    expiresAt: Date.now() + CODE_TTL_MS,
    redirect,
    state: sanitizeState(body.state),
  });

  return json(res, 200, {
    ok: true,
    code,
    redirect,
    state: sanitizeState(body.state),
    expiresIn: Math.floor(CODE_TTL_MS / 1000),
  });
}

async function handleExchange(req, res) {
  const ip = clientIp(req);
  if (!allow(exchangeHits, ip, MAX_EXCHANGES_PER_WINDOW)) {
    return json(res, 429, { ok: false, error: '请求过于频繁，请稍后再试' });
  }

  let body;
  try {
    body = await readJson(req);
  } catch (e) {
    return json(res, e.status || 400, { ok: false, error: e.message });
  }

  const code = String(body.code || '').trim();
  if (!/^[A-Za-z0-9_-]{16,120}$/.test(code)) {
    return json(res, 400, { ok: false, error: '登录码格式不正确' });
  }

  const record = pendingCodes.get(code);
  if (!record) {
    return json(res, 401, { ok: false, error: '登录码已失效，请重新登录' });
  }
  // 一次性：无论后续校验是否通过都作废
  pendingCodes.delete(code);
  if (record.expiresAt <= Date.now()) {
    return json(res, 401, { ok: false, error: '登录码已过期，请重新登录' });
  }

  return json(res, 200, {
    ok: true,
    username: record.username,
    token: record.token,
  });
}

module.exports = {
  handleLoginPage,
  handleStatus,
  handleCreateCode,
  handleExchange,
};
