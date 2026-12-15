"use strict";
const el = id => document.getElementById(id);
const listing = JSON.parse(document.body.dataset.listing);
const money = amount => new Intl.NumberFormat("en-KE", {
  style:"currency",currency:listing.currency,currencyDisplay:"code",minimumFractionDigits:0
}).format(Number(amount));
el("specs").textContent = [["max_guests","guest"],["bedrooms","bedroom"],["bathrooms","bath"]]
  .filter(([key])=>listing[key]!=null)
  .map(([key,label])=>listing[key]+" "+label+(listing[key]===1?"":"s")).join(" · ");
el("host").textContent = listing.host_name ? "Hosted by "+listing.host_name : "";
el("description").textContent = listing.description || "";
for (const item of listing.amenities || []) {
  const tag = document.createElement("span");
  tag.textContent=item;
  el("amenities").append(tag);
}
for (const [id,value] of [["rules",listing.house_rules],["policy",listing.cancellation_policy]]) {
  el(id).hidden=!value;
  el(id).querySelector("p").textContent=value || "";
}
const photos=listing.photos;
let photo=0;
function showPhoto(n) {
  photo=(n+photos.length)%photos.length;
  el("cover").src=photos[photo];
  el("cover").alt=listing.name+" · photo "+(photo+1);
  el("position").textContent=(photo+1)+" / "+photos.length;
}
if (photos.length) {
  el("gallery").hidden=false;
  el("controls").hidden=photos.length<2;
  el("prev").onclick=()=>showPhoto(photo-1);
  el("next").onclick=()=>showPhoto(photo+1);
  showPhoto(0);
}
el("share").onclick=async()=>{
  const url=location.origin+location.pathname;
  try {
    if (navigator.share) return await navigator.share({title:listing.name,url});
    await navigator.clipboard.writeText(url);
    el("share").textContent="Copied";
  } catch(e) { if(e.name!=="AbortError") window.prompt("Copy listing link",url); }
};
el("rate").textContent=money(listing.nightly_rate);
el("arrival").min=listing.today;
el("guests").max=listing.max_guests || 1000;
// Legacy availability links and storefront searches prefill only. Always request a fresh server quote.
const search=new URLSearchParams(location.search);
if (search.has("check_in") && search.has("check_out")) {
  const arrival=search.get("check_in"), departure=search.get("check_out"), guests=search.get("guests");
  const validDate=value=>/^\d{4}-\d{2}-\d{2}$/.test(value) &&
    Number.isFinite(Date.parse(value)) && new Date(value).toISOString().slice(0,10)===value;
  if (validDate(arrival) && validDate(departure) && arrival>=listing.today &&
      departure>arrival && Date.parse(departure)-Date.parse(arrival)<=365*86400000 &&
      /^[1-9]\d{0,3}$/.test(guests) && Number(guests)<=Number(el("guests").max)) {
    el("arrival").value=arrival;
    el("departure").value=departure;
    el("guests").value=guests;
  }
}
let quote, pending, busy=false;
function resetQuote() {
  quote=null;
  el("submitRequest").textContent="Request booking";
  el("contact").hidden=el("summary").hidden=true;
  el("feedback").textContent="";
  el("check").textContent="Check dates & price";
}
function updateStayBounds() {
  const arrival=el("arrival").value;
  const start=arrival && arrival>=listing.today ? arrival : listing.today;
  const offset=days=>new Date(Date.parse(start)+days*86400000).toISOString().slice(0,10);
  const departure=el("departure");
  departure.min=offset(1);
  departure.max=arrival ? offset(365) : "";
  if(departure.value && (departure.value<departure.min || (departure.max && departure.value>departure.max))) {
    departure.value="";
  }
}
updateStayBounds();
el("dates").oninput=e=>{
  resetQuote();
  if(e.target===el("arrival")) updateStayBounds();
};
function controls(disabled) {
  for(const item of document.querySelectorAll("form input, form button")) item.disabled=disabled;
}
async function send(action,body) {
  busy=true;
  controls(true);
  const feedback=el("feedback");
  feedback.textContent=action==="quote"?"Checking current availability…":"Sending your request…";
  try {
    const res=await fetch(location.pathname+"/"+action,{
      method:"POST",credentials:"omit",cache:"no-store",headers:{"Content-Type":"application/json"},
      body:JSON.stringify(body),signal:AbortSignal.timeout(60000)
    });
    if (!res.ok) throw {status:res.status};
    return await res.json();
  } finally {
    busy=false;
    controls(false);
    feedback.textContent="";
  }
}
function failed(e) {
  const retry=pending && ![404,409,422].includes(e.status);
  if (!retry) { pending=null; resetQuote(); }
  else {
    controls(true);
    el("submitRequest").disabled=false;
    el("submitRequest").textContent="Retry same request";
  }
  el("feedback").textContent=retry?"Delivery unconfirmed. Retry here to avoid a duplicate.":
    ({404:"This listing is no longer taking requests.",409:"Dates, price or availability changed. Please check again.",
      422:"Check your details and dates, then try again.",429:"Please wait a moment before retrying."})[e.status] ||
    "We couldn’t check availability. Please try again.";
  el("feedback").focus();
}
el("dates").onsubmit=async e=>{
  e.preventDefault();
  if(busy || pending) return;
  resetQuote();
  try {
    const data=await send("quote",{check_in:el("arrival").value,check_out:el("departure").value,guests:+el("guests").value});
    if(!data.quote_id || data.currency!==listing.currency || !Number.isInteger(data.nights) || data.nights<1) throw Error();
    const dl=document.querySelector("dl");
    dl.replaceChildren();
    for (const [label,value] of [[data.nights+(data.nights===1?" night":" nights"),data.room_total],["Cleaning",data.cleaning_fee],["Tax",data.tax],["Total",data.total]]) {
      if(value==null || !Number.isFinite(Number(value))) throw Error();
      const row=document.createElement("div");
      for (const [tag,txt] of [["dt",label],["dd",money(value)]]) {
        const node=document.createElement(tag);
        node.textContent=txt;
        row.append(node);
      }
      dl.append(row);
    }
    quote=data;
    el("check").textContent="Refresh price";
    el("summary").hidden=el("contact").hidden=false;
    el("summary").scrollIntoView({block:"nearest"});
  } catch(e) { failed(e); }
};
el("contact").onsubmit=async e=>{
  e.preventDefault();
  if(busy || !quote) return;
  pending ??= {quote_id:quote.quote_id,name:el("guest").value.trim(),email:el("email").value.trim(),
    phone:el("phone").value.trim(),idempotency_key:crypto.randomUUID()};
  try {
    const receipt=await send("requests",pending);
    const outcomes = {
      pending: "Waiting for host approval. Your stay is not confirmed yet.",
      accepted: "The host accepted your request. Contact the host for next steps.",
      declined: "The host declined this request. Your stay is not confirmed.",
      expired: "This request expired without approval. Reopen the listing to check new dates."
    };
    if(!receipt.reference || !Object.hasOwn(outcomes,receipt.status)) throw Error();
    el("contact").reset();
    pending=quote=null;
    for(const id of ["contact","dates","terms","price"]) el(id).hidden=true;
    el("feedback").textContent="Request received · "+receipt.reference+"\n"+outcomes[receipt.status];
    el("feedback").focus();
  } catch(e) { failed(e); }
};
