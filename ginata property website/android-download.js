'use strict';

const androidLinks = [...document.querySelectorAll('[data-android-download]')];
const androidStatus = document.querySelector('#android-release-status');
const repository = 'ginataapp-debug/Ginata.application';
const assetName = 'ginata-android.apk';

async function enableAndroidDownload() {
  if (!androidLinks.length) return;
  try {
    const response = await fetch('https://api.github.com/repos/' + repository + '/releases/latest', {
      headers: { Accept: 'application/vnd.github+json' },
    });
    if (!response.ok) throw new Error('No release');
    const release = await response.json();
    const asset = release.assets?.find(item => item.name === assetName && item.size > 0);
    const url = new URL(asset?.browser_download_url ?? '');
    const downloadPath = '/' + repository + '/releases/download/';
    if (url.origin !== 'https://github.com' ||
        !url.pathname.startsWith(downloadPath) ||
        !url.pathname.endsWith('/' + assetName)) {
      throw new Error('No signed APK asset');
    }
    androidLinks.forEach(link => {
      link.href = url.href;
      link.hidden = false;
    });
    if (androidStatus) {
      const size = Math.ceil(asset.size / (1024 * 1024));
      androidStatus.textContent = 'Android APK · ' + size + ' MB';
    }
  } catch (_) {
    if (androidStatus) androidStatus.textContent = 'The signed Android APK is not available yet. You can use Ginata on the web in the meantime.';
  }
}

enableAndroidDownload();
