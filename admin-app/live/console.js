'use strict';

const api = 'https://ginata-backend.onrender.com/api/v1';
const size = 16;
const looks = [
  ['highlands','Highlands','Forest green and sunlit hills'],
  ['sage','Sage Glass','Soft mint and frosted surfaces'],
  ['boutique','Boutique Stays','Warm linen and deep plum'],
  ['noir','Eclipse Noir','Charcoal and moonlight']
];
function applyAppearance(value){
  document.documentElement.dataset.look=looks.some(([key])=>key===value)?value:'highlands';
}
try{applyAppearance(localStorage.getItem('ginata.admin.appearance'))}catch{applyAppearance('highlands')}
const appearanceButton=()=>action('appearance',icon('Plans',20)+'<span class="sr">Appearance</span>','lookButton');
function appearance(){
  const current=document.documentElement.dataset.look;
  modal('Appearance',`<p>Choose a theme for Admin on this device.</p><div class="looks">${looks.map(([key,name,description])=>
    `<button type="button" data-cmd="look" data-id="${key}" aria-pressed="${key===current}"><span class="sample"></span><span>${name}<small>${description}</small></span>${key===current?'<span aria-hidden="true">✓</span>':''}</button>`).join('')}</div>`);
}
const brand = '<div class="brand"><img src="/assets/ginata-tree.webp" alt=""><div>Ginata<small>Administration</small></div></div>';
let token = '', who, version = 0, requestId = 0, detailId = 0, writing = false;
let page = 'Overview', filter = '', query = '', offset = 0, rows = [], focusOrg, draft, lastActive;
let timer, debounce, idleTimer, firstPending, lastData = '', reading = false;
const fmt = n => Number(n ?? 0).toLocaleString('en-KE',{maximumFractionDigits:2});
const money = n => 'KES ' + fmt(n);
const safeId = value => encodeURIComponent(String(value));
const title = value => String(value || '—').replaceAll('_',' ').replace(/^\w/,ch=>ch.toUpperCase());
const when = value => {
  if (!value) return '—';
  const d = new Date(value);
  return isNaN(d) ? '—' : d.toLocaleDateString('en-GB',{day:'numeric',month:'short',year:'numeric'});
};
const detail = fields => `<dl class="fields">${fields.map(([k,v])=>`<div><dt>${esc(k)}</dt><dd>${esc(v ?? '—')}</dd></div>`).join('')}</dl>`;
const btn = (cmd,name,id='',cls='outline') => action(cmd,esc(name),cls,id);
const errorText = e => e instanceof PublicError ? e.message : 'Unable to confirm the result. Check the latest records before trying again.';
class PublicError extends Error {}

function dismiss(){
  clearTimeout(timer);
  $('#notice').hidden = true;
  $('#notice [role=status]').textContent = '';
}
function notify(message){
  dismiss();
  $('#notice').hidden = false;
  $('#notice [role=status]').textContent = message;
  timer = setTimeout(dismiss,6500);
}
$('#notice button').onclick = dismiss;
function closePanel(){
  detailId++;
  panel.close();
  panel.replaceChildren();
  draft = null;
  focusOrg = null;
}
function modal(name,body,drawer=false){
  dismiss();
  panel.className = drawer?'drawer':'';
  panel.innerHTML = `<div class="boxhead"><h2 id="panelTitle">${esc(name)}</h2>${action('close',icon('x')+'<span class="sr">Close</span>','close')}</div><div class="body">${body}</div>`;
  if(!panel.open)panel.showModal();
  panel.scrollTop=0;
}
panel.oncancel=e=>{e.preventDefault();if(!writing)closePanel()};

async function apiCall(path,{method='GET',body,blob=false,code,purpose}={}){
  const epoch = version;
  const headers={Accept:blob?'text/csv':'application/json'};
  if(code)headers['X-Admin-Code']=code;
  if(purpose)headers['X-Admin-Purpose']=purpose;
  if(token)headers.Authorization='Bearer '+token;
  if(body)headers['Content-Type']='application/json';
  const response=await fetch(api+path,{method,headers,body:body?JSON.stringify(body):undefined,
    redirect:'error',credentials:'omit',cache:'no-store',referrerPolicy:'no-referrer',signal:AbortSignal.timeout(55000)});
  if(epoch!==version)throw new PublicError('Session ended.');
  if(token && [401,403].includes(response.status)){
    signOut('Your session ended. Sign in with a Super Admin account.');
    throw new PublicError('Access denied.');
  }
  if(response.status===428 && path==='/admin/session')return {factorRequired:true};
  if(!response.ok){
    const data=await response.json().catch(()=>null);
    const reason=typeof data?.detail==='string'?data.detail.slice(0,260):null;
    throw new PublicError(response.status>=500 ? 'Service unavailable. Check the latest records before retrying.' :
      (reason || 'The request was declined. Check your entries and access.'));
  }
  const result=blob?await response.blob():response.status===204?null:await response.json();
  if(epoch!==version)throw new PublicError('Session ended.');
  return result;
}
const get=path=>apiCall('/admin/'+path);
function signOut(message=''){
  nativeAttempt=null;
  if(token)fetch(api+'/auth/logout',{method:'POST',credentials:'omit',redirect:'error',cache:'no-store',
    keepalive:true,headers:{Authorization:'Bearer '+token}}).catch(()=>{});
  version++;requestId++;selectedUser=null;token='';who=null;rows=[];lastData='';firstPending=null;
  filter='';query='';offset=0;page='Overview';writing=reading=false;
  clearTimeout(idleTimer);clearTimeout(debounce);dismiss();closePanel();
  document.title='Sign in · Ginata Admin';
  main.innerHTML=`<main class="gate" id="main"><form method="post" id="login" class="box"><div class="loginBrand">${brand}${appearanceButton()}</div>
    <h1>Welcome back</h1><p class="authIntro">Sign in to manage hosts, subscriptions and payments.</p>
    <label>Admin email<input name="email" type="email" autocomplete="username" required></label>
    <label>Password<input name="password" type="password" autocomplete="current-password" required></label>
    <p role="alert" class="error">${esc(message)}</p><button class="primary">Sign in to Admin ${icon('arrow')}</button>
    <div class="authLinks"><button type="button" id="reset">Reset password</button></div>
    <div class="separator">or</div>
    <button type="button" id="google" class="outline">Sign in with Google</button>
    <small>Super Admin access only. This tab signs out after 15 minutes of inactivity.</small>
    </form></main>`;
  $('#google').onclick=e=>googleStart(e.currentTarget);
  $('#reset').onclick=()=>recovery($('#login input[name=email]').value);
}
function active(){
  if(!who)return;
  lastActive=Date.now();
  clearTimeout(idleTimer);
  idleTimer=setTimeout(()=>signOut('Signed out after 15 minutes of inactivity.'),900000);
}
for(const name of ['pointerdown','keydown','wheel'])window.addEventListener(name,active,{passive:true});
window.addEventListener('pagehide',()=>signOut());
async function login(form){
  const button=form.querySelector('.primary');
  if(button.disabled)return;
  button.disabled=true;
  button.textContent='Checking access…';
  const data=Object.fromEntries(new FormData(form));
  form.elements.password.value='';
  const epoch=version;
  try{
    const session=await apiCall('/auth/login',{method:'POST',body:data});
    await openConsole(session);
  }catch(e){
    if(version===epoch)signOut(errorText(e));
  }
}
async function openConsole(session){
    nativeAttempt=null;
    if(!session.success || !session.token || session.verification_required)
      throw new PublicError('Complete email verification in the host app before signing in.');
    token=session.token;
    await verifyConsole(session.organization_id);
}
async function verifyConsole(org,code){
    const current=await apiCall('/admin/session',{code});
    if(current.factorRequired){
      main.innerHTML=`<main class="gate"><form id="factor" method="post" class="box">
        <div class="loginBrand">${brand}</div><h1>Verify your sign-in</h1>
        <label>Authenticator code<input name="code" inputmode="numeric" autocomplete="one-time-code" required pattern="[0-9]{6}" maxlength="6"></label>
        <p role="alert" class="error"></p><button class="primary">Verify</button>
        <button type="button" id="cancelFactor" class="outline">Cancel</button></form></main>`;
      const form=$('#factor');
      $('#cancelFactor').onclick=()=>signOut();
      form.elements.code.focus();
      form.onsubmit=async e=>{
        e.preventDefault();
        const button=form.querySelector('.primary');
        if(button.disabled)return;
        button.disabled=true;
        const value=form.elements.code.value;
        form.elements.code.value='';
        try{await verifyConsole(org,value)}
        catch(err){form.querySelector('.error').textContent=errorText(err);button.disabled=false}
      };
      return;
    }
    if(current.is_super_admin!==true || current.admin_role!=='super_admin')throw new PublicError('Super Admin access required.');
    who={...current,org};
    active();goTo('Overview');
}

const endpoints={Hosts:'organizations',Users:'users',Properties:'properties',Subscriptions:'subscriptions',
  Payments:'payments',Audit:'audit-logs',Plans:'plans',Settings:'settings'};
const choices={Hosts:[['','All hosts'],['active','Active'],['suspended','Suspended'],['trial','Trials'],['ending','Ending in 3 days']],
 Subscriptions:[['','All subscriptions'],['trialing','Trial'],['active','Active'],['expired','Expired'],['cancelled','Cancelled']],
 Users:[['','All users'],['closure','Closure requests']],
 Payments:[['','Review queue'],['all','All payments'],['successful','Successful'],['failed','Failed']],
 Reports:[['','All dates'],['30','Last 30 days'],['90','Last 90 days'],['365','Last year']]};
const pageTitle=()=>label(page);
const searchable=()=>['Hosts','Users','Properties','Subscriptions','Payments'].includes(page);
const pageable=()=>searchable() || page==='Audit';
function nav(){
  return brand+groups.map(([group,...items])=>`<div class="group">${group}</div>`+
    items.map(s=>`<button type="button" data-cmd="go" data-id="${s}" ${page===s?'aria-current="page"':''}>${icon(s)}${label(s)}</button>`).join('')).join('')+
    `<div class="railfoot">${esc(who.full_name)}<small>Super Admin</small>${action('logout',icon('lock',16)+' Sign out','reset')}</div>`;
}
function goTo(next,selection='',search=''){
  if(!who || !sections.includes(next) || writing)return;
  closePanel();dismiss();clearTimeout(debounce);
  page=next;offset=0;query=search;filter=selection;rows=[];lastData='';
  document.title=pageTitle()+' · Ginata Admin';
  const tools=searchable()||choices[page];
  main.innerHTML=`<aside>${nav()}</aside><div class="workspace">
    <header>${action('menu',icon('menu')+'<span>Ginata Admin</span><span class="sr"> Menu</span>','hamburger')}
      <span class="crumb">Ginata ${icon('right',14)} <b>${pageTitle()}</b></span><span class="headerSpace"></span>
      ${action('find',icon('search')+'<span class="searchText">Find a host</span><kbd>Ctrl K</kbd>','globalsearch')}
      ${appearanceButton()}${action('queue',icon('bell')+'<span class="sr">Payment reviews</span>','bell')}
      ${action('account','<span class="me">'+esc(initials(who.full_name || 'Admin'))+'</span><span class="sr">Account</span>','account')}
    </header>
    <main id="main"><div class="heading"><div><div class="eyebrow"><i></i><span id="sync" role="status">Loading data…</span></div>
      <h1 tabindex="-1">${pageTitle()}</h1></div>
      <div class="actions">${page==='Reports'?action('csv',icon('download')+' Download CSV','outline'):''}${page==='Overview'?btn('go','View hosts','Hosts','primary'):''}</div></div>
    <div id="content">${tools?`<div class="tools box">
    ${searchable()?`<label>${icon('search')}<input id="query" placeholder="Search ${page.toLowerCase()}" aria-label="Search ${page}" maxlength="160" value="${esc(query)}"></label>`:''}
    ${choices[page]?`<select id="filter" aria-label="Filter ${page}">${choices[page].map(([key,text])=>`<option value="${key}" ${filter===key?'selected':''}>${text}</option>`).join('')}</select>`:''}</div>`:''}
    <div id="results" class="results"></div></div></main>
    <div class="mobileTabs">${['Overview','Hosts','Payments'].map(s=>`<button data-cmd="go" data-id="${s}" ${s===page?'aria-current="page"':''}>${icon(s)}${s}</button>`).join('')}${action('menu',icon('menu')+'More')}</div>
    </div>`;
  $('#main h1').focus({preventScroll:true});
  window.scrollTo(0,0);
  load();
}
function period(){
  const params=new URLSearchParams();
  if(filter){
    const now=new Date();
    const end=new Date(now.getTime()+3*3600000);
    const start=new Date(end.getTime()-(Number(filter)-1)*86400000);
    params.set('start_date',start.toISOString().slice(0,10));
    params.set('end_date',end.toISOString().slice(0,10));
  }
  return params;
}
async function load(quiet=false){
  if(!who || (quiet && (reading||writing||panel.open||document.hidden||document.activeElement?.matches('input,textarea,select'))))return;
  const serial=++requestId;
  reading=true;
  if(!quiet){
    $('#sync').textContent='Loading data…';
    $('#results').innerHTML='<div class="pa" role="status">Loading…</div>';
  }
  try{
    let result;
    if(page==='Overview')result=await Promise.all([get('dashboard'),get('reports'),get('revenue'),get('audit-logs?limit=5')]);
    else if(page==='Reports')result=await Promise.all([get('revenue?'+period()),get('reports')]);
    else {
      const params=new URLSearchParams();
      if(pageable()){params.set('offset',offset);params.set('limit',size+1)}
      if(searchable() && query.trim())params.set('search',query.trim());
      if(filter && filter!=='all')params.set(page==='Hosts'?'state':'status',filter);
      const path=page==='Payments'&&!filter?'payments/manual':endpoints[page];
      result=await get(path+'?'+params);
    }
    if(serial!==requestId||!who)return;
    const signature=JSON.stringify(result,(k,v)=>k==='generated_at'?undefined:v);
    if(!quiet || signature!==lastData){
      const html=render(result);
      $('#results').innerHTML=html;
      lastData=signature;
    }
    $('#sync').textContent='Updated '+new Date().toLocaleTimeString('en-GB',{hour:'2-digit',minute:'2-digit'});
  }catch(e){
    if(serial!==requestId||!who)return;
    $('#sync').textContent='Connection interrupted';
    if(!quiet)$('#results').innerHTML=`<div class="box pa"><p role="alert">${esc(errorText(e))}</p>${btn('retry','Try again')}</div>`;
  }finally{if(serial===requestId)reading=false}
}
function table(headers,list){
  if(!list.length)return '<p class="pa">No matching records.</p>';
  return `<table><thead><tr>${headers.map(h=>`<th>${esc(h)}</th>`).join('')}</tr></thead><tbody>${list.map(r=>`<tr>${r.map((v,i)=>`<td data-label="${esc(headers[i])}">${v}</td>`).join('')}</tr>`).join('')}</tbody></table>`;
}
function revenue(r){
  const points=r.by_month.slice(-6), top=Math.max(1,...points.map(i=>i.amount));
  return `<section class="box pa"><div class="line"><h2>Collections</h2>${page==='Overview'?go('Reports','Full report'):''}</div><div class="revenue">${money(r.total_revenue)}</div>
    <small>${fmt(r.payment_count)} successful payments · ${filter?'Selected dates':'All dates'}</small>
    ${points.map(p=>`<div class="meter"><span>${esc(p.month)}</span><meter aria-label="${esc(p.month)}" max="${top}" value="${Number(p.amount)}"></meter><b>${fmt(p.amount)}</b></div>`).join('')||'<p>No recorded collections in this period.</p>'}</section>`;
}
function activity(items){
  return table(['Action','Operator','Date'],items.map(a=>[esc(title(a.action)),esc(a.actor_name),when(a.created_at)]));
}
// A vector landscape scales with the panel without a network request.
function highlands(){
  return `<svg class="highlands" viewBox="0 0 820 220" preserveAspectRatio="xMaxYMid slice" aria-hidden="true">
    <defs>
      <linearGradient id="light"><stop stop-color="#145e56"/><stop offset=".72" stop-color="#8cc6ad"/><stop offset="1" stop-color="#fae6b5"/></linearGradient>
      <linearGradient id="shade"><stop stop-color="#073b36"/><stop offset=".33" stop-color="#073b36" stop-opacity=".89"/><stop offset=".76" stop-color="#073b36" stop-opacity="0"/></linearGradient>
      <g id="thorn" fill="#073e36">
        <path d="M-6 0L-2-43 -16-62 -39-76 -15-66 -4-56 -9-78 0-54 14-73 6-54 37-73 4-45 5 0Z"/>
        <path d="M-65-73Q-64-82-46-83Q-42-90-31-88Q-22-100-6-94Q7-101 22-93Q38-94 41-84Q60-84 60-76Q48-69 19-72Q9-69-2-71Q-21-70-32-74Q-51-69-65-73"/>
      </g>
    </defs>
    <path fill="url(#light)" d="M0 0H820V220H0Z"/>
    <circle cx="642" cy="79" r="42" fill="#ffdf9e"/>
    <path fill="#fff5cf" opacity=".55" d="M478 51h106l-28-3-11-4-23 4Zm165 15h133l-39-5-11-5-16 4Z"/>
    <path fill="none" stroke="#225b50" stroke-width="1.6" stroke-linecap="round" d="M528 31q6-2 9 4 2-6 9-6m15 7q5-1 7 3 1-5 6-5m-21-13q4-1 6 3 1-4 6-5"/>
    <path fill="#74ab94" d="M0 124L324 86 402 96 494 55 524 73 540 71 618 106 704 88 820 63V220H0Z"/>
    <path fill="#519683" d="M0 142L384 133Q484 85 576 102T820 77V220H0Z"/>
    <path fill="#297968" d="M0 180Q240 76 473 131Q673 165 820 98V220H0Z"/>
    <path fill="#a2c78a" d="M400 220Q530 107 820 124V220Z"/>
    <path fill="#609a6f" d="M475 220Q600 134 820 133V220Z"/>
    <path fill="#f6d598" d="M650 144Q735 151 629 173T614 220H567Q527 193 618 171T650 144"/>
    <g transform="translate(612 112)">
      <path fill="#fff2cd" d="M0 17L20 1 40 17H78V34H0Z"/>
      <path fill="#e0ae71" d="M39 17H78V34H39Z"/>
      <path fill="#184b43" d="M-6 18L20-4H65L85 18H38L20 3 3 18ZM15 34V19H25V34M47 21H55V30H47ZM61 21H69V30H61Z"/>
      <path fill="#ca7448" d="M20-4H65L85 15H41Z"/>
    </g>
    <use href="#thorn" transform="translate(588 150) scale(.39)"/>
    <use href="#thorn" transform="translate(767 178) scale(1.23)"/>
    <path fill="#104f43" d="M0 168Q338 99 593 220H0ZM633 220Q733 154 820 157V220Z"/>
    <path fill="#073b36" d="M0 165Q410 150 521 220H0ZM708 220Q765 181 820 177V220Z"/>
    <path fill="url(#shade)" d="M0 0H820V220H0Z"/>
  </svg>`;
}
function overview([d,r,rev,logs]){
  const stats=[
    ['Hosts',d.total_organizations,fmt(d.active_organizations)+' active'],
    ['Properties',d.total_properties,fmt(d.active_properties)+' active'],
    ['Subscriptions',d.total_subscriptions,fmt(d.active_trials)+' on trial']
  ];
  const queue=[
    ['Payments','','M-Pesa receipts','Check manual payments',r.manual_payments_awaiting_review],
    ['Hosts','ending','Trials ending','Within three days',r.trials_ending_in_3_days],
    ['Users','closure','Account closures','Review owner requests',r.closure_requests],
    ['Hosts','suspended','Suspended hosts','Review access',d.suspended_organizations]
  ];
  queue.sort((a,b)=>Number(b[4]||0)-Number(a[4]||0));
  if(firstPending!==null && r.manual_payments_awaiting_review>firstPending)notify('New payment awaiting review');
  firstPending=r.manual_payments_awaiting_review;
  return `<section class="outlook">
    <div class="vista">${highlands()}<div class="balance">
      <h2>Verified revenue · all time</h2><strong>${money(d.verified_revenue)}</strong>
      <p>${fmt(rev.payment_count)} successful payments</p>
      <div>${go('Reports','View report '+icon('right',16),'seeReport')}${action('queue','All payments','seeLedger','Payments|all')}</div>
    </div></div>
    <div class="stats">${stats.map(([k,v,n])=>action('go',`<span class="metricIcon">${icon(k)}</span><span class="metricName">${k}</span><strong>${fmt(v)}</strong><small>${n}</small>`,'metric',k)).join('')}</div>
  </section>
  <div class="desk">
    <section class="queue box"><div class="boxhead"><h2>Review queue</h2></div>
    ${queue.map(([to,f,k,n,count])=>action('queue',`<span class="queueicon">${icon(to)}</span><span>${k}<small>${n}</small></span><strong>${fmt(count)}</strong>${icon('right',16)}`,'item'+(count?' pending':''),to+'|'+f)).join('')}
    </section>
    <div class="ledger">
      <section class="box shortcuts"><h2>Quick actions</h2><div>
      ${go('Users',icon('Users',18)+'Account support','shortcut')}
      ${go('Subscriptions',icon('Subscriptions',18)+'Subscriptions','shortcut')}
      ${action('queue',icon('Payments',18)+'Failed payments','shortcut','Payments|failed')}
      ${go('Plans',icon('Plans',18)+'Manage plans','shortcut')}
      </div></section>
      <section class="box trail"><div class="boxhead"><h2>Recent activity</h2>${go('Audit','Audit log '+icon('right',15))}</div>
      ${logs.map(a=>`<div class="event">${icon('Audit',17)}<div><b>${esc(title(a.action))}</b><small>${esc(a.actor_name)}</small></div><time>${esc(when(a.created_at))}</time></div>`).join('')||'<p class="pa">No activity recorded yet.</p>'}</section>
    </div>
  </div>`;
}

function render(data){
  if(page==='Overview')return overview(data);
  if(page==='Reports'){
    const [r,report]=data;
    return `<div class="pair">${revenue(r)}
      <div class="box pa"><h2>Last 30 days</h2>${detail([['New hosts',report.new_organisations_last_30_days],['Collections',money(report.revenue_last_30_days)],['Expiring in 7 days',report.subscriptions_expiring_in_7_days],['Payments to review',report.manual_payments_awaiting_review]])}</div></div>
      <section class="box"><div class="boxhead"><h2>Revenue by plan</h2></div>${table(['Plan','Payments','Collected'],r.by_plan.map(p=>[esc(title(p.plan)),fmt(p.count),money(p.amount)]))}</section>
      <section class="box"><div class="boxhead"><h2>Current subscriptions</h2></div>${table(['Plan','Status','Hosts'],report.subscriptions_by_plan.map(p=>[esc(title(p.plan)),status(title(p.status)),fmt(p.count)]))}</section>`;
  }
  rows=pageable()?data.slice(0,size):data;
  const open=(r,i)=>btn('host','Open',r.organization_id||r.id,'link');
  const layouts={
    Hosts:[['Host','Plan','Homes','Access',''],(r,i)=>[identity(r.name,r.email,i),esc(title(r.subscription_plan)),fmt(r.property_count),status(r.is_active?'Active':'Suspended'),open(r)]],
    Users:[['User','Workspace','Role','Access',''],(r,i)=>[identity(r.full_name||'User',masked(r.email),i),esc(r.organization_name),esc(title(r.role)),status(r.is_active?(r.is_verified?'Verified':'Unverified'):'Inactive'),btn('support','Manage',r.id,'link')]],
    Properties:[['Property','Workspace','Guests','Nightly rate','Status',''],r=>[esc(r.name)+`<small>${esc(r.city)}</small>`,esc(r.organization_name),fmt(r.max_guests),esc(r.currency)+' '+fmt(r.default_nightly_rate),status(title(r.status)),open(r)]],
    Subscriptions:[['Host','Plan','Status','Ends',''],r=>[esc(r.organization_name),esc(title(r.plan)),status(title(r.status)),when(r.status==='trialing'?r.trial_ends_at:r.current_period_end),open(r)]],
    Payments:[['Workspace','Amount','Reference','Date','Status',''],(r,i)=>[esc(r.organization_name)+`<small>${esc(title(r.plan))}</small>`,money(r.amount),esc(r.mpesa_receipt_number||r.submitted_receipt_reference||'—'),when(r.created_at),status(title(r.status)),filter?open(r):btn('payment','Review',i,'link')]],
    Plans:[['Plan','Monthly','Annual','Homes','Visibility',''],(r,i)=>[esc(r.name),money(r.monthly_price_kes),money(r.annual_price_kes),esc(r.max_properties??'Unlimited'),status(r.is_available?'Available':'Hidden'),btn('plan','Edit',i,'link')]],
    Settings:[['Platform setting','Last change','Operator',''],(r,i)=>[esc(r.key)+`<small>${esc(r.description)}</small>`,when(r.updated_at),esc(r.updated_by),sensitive(r.key)?'Restricted':btn('setting','Edit',i,'link')]],
    Audit:[['Action','Operator','Date','Record',''],r=>[esc(title(r.action)),esc(r.actor_name),when(r.created_at),esc(title(r.entity_type)),r.organization_id?btn('host','Workspace',r.organization_id,'link'):'—']]
  };
  const [columns,cells]=layouts[page];
  return `<section class="box">${page==='Payments'&&!filter?'<p class="pa">Compare each receipt with the M-Pesa settlement record before approving access.</p>':''}
    ${page==='Users'?'<div class="pa"><h2>Account support</h2><p>Use the registered inbox for recovery. Review closure requests within 14 days. Never ask for a code or password.</p></div>':''}
    ${page==='Settings'?'<p class="pa">These are platform settings. Credentials are managed separately in Render.</p>':''}
    ${table(columns,rows.map(cells))}
    ${pageable()?`<div class="foot">${offset?btn('previous','Previous'):'<span></span>'}<span id="matches">${rows.length?(offset+1)+'–'+(offset+rows.length):'0'} records</span>${data.length>size?btn('next','Next'):'<span></span>'}</div>`:''}
    </section>`;
}
function sensitive(key){return /password|token|secret|api.?key|credential|private|connection|smtp|database/i.test(key)}
async function host(id){
  closePanel();
  const run=++detailId, path='organizations/'+safeId(id);
  modal('Workspace','<p>Checking account and subscription…</p>',true);
  try{
    const [org,billing,users,homes,logs]=await Promise.all([get(path),get(path+'/billing'),
      get('users?org_id='+safeId(id)),get('properties?org_id='+safeId(id)),
      get('audit-logs?limit=8&org_id='+safeId(id))]);
    if(!who||run!==detailId)return;
    if(org.id!==id||billing.organization_id!==id)throw new PublicError('Workspace mismatch. Close the panel and try again.');
    focusOrg={org,billing};
    const sub=billing.subscription;
    modal(org.name,`<div class="line">${status(org.is_active?'Active':'Suspended')}<span>${esc(org.email)}</span></div>
      ${detail([['Plan',title(sub.plan)],['Status',title(sub.status)],['Trial ends',when(sub.trial_ends_at)],['Paid through',when(sub.current_period_end)],['Renewal',sub.auto_renew?'On':'Off'],['Joined',when(org.created_at)]])}
      <div class="barline">
      ${org.is_active?btn('change','Grant access','grant_access','primary'):''}
      ${sub.status==='trialing'&&org.is_active?btn('change','Extend trial','extend_trial')+btn('change','Revoke trial','revoke_trial'):''}
      ${billing.can_stop_renewal?btn('change','Stop renewal','stop_renewal'):''}
      ${billing.can_cancel_now?btn('change','End paid access','cancel_now'):''}
      ${org.id===who.org?'':btn('change',org.is_active?'Suspend':'Reactivate',org.is_active?'suspend':'reactivate')}
      ${btn('orgcsv','Export CSV')}</div>
      <h3>People · ${users.length}</h3>${users.map(u=>`<p>${esc(u.full_name)} · ${esc(title(u.role))}<small>${esc(masked(u.email))} · ${u.is_active?'Active':'Inactive'}</small>${btn('support','Manage account',u.id,'link')}</p>`).join('')}
      <h3>Homes · ${homes.length}</h3>${homes.map(h=>`<p>${esc(h.name)}<small>${esc(h.city)} · ${esc(title(h.status))} · ${esc(h.currency)} ${fmt(h.default_nightly_rate)}</small></p>`).join('')}
      <h3>Recent activity</h3>${logs.map(l=>`<p>${esc(title(l.action))}<small>${esc(l.actor_name)} · ${when(l.created_at)}</small></p>`).join('')||'No activity yet.'}`,true);
  }catch(e){if(who&&run===detailId)modal('Workspace',`<p role="alert">${esc(errorText(e))}</p>`)}
}
function edit(titleText,target,fields,impact,build,reason=true){
  draft=build;
  modal(titleText,`<form method="post" id="edit"><b>${esc(target)}</b><p>${esc(impact)}</p>${fields}
    ${reason?'<label>Reason<textarea name="reason" required minlength="3" maxlength="1000"></textarea></label>':''}
    <label><input name="confirmed" required type="checkbox"> I have checked the target and the proposed change.</label>
    <p role="alert" class="error"></p><div class="buttons">${btn('close','Cancel')}<button type="submit" class="primary">Confirm change</button></div></form>`);
}
function change(kind){
  if(!focusOrg)return;
  const {org,billing}=focusOrg;
  const actions={
    grant_access:['Grant access','This changes access without recording a payment.','<label>Plan<select name="plan"><option value="pro">Pro</option><option value="premium">Premium</option></select></label><label>Days<select name="days"><option>30</option><option>90</option><option>365</option></select></label>'],
    stop_renewal:['Stop renewal','Paid access will continue to the current end date.'],
    cancel_now:['End paid access','This workspace will move to Starter immediately.'],
    extend_trial:['Extend trial','Add time to the current trial.','<label>Additional days<input name="days" type="number" required min="1" max="90" value="7"></label>'],
    revoke_trial:['Revoke trial','Return this trial to Starter now.'],
    suspend:['Suspend workspace','All active sessions for this workspace will end.'],
    reactivate:['Reactivate workspace','Previously disabled users will remain disabled.']
  };
  if(!Object.hasOwn(actions,kind))return;
  const [name,impact,fields]=actions[kind];
  edit(name,org.name+' · '+org.email,fields||'',impact,v=>{
    const useBilling=['grant_access','stop_renewal','cancel_now'].includes(kind);
    const body={action:kind,reason:v.reason,...(useBilling?{revision:billing.revision}:{organization_id:org.id})};
    if(v.days)body.days=Number(v.days);
    if(v.plan)body.plan=v.plan;
    return ['organizations/'+safeId(org.id)+(useBilling?'/billing':'/action'),body];
  });
}
const masked=email=>email?email.slice(0,1)+'•••@'+email.split('@').pop():'—';
const localTime=t=>t?new Date(/[Z+]/.test(t)?t:t+'Z').toLocaleString('en-KE',{dateStyle:'medium',timeStyle:'short',timeZone:'Africa/Nairobi'}):'—';
let selectedUser;
function askPurpose(next){
  modal('Reason for access',`<p>This choice is recorded in the admin audit log.</p>
    <label>Reason<select id="accessPurpose"><option value="">Select a reason</option>
    <option value="owner_request">Host requested help</option>
    <option value="billing_review">Billing review</option>
    <option value="security_review">Security review</option>
    <option value="privacy_request">Privacy request</option></select></label>
    <button id="allowAccess" class="primary" disabled>Continue</button>`);
  const choice=$('#accessPurpose'),button=$('#allowAccess');
  choice.onchange=()=>button.disabled=!choice.value;
  button.onclick=()=>{const value=choice.value;if(value){closePanel();next(value)}};
}
async function supportPanel(id,purpose){
  const run=++detailId;
  focusOrg=null;
  modal('Account support','<p role="status">Checking access…</p>');
  try{
    const u=await apiCall('/admin/users/'+safeId(id)+'/support',{purpose});
    if(run!==detailId||!who)return;
    selectedUser=u;
    const eligible=u.enabled&&u.closure&&Date.now()>=Date.parse(u.eligible_at+'Z')&&Date.now()<Date.parse(u.deadline+'Z');
    modal('Account support',`<h3>${esc(u.name)}</h3>
      ${detail([['Workspace',u.workspace],['Inbox',u.inbox],['Role',title(u.role)]])}
      <div class="supportTile"><h3>Recover access</h3><p>Send a reset code to the verified address only. The user chooses their new password.</p>
      ${u.allowed?btn('recover','Send reset email',id,'primary'):'Protected or inactive account'}</div>
      ${u.allowed?`<div class="supportTile"><h3>Device security</h3><p>End this user's Ginata sessions on all devices. They can sign in again.</p>${btn('revoke','Sign out everywhere',id)}</div>`:''}
      <div class="supportTile"><h3>Account closure</h3>
      ${u.closure?detail([['Requested',localTime(u.requested)],['Earliest closure',localTime(u.eligible_at)],['Review by',localTime(u.deadline)]])+'<p>Nairobi time · verify ownership, retention obligations and unresolved disputes before proceeding.</p>':'<p>No pending owner request. Assisted closure requires a verified request from the owner.</p>'}
      ${eligible&&u.allowed?btn('closeUser','Review deletion',id,'outline'):''}</div>
      ${btn('host','View workspace',u.organization_id)}`,true);
  }catch(e){if(run===detailId&&who)modal('Account support',`<p role="alert">${esc(errorText(e))}</p>`)}
}
function closeUser(id){
  const u=selectedUser;
  edit('Permanent closure',u.workspace,
    '<label><input type="checkbox" name="reviewed" required> I verified the request, retention requirements and absence of holds.</label><label>Type DELETE EMPTY ACCOUNT<input name="confirm" required pattern="DELETE EMPTY ACCOUNT" autocomplete="off"></label>',
    'Permanently delete this empty workspace and its sole account. This cannot be undone. Stop if ownership or records are disputed.',
    v=>['users/'+safeId(id)+'/close',{request_id:u.closure,confirm:v.confirm,retention_checked:!!v.reviewed}],false)
}
function payment(p){
  edit('Review payment',p.organization_name,detail([['M-Pesa reference',p.submitted_receipt_reference],['Phone',p.phone_number],['Amount',money(p.amount)],['Plan',title(p.plan)],['Period',p.billing_period],['Date',when(p.created_at)]])+
    '<label>Decision<select name="decision" required><option value="">Choose a decision</option><option value="needs_info">Request information</option><option value="reject">Reject</option><option value="approve">Approve verified payment</option></select></label>',
    'Approval records the payment and may activate the subscription. Only approve after matching the receipt.',
    v=>['payments/'+safeId(p.id)+'/verify',{decision:v.decision,reason:v.reason,...(v.decision==='approve'?{approved_amount:p.amount}:{})}]);
}
function plan(p){
  const inputs=[['monthly_price_kes','Monthly price in KES'],['annual_price_kes','Annual price in KES'],['storage_limit_mb','Storage in MB']];
  edit('Edit plan',p.name,inputs.map(([k,label])=>`<label>${label}<input type="number" name="${k}" min="${k==='storage_limit_mb'?1:0}" step="${k==='storage_limit_mb'?1:0.01}" required value="${Number(p[k])}"></label>`).join('')+
    `<label><input type="checkbox" name="available" ${p.is_available?'checked':''}> Available for new subscriptions</label>`,
    'Prices and visibility apply to the platform catalogue.',
    v=>['plans/'+safeId(p.id),{...Object.fromEntries(inputs.map(([k])=>[k,Number(v[k])])),is_available:!!v.available},'PUT'],false);
}
function setting(s){
  if(sensitive(s.key))return;
  edit('Edit setting',s.key,`<label>Value in JSON<textarea name="value" required maxlength="4000">${esc(JSON.stringify(s.value))}</textarea></label>`,
    'This affects all workspaces. Keep credentials out of settings.',
    v=>{
      let next;
      try{next=JSON.parse(v.value)}catch{throw new PublicError('Enter a valid JSON value.')}
      return ['settings/'+safeId(s.key),{value:next,description:s.description},'PUT'];
    },false);
}
async function submit(form){
  if(writing||!draft||!who)return;
  const epoch=version;
  const values=Object.fromEntries(new FormData(form));
  if(values.reason!==undefined)values.reason=values.reason.trim();
  const err=form.querySelector('.error');
  if(values.reason!==undefined && values.reason.length<3){err.textContent='Enter a reason with at least three characters.';return}
  try{
    const [path,body,method='POST']=draft(values);
    writing=true;
    panel.querySelectorAll('button,input,textarea,select').forEach(el=>el.disabled=true);
    err.textContent='';
    const current=await get('session');
    if(!who || current.id!==who.id || current.is_super_admin!==true){signOut('Sign in again to continue.');return}
    if(focusOrg){
      const fresh=await get('organizations/'+safeId(focusOrg.org.id)+'/billing');
      if(fresh.revision!==focusOrg.billing.revision)throw new PublicError('Billing changed. Reopen the workspace and review it before continuing.');
    }
    const response=await apiCall('/admin/'+path,{body,method});
    if(epoch!==version)return;
    writing=false;closePanel();notify(response?.message||'Change recorded.');await load();
  }catch(e){
    if(epoch!==version)return;
    err.textContent=errorText(e);
    form.querySelector('[name=confirmed]').checked=false;
    panel.querySelectorAll('button,input,textarea,select').forEach(el=>el.disabled=false);
    if(!(e instanceof PublicError))form.querySelector('[type=submit]').disabled=true;
  }finally{if(epoch===version)writing=false}
}
async function download(org,purpose){
  if(!who||writing)return;
  const path=org?'organizations/'+safeId(org.id)+'/export':'revenue/export?'+period();
  try{
    const blob=await apiCall('/admin/'+path,{blob:true,purpose});
    if(!blob.type.startsWith('text/csv'))throw new PublicError('Export was unavailable.');
    const a=document.createElement('a');
    a.href=URL.createObjectURL(blob);
    a.download=org?'Ginata-workspace.csv':'Ginata-revenue.csv';
    a.click();setTimeout(()=>URL.revokeObjectURL(a.href),60000);
  }catch(e){if(who)modal('Export unavailable',`<p>${esc(errorText(e))}</p>`)}
}

document.addEventListener('submit',e=>{
  e.preventDefault();
  if(e.target.id==='login')login(e.target);
  if(e.target.id==='edit')submit(e.target);
});
document.addEventListener('input',e=>{
  if(e.target.id!=='query')return;
  query=e.target.value;offset=0;requestId++;
  clearTimeout(debounce);debounce=setTimeout(()=>load(),300);
});
document.addEventListener('change',e=>{
  if(e.target.id==='filter'){clearTimeout(debounce);filter=e.target.value;offset=0;load()}
});
function findHost(){goTo('Hosts');$('#query')?.focus()}
document.addEventListener('keydown',e=>{
  if(e.key==='Escape')dismiss();
  if(who&&!panel.open&&(e.ctrlKey||e.metaKey)&&e.key.toLowerCase()==='k'){
    e.preventDefault();findHost();
  }
});
document.addEventListener('click',e=>{
  const el=e.target.closest('button[data-cmd]');
  if(!el||writing)return;
  if(el.dataset.cmd==='close')return closePanel();
  if(el.dataset.cmd==='appearance')return appearance();
  if(el.dataset.cmd==='look' && panel.open){
    const value=el.dataset.id;
    if(!looks.some(([key])=>key===value))return;
    applyAppearance(value);
    if(window.ginataNativeTheme)location.href='ginata-theme://select/'+value;
    else try{localStorage.setItem('ginata.admin.appearance',value)}catch{}
    closePanel();
    return;
  }
  if(!who)return;
  const {cmd,id}=el.dataset;
  switch(cmd){
    case 'menu':return modal('Navigation','<nav>'+nav()+'</nav>',true);
    case 'close':return closePanel();
    case 'go':return goTo(id);
    case 'queue':return id?goTo(...id.split('|')):goTo('Payments');
    case 'find':return findHost();
    case 'retry':return load();
    case 'previous':offset=Math.max(0,offset-size);return load();
    case 'next':offset+=size;return load();
    case 'support':return askPurpose(reason=>supportPanel(id,reason));
    case 'recover':return edit('Send reset email',selectedUser.name,'','Only continue for a request from this user. The code goes to their verified inbox. It never appears in Admin.',()=>['users/'+safeId(id)+'/recovery',{requested_by_user:true}],false);
    case 'revoke':return edit('End Ginata sessions',selectedUser.name,
      '<label>Reason<select name="reason" required><option value="">Choose a reason</option><option value="lost_device">Lost device</option><option value="suspected_compromise">Suspected compromise</option><option value="owner_request">Owner request</option></select></label>',
      'This signs the user out of Ginata on all devices. Their password and Google account stay unchanged. The reason is recorded in the audit log.',
      v=>['users/'+safeId(id)+'/sign-out',{reason:v.reason,confirmed:!!v.confirmed}],false);
    case 'closeUser':return closeUser(id);
    case 'host':return host(id);
    case 'change':return change(id);
    case 'payment':return payment(rows[id]);
    case 'plan':return plan(rows[id]);
    case 'setting':return setting(rows[id]);
    case 'csv':return askPurpose(reason=>download(null,reason));
    case 'orgcsv':{const org=focusOrg.org;return askPurpose(reason=>download(org,reason))}
    case 'logout':return signOut();
    case 'account':return modal('Your account',`<p>${esc(who.email)}</p><p>Super Admin · Signs out after 15 minutes of inactivity.</p><div class="buttons">${btn('logout','Sign out','','primary')}</div>`);
  }
});
function check(){
  if(!who)return;
  if(Date.now()-lastActive>=900000){signOut('Signed out after 15 minutes of inactivity.');return}
  if(document.hidden)return;
  if(panel.open || document.activeElement?.matches('input,select,textarea')){
    get('session').catch(()=>{});
  } else load(true);
}
document.addEventListener('visibilitychange',check);
setInterval(check,30000);
signOut();
resumeLogin();
