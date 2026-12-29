(() => {
  const root = document.documentElement;
  const start = Date.parse('2026-12-01T00:00:00+03:00');
  const end = Date.parse('2027-01-08T00:00:00+03:00');
  if (Date.now() < start || Date.now() >= end) return;
  root.classList.add('holiday');
  const preload = document.createElement('link');
  preload.rel = 'preload';
  preload.as = 'image';
  preload.href = 'assets/christmas-lodge.webp';
  if (document.querySelector('link[href="assets/holiday-sky.css"]')) document.head.append(preload);
  try {
    root.classList.toggle('holiday-paused', localStorage.getItem('ginata.holidayPaused') === 'yes');
  } catch { /* Browser storage is optional. */ }

  document.addEventListener('ginata:new-year', () => {
    document.getElementById('holiday-title').innerHTML = 'Happy<br><em>New Year!</em>';
  }, {once: true});

  document.addEventListener('DOMContentLoaded', () => {
    const button = document.querySelector('.motion-switch');
    const syncButton = () => {
      const paused = root.classList.contains('holiday-paused');
      button.title = paused ? 'Play animations' : 'Pause animations';
      button.setAttribute('aria-label', button.title);
      button.querySelector('path').setAttribute('d', paused ? 'M6 3v18l15-9z' : 'M5 4h5v16H5zm9 0h5v16h-5z');
    };
    if (button) {
      syncButton();
      button.addEventListener('click', () => {
        const paused = root.classList.toggle('holiday-paused');
        syncButton();
        try { localStorage.setItem('ginata.holidayPaused', paused ? 'yes' : 'no'); } catch {}
      });
    }
    const header = document.querySelector('.site-header');
    const lights = document.createElement('div');
    lights.className = 'fairy-lights';
    lights.setAttribute('aria-hidden', 'true');
    function fitLights() {
      const count = Math.ceil(header.clientWidth / 190);
      while (lights.childElementCount > count) lights.lastChild.remove();
      for (let i = lights.childElementCount; i < count; i++) {
        const strand = document.createElement('div');
        for (let j = 0; j < 9; j++) {
          const bulb = document.createElement('i');
          bulb.style.setProperty('--drop', Math.round(20 * Math.sin(j * Math.PI / 9)) + 'px');
          bulb.style.animationDelay = -(i + j * 0.6) + 's';
          strand.append(bulb);
        }
        lights.append(strand);
      }
    }
    fitLights();
    window.addEventListener('resize', fitLights);
    header.append(lights);
    // Retire the seasonal layer even if a host leaves the page open for days.
    let expiryTimer;
    function expire() {
      clearTimeout(expiryTimer);
      const remaining = end - Date.now();
      if (remaining > 0) {
        expiryTimer = setTimeout(expire, Math.min(remaining, 86400000));
      } else {
        root.classList.remove('holiday', 'holiday-paused');
        lights.remove();
        document.removeEventListener('visibilitychange', expire);
        window.removeEventListener('pageshow', expire);
        document.dispatchEvent(new Event('ginata:expired'));
        window.removeEventListener('resize', fitLights);
      }
    }
    document.addEventListener('visibilitychange', expire);
    window.addEventListener('pageshow', expire);
    expire();
  });
})();
