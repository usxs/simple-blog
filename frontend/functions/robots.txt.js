// Cloudflare Pages Function：按当前访问域名生成 robots.txt，避免把生产域名写死在开源代码里。
export async function onRequest(context) {
  let origin = '';
  try { origin = new URL(context.request.url).origin; } catch (e) { origin = ''; }
  const body =
    'User-agent: *\n' +
    'Allow: /\n' +
    'Disallow: /admin\n' +
    'Disallow: /api/\n' +
    (origin ? 'Sitemap: ' + origin + '/sitemap.xml\n' : '');
  return new Response(body, {
    headers: {
      'Content-Type': 'text/plain; charset=utf-8',
      'Cache-Control': 'public, max-age=3600'
    }
  });
}
