// Configure only after review of the GA4 web stream and public privacy notice.
(() => {
  const id = '';
  const { origin, pathname, search, hash } = location;
  const home = ['/', '/index.html'].includes(pathname);
  if (!/^G-[A-Z0-9]{6,20}$/.test(id) || origin !== 'https://ginata.co.ke' ||
      (!home && !['/download', '/download.html', '/download/'].includes(pathname)) ||
      search || hash || navigator.globalPrivacyControl || navigator.doNotTrack === '1') return;

  const key = 'ginata-metrics-v1';
  let enabled;
  try { enabled = localStorage.getItem(key) === 'yes'; } catch { return; }
  const panel = document.createElement('div');
  panel.className = 'container';
  panel.style.cssText = 'padding:16px 0;text-align:center;font-size:14px';
  const label = document.createElement('span');
  label.textContent = 'Optional Google Analytics helps us measure visits and download clicks. ';
  const button = document.createElement('button');
  button.type = 'button';
  button.style.cssText = 'font:inherit;color:inherit;background:none;border:1px solid currentColor;border-radius:22px;padding:10px 16px;cursor:pointer';
  button.textContent = enabled ? 'Turn off analytics' : 'Allow analytics';
  panel.append(label, button);
  document.querySelector('footer').before(panel);
  button.onclick = () => {
    try { localStorage.setItem(key, enabled ? 'no' : 'yes'); } catch { return; }
    if (enabled) {
      window['ga-disable-' + id] = true;
      for (const item of document.cookie.split(';')) {
        const name = item.split('=')[0].trim();
        if (/^_ga(?:_[A-Z0-9]+)?$/.test(name)) {
          for (const domain of ['', '; Domain=ginata.co.ke']) {
            document.cookie = name + '=; Max-Age=0; Path=/' + domain;
          }
        }
      }
    }
    location.reload();
  };
  if (!enabled) return;
  window.dataLayer = window.dataLayer || [];
  function tag() { window.dataLayer.push(arguments); }
  const page = origin + (home ? '/' : '/download');
  tag('consent', 'default', {analytics_storage:'granted', ad_storage:'denied',
    ad_user_data:'denied', ad_personalization:'denied'});
  tag('js', new Date());
  tag('config', id, {send_page_view:false, page_location:page, page_referrer:'',
    allow_google_signals:false, allow_ad_personalization_signals:false});
  tag('event', 'page_view', {page_location:page});
  document.addEventListener('click', event => {
    const link = event.target.closest('a[href]');
    if (!link) return;
    const url = new URL(link.href, origin);
    if (url.origin === origin && url.pathname === '/app/' && url.search === '?mode=signup') {
      tag('event', 'signup_click', {page_location:page});
    } else if (/^https:\/\/github\.com\/ginataapp-debug\/Ginata\.application\/releases\/download\/android-v[\d.]+-build\.\d+\/Ginata-android-universal\.apk$/.test(url.href)) {
      tag('event', 'apk_download_click', {page_location:page});
    }
  });
  const script = document.createElement('script');
  script.async = true;
  script.referrerPolicy = 'no-referrer';
  script.src = 'https://www.googletagmanager.com/gtag/js?id=' + id;
  document.head.append(script);
})();
