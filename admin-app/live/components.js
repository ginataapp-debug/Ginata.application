'use strict';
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
