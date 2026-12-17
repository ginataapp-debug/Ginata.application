(() => {
  // Flutter's legacy SharedPreferences web plugin stores JSON under this key.
  const key = 'flutter.ginata_appearance';
  const appearances = ['classic', 'sage', 'lagoon', 'boutique', 'eclipse'];
  const apply = (appearance) => {
    const current = appearances.includes(appearance) ? appearance : 'classic';
    document.documentElement.dataset.appearance = current;
    const choice = document.querySelector(`#site-appearance input[value="${current}"]`);
    if (choice) choice.checked = true;
    const chrome = document.querySelector('meta[name="theme-color"]');
    if (chrome) chrome.content = current === 'eclipse' ? '#101113' : '#173e35';
  };
  let saved = 'classic';
  try {
    saved = JSON.parse(localStorage.getItem(key)) ?? saved;
  } catch {
    // Keep the default when browser storage is unavailable.
  }
  apply(saved);

  document.addEventListener('DOMContentLoaded', () => {
    apply(document.documentElement.dataset.appearance);
    document.getElementById('site-appearance')?.addEventListener('change', ({ target }) => {
      apply(target.value);
      try {
        localStorage.setItem(key, JSON.stringify(target.value));
      } catch {
        // The theme still works during this visit.
      }
    });
  });
  window.addEventListener('storage', (event) => {
    if (event.key !== null && event.key !== key) return;
    try {
      apply(JSON.parse(event.newValue));
    } catch {
      apply('classic');
    }
  });
})();
