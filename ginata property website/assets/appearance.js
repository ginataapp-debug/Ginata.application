(() => {
  // Flutter's legacy SharedPreferences web plugin stores JSON under this key.
  const key = 'flutter.ginata_appearance';
  const appearances = ['classic', 'sage', 'boutique'];
  const apply = (appearance) => {
    const current = appearances.includes(appearance) ? appearance : 'classic';
    document.documentElement.dataset.appearance = current;
    document.querySelectorAll('[data-theme-choice]').forEach((button) => {
      button.setAttribute('aria-pressed', String(button.dataset.themeChoice === current));
    });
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
    document.querySelectorAll('[data-theme-choice]').forEach((button) => {
      button.addEventListener('click', () => {
        const appearance = button.dataset.themeChoice;
        apply(appearance);
        try {
          localStorage.setItem(key, JSON.stringify(appearance));
        } catch {
          // The theme still works during this visit.
        }
      });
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
