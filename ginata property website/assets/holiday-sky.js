(() => {
  const root = document.documentElement;
  const sky = document.querySelector('.holiday .holiday-sky');
  if (!sky) return;
  const motion = matchMedia('(prefers-reduced-motion: reduce)');
  const animate = () => !motion.matches && !root.classList.contains('holiday-paused');
  const hero = sky.closest('.festive');
  const toast = document.createElement('p');
  toast.className = 'winter-wish';
  toast.setAttribute('role','status');
  hero.append(toast);
  let clearWish;
  const found = new Set();
  const secrets = [
    [367,405,'Knock on the door','Karibu! The fire is warm and the cocoa is ready.'],
    [621,259,'Make a wish on the star','A little extra sparkle for your next adventure.'],
    [565,546,'Unwrap the present','Santa left you a quiet morning and a late checkout.']
  ];
  sky.removeAttribute('aria-hidden');
  const buttons = secrets.map(([x,y,label,wish]) => {
    const button = document.createElement('button');
    button.type = 'button';
    button.className = 'winter-secret';
    button.setAttribute('aria-label',label);
    button.onclick = () => {
      found.add(label);
      clearTimeout(clearWish);
      toast.textContent = found.size === 3 ? 'All three found! Asante for hosting with Ginata.' : wish;
      toast.classList.add('shown');
      clearWish = setTimeout(() => toast.classList.remove('shown'),4200);
      if (!animate()) return;
      for (let i=0;i<14;i++) {
        const mote = document.createElement('span');
        mote.setAttribute('aria-hidden','true');
        mote.textContent = i%2 ? '✦' : '•';
        button.append(mote);
        const angle = i*Math.PI/7;
        const r = i%2 ? 70 : 45;
        const effect = mote.animate([
          {opacity:1, transform:'scale(.2)'},
          {opacity:1, offset:.4},
          {opacity:0, transform:'translate('+Math.cos(angle)*r+'px,'+(Math.sin(angle)*r-25)+'px) scale(1.3)'}
        ], {duration:850,easing:'ease-out'});
        effect.onfinish = () => mote.remove();
      }
    };
    sky.append(button);
    return button;
  });
  // Account for the centered crop of the 800 × 640 illustration.
  function position() {
    const w = sky.clientWidth, h = sky.clientHeight;
    const scale = Math.max(w/800,h/640);
    secrets.forEach(([x,y],i) => {
      buttons[i].style.left = (w/2+(x-400)*scale)+'px';
      buttons[i].style.top = (h/2+(y-320)*scale)+'px';
    });
  }
  position();
  new ResizeObserver(position).observe(sky);
  let visible = true;
  function update() {
    sky.classList.toggle('is-visible',visible && !document.hidden);
  }
  new IntersectionObserver(([entry]) => {
    visible = entry.isIntersecting;
    update();
  }).observe(sky);
  document.addEventListener('visibilitychange', update);
  document.addEventListener('ginata:new-year', () => {
    sky.classList.add('is-midnight');
    setTimeout(() => sky.classList.remove('is-midnight'),16000);
  }, {once:true});

  if (!animate() || location.hash || document.hidden || !window.HTMLDialogElement) return;
  const key = Date.now() >= Date.parse('2026-12-31T21:00:00Z') ? 'newyear' : 'christmas';
  try {
    if (sessionStorage.getItem('ginata.intro.'+key)) return;
    sessionStorage.setItem('ginata.intro.'+key,'seen');
  } catch { return; }
  const splash = document.createElement('dialog');
  splash.className = 'ginata-intro';
  splash.setAttribute('aria-label','Season’s greetings from Ginata');
  splash.innerHTML = '<div class="snow-globe" aria-hidden="true"></div><strong>Ginata</strong><p></p><button type="button">Skip intro</button>';
  splash.querySelector('p').textContent = key==='newyear' ? 'Happy New Year 2027!' : 'Merry Christmas!';
  const close = () => { splash.close(); splash.remove(); };
  splash.onclick = close;
  splash.oncancel = close;
  document.body.append(splash);
  if (!splash.showModal) { splash.remove(); return; }
  splash.showModal();
  document.addEventListener('ginata:expired',close,{once:true});
  setTimeout(close,1750);
})();
