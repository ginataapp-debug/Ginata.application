(() => {
  const loadedRevision = document.querySelector('meta[name="ginata-revision"]')?.content;
  const notice = document.getElementById('ginata-update');
  if (!loadedRevision || !notice) return;

  let checking = false;
  async function checkForUpdate() {
    if (checking || document.hidden || !notice.hidden) return;
    checking = true;
    try {
      const manifest = new URL('../deployment.json', document.baseURI);
      const response = await fetch(manifest, { cache: 'no-store' });
      if (!response.ok) return;
      const { revision } = await response.json();
      if (/^[a-f0-9]{40}$/.test(revision) && revision !== loadedRevision) {
        notice.hidden = false;
      }
    } catch {
      // The open app remains usable during temporary network failures.
    } finally {
      checking = false;
    }
  }

  notice.querySelector('button').addEventListener('click', () => window.location.reload());
  document.addEventListener('visibilitychange', checkForUpdate);
  window.addEventListener('focus', checkForUpdate);
  window.setInterval(checkForUpdate, 60_000);
  checkForUpdate();
})();
