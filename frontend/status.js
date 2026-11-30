(function () {
  var d = document.documentElement;
  try {
    var mode = window.localStorage.getItem('site-theme-mode');
    if (mode !== 'auto' && mode !== 'dark' && mode !== 'light') mode = 'auto';
    var isLight = window.matchMedia('(prefers-color-scheme: light)').matches;
    var theme = mode === 'light' ? 'light' : (mode === 'dark' ? 'dark' : (isLight ? 'light' : 'dark'));
    d.setAttribute('data-theme', theme);
    d.setAttribute('data-theme-mode', mode);
    d.style.colorScheme = theme;
  } catch (e) {
    d.setAttribute('data-theme', 'light');
  }

  var code = document.body.getAttribute('data-status-code') || '404';

  function setText(selector, value) {
    if (!value) return;
    var nodes = document.querySelectorAll(selector);
    for (var i = 0; i < nodes.length; i++) nodes[i].textContent = value;
  }

  function paintFavicon(text) {
    var link = document.getElementById('status-favicon');
    if (!link) return;
    var chars = Array.from(String(text || '站').trim() || '站').slice(0, 2).join('');
    var dark = d.getAttribute('data-theme') === 'dark';
    var canvas = document.createElement('canvas');
    canvas.width = 128;
    canvas.height = 128;
    var ctx = canvas.getContext('2d');
    if (!ctx) return;
    var r = 26;
    ctx.beginPath();
    ctx.moveTo(r, 0);
    ctx.arcTo(128, 0, 128, 128, r);
    ctx.arcTo(128, 128, 0, 128, r);
    ctx.arcTo(0, 128, 0, 0, r);
    ctx.arcTo(0, 0, 128, 0, r);
    ctx.closePath();
    ctx.fillStyle = dark ? '#FFFFFF' : '#18181B';
    ctx.fill();
    ctx.fillStyle = dark ? '#18181B' : '#F4F4F5';
    ctx.textAlign = 'center';
    ctx.textBaseline = 'middle';
    ctx.font = '700 ' + (chars.length > 1 ? 62 : 94) + 'px -apple-system,BlinkMacSystemFont,"Helvetica Neue",Arial,"PingFang SC","Microsoft YaHei",sans-serif';
    ctx.fillText(chars, 64, 67);
    link.type = 'image/png';
    link.href = canvas.toDataURL('image/png');
  }

  paintFavicon('站');

  var meta = document.querySelector('meta[name="site-api-base"]');
  var apiBase = meta ? String(meta.content || '').replace(/\/+$/, '') : '';
  if (!apiBase && window.SITE_API_BASE) apiBase = String(window.SITE_API_BASE).replace(/\/+$/, '');
  if (!apiBase && /^(localhost|127\.0\.0\.1|\[::1\])$/.test(window.location.hostname)) apiBase = '';
  if (!apiBase && window.location.hostname && !/^(localhost|127\.0\.0\.1|\[::1\])$/.test(window.location.hostname)) {
    apiBase = 'https://api.' + window.location.hostname.replace(/^www\./, '');
  }

  fetch(apiBase + '/api/site', { cache: 'no-store', headers: { Accept: 'application/json' } })
    .then(function (res) { return res.ok ? res.json() : null; })
    .then(function (payload) {
      var site = payload && payload.site ? payload.site : null;
      if (!site) return;
      var name = String(site.name || '站点').trim() || '站点';
      var avatar = String(site.avatarText || Array.from(name)[0] || '站').trim() || '站';
      setText('[data-site-name]', name);
      setText('[data-site-avatar]', avatar);
      document.title = code + ' · ' + name;
      paintFavicon(avatar);
      setText('[data-site-copyright]', '© ' + new Date().getFullYear() + ' ' + name);
      if (site.footer && typeof site.footer.copyright === 'string' && site.footer.copyright.trim()) {
        setText('[data-site-copyright]', site.footer.copyright);
      }
      var urlEl = document.querySelector('[data-site-url]');
      if (urlEl) {
        urlEl.href = window.location.origin + '/';
        urlEl.textContent = window.location.hostname;
      }
    })
    .catch(function () { /* 静态兜底文案已经足够 */ });
})();
