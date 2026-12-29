(() => {
  const clock = document.getElementById('new-year-clock');
  if (!clock || !document.documentElement.classList.contains('holiday')) return;

  const midnight = Date.parse('2027-01-01T00:00:00+03:00');
  const units = [
    ['Days', 86400],
    ['Hours', 3600],
    ['Minutes', 60],
    ['Seconds', 1],
  ];
  clock.innerHTML = `
    <div class="ny-title">Countdown to 2027 · Kenya</div>
    <div class="ny-board" role="timer" aria-label="Time until New Year in Kenya">
      ${units.map(([label]) => `
        <div class="ny-unit">
          <span class="ny-flap"><span class="ny-value"></span><span aria-hidden="true" class="ny-leaf"></span></span>
          <span class="ny-label">${label}</span>
        </div>`).join('')}
    </div>
    <div class="ny-trail" aria-hidden="true"><i></i></div>
    <div class="ny-finale" role="status"></div>`;

  const values = clock.querySelectorAll('.ny-value');
  clock.dataset.model = 'flip';
  let timeout;
  function update() {
    clearTimeout(timeout);
    if (document.hidden || clock.dataset.state === 'celebrating') return;

    // Derive the time from the wall clock, including after a sleeping tab wakes.
    const remaining = midnight - Date.now();
    if (remaining <= 0) {
      clock.dataset.state = 'celebrating';
      clock.querySelector('.ny-finale').innerHTML =
        '<div class="ny-title">Happy New Year!</div><div class="ny-year">2027</div>';
      document.dispatchEvent(new Event('ginata:new-year'));
      return;
    }
    let seconds = Math.ceil(remaining / 1000);
    const trail = clock.querySelector('.ny-trail i');
    const elapsed = (60 - seconds % 60) % 60;
    trail.style.transitionDuration = elapsed ? '1s' : '0s';
    trail.style.width = ((elapsed + 1) / 60 * 100) + '%';
    units.forEach(([, size], index) => {
      const amount = Math.floor(seconds / size);
      seconds %= size;
      const next = String(amount).padStart(2, '0');
      const value = values[index];
      const limits = [31, 24, 60, 60];
      value.closest('.ny-unit').style.setProperty('--progress', Math.min(100, amount / limits[index] * 100) + '%');
      if (value.textContent === next) return;
      const previous = value.textContent;
      const leaf = value.nextElementSibling;
      value.textContent = next;
      if (previous && !document.documentElement.classList.contains('holiday-paused')
          && !matchMedia('(prefers-reduced-motion: reduce)').matches) {
        // The upper leaf folds away before the lower leaf lands.
        const sheet = leaf.cloneNode(false);
        sheet.dataset.old = previous;
        sheet.dataset.next = next;
        const bottom = document.createElement('span');
        bottom.textContent = previous;
        sheet.append(bottom);
        leaf.replaceWith(sheet);
      } else {
        leaf.replaceChildren();
        delete leaf.dataset.old;
        delete leaf.dataset.next;
      }
    });
    timeout = setTimeout(update, remaining % 1000 || 1000);
  }

  document.addEventListener('visibilitychange', update);
  document.addEventListener('ginata:expired', () => {
    clearTimeout(timeout);
    document.removeEventListener('visibilitychange',update);
  }, {once:true});
  update();
})();
