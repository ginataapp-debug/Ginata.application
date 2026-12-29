"""Run from the repository root with Playwright Python and Chromium installed."""
from pathlib import Path
from playwright.sync_api import sync_playwright
root=Path("ginata property website").resolve()
contrast='''() => {
 const rgb=s=>s.match(/[.0-9]+/g).map(Number);
 const lum=a=>a.slice(0,3).map(v=>v/255).map(v=>v<=.04045?v/12.92:((v+.055)/1.055)**2.4).reduce((s,v,i)=>s+v*[.2126,.7152,.0722][i],0);
 let bad={};
 for (let el of document.querySelectorAll('body *')){
 if(!el.offsetWidth || !el.offsetHeight || ![...el.childNodes].some(x=>x.nodeType===3&&x.textContent.trim()))continue;
 const st=getComputedStyle(el);
 if(st.visibility==='hidden')continue;
 let bg=[0,0,0],opacity=1;
 for(let a=el;a&&opacity>.01;a=a.parentElement){
 const c=rgb(getComputedStyle(a).backgroundColor),v=c[3]??1;
 for(let k=0;k<3;k++)bg[k]+=opacity*v*c[k];
 opacity*=1-v;
 }
 if(opacity>.02)continue;
 const fg=rgb(st.color),one=lum(bg),two=lum(fg.map((x,i)=>x*(fg[3]??1)+bg[i]*(1-(fg[3]??1))));
 const ratio=(Math.max(one,two)+.05)/(Math.min(one,two)+.05);
 if(ratio<(parseFloat(st.fontSize)>=24?3:4.5)){
 let key=el.className||el.parentElement.className+'/'+el.tagName;
 bad[key]=ratio.toFixed(1)+' '+el.innerText.trim().slice(0,14);
 }
 }
 return bad;
}'''
with sync_playwright() as pw:
 b=pw.chromium.launch()
 p=b.new_page(viewport={'width':1366,'height':900},reduced_motion='reduce')
 errors=[]
 p.on('pageerror',lambda e:errors.append(str(e)))
 p.route('https://**',lambda r:r.abort())
 p.set_default_timeout(4500)
 for theme in ['classic','sage','lagoon','boutique','eclipse']:
  p.goto((root/'index.html').as_uri())
  choice=p.locator(f'#site-appearance input[value="{theme}"]')
  choice.check()
  assert p.locator('html').get_attribute('data-appearance')==theme
  if theme!='classic':
   assert p.evaluate("JSON.parse(localStorage.getItem('flutter.ginata_appearance'))")==theme
  p.reload()
  assert choice.is_checked()
  p.evaluate('document.fonts.ready')
  assert p.evaluate('''()=>[...document.querySelectorAll('a[href^="#"]')].every(a=>!a.hash||document.getElementById(a.hash.slice(1)))''')
  assert not p.locator('a[href*="preview=clouds"]').count()
  assert p.locator('#site-appearance').get_by_role('radio').count()==5
  for value,balance in [('0','10,000'),('10000','0'),('3000','7,000')]:
   p.locator(f'input[name="sample-paid"][value="{value}"]').check()
   assert p.locator('#example-balance').inner_text()=='KES '+balance
  issues={}
  for tab in ['overview','calendar','finances','messages']:
   p.locator('#tab-'+tab).click()
   p.wait_for_timeout(300)
   assert p.locator('#panel-'+tab).is_visible()
   issues.update(p.evaluate(contrast))
   if tab=='calendar':
    p.locator('#previous-month').click()
    p.locator('#next-month').click()
    days=p.locator('.calendar-grid button')
    assert p.locator('.calendar-grid button[aria-label*="sample stay"]').count()==8
    assert 'sample stay' not in days.nth(9).get_attribute('aria-label')
    assert 'sample guest movement' in days.nth(10).get_attribute('aria-label')
    stay=days.nth(11)
    assert 'sample stay' in stay.get_attribute('aria-label')
    assert stay.evaluate("e=>getComputedStyle(e).textDecorationLine")=='underline'
    stay.click()
    assert stay.get_attribute('aria-pressed')=='true'
   elif tab=='finances':
    profit=p.locator('#finance-profit').inner_text()
    p.locator('#finance-property').select_option(index=1)
    assert profit!=p.locator('#finance-profit').inner_text()
   elif tab=='messages':
    p.locator('.message-option').nth(1).click()
    p.locator('#message-content').fill('')
    p.locator('#copy-message').click()
    assert 'Add a message' in p.locator('#copy-status').inner_text()
  p.locator('#privacy-button').click()
  assert p.locator('dialog[open]').count()==1
  p.keyboard.press('Escape')
  for w,h in [(320,640),(390,844),(844,390),(648,679),(1366,900)]:
   p.set_viewport_size(dict(width=w,height=h))
   p.wait_for_timeout(150)
   assert p.evaluate('document.documentElement.scrollWidth<=innerWidth')
   assert p.locator('.site-header').evaluate("el=>getComputedStyle(el).borderBottomWidth==='0px' && getComputedStyle(el).boxShadow==='none'")
   if w==648:
    choice.focus()
    p.keyboard.press('ArrowRight')
    assert not choice.is_checked()
    p.keyboard.press('ArrowLeft')
    assert choice.is_checked()
    assert p.evaluate("JSON.parse(localStorage.getItem('flutter.ginata_appearance'))")==theme
    assert choice.evaluate("e=>e.offsetHeight>=44 && e.offsetWidth>=44")
   if p.locator('.menu-toggle').is_visible():
    p.locator('.menu-toggle').click()
    assert p.locator('#site-nav').is_visible()
    p.keyboard.press('Escape')
    assert p.locator('.menu-toggle').get_attribute('aria-expanded')=='false'
    p.locator('.menu-toggle').click()
    p.locator('#site-nav a').last.focus()
    assert p.locator('#site-nav').is_visible()
    p.keyboard.press('Tab')
    assert not p.locator('#site-nav').is_visible()
    assert p.locator('.menu-toggle').get_attribute('aria-expanded')=='false'
  for page in ['download','privacy','account-deletion']:
   p.goto((root/(page+'.html')).as_uri())
   issues.update(p.evaluate(contrast))
  assert not issues, (theme,issues)
  print(theme,'passed',flush=True)
 assert not errors, errors
 p.goto((root/'index.html').as_uri())
 p.evaluate("""window.dispatchEvent(new StorageEvent('storage',{
   key:'flutter.ginata_appearance',newValue:JSON.stringify('lagoon')}))""")
 assert p.get_by_role('radio',name='Lagoon House').is_checked()
 assert p.locator('html').get_attribute('data-appearance')=='lagoon'
 b.close()
