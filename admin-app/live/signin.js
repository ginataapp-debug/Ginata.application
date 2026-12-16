'use strict';
// The admin and host app share the registered Supabase return URL. Only
// this tab's short-lived Admin attempt may take over the host callback.
const ADMIN_FLOW = 'ginata.admin.pkce.v1';
const GOOGLE_START = 'https://ginata.co.ke/admin/google/';
const GOOGLE_REDIRECT = 'https://ginata.co.ke/app/';
const MAX_LOGIN_MS = 10*60*1000;
let nativeAttempt=null;

function randomText(bytes){
  return btoa(String.fromCharCode(...bytes)).replaceAll('+','-').replaceAll('/','_').replaceAll('=','');
}

async function authorization(challenge){
  const data=await apiCall('/auth/google/authorize-url',{method:'POST',body:{
    redirect_to:GOOGLE_REDIRECT,code_challenge:challenge
  }});
  const u=new URL(data.url);
  if(u.origin!=='https://nwzivgrkvqynhfivvrlq.supabase.co'||u.pathname!=='/auth/v1/authorize'||
     u.searchParams.get('provider')!=='google'||u.searchParams.get('redirect_to')!==GOOGLE_REDIRECT||
     u.searchParams.get('code_challenge')!==challenge||u.searchParams.get('code_challenge_method')!=='s256')
    throw new PublicError('Google sign-in is unavailable.');
  return u.href;
}

async function googleStart(button){
  const epoch=version;
  button.disabled=true;
  try{
    if(location.origin!=='https://ginata.co.ke')throw new PublicError('Open ginata.co.ke/admin/ to sign in with Google.');
    const verifier=randomText(crypto.getRandomValues(new Uint8Array(32)));
    const challenge=randomText(new Uint8Array(await crypto.subtle.digest('SHA-256',new TextEncoder().encode(verifier))));
    if(version!==epoch||who)return;
    if(window.ginataAndroid===true){
      const state=randomText(crypto.getRandomValues(new Uint8Array(24)));
      nativeAttempt={verifier,state,at:Date.now()};
      location.href=GOOGLE_START+'#'+challenge+'.'+state;
      button.disabled=false;
      return;
    }
    const url=await authorization(challenge);
    if(version!==epoch||who)return;
    sessionStorage.setItem(ADMIN_FLOW,JSON.stringify({verifier,at:Date.now()}));
    location.assign(url);
  }catch(e){if(epoch===version)signOut(errorText(e))}
}

async function completeGoogle(code,attempt){
  const epoch=version;
  if(who||token)return;
  if(!attempt || !/^[\w-]{43}$/.test(attempt.verifier) || !/^[\w.-]{1,2048}$/.test(code||'') ||
      !Number.isFinite(attempt.at) || Date.now()-attempt.at>MAX_LOGIN_MS){
    signOut('Google sign-in expired or was cancelled. Try again.');return;
  }
  const form=$('#login');
  if(form){
    for(const field of form.elements)field.disabled=true;
    form.querySelector('.primary').textContent='Checking Google account…';
  }
  try{
    const result=await apiCall('/auth/google',{method:'POST',body:{
      code,code_verifier:attempt.verifier,admin_console:true
    }});
    await openConsole(result);
  }catch(e){if(epoch===version)signOut(errorText(e))}
}

function finishAndroidLogin(state,code){
  if(window.ginataAndroid!==true||!nativeAttempt||state!==nativeAttempt.state||who)return;
  const attempt=nativeAttempt;
  nativeAttempt=null;
  completeGoogle(code,attempt);
}

async function resumeLogin(){
  if(location.pathname==='/admin/google/'){
    const parts=location.hash.slice(1).split('.');
    history.replaceState(null,'',location.pathname);
    main.textContent='Connecting to Google…';
    try{
      if(!/^[\w-]{43}$/.test(parts[0])||!/^[\w-]{32}$/.test(parts[1]))throw Error();
      const url=await authorization(parts[0]);
      sessionStorage.setItem(ADMIN_FLOW,JSON.stringify({state:parts[1],at:Date.now()}));
      location.replace(url);
    }catch{main.textContent='Return to Ginata Admin and start Google sign-in again.'}
    return;
  }
  if(location.hash!=='#google-return')return;
  history.replaceState(null,'',location.pathname);
  try{
    const attempt=JSON.parse(sessionStorage.getItem(ADMIN_FLOW));
    sessionStorage.removeItem(ADMIN_FLOW);
    if(!attempt||!attempt.code||Date.now()-attempt.at>MAX_LOGIN_MS)throw Error();
    if(attempt.state){
      if(!/^[\w-]{32}$/.test(attempt.state)||!/^[\w.-]{1,2048}$/.test(attempt.code))throw Error();
      main.innerHTML=`<main id="main" class="gate"><section class="box app-return" aria-labelledby="returnTitle">${brand}<h1 id="returnTitle">Continue in Ginata Admin</h1>
        <p>Open the app on this phone to finish signing in.</p><a id="returnApp" class="primary">Open Ginata Admin</a></section></main>`;
      $('#returnApp').href='intent://signin?state='+attempt.state+'&code='+encodeURIComponent(attempt.code)+
        '#Intent;scheme=ginataadmin;package=ke.co.ginata.admin;end';
      return;
    }
    await completeGoogle(attempt.code,attempt);
  }catch{signOut('Google sign-in was interrupted. Please try again.')}
}

function recovery(email='',verify=false){
  nativeAttempt=null;
  version++;
  main.innerHTML=`<main id="main" class="gate"><form id="recover" class="box" method="post">${brand}
    <h1>${verify?'Choose a password':'Reset password'}</h1>
    <p>${verify?'If the account is eligible, look for a six-digit code in your inbox. It expires in 30 minutes.':'Enter your admin email to receive a one-time code.'}</p>
    <label>Admin email<input type="email" name="email" autocomplete="username" required value="${esc(email)}" ${verify?'readonly':''}></label>
    ${verify?`<label>Email code<input name="code" autocomplete="one-time-code" inputmode="numeric" maxlength="6" pattern="[0-9]{6}" required></label>
      <label>New password<input type="password" name="new_password" autocomplete="new-password" minlength="10" maxlength="1024" required></label>
      <small>Use at least 10 characters. Saving signs you out on all devices.</small>
      <label>Confirm password<input type="password" name="confirm" autocomplete="new-password" required></label>`:''}
    <p role="alert" class="error"></p><button class="primary" type="submit">${verify?'Save password':'Send reset code'}</button>
    <div class="authLinks"><button type="button" id="backLogin">Back to sign in</button>
    ${verify?'<button type="button" id="newCode">Request new code</button>':''}</div></form></main>`;
  $('#backLogin').onclick=()=>signOut();
  if(verify)$('#newCode').onclick=()=>recovery(email);
  $('#recover').onsubmit=async e=>{
    e.preventDefault();
    const form=e.currentTarget, submit=form.querySelector('.primary'), epoch=version;
    if(submit.disabled)return;
    const data=Object.fromEntries(new FormData(form));
    const err=form.querySelector('.error');
    err.textContent='';
    if(verify&&data.confirm!==data.new_password){err.textContent='Passwords must match.';return}
    delete data.confirm;
    submit.disabled=true;
    try{
      await apiCall('/auth/password/'+(verify?'reset':'forgot'),{method:'POST',body:data});
      if(epoch!==version)return;
      if(!verify)return recovery(data.email,true);
      signOut();
      $('#login input[name=email]').value=data.email;
      $('#login .authIntro').textContent='Password saved. Sign in with your new password.';
    }catch(error){err.textContent=errorText(error)}
    finally{submit.disabled=false}
  };
}
