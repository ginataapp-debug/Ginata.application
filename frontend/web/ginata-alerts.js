// Registration has a narrow scope and never intercepts the app's network requests.
window.ginataAlerts = async function (action, key) {
  const result = (state, extra = {}) => JSON.stringify({state, ...extra});
  if (!window.isSecureContext || !('serviceWorker' in navigator) ||
      !('PushManager' in window) || !('Notification' in window)) return result('unsupported');
  try {
    if (Notification.permission === 'denied') return result('blocked');
    if (action === 'enable' && Notification.permission !== 'granted') {
      // Call while the browser is still processing a real tap.
      const choice = await Notification.requestPermission();
      if (choice !== 'granted') return result(choice === 'denied' ? 'blocked' : 'off');
    }
    const scope = new URL('alerts/',document.baseURI).href;
    let registration = await navigator.serviceWorker.getRegistration(scope);
    if (!registration || registration.scope !== scope) {
      if (action !== 'enable') return result('off');
      registration = await navigator.serviceWorker.register('ginata-push.js', {scope, updateViaCache:'none'});
    }
    const worker = registration.installing || registration.waiting || registration.active;
    if (!registration.active && worker) {
      await new Promise((resolve,reject)=>{
        const timeout = setTimeout(reject,12000);
        const check = () => {
          if (worker.state==='activated' || worker.state==='redundant') {
            clearTimeout(timeout);
            worker.removeEventListener('statechange',check);
            worker.state==='activated' ? resolve() : reject();
          }
        };
        worker.addEventListener('statechange',check);
        check();
      });
    }
    let sub = await registration.pushManager.getSubscription();
    if (action === 'disable') {
      if (sub) await sub.unsubscribe();
      return result('off');
    }
    if (action === 'enable') {
      const decode = value => Uint8Array.from(atob(value.replace(/-/g,'+').replace(/_/g,'/')+
        '='.repeat((4-value.length%4)%4)), c=>c.charCodeAt(0));
      const bytes = decode(key);
      const old = sub?.options?.applicationServerKey;
      if (old && (old.byteLength !== bytes.length || bytes.some((b,i)=>new Uint8Array(old)[i] !== b))) {
        await sub.unsubscribe();
        sub = null;
      }
      sub ||= await registration.pushManager.subscribe({userVisibleOnly:true, applicationServerKey:bytes});
    }
    if (!sub) return result('off');
    const hash = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(sub.endpoint));
    const id = Array.from(new Uint8Array(hash), b=>b.toString(16).padStart(2,'0')).join('');
    const data = sub.toJSON();
    return result('on',{id, device:{endpoint:data.endpoint,auth:data.keys.auth,p256dh:data.keys.p256dh}});
  } catch {
    return result('failed');
  }
};
