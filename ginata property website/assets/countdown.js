(() => {
  const clock = document.getElementById('new-year-clock');
  if (!clock || !document.documentElement.classList.contains('holiday')) return;

  const midnight = Date.parse('2027-01-01T00:00:00+03:00');
  const units = [
    ['Days', 86400, 31],
    ['Hours', 3600, 24],
    ['Minutes', 60, 60],
    ['Seconds', 1, 60],
  ];
  clock.innerHTML = `
    <div class="ny-title">Midnight in Kenya · 2027</div>
    <div class="ny-dials" role="timer" aria-label="Time until New Year in Kenya">
      ${units.map(([label]) => `
        <div class="ny-unit">
          <span class="ny-dial"><span class="ny-value"></span></span>
          <span class="ny-label">${label}</span>
        </div>`).join('')}
    </div>
    <div class="ny-finale" role="status"></div>`;

  const values = clock.querySelectorAll('.ny-value');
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
    units.forEach(([, size, range], index) => {
      const amount = Math.floor(seconds / size);
      seconds %= size;
      const next = String(amount).padStart(2, '0');
      const value = values[index];
      if (value.textContent === next) return;
      const previous = value.lastElementChild;
      const digits = document.createElement('span');
      digits.textContent = next;
      if (previous && !document.documentElement.classList.contains('holiday-paused')
          && !matchMedia('(prefers-reduced-motion: reduce)').matches) {
        previous.className = 'outgoing';
        previous.setAttribute('aria-hidden','true');
        digits.className = 'incoming';
        previous.addEventListener('animationend', () => previous.remove(), {once:true});
        value.replaceChildren(previous,digits);
      } else {
        value.replaceChildren(digits);
      }
      value.parentElement.style.setProperty('--turn', `${amount / range}turn`);
    });
    timeout = setTimeout(update, remaining % 1000 || 1000);
  }

  document.addEventListener('visibilitychange', update);
  update();
})();
