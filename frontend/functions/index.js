// 首页元信息注入：静态 index.html 只放通用占位，站点名/简介/域名从 /api/site 读取。
// 这样同一份开源代码部署到任何域名都能得到正确的 <title>、description、canonical、og。
const DEFAULT_NAME = '站点';
const DEFAULT_BIO = '这里是我的个人博客，记录技术、折腾与生活。';

function esc(value) {
  return String(value || '')
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&#39;');
}

function apiBase(env, url) {
  const configured = String((env && env.API_BASE_URL) || '').replace(/\/+$/, '');
  if (configured) return configured;
  const host = url.hostname.replace(/^www\./, '');
  return host ? 'https://api.' + host : '';
}

async function loadSite(env, url) {
  const site = {
    name: (env && env.SITE_NAME) ? String(env.SITE_NAME) : DEFAULT_NAME,
    bio: (env && env.SITE_BIO) ? String(env.SITE_BIO) : DEFAULT_BIO,
    url: (env && env.SITE_URL) ? String(env.SITE_URL).replace(/\/+$/, '') : url.origin
  };
  const base = apiBase(env, url);
  if (!base) return site;
  try {
    const res = await fetch(base + '/api/site', { cf: { cacheTtl: 300, cacheEverything: true } });
    if (!res.ok) return site;
    const data = await res.json();
    if (data && data.ok && data.site) {
      if (data.site.name) site.name = String(data.site.name);
      if (data.site.subtitle) site.bio = String(data.site.subtitle);
    }
  } catch (e) { /* 后端不可达时保留通用占位 */ }
  return site;
}

export async function onRequest(context) {
  const url = new URL(context.request.url);
  const assetUrl = new URL('/index.html', url);
  const asset = await context.env.ASSETS.fetch(new Request(assetUrl.toString(), {
    headers: context.request.headers
  }));
  if (!asset.ok) return asset;

  const contentType = asset.headers.get('content-type') || '';
  if (!contentType.includes('text/html')) return asset;

  const site = await loadSite(context.env, url);
  const name = esc(site.name);
  const bio = esc(site.bio);
  const pageUrl = esc(site.url + '/');
  let html = await asset.text();

  html = html.replace(/<title>[\s\S]*?<\/title>/, '<title>' + name + '</title>');
  html = html.replace(/<meta name="description" content="[^"]*" \/>/, '<meta name="description" content="' + bio + '" />');
  html = html.replace(/<meta name="author" content="[^"]*" \/>/, '<meta name="author" content="' + name + '" />');
  html = html.replace(/<link rel="canonical" href="[^"]*" \/>/, '<link rel="canonical" href="' + pageUrl + '" />');
  html = html.replace(/<meta property="og:site_name" content="[^"]*" \/>/, '<meta property="og:site_name" content="' + name + '" />');
  html = html.replace(/<meta property="og:title" content="[^"]*" \/>/, '<meta property="og:title" content="' + name + '" />');
  html = html.replace(/<meta property="og:description" content="[^"]*" \/>/, '<meta property="og:description" content="' + bio + '" />');
  html = html.replace(/<meta property="og:url" content="[^"]*" \/>/, '<meta property="og:url" content="' + pageUrl + '" />');
  html = html.replace(/<meta name="twitter:title" content="[^"]*" \/>/, '<meta name="twitter:title" content="' + name + '" />');
  html = html.replace(/<meta name="twitter:description" content="[^"]*" \/>/, '<meta name="twitter:description" content="' + bio + '" />');
  html = html.replace(/"name":"站点"/, '"name":"' + name.replace(/"/g, '\\"') + '"');
  html = html.replace(/"url":"\/"/, '"url":"' + pageUrl.replace(/"/g, '\\"') + '"');

  const headers = new Headers(asset.headers);
  headers.delete('content-length');
  return new Response(html, { status: asset.status, headers });
}
