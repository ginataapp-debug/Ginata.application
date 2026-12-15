const $ = selector => document.querySelector(selector);
const main = $('#app'), panel = $('#panel');
const esc = text => String(text??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
const glyphs = {
  Overview:'M3 3h7v7H3zM14 3h7v7h-7zM3 14h7v7H3zM14 14h7v7h-7z',
  Hosts:'M3 20v-2a5 5 0 015-5h2a5 5 0 015 5v2M13 7a4 4 0 11-8 0 4 4 0 018 0M16 4a4 4 0 010 7m2 3q4 1 3 6',
  Properties:'M2 11l10-8 10 8M5 9v12h5v-7h4v7h5V9',
  Users:'M16 7a4 4 0 11-8 0 4 4 0 018 0M5 21v-2q0-5 7-5t7 5v2',
  Subscriptions:'M21 11v-7l-7 0M3 13v7h7M21 11a9 9 0 00-17-3m-1 5a9 9 0 0017 3',
  Payments:'M3 5h18v14H3zM3 10h18M7 15h3',
  Plans:'M2 8l10-5 10 5-10 5zM3 12l9 5 9-5m-18 4 9 5 9-5',
  Reports:'M4 20V9m7 11V4m7 16v-7',
  Audit:'M3 11a9 9 0 119 10 9 9 0 01-8-5M3 4v7h6m3-4v6l4 2',
  Settings:'M3 7h8m4 0h6M3 17h3m4 0h11M15 7a2 2 0 11-4 0 2 2 0 014 0m-5 10a2 2 0 11-4 0 2 2 0 014 0',
  search:'M17 10a7 7 0 11-14 0 7 7 0 0114 0m-2 5 6 6',
  bell:'M5 15v-5a7 7 0 0114 0v5l2 2H3zm5 5q2 2 4 0',
  x:'M6 6l12 12M18 6 6 18',menu:'M3 6h18M3 12h18M3 18h18',
  right:'M9 6l6 6-6 6',arrow:'M4 12h16m-6-6 6 6-6 6',
  up:'M6 17 17 6H7m10 0v10',down:'M6 7l11 11H7m10 0V8',
  date:'M3 5h18v16H3zM3 10h18M8 3v4m8-4v4',
  cash:'M4 6h16v12H4zM15 12a3 3 0 11-6 0 3 3 0 016 0',
  download:'M12 3v12m-5-5 5 5 5-5m-12 0v5h14v-5',
  lock:'M5 10h14v11H5zM8 10V7a4 4 0 018 0v3',
  tick:'M4 12l5 5L20 6'
};
const icon=(name,size=19)=>`<svg aria-hidden="true" width="${size}" height="${size}" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-linecap="round" stroke-linejoin="round" stroke-width="1.7"><path d="${glyphs[name]}"/></svg>`;
const groups=[['Workspace','Overview','Hosts','Properties','Users'],['Billing','Payments','Subscriptions','Plans'],['Platform','Reports','Audit','Settings']];
const sections=groups.flatMap(g=>g.slice(1));
const label=s=>s==='Audit'?'Audit log':s;
const action=(cmd,text,cls='',arg='')=>`<button type="button" class="${cls}" data-cmd="${cmd}" data-id="${esc(arg)}">${text}</button>`;
const go=(s,text,cls='link')=>action('go',text,cls,s);
const options=(items,sel)=>items.map(x=>`<option ${x===sel?'selected':''}>${esc(x)}</option>`).join('');
const status=s=>`<span class="pill ${['Suspended','Rejected'].includes(s)?'red':['Trial','Pending','Needs info'].includes(s)?'gold':['Inactive','Off'].includes(s)?'gray':''}">${esc(s)}</span>`;
const initials=name=>name.split(' ').slice(0,2).map(w=>w[0]).join('');
const identity=(name,note,id)=>`<span class="identity"><span class="avatar tint${id%4}">${esc(initials(name))}</span><span><b>${esc(name)}</b><small>${esc(note)}</small></span></span>`;
const range=()=>`<label class="range">${icon('date',16)}<select aria-label="Reporting period" id="period">${[7,14,30,90].map(n=>`<option value="${n}" ${state.days===n?'selected':''}>Last ${n} days</option>`).join('')}</select></label>`;
function navigation(){
  return `<div class="brand"><img src="TREE_DATA_URL" alt=""><div>Ginata<small>Administration</small></div></div>`+
    groups.map(([group,...items])=>`<div class="group">${group}</div>`+items.map(s=>`<button data-cmd="go" data-id="${s}" ${s===state.page?'aria-current="page"':''}>${icon(s)}${label(s)}${s==='Payments'&&bills().length?`<span class="count">${bills().length}</span>`:''}</button>`).join('')).join('')+
    `<div class="railfoot"><b>Sample workspace</b><small>Changes stay in this tab</small>${action('reset',icon('Audit',16)+' Reset demo','reset')}</div>`;
}
function shell(focus=false){
  const inbox=bills().length+trials().length+db.hosts.filter(h=>h.suspended).length;
  main.innerHTML=`<aside>${navigation()}</aside><div class="workspace">
  <header>${action('nav',icon('menu')+'<span>Ginata Admin</span><span class="sr">Menu</span>','hamburger')}
  <span class="crumb">Ginata Admin ${icon('right',14)} <b>${label(state.page)}</b></span>
  ${action('find',icon('search',17)+'<span class="searchText">Search workspace</span><kbd>Ctrl K</kbd>','globalsearch')}
  ${action('inbox',icon('bell',21)+`<span class="sr">Review queue, ${inbox} items</span>`+(inbox?'<i></i>':''),'bell')}
  ${action('go','<span class="me">GA</span><span class="sr">Admin settings</span>','account','Settings')}</header>
  <main id="main" tabindex="-1" class="${state.compact?'compact':''}">
  <div class="heading"><div><div class="eyebrow"><i></i> Demo data <span>·</span> 15 Dec 2026</div><h1>${label(state.page)}</h1></div>
  <div class="actions">${['Overview','Reports'].includes(state.page)?range():''}
  ${state.page==='Reports'?action('export',icon('download',16)+' Export CSV','primary'):''}</div></div>
  <div id="content"></div></main></div>`;
  renderPage();refreshRows();
  if(focus){$('#main').focus({preventScroll:true});window.scrollTo(0,0)}
}
function renderPage(){
  const page=state.page;
  $('#content').innerHTML=page==='Overview'?overview():page==='Reports'?reports():page==='Plans'?pricing():
    page==='Settings'?settings():directory();
}
const paidCount=()=>db.hosts.filter(h=>!h.suspended&&!h.trial&&h.plan!=='Starter').length;
function stats(){
  const n=state.days, series=revenue(2*n), current=sum(series.slice(n)), past=sum(series.slice(0,n));
  const delta=past?((current-past)/past*100).toFixed(1):null;
  const diff=delta===null?'No previous payments':`<b class="change">${icon(+delta>=0?'up':'down',13)}${Math.abs(+delta)}%</b> vs previous ${n} days`;
  const cards=[
    ['Reports','cash','Revenue',money(current),diff],
    ['Hosts','Hosts','Host workspaces',db.hosts.length,`${db.hosts.filter(h=>inRange(h.joined)).length} joined in ${n} days`],
    ['Properties','Properties','Properties',db.properties.length,`${db.properties.filter(p=>p.active&&!hostFor(p).suspended).length} active now`],
    ['Subscriptions','Subscriptions','Paid subscriptions',paidCount(),`${db.hosts.filter(h=>h.trial&&!h.suspended).length} active trials`]
  ];
  return '<div class="stats">'+cards.map(([page,g,title,value,note])=>go(page,`<span class="stathead"><span class="badge">${icon(g,17)}</span>${title}${icon('up',16)}</span><strong>${value}</strong><span class="note">${note}</span>`,'stat box')).join('')+'</div>';
}
function chart(){
  const n=state.days, amounts=revenue(2*n), now=amounts.slice(n), prior=amounts.slice(0,n);
  const cap=Math.max(4000,Math.ceil(Math.max(...amounts)/4000)*4000);
  const y=v=>190-180*v/cap, x=i=>i*600/(n-1);
  function curve(values){
    return values.reduce((path,v,i)=>{
      if(!i)return 'M0 '+y(v);
      const middle=(x(i-1)+x(i))/2;
      return path+' C'+middle+' '+y(values[i-1])+' '+middle+' '+y(v)+' '+x(i)+' '+y(v);
    },'');
  }
  const line=curve(now);
  return `<section class="box chart"><div class="boxhead"><h2>Subscription revenue</h2>${go('Reports','Reports '+icon('arrow',16))}</div>
    <div class="legend"><span>Current period</span><span>Previous period</span></div>
    <div class="plot">
    ${[4,3,2,1,0].map(i=>`<span class="tick" style="top:${(190-i*45)/2}%">${i?cap*i/4000+'k':'0'}</span>`).join('')}
    <svg aria-label="Daily payments in Kenyan shillings" viewBox="0 0 600 200" preserveAspectRatio="none">
    <defs><linearGradient id="fill" x1="0" y1="0" x2="0" y2="1"><stop stop-color="#52c098" stop-opacity=".32"/><stop offset="1" stop-color="#52c098" stop-opacity=".02"/></linearGradient></defs>
    <path d="${line} L600 190 H0 Z" fill="url(#fill)"/>
    <path d="${curve(prior)}" fill="none" stroke="#a1b8b2" stroke-width="2" stroke-dasharray="5 6" vector-effect="non-scaling-stroke"/>
    <path d="${line}" fill="none" stroke="#087354" stroke-width="2.6" vector-effect="non-scaling-stroke"/>
    </svg>
    <input type="range" id="chartCursor" min="0" max="${n-1}" value="${n-1}" aria-label="Inspect daily revenue" aria-valuetext="${dayLabel(0)} ${money(now[n-1])}">
    <output id="tip" hidden></output>
    <div class="dates">${Array.from({length:5},(_,i)=>'<span>'+dayLabel(Math.round(i*(n-1)/4)-n+1)+'</span>').join('')}</div>
    </div></section>`;
}
function review(){
  const rows=[
    ['Payments','Manual payments','Awaiting a decision',bills().length,'Review'],
    ['Subscriptions','Trials ending soon','Within seven days',trials().length,'Ending soon'],
    ['Hosts','Suspended hosts','Workspace access paused',db.hosts.filter(h=>h.suspended).length,'Suspended']
  ];
  return `<section class="box queue"><div class="boxhead"><h2>Needs attention</h2></div>
  ${rows.map(([page,title,note,n,f],i)=>action('queue',`<span class="queueicon tint${i+1}">${icon(page)}</span><span><b>${title}</b><small>${note}</small></span><strong>${n}</strong>${icon('right',16)}`,'item',page+'|'+f)).join('')}
  ${action('inbox','Open review queue '+icon('arrow',16),'link')}</section>`;
}
function overview(){
  return stats()+'<div class="pair">'+chart()+review()+'</div><section class="box"><div class="boxhead"><h2>Recently joined hosts</h2>'+go('Hosts','View all '+icon('arrow',16))+'</div>'+table('Hosts',db.hosts.slice(0,5))+'</section>';
}
function reports(){
  const n=state.days, all=revenue(n*2);
  return stats()+'<div class="pair">'+chart()+
    `<section class="box"><div class="boxhead"><h2>Plans across workspaces</h2></div>`+
    plans.map(p=>{
      const count=db.hosts.filter(h=>h.plan===p).length;
      return `<div class="bar"><b>${p}</b><strong>${count}</strong><meter min="0" max="${db.hosts.length}" value="${count}"></meter></div>`;
    }).join('')+'</section></div><section class="box"><div class="boxhead"><h2>Daily revenue · KES</h2></div>'+
    grid(['Date','Paid','Previous period','Difference'],all.slice(n).map((v,i)=>[dayLabel(i-n+1),money(v),money(all[i]),money(v-all[i])]).reverse())+'</section>';
}
function pricing(){
  return `<div class="pricing">${plans.map(p=>`<section class="box pad"><div class="badge">${icon('Plans')}</div><h2>${p}</h2><strong>${money(db.prices[p])} <small>per month</small></strong><p>${db.hosts.filter(h=>h.plan===p).length} workspaces</p>${p==='Starter'?'Free tier':action('price','Edit sample price','outline',p)}</section>`).join('')}</div>
    <p>Sample prices only. Changing a price here does not charge a customer or modify an existing payment.</p>`;
}
function settings(){
  return `<section class="box pad"><h2>Workspace preferences</h2>
  <label class="toggle"><input id="density" type="checkbox" ${state.compact?'checked':''}> Compact tables</label>
  <p>Sample data · Nairobi time · Kenyan shillings</p>
  ${action('reset','Reset demo','outline')}</section>
  <section class="box pad"><h2>Access &amp; privacy</h2>
  <p>Offline design preview. There is no live administrator session. Use only fictional details. Changes and audit entries reset when you reload.</p>
  <p>Live access requires server verification of Super Admin permissions. This preview never connects to Ginata or asks for a password.</p></section>`;
}
const filters={
  Hosts:['All','Active','Trial','Suspended'],Properties:['All','Active','Inactive','Suspended'],
  Users:['All','Owner','Staff'],Payments:['All','Review','Paid','Pending','Needs info','Rejected'],
  Subscriptions:['All','Ending soon','Trial','Starter','Pro','Premium','Suspended'],Audit:['All']
};
function rowsFor(page,q='',filter='All'){
  const rows=({Hosts:db.hosts,Properties:db.properties,Users:db.users,Subscriptions:db.hosts,Payments:db.payments,Audit:db.audit})[page];
  const needle=q.toLowerCase().trim();
  return rows.filter(r=>{
    const h=hostFor(r);
    const tags=page==='Properties'?[propertyStatus(r)]:page==='Users'?[r.role]:
      page==='Payments'?[r.status,...(bills().includes(r)?['Review']:[])]:page==='Audit'?[]:[access(r),r.plan,...(endingSoon(r)?['Ending soon']:[])];
    const terms=[r.name,r.id,r.owner,r.location,r.method,r.title,r.detail,r.by,r.amount,h?.name,...tags].join(' ').toLowerCase();
    return (!needle||terms.includes(needle))&&(filter==='All'||tags.includes(filter));
  });
}
function directory(){
  return `<section class="box"><div class="tools">
    <label>${icon('search',17)}<input id="query" aria-label="Filter records" placeholder="Search ${label(state.page).toLowerCase()}" value="${esc(state.q)}"></label>
    ${filters[state.page].length>1?`<select id="filter" aria-label="Filter by status or type">${options(filters[state.page],state.filter)}</select>`:''}
    <small id="matches" role="status"></small></div><div id="rows"></div></section>`;
}
function refreshRows(){
  if(!$('#rows'))return;
  const rows=rowsFor(state.page,state.q,state.filter);
  $('#matches').textContent=rows.length+' records';
  $('#rows').innerHTML=rows.length?table(state.page,rows.slice(0,state.limit))+
    (rows.length>state.limit?action('more','Show more','more outline'):''):
    '<div class="empty">No matching records. '+action('clear','Clear filters','link')+'</div>';
}
const propertyStatus=r=>hostFor(r).suspended?'Suspended':r.active?'Active':'Inactive';
function grid(headers,rows){
  return `<table><thead><tr>${headers.map(h=>'<th scope="col">'+h+'</th>').join('')}</tr></thead><tbody>`+
  rows.map(row=>'<tr>'+row.map((val,i)=>`<td data-label="${headers[i]}">${val}</td>`).join('')+'</tr>').join('')+'</tbody></table>';
}
function table(page,rows){
  const heads={Hosts:['Workspace','Location','Homes','Plan','Status','Joined'],Properties:['Property','Workspace','Capacity','Listing'],
    Users:['Member','Workspace','Role','Workspace access'],Payments:['Payment','Date','Method','Amount','Status',''],
    Subscriptions:['Workspace','Plan','Status','Renewal','Through',''],Audit:['Activity','Administrator','Time']};
  const hostLink=h=>action('host',esc(h.name),'link',h.id);
  return grid(heads[page],rows.map(r=>{
    const h=hostFor(r);
    const first=()=>action('host',identity(r.name,r.owner,r.id),'hostlink',r.id);
    switch(page){
      case 'Hosts':return [first(),r.location,r.count,r.plan,status(access(r)),dayLabel(r.joined)];
      case 'Subscriptions':return [first(),r.plan,status(access(r)),r.renewal?'On':'Off',r.end?expiryLabel(r.end):'—',action('host','Manage','link',r.id)];
      case 'Users':return [identity(r.name,'User '+r.id,r.id),hostLink(h),r.role,status(h.suspended?'Suspended':'Active')];
      case 'Properties':return [identity(r.name,r.location,r.id),hostLink(h),r.guests+' guests',status(propertyStatus(r))];
      case 'Payments':return [h?hostLink(h):'Ledger #'+r.id,dayLabel(r.day),r.method,money(r.amount),status(r.status),
        bills().includes(r)?action('payment','Review','link',r.id):''];
      case 'Audit':return ['<b>'+esc(r.title)+'</b><small>'+esc([h?.name,r.detail].filter(Boolean).join(' · '))+'</small>',r.by,r.time];
    }
  }));
}
let returnHost=null;
function show(title,body,drawer=false){
  dismissNotice();
  returnHost=null;
  panel.className=drawer?'drawer':'';
  panel.innerHTML=`<div class="boxhead"><h2 id="panelTitle">${esc(title)}</h2>${action('dismiss',icon('x')+'<span class="sr">Close</span>','close')}</div><div class="body">${body}</div>`;
  if(!panel.open)panel.showModal();
  panel.scrollTop=0;

  (panel.querySelector('[autofocus]')||panel.querySelector('button'))?.focus({preventScroll:true});
}
function showHost(id){
  const h=byId(db.hosts,id);
  if(!h)return;
  const related=a=>a.filter(x=>x.host===h.id);
  const cmd=(name,title,kind='outline')=>action(name,title,kind,id);
  const details=[['Owner',h.owner],['Location',h.location],['Plan',h.plan],['Access',access(h)],['Through',h.end?expiryLabel(h.end):'No expiry'],['Auto-renew',h.renewal?'On':'Off']];
  show(h.name,`<div class="facts">${details.map(([name,value])=>'<div><small>'+name+'</small><b>'+esc(value)+'</b></div>').join('')}</div>
  ${cmd('downloadHost',icon('download',16)+' Export sample records','link')}
  <h3>Manage access</h3><div class="buttons">
  ${h.suspended?cmd('reactivate','Reactivate workspace','primary'):
    cmd('grant','Grant or extend access','primary')+
    (h.trial?cmd('extend','Extend trial 7 days'):'')+(h.renewal?cmd('stop','Stop renewal'):'')+
    (h.plan!=='Starter'?cmd('cancel',h.trial?'End trial':'End paid access','danger'):'')+cmd('suspend','Suspend workspace','danger')}</div>
  <h3>Properties</h3>${related(db.properties).map(p=>'<div class="line">'+esc(p.name)+status(propertyStatus(p))+'</div>').join('')}
  <h3>Team</h3>${related(db.users).map(u=>'<div class="line">'+esc(u.name)+'<small>'+u.role+'</small></div>').join('')}
  <h3>Payments</h3>${related(db.payments).map(r=>`<div class="line">#${r.id} · ${money(r.amount)} ${bills().includes(r)?action('payment','Review','link',r.id):status(r.status)}</div>`).join('')||'<small>No linked sample payments</small>'}
  <h3>Audit log</h3>${related(db.audit).map(r=>'<p><b>'+esc(r.title)+'</b><small>'+esc(r.detail)+'</small></p>').join('')||'<small>No changes recorded</small>'}`,true);
}
function change(actionName,id){
  const previous=panel.open&&panel.querySelector('.facts')?panel.querySelector('[data-cmd=downloadHost]').dataset.id:null;
  const row=actionName==='payment'?byId(db.payments,id):null;
  const h=row?hostFor(row):byId(db.hosts,id);
  const [title,why]={
    grant:['Grant or extend access','Manual access turns off renewal. The same paid plan adds days. Switching preserves any longer paid term.'],
    extend:['Extend trial','Add seven days to the current trial.'],
    stop:['Stop renewal','Access continues until the current term ends.'],
    suspend:['Suspend workspace','All members lose access until reactivation. Records are preserved.'],
    reactivate:['Reactivate workspace','Restore access for active members only.'],
    cancel:['End access','Switch to Starter immediately. Records stay intact. No refund is issued.'],
    payment:['Review payment','Check the sample receipt against the payment record. Only the demo ledger changes.'],
    price:['Edit sample price','This affects the demo price list only.']
  }[actionName];
  let fields='';
  if(row)fields=`<p>Manual receipt #${row.id} · ${money(row.amount)}</p><label>Decision<select name="decision" required><option value="">Choose a decision</option><option value="Paid">Approve</option><option value="Rejected">Reject</option>${row.status==='Pending'?'<option>Needs info</option>':''}</select></label>`;
  if(actionName==='grant')fields=`<label>Plan<select name="plan">${options(['Pro','Premium'],h.plan)}</select></label><label>Days<select name="days">${options([30,90,365],30)}</select></label>`;
  if(actionName==='price')fields=`<label>Monthly price in KES<input name="price" type="number" value="${db.prices[id]}" min="1" max="1000000" step="1" required></label>`;
  show(title,`<form data-change="${actionName}" data-target="${id}"><b>${esc(h?.name||id)}</b><p>${why}</p>${fields}
    <label>Reason for the audit log<textarea name="reason" minlength="3" maxlength="240" placeholder="Use sample information only" required></textarea></label>
    <label class="toggle"><input type="checkbox" required> I reviewed this demo change</label>
    <p role="alert"></p><div class="buttons">${action('cancelEdit','Cancel','outline')}<button class="primary">Apply to demo</button></div></form>`);
  returnHost=previous;
}
function search(text){
  const results=sections.filter(s=>s!=='Audit'&&filters[s]&&s!=='Subscriptions')
    .flatMap(s=>rowsFor(s,text).filter(r=>s!=='Payments'||r.host).slice(0,4).map(r=>{
      const host=s==='Hosts'?r:hostFor(r);
      if(s==='Payments' && bills().includes(r))
        return action('payment',identity('Receipt #'+r.id+' · '+money(r.amount),host.name+' · '+r.status,r.id),'result',r.id);
      return host?action('host',identity(s==='Payments'?'Receipt #'+r.id:r.name,s+' · '+host.name,r.id),'result',host.id):'';
    })).filter(Boolean);
  $('#results').innerHTML=results.join('')||'<p>No matches. Try a name or location.</p>';
}
function inbox(){
  show('Review queue',`<h3>Payment decisions</h3>`+
    (bills().map(r=>action('payment',identity(hostFor(r).name,'Receipt '+r.id+' · '+money(r.amount),r.id),'result',r.id)).join('')||'No payments awaiting review')+
    '<h3>Trials ending soon</h3>'+(trials().map(h=>action('host',identity(h.name,'Ends '+expiryLabel(h.end),h.id),'result',h.id)).join('')||'No trials due')+
    '<h3>Suspended hosts</h3>'+(db.hosts.filter(h=>h.suspended).map(h=>action('host',identity(h.name,h.location,h.id),'result',h.id)).join('')||'No suspended workspaces'),true);
}
function gotoPage(page,filter='All'){
  if(!sections.includes(page))return;
  dismissNotice();
  panel.close();
  Object.assign(state,{page,filter,q:'',limit:12});
  shell(true);
}
function downloadRecords(id){
  const workspace=byId(db.hosts,id);
  if(!workspace)return;
  const select=list=>list.filter(x=>x.host===workspace.id);
  const record={demo:true,workspace,users:select(db.users),properties:select(db.properties),
    payments:select(db.payments),audit:select(db.audit)};
  download(new Blob([JSON.stringify(record,null,2)],{type:'application/json'}),'ginata-sample-host-'+workspace.id+'.json');
}
function download(blob,name){
  const a=document.createElement('a');
  a.href=URL.createObjectURL(blob);
  a.download=name;
  a.click();
  setTimeout(()=>URL.revokeObjectURL(a.href),1000);
}
function csv(){
  const n=state.days, data=revenue(n*2);
  const rows=['Date (UTC),Paid KES,Prior period KES'];
  data.slice(n).forEach((v,i)=>rows.push([new Date(Date.UTC(2026,11,16+i-n)).toISOString().slice(0,10),v,data[i]].join(',')));
  download(new Blob([rows.join('\r\n')],{type:'text/csv'}),'ginata-sample-revenue-'+n+'d.csv');
}
function find(){
  show('Search workspace','<input autofocus aria-label="Search all records" placeholder="Host, property, member or receipt" id="searchall"><div id="results"></div>');
  search('');
}
const notice = $('#notice');
let timer;
function dismissNotice(){
  clearTimeout(timer);
  notice.hidden = true;
  notice.querySelector('[role=status]').textContent = '';
}
function restartNoticeTimer(){
  clearTimeout(timer);
  if (!notice.hidden && !notice.matches(':hover,:focus-within')) {
    timer = setTimeout(dismissNotice, 6500);
  }
}
function notify(text){
  notice.hidden = false;
  notice.querySelector('[role=status]').textContent = text;
  restartNoticeTimer();
}
notice.querySelector('button').addEventListener('click', dismissNotice);
notice.addEventListener('pointerenter', () => clearTimeout(timer));
notice.addEventListener('pointerleave', restartNoticeTimer);
notice.addEventListener('focusin', () => clearTimeout(timer));
notice.addEventListener('focusout', () => queueMicrotask(restartNoticeTimer));
document.addEventListener('click',e=>{
  const button=e.target.closest('button[data-cmd]');
  if(!button)return;
  const {cmd,id}=button.dataset;
  switch(cmd){
    case 'go':return gotoPage(id);
    case 'queue':return gotoPage(...id.split('|'));
    case 'host':return showHost(id);
    case 'nav':return show('Navigation','<nav>'+navigation()+'</nav>',true);
    case 'find':return find();
    case 'inbox':return inbox();
    case 'cancelEdit':return returnHost?showHost(returnHost):panel.close();
    case 'dismiss':return panel.close();
    case 'more':state.limit+=12;refreshRows();return;
    case 'clear':return gotoPage(state.page);
    case 'reset':return show('Reset demo?','<p>Discard all changes to the sample records?</p><div class="buttons">'+action('dismiss','Cancel','outline')+action('confirmReset','Reset sample data','primary')+'</div>');
    case 'confirmReset':db=sample();state.compact=false;state.days=30;gotoPage('Overview');return notify('Demo reset');
    case 'export':return csv();
    case 'downloadHost':return downloadRecords(id);
    default:return change(cmd,id);
  }
});
panel.addEventListener('submit',e=>{
  e.preventDefault();
  const f=e.target;
  try{
    const title=applyChange(f.dataset.change,f.dataset.target,Object.fromEntries(new FormData(f)));
    panel.close();shell();notify(title+' · Demo only');
  }catch(err){ f.querySelector('[role=alert]').textContent=err.message }
});
function chartPoint(el,index){
  const n=state.days, current=revenue(n)[index], when=dayLabel(index-n+1);
  const tip=$('#tip');
  tip.textContent=when+' · '+money(current);
  el.setAttribute('aria-valuetext',tip.textContent);
  tip.style.left=Math.min(75,Math.max(25,100*index/(n-1)))+'%';
  tip.hidden=false;
}
document.addEventListener('pointermove',e=>{
  if(e.target.id==='chartCursor'&&e.pointerType==='mouse'){
    chartPoint(e.target,Math.max(0,Math.min(state.days-1,Math.round(e.offsetX/e.target.clientWidth*(state.days-1)))));
  }
});
for(const event of ['pointerout','focusout'])document.addEventListener(event,e=>{
  if(e.target.id==='chartCursor'&&$('#tip'))$('#tip').hidden=true;
});
document.addEventListener('input',e=>{
  const el=e.target;
  if(el.id==='query'){state.q=el.value;state.limit=12;refreshRows()}
  if(el.id==='searchall')search(el.value);
  if(el.id==='chartCursor')chartPoint(el,Number(el.value));
});
document.addEventListener('change',e=>{
  const el=e.target;
  if(el.id==='period'){state.days=Number(el.value);renderPage()}
  if(el.id==='filter'){state.filter=el.value;state.limit=12;refreshRows()}
  if(el.id==='density'){state.compact=el.checked;$('#main').classList.toggle('compact',state.compact)}
});
document.addEventListener('keydown',e=>{
  if(e.key==='Escape'&&!panel.open&&!notice.hidden)dismissNotice();
  if((e.ctrlKey||e.metaKey)&&e.key.toLowerCase()==='k'&&!panel.open){e.preventDefault();find()}
});
shell();
