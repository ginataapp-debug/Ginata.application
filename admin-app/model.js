'use strict';
// Every object is fictional. Only the current tab owns the state.
const format = new Intl.NumberFormat('en-KE');
const money = n => 'KES ' + format.format(n);
const dayLabel = d => new Date(Date.UTC(2026,11,15+d)).toLocaleDateString('en-GB',
  {day:'numeric',month:'short',timeZone:'UTC'});
const expiryLabel = d => new Date(Date.UTC(2026,11,15+d)).toLocaleDateString('en-GB',
  {day:'numeric',month:'short',year:'numeric',timeZone:'UTC'});
const plans = ['Starter','Pro','Premium'];
const places = ['Nairobi','Mombasa','Nakuru','Naivasha','Kisumu','Diani'];
const names = ['Acacia','Palm','Kifaru','Cedar','Lake','Coral','Marula','Savanna','Jacaranda','Willow','Olive','Indigo'];
const people = ['Amani','Zuri','Robin','Rehema','Eli','Sami','Wema','Juma','Ari','Sam','Kendi','Nuru'];
const sum = items => items.reduce((total,x)=>total+x,0);
const byId = (items,id) => items.find(x=>x.id===Number(id));

function sample() {
  const hosts = [], properties = [], users = [], payments = [];
  for(let i=0;i<48;i++) {
    const group = Math.floor(i/12), id = i+1;
    const name = names[i%12]+' '+['Stays','Residences','Retreats','Villas'][group];
    let plan = plans[[2,1,1,0,1,0,1,2,0,0,1,2][(i+group)%12]];
    const trial = [3,6,9,15,30].includes(id);
    if(trial)plan='Pro';
    const suspended = [22,41].includes(id);
    const renewal = plan!=='Starter' && !trial && id%3!==0;
    const location = places[(i+group)%6];
    const count = 1+(i*7%4);
    const owner = people[(i*5+group)%12]+' '+String.fromCharCode(65+i%26)+'.';
    hosts.push({id,name,owner,location,plan,trial,suspended,renewal,count,
      joined:-Math.floor(i*1.65),end:trial ? 1+i%6 : plan==='Starter'?null:5+i%26});
    for(let j=0;j<count;j++)properties.push({id:properties.length+1,host:id,
      name:name.split(' ')[0]+' '+['Garden','Terrace','Courtyard','Sunset'][j]+' '+(group+1),
      location,guests:2+j*2,active:(i+j)%13!==7});
    users.push({id:users.length+1,host:id,name:owner,role:'Owner'});
    if(plan==='Premium')users.push({id:users.length+1,host:id,name:people[(i+1)%12]+' K.',role:'Staff'});
  }
  // A separate historical ledger includes past subscribers outside the current host directory.
  for(let i=0;i<180;i++){
    const wave = Math.sin(i*0.68)+0.42*Math.sin(i*1.92)+0.7*Math.cos(i*0.29);
    const amount=500*Math.max(1,Math.round(4+wave*1.7+Math.max(0,30-i)/7));
    payments.push({id:1000-i,day:-i,amount,host:null,method:i%3?'M-PESA':'Card',status:'Paid'});
  }
  [2,5,8,11].forEach((host,i)=>payments.unshift({id:1001+i,host,day:0,method:'Manual',
    amount:[1500,1500,3000,1500][i],status:'Pending'}));
  return {hosts,properties,users,payments,prices:{Starter:0,Pro:1500,Premium:3000},
    audit:[{title:'Premium access granted',detail:'Annual plan review',host:1,by:'Sample admin',time:'10:15'},
           {title:'Trial extended',detail:'Onboarding follow-up',host:6,by:'Sample admin',time:'09:20'}]};
}
const state = {page:'Overview',days:30,filter:'All',q:'',limit:12,compact:false};
let db = sample();
const hostFor = row => byId(db.hosts,row.host);
const bills = () => db.payments.filter(x=>x.status==='Pending'||x.status==='Needs info');
const endingSoon = h => h.trial && h.end>0 && h.end<=7 && !h.suspended;
const trials = () => db.hosts.filter(endingSoon);
const inRange = day => day> -state.days && day<=0;
const revenue = days => Array.from({length:days},(_,i)=>sum(db.payments
  .filter(x=>x.status==='Paid'&&x.day===i-days+1).map(x=>x.amount)));
const access = h => h.suspended?'Suspended':h.trial?'Trial':'Active';

function applyChange(action,id,fields) {
  const reason = fields.reason.trim();
  if(reason.length<3 || reason.length>240)throw Error('Enter a reason using 3 to 240 characters.');
  let h=byId(db.hosts,id),title,detail='';
  if(action==='payment'){
    const row=byId(bills(),id);
    if(!row || !['Paid','Rejected','Needs info'].includes(fields.decision) || row.status===fields.decision)
      throw Error('Choose a different decision for a pending payment.');
    h=hostFor(row);
    title='Payment #'+id+' · '+fields.decision;
    detail=money(row.amount);
    row.status=fields.decision;
  }else if(action==='price'){
    const price=Number(fields.price);
    if(!['Premium','Pro'].includes(id)||!Number.isSafeInteger(price)||price<1||price>1000000)
      throw Error('Use a whole monthly amount between 1 and 1,000,000.');
    if(db.prices[id]===price)throw Error('Enter a different monthly amount.');
    title=id+' monthly price changed';
    detail=money(db.prices[id])+' → '+money(price);
    db.prices[id]=price;
  }else{
    if(!h)throw Error('Choose an organisation.');
    if(action==='suspend'||action==='reactivate'){
      if(h.suspended===(action==='suspend'))throw Error('Access already changed.');
      h.suspended=!h.suspended;
      title=h.suspended?'Workspace suspended':'Workspace reactivated';
    }else if(h.suspended){
      throw Error('Reactivate the workspace first.');
    }else if(action==='grant'){
      const days=Number(fields.days);
      if(![30,90,365].includes(days)||!['Premium','Pro'].includes(fields.plan))throw Error('Check plan and term.');
      const oldEnd=h.end||0;
      const same=!h.trial && h.plan===fields.plan;
      h.end=same?oldEnd+days:Math.max(h.trial?0:oldEnd,days);
      detail=h.plan+' → '+fields.plan+' until '+expiryLabel(h.end)+' · Renewal off';
      h.plan=fields.plan;
      h.trial=h.renewal=false;
      title=same?'Paid period extended':'Access granted';
    }else if(action==='extend'&&h.trial){
      h.end+=7;
      title='Trial extended by 7 days';
      detail='Until '+expiryLabel(h.end);
    }else if(action==='stop'&&h.renewal){
      h.renewal=false;
      title='Renewal turned off';
      detail='Access through '+expiryLabel(h.end);
    }else if(action==='cancel'&&h.plan!=='Starter'){
      title=h.trial?'Trial ended':'Paid access ended';
      detail=h.plan+' → Starter';
      Object.assign(h,{plan:'Starter',trial:false,renewal:false,end:null});
    }else throw Error('This change is no longer available.');
  }
  db.audit.unshift({title,host:h?.id,detail:[detail,reason].filter(Boolean).join(' · '),by:'You · Demo',time:'Just now'});
  return title;
}
