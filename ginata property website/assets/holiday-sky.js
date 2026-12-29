(() => {
  const root = document.documentElement;
  const sky = document.querySelector('.holiday .holiday-sky');
  if (!sky) return;
  const links = [...document.querySelectorAll('.site-header .site-nav > a[href^="#"]')];
  const icons = {'#about':'leaf','#workspace':'monitor','#how-it-works':'grid','#pricing':'wallet','#faq':'message'};
  for (const link of links) {
    const id = icons[link.hash];
    if (id) link.insertAdjacentHTML('afterbegin','<svg aria-hidden="true" class="icon holiday-link-icon"><use href="#i-'+id+'"/></svg>');
  }
  const sections = links.map(link=>document.getElementById(link.hash.slice(1)));
  let selected;
  function highlightSection() {
    const current = links.find((_,i)=>{
      const rect=sections[i]?.getBoundingClientRect();
      return rect && rect.top<=125 && rect.bottom>125;
    });
    if (selected===current) return;
    selected?.removeAttribute('aria-current');
    current?.setAttribute('aria-current','location');
    selected=current;
  }
  highlightSection();
  window.addEventListener('scroll',highlightSection,{passive:true});
  window.addEventListener('resize',highlightSection);
  document.addEventListener('ginata:expired',()=>{
    window.removeEventListener('scroll',highlightSection);
    window.removeEventListener('resize',highlightSection);
    selected?.removeAttribute('aria-current');
  },{once:true});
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
    [433,658,'Knock on the door','Karibu! The fire is warm and the cocoa is ready.'],
    [845,315,'Make a wish on the star','A little extra sparkle for your next adventure.'],
    [867,730,'Unwrap the present','Santa left you a quiet morning and a late checkout.']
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

    return button;
  });
  // Hotspots use thousandths of the square painted scene.
  const scene = document.createElement('div');
  scene.className = 'lodge-scene';
  sky.append(scene);
  secrets.forEach(([x,y],i) => {
    buttons[i].style.left = x/10+'%';
    buttons[i].style.top = y/10+'%';
    scene.append(buttons[i]);
  });
  const snow = document.createElement('div');
  snow.className = 'painted-snow';
  snow.setAttribute('aria-hidden','true');
  for (let i=1; i<=42; i++) {
    const flake = document.createElement('i');
    flake.style.cssText = 'left:'+ (i*.618%1*100)+'%;animation-delay:-'+(i*1.37%10)+'s;animation-duration:'+(6+i%5)+'s;width:'+(2+i%4)+'px';
    snow.append(flake);
  }
  scene.append(snow);
  for (const [x,y] of [[84.5,31.5],[44,52],[35.6,62],[51.6,62],[86,50],[79,58],[87,67],[40,82],[66,91]]) {
    const glow = document.createElement('i');
    glow.className='candle';
    glow.style.cssText='left:'+x+'%;top:'+y+'%;animation-delay:-'+x%3+'s';
    scene.append(glow);
  }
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

    if (!animate()) return;
    const fireworks = document.createElement('div');
    fireworks.className = 'lodge-fireworks';
    fireworks.setAttribute('aria-hidden','true');
    for (const [x,y,delay,color] of [[70,24,0,'#ffe899'],[22,12,.65,'#ffab84'],[88,15,1.2,'#fff7bf']]) {
      const burst = document.createElement('div');
      burst.style.cssText = 'left:'+x+'%;top:'+y+'%;color:'+color+';--launch:'+delay+'s';
      for (let i=0; i<24; i++) {
        const spark = document.createElement('i');
        spark.style.setProperty('--angle',i*15+'deg');
        burst.append(spark);
      }
      fireworks.append(burst);
    }
    scene.append(fireworks);
    setTimeout(() => fireworks.remove(),9500);
  }, {once:true});

  const replay = document.createElement('button');
  replay.type = 'button';
  replay.className = 'holiday-replay';
  replay.textContent = 'Replay greeting';
  replay.setAttribute('aria-label','Replay the Christmas lodge greeting');
  hero.append(replay);
  replay.addEventListener('click', () => showIntro(true));
  // Keep the chimney at the painted coordinates. The foreground snow moves
  // independently while the tappable door, star and gift stay on the house.
  const winter = new AbortController();
  const passive = {signal:winter.signal,passive:true};
  let breeze=0;
  function tilt(e) {
    if(!animate() || !visible) return;
    const r=hero.getBoundingClientRect();
    const x=e ? Math.max(-1,Math.min(1,2*(e.clientX-r.left)/r.width-1)) : 0;
    const y=e ? Math.max(-1,Math.min(1,2*(e.clientY-r.top)/r.height-1)) : 0;
    breeze=x;
    scene.style.setProperty('--yaw',x*4+'deg');
    scene.style.setProperty('--pitch',-y*3+'deg');
    scene.style.setProperty('--drift',-x*14+'px');
  }
  hero.addEventListener('pointermove',tilt,passive);
  hero.addEventListener('pointerdown',tilt,passive);
  hero.addEventListener('pointerleave',()=>tilt(null),passive);

  function chimney(parent,film) {
    const canvas=document.createElement('canvas');
    canvas.width=180; canvas.height=210;
    canvas.className='hearth-plume';
    canvas.setAttribute('aria-hidden','true');
    const c=canvas.getContext('2d');
    if(!c) return ()=>{};
    parent.append(canvas);
    let timer;
    function draw() {
      if(!parent.isConnected) return;
      const active=animate()&&!document.hidden&&(film? !film.paused : visible&&!document.querySelector('.ginata-intro[open]'));
      timer=setTimeout(draw,active?55:350);
      c.clearRect(0,0,180,210);
      if(!active) return;
      if(film){
        // Follow the seven-second dolly in the lodge clip.
        const z=(1-Math.cos(Math.PI*2*film.currentTime/7))/2;
        canvas.style.left=(22-7.6*z)+'%';
        canvas.style.top=(22-15.6*z)+'%';
      }
      const t=performance.now()/1000;
      for(let n=0;n<54;n++){
        const age=(t*.33+n/54)%1;
        const gust=film?0:breeze;
        const x=48+age*(53+gust*18)+Math.sin(age*10-t*1.6)*age*19+Math.cos(n*29)*age*13;
        const y=207-184*age;
        const size=7+age*(27+Math.sin(n*7)*8);
        const mist=c.createRadialGradient(x,y,0,x,y,size);
        mist.addColorStop(0,'rgba(255,239,216,'+(.19*Math.pow(1-age,1.5))+')');
        mist.addColorStop(1,'rgba(203,224,248,0)');
        c.fillStyle=mist;c.fillRect(x-size,y-size,size*2,size*2);
      }
    }
    draw();
    return ()=>{clearTimeout(timer);canvas.remove()};
  }
  const stopSmoke=chimney(scene);
  const caps=document.querySelectorAll('.button:not(dialog *),.feature-card,.account-card,.price-card,.closing-card,.ny-board,.calendar-card,.stay-example,.holiday-replay');
  caps.forEach(el=>el.classList.add('snow-cap'));
  caps.forEach(cap=>cap.addEventListener('click',e=>{
    const target=e.target.closest?.('.snow-cap:not(.brushed)');
    if(!target||!animate()) return;
    target.classList.add('brushed');
    const r=target.getBoundingClientRect();
    if(target.animate)target.animate([{translate:'0 0'},{translate:'-2px 1px'},{translate:'2px 0'},{translate:'0 0'}],{duration:220});
    for(let i=0;i<14;i++){
      const dot=document.createElement('i');
      dot.className='snow-dust';
      dot.setAttribute('aria-hidden','true');
      dot.style.left=r.left+r.width*(.14+.72*i/13)+'px';
      dot.style.top=r.top+'px';
      document.body.append(dot);
      const x=60*(Math.random()-.5);
      const flight=dot.animate([{opacity:1},{translate:x+'px -16px',offset:.24},{translate:2*x+'px 75px',opacity:0}],{duration:540+Math.random()*350});
      flight.oncancel=flight.onfinish=()=>dot.remove();
    }
    setTimeout(()=>target.classList.remove('brushed'),5200);
  },{signal:winter.signal,capture:true}));
  document.addEventListener('ginata:expired',()=>{
    winter.abort();stopSmoke();
    caps.forEach(el=>el.classList.remove('snow-cap'));
  },{once:true});
  function showIntro(force = false) {
    if (!animate() || (!force && location.hash) || document.hidden || !window.HTMLDialogElement ||
        document.querySelector('dialog.ginata-intro')) return;
  const key = Date.now() >= Date.parse('2026-12-31T21:00:00Z') ? 'newyear' : 'christmas';
  try {
    if (!force && sessionStorage.getItem('ginata.intro.manual.v1.'+key)) return;
    // Only remember a greeting once the guest explicitly opens or skips it.
  } catch { return; }
  const splash = document.createElement('dialog');
  splash.className = 'ginata-intro';
  splash.setAttribute('aria-label','Season’s greetings from Ginata');
  // A small cut-paper forest, built once for the opening scene.
  const forest = [0,1,2].map(layer => {
    let trees = '';
    for (let i=0;i<60;i++) {
      const x = i*25;
      const edge = Math.abs(x-735)/735;
      const y = 295 - (130-48*layer)*edge*edge;
      const scale = (.32 + .64*edge) * (.5 + (i*13%19)/22);
      trees += '<use href="#fir" transform="translate('+x+' '+y+') scale('+scale+')"/>';
    }
    return '<g fill="'+['#19615a','#0c4743','#062e31'][layer]+'">'+trees+
      '<path d="M0 '+(165+48*layer)+' Q735 '+(423-48*layer)+' 1470 '+(165+48*layer)+' V350H0Z"/></g>';
  }).join('');
  splash.innerHTML = `
    <svg class="intro-forest" aria-hidden="true" viewBox="0 0 1470 340" preserveAspectRatio="none">
      <defs><path id="fir" d="M0 -144L-17 -94L-9 -98L-26 -65L-15 -68L-33 -33L-21 -37L-40 0H40L21 -37L33 -33L15 -68L26 -65L9 -98L17 -94Z"/></defs>
      ${forest}
    </svg>
    <div class="intro-flakes" aria-hidden="true"></div>
    <strong>Ginata</strong><p></p>
    <div class="snow-globe">
      <button type="button" class="glass-ball" aria-label="Shake the snow globe" title="Shake the snow globe">
      <span class="lodge-film"><video autoplay muted playsinline loop disablepictureinpicture preload="auto" poster="assets/christmas-lodge.webp" src="assets/christmas-lodge-journey.mp4"></video></span>
        <span class="flurry" aria-hidden="true"></span>
        <span class="glass-sheen" aria-hidden="true"></span>
      </button>
      <div class="globe-base" aria-hidden="true"><span>✦</span></div>
    </div>
    <div class="pendant">
      <svg class="elastic-rope"  aria-hidden="true">
        <defs>
          <linearGradient id="rope-silk"><stop stop-color="#711c2c"/><stop offset=".32" stop-color="#ef5860"/><stop offset=".58" stop-color="#bc253c"/><stop offset="1" stop-color="#6c1428"/></linearGradient>
          <linearGradient id="rope-gold" x1="0" x2="1" y1="0" y2="1"><stop stop-color="#8f5925"/><stop offset=".28" stop-color="#fff1ad"/><stop offset=".72" stop-color="#e6ac5f"/><stop offset="1" stop-color="#7b481f"/></linearGradient>
        </defs>
        <path class="rope-shadow" d="M130 0 C130 22 130 48 130 77" stroke="#021d1a" stroke-width="13" fill="none" stroke-linecap="round"/>
        <path class="rope-main" d="M130 0 C130 22 130 48 130 77" stroke="url(#rope-silk)" stroke-width="9" fill="none" stroke-linecap="round"/>
        <path class="rope-twist" d="M130 0 C130 22 130 48 130 77" stroke="#ffd28b" stroke-width="1.3" stroke-dasharray="3 5" fill="none" stroke-linecap="round"/>
        <g class="rope-ring">
          <circle r="23" fill="#072e2a" stroke="url(#rope-gold)" stroke-width="4"/>
          <circle r="19" fill="none" stroke="#fdd491" stroke-width=".8"/>
          <path class="charm" fill="url(#rope-gold)" d="M0-15Q2-3 13 0Q2 3 0 15Q-2 3-13 0Q-2-3 0-15"/>
          <path class="check" d="M-9 0l6 6 12-13" fill="none" stroke="#fff4c9" stroke-width="3.5" stroke-linecap="round" stroke-linejoin="round"/>
          <rect x="-5" y="-28" width="10" height="6" rx="2" fill="url(#rope-gold)"/>
        </g>
      </svg>
      <button class="rope-grip" type="button" aria-label="Tug the gold star to open Ginata, or press Enter"></button>
    </div><span class="pull-cue">Tug the gold star</span><small class="shake-hint">Tap the globe to stir the snow</small>
    <button type="button" class="intro-skip">Skip intro</button>`;
  const flakes = splash.querySelector('.intro-flakes');
  for (let i=1;i<=90;i++) {
    const flake = document.createElement('i');
    flake.style.cssText = 'left:'+ (i*.618%1*100)+'%;--delay:-'+(i*1.37%10)+'s;--speed:'+(6+i%5)+'s;width:'+(2+i%4)+'px';
    if (i%6===0) { flake.textContent = '✦'; flake.style.top = (i*.347%1*100)+'%'; }
    flakes.append(flake);
  }
  const greeting = splash.querySelector('p');
  const celebrate = () => { greeting.textContent = 'Happy New Year 2027!'; };
  if (key==='newyear') celebrate();
  else greeting.textContent = 'Merry Christmas!';
  const cue = splash.querySelector('.pull-cue');
  const film = splash.querySelector('.lodge-film video');
  const rope = splash.querySelector('.elastic-rope');
  const ropePaths = rope.querySelectorAll(':scope > path');
  const ring = rope.querySelector('.rope-ring');
  let drag, dismiss, springFrame;
  let shownX = 0, shownY = 0;
  const globe = splash.querySelector('.glass-ball');
  const flurry = globe.querySelector('.flurry');
  const drift = snow.cloneNode(true);
  globe.insertBefore(drift, flurry);
  // Keep the base and its eyelet fixed. The glass rocks around the socket.
  const flakesInGlass = Array.from({length:56}, (_,i) => {
    const dot = document.createElement('i');
    dot.style.cssText = 'left:'+(8+i*37%85)+'%;width:'+(2+i%4)+'px;bottom:'+(i*11%24)+'%';
    flurry.append(dot);
    return dot;
  });
  function shake(strength = 1) {
    if (!animate() || dismiss) return;
    globe.getAnimations().forEach(a=>a.cancel());
    globe.animate([0,-4,3,-2,1,-.4,0].map(angle=>({
      transform:'rotate('+angle*strength+'deg)'
    })), {duration:680,easing:'ease-in-out'});
    flakesInGlass.forEach((dot,i)=>{
      dot.getAnimations().forEach(a=>a.cancel());
      const dx = 42*Math.sin(i*13), lift = (22+i*29%67)*strength;
      dot.animate([
        {opacity:0,transform:'translate(0,0)'},
        {opacity:1,offset:.12},
        {opacity:.96,offset:.36,transform:'translate('+dx+'px,-'+lift+'cqw)',easing:'ease-in'},
        {opacity:.7,offset:.8,transform:'translate('+(-dx*.7)+'px,-'+lift*.34+'cqw)'},
        {opacity:0,transform:'translate(0,22px)'}
      ],{duration:1450+i*47%1450,delay:i*19%200});
    });
  }
  globe.onclick=()=>shake();
  const grip = splash.querySelector('.rope-grip');
  const distance = () => Math.max(42, Math.min(innerWidth * .16, innerHeight * .14, 86));
  // Track the pointer directly until the cord becomes taut, then add resistance.
  function drawRope(dx, dy) {
    shownX = dx; shownY = dy;
    const length = Math.hypot(dx,dy);
    const limit = distance();
    const travel = length <= limit ? length : limit + 24 * Math.tanh((length-limit)/36);
    const x = dx * travel / (length || 1);
    const y = dy * travel / (length || 1);
    const rest = rope.clientHeight - 34;
    const end = rest+y-19;
    const slack = Math.max(0, -y) * .65;
    const curve = 'M0 -4 C'+(x*.12+slack)+' '+(rest*.33)+' '+(x*.75+slack)+' '+(end*.7)+' '+x+' '+end;
    ropePaths.forEach(segment => segment.setAttribute('d',curve));
    ring.setAttribute('transform','translate('+x+' '+(rest+y)+') rotate(0)');
    grip.style.transform = 'translate('+x+'px,'+y+'px)';
    const taut = !!drag && length >= limit;
    if (taut && !drag.shaken) { drag.shaken=true; shake(.85); }
    splash.classList.toggle('taut',taut);
  }
  function resize() {
    cancelPull();
    drawRope(shownX, shownY);
  }
  function settle() {
    cancelAnimationFrame(springFrame);
    const sx = shownX, sy = shownY, start = performance.now();
    function frame(now) {
      const t = Math.min(1,(now-start)/650);
      const bounce = Math.exp(-6*t) * Math.cos(t*12)*(1-t);
      drawRope(sx*bounce,sy*bounce);
      if(t < 1) springFrame=requestAnimationFrame(frame);
      else { drawRope(0,0); splash.classList.remove('pulling','held'); }
    }
    springFrame=requestAnimationFrame(frame);
  }
  const close = () => {

    clearTimeout(dismiss);
    stopFilmSmoke();
    cancelAnimationFrame(springFrame);
    window.removeEventListener('resize',resize);
    film.removeEventListener('ended',syncFilm);
    window.removeEventListener('pageshow',syncFilm);
    film.pause();
    document.removeEventListener('visibilitychange', syncFilm);
    try { sessionStorage.setItem('ginata.intro.manual.v1.'+key,'seen'); } catch {}
    document.removeEventListener('pointermove',move,true);
    document.removeEventListener('pointerup',release,true);
    document.removeEventListener('pointercancel',release,true);
    window.removeEventListener('blur',cancelPull);
    motion.removeEventListener('change',close);
    document.removeEventListener('ginata:expired',close);
    document.removeEventListener('ginata:new-year',celebrate);
    splash.close();
    splash.remove();
  };
  function reveal() {
    if(dismiss)return;

    cancelAnimationFrame(springFrame);
    splash.classList.remove('pulling');
    splash.classList.add('revealing');
    splash.style.opacity = '0';
    dismiss = setTimeout(close,300);
  }
  splash.querySelector('.intro-skip').onclick = close;
  splash.querySelector('.rope-grip').onclick = event => {
    if (event.detail === 0) reveal(); // Keyboard activation remains available.
  };

  film.addEventListener('playing', () => splash.classList.add('film-playing'));
  function syncFilm() {
    if (document.hidden || !splash.open) {
      film.pause();
      return;
    }
    if (film.ended) film.currentTime = 0;
    if (film.paused) film.play().catch(() => splash.classList.remove('film-playing'));
  }
  document.addEventListener('visibilitychange', syncFilm);
  // Some mobile browsers interrupt looping when the page is suspended.
  film.addEventListener('ended',syncFilm);
  window.addEventListener('pageshow',syncFilm);
  grip.onpointerdown = event => {
    if (!event.isPrimary || event.button !== 0 || drag || dismiss) return;

    if (film.paused) syncFilm();
    cancelAnimationFrame(springFrame);
    // Preserve the exact pickup point even halfway through the idle swing.
    const box = grip.getBoundingClientRect();
    splash.classList.add('pulling','held');
    const fixed = grip.getBoundingClientRect();
    shownX += box.left - fixed.left + (box.width-fixed.width)/2;
    shownY += box.top - fixed.top + (box.height-fixed.height)/2;
    drag = {id:event.pointerId, startX:event.clientX-shownX, startY:event.clientY-shownY, dx:0, dy:0};
    try { grip.setPointerCapture(drag.id); } catch {}
    drawRope(shownX,shownY);
    event.preventDefault();
  };
  function move(event) {
    if (event.pointerId !== drag?.id) return;
    drag.dx = event.clientX-drag.startX;
    drag.dy = event.clientY-drag.startY;
    drawRope(drag.dx,drag.dy);
    cue.textContent = Math.hypot(drag.dx,drag.dy) >= distance() ? 'Release to open' : 'Tug the gold star';
  };
  function release(event) {
    if (event.pointerId !== drag?.id) return;
    if (event.type === 'pointerup') move(event);
    const open = event.type === 'pointerup' && Math.hypot(drag.dx,drag.dy) >= distance();
    if (!open && event.type==='pointerup' && !drag.shaken) shake(.65);
    drag = null;
    if (open) return reveal();
    splash.classList.remove('taut');
    cue.textContent = 'Tug the gold star';
    settle();

  }
  // Top-layer dialogs can lose capture when browser chrome changes focus.
  // Observe the full document until the actual up/cancel so the rope remains attached.
  document.addEventListener('pointermove',move,true);
  document.addEventListener('pointerup',release,true);
  document.addEventListener('pointercancel',release,true);
  function cancelPull() {
    if (drag) release({pointerId:drag.id,type:'pointercancel'});
  }
  window.addEventListener('blur',cancelPull);
  splash.oncancel = close;
  document.body.append(splash);
  if (!splash.showModal) { splash.remove(); return; }
  splash.showModal();
  const stopFilmSmoke=chimney(film.parentElement,film);
  grip.focus({preventScroll:true});
  syncFilm();
  drawRope(0,0);
  window.addEventListener('resize',resize);

  motion.addEventListener('change',close);
  document.addEventListener('ginata:expired',close);
  document.addEventListener('ginata:new-year',celebrate);
  }
  showIntro();
})();
