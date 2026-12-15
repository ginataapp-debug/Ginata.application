"use strict";
(() => {
  const form = document.querySelector("#dates") || document.querySelector("main > form");
  if (!form) return;
  const start = form.querySelector('#arrival,[name="check_in"]');
  const end = form.querySelector('#departure,[name="check_out"]');
  const count = form.querySelector('#guests,[name="guests"]');
  if (!start || !end || !count || !start.min) return;
  const single = form.id === "dates";
  const day = 86400000;
  const today = start.min;
  const add = (date,n) => new Date(Date.parse(date)+n*day).toISOString().slice(0,10);
  const button = (text, label, handler) => {
    const b = document.createElement("button");
    b.type="button";
    b.textContent=text;
    b.setAttribute("aria-label",label);
    b.addEventListener("click",handler);
    return b;
  };
  const notify = input => input.dispatchEvent(new Event("input",{bubbles:true}));
  form.classList.add("stay-picker");
  if (!single) form.classList.add("home-search");
  for (const field of [start,end]) {
    field.closest("label").classList.add("date-cell");
    field.addEventListener("click", e => {
      if (!field.showPicker || !e.isTrusted) return;
      try { field.showPicker(); } catch {}
    });
  }
  const label=count.closest("label");
  label.classList.add("people");
  const stepper=document.createElement("span");
  stepper.className="stepper";
  label.after(stepper);
  const people=document.createElement("div");
  people.className="guest-row";
  label.before(people);
  count.id ||= "guestCount";
  label.htmlFor=count.id;
  people.append(label,stepper);
  const limit=Number(count.max)||1000;
  if (single && limit<1000) {
    const note=document.createElement("span");
    note.textContent="Up to "+limit;
    label.append(note);
  }
  const adjust = delta => {
    count.value=Math.min(limit,Math.max(1,Math.trunc(Number(count.value)||1)+delta));
    notify(count);
  };
  const minus=button("−","Remove one guest",()=>adjust(-1));
  const plus=button("+","Add one guest",()=>adjust(1));
  stepper.append(minus,count,plus);
  const shortcuts=document.createElement("div");
  shortcuts.className="quick-stays";
  const summary=document.createElement("output");
  summary.className="stay-length";
  summary.setAttribute("aria-live","polite");
  const presets=[];
  for(const nights of [1,2,3]) {
    const text=nights===1?"1 night":nights+" nights";
    const b=button(text,"Stay for "+text,()=>{
      if(!start.value || start.value<today) start.value=add(today,1);
      end.value=add(start.value,nights);
      notify(start);
      notify(end);
    });
    presets.push(b);
    shortcuts.append(b);
  }
  const group=single?form.querySelector(".pair"):end.closest("label");
  group.after(shortcuts);
  const submit=form.querySelector("button:not([type=button])");
  submit.before(summary);
  function sync(event) {
    const base=start.value>=today?start.value:today;
    end.min=add(base,1);
    end.max=start.value?add(base,365):"";
    if(event?.target===start && end.value && (end.value<end.min || end.value>end.max)) end.value="";
    const nights=(Date.parse(end.value)-Date.parse(start.value))/day;
    const valid=nights>0 && nights<=365 && start.validity.valid && end.validity.valid;
    const guests=Number(count.value);
    minus.disabled=count.disabled || guests<=1;
    plus.disabled=count.disabled || guests>=limit;
    presets.forEach((b,i)=>{
      b.disabled=start.disabled;
      b.setAttribute("aria-pressed",String(valid && nights===i+1));
    });
    summary.textContent=valid && count.validity.valid && guests>0 ?
      nights+(nights===1?" night":" nights")+" · "+guests+(guests===1?" guest":" guests") :
      !start.value?"Quick stays start tomorrow. Pick a date to change it.":!end.value?"Choose checkout or a stay length.":"";
  }
  form.addEventListener("input",sync);
  new MutationObserver(()=>sync()).observe(count,{attributes:true,attributeFilter:["disabled"]});
  sync();
})();
