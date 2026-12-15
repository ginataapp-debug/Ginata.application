"""Run with python test_admin.py and Playwright Chromium installed."""
import json
from pathlib import Path
from tempfile import TemporaryDirectory
from playwright.sync_api import sync_playwright
from build import build

SECTIONS = ['Overview','Hosts','Users','Properties','Subscriptions','Payments','Plans','Reports','Settings','Audit']
WIDTHS = [320, 360, 390, 412, 600, 700, 701, 820, 960, 1080, 1081, 1280, 1440]

def run(browser, file):
    page = browser.new_page(reduced_motion="reduce")
    page.set_default_timeout(4000)
    errors, requests = [], []
    page.on("pageerror", lambda e: errors.append(str(e)))
    page.on('console', lambda e: errors.append(e.text) if e.type == 'error' else None)
    page.on("request", lambda r: requests.append(r.url) if r.url.startswith('http') else None)
    page.goto(file.as_uri())
    page.evaluate('document.fonts.ready')
    loc = page.locator
    def click(cmd, parent='body'):
        loc(parent+' [data-cmd="'+cmd+'"]').first.click()
    def open_page(name):
        small = loc('.hamburger').is_visible()
        if small:
            click('nav')
        loc(('dialog nav' if small else 'aside')+' [data-id="'+name+'"]').click()
        assert loc('h1').inner_text().startswith(name)
    def apply(reason='Sample approval'):
        loc('textarea').fill(reason)
        loc('[type=checkbox]').last.check()
        loc('form button.primary').click()
        assert not loc('dialog').is_visible()
        assert 'Demo only' in loc('#notice [role=status]').inner_text()
        loc('#notice button').click()
        assert loc('#notice').is_hidden()
    def fits():
        return page.evaluate('document.documentElement.scrollWidth<=innerWidth && [...document.querySelectorAll("dialog[open]")].every(e=>e.scrollWidth<=e.clientWidth)')
    for width in WIDTHS:
        page.set_viewport_size(dict(width=width,height=800))
        for name in SECTIONS:
            page.evaluate('s=>gotoPage(s)',name)
            assert fits(),(name,width)
        page.evaluate('gotoPage("Hosts")')
        click('host','main')
        assert fits(),('host drawer',width)
        page.keyboard.press('Escape')
        page.evaluate("notify('Check the new workspace notification ' + 'X'.repeat(70))")
        box = loc('#notice').bounding_box()
        assert fits() and box and 0 <= box['x'] <= width - box['width']
        assert loc('#notice').evaluate('e=>getComputedStyle(e).animationName') == 'none'
        page.keyboard.press('Escape')
        assert loc('#notice').is_hidden()
    print('All ten sections and the host drawer fit',len(WIDTHS),'widths',flush=True)
    for width in (390,1366):
        page.set_viewport_size(dict(width=width,height=844))
        page.reload()
        for name in SECTIONS:
            open_page(name)
        open_page('Overview')
        # The same demo cannot be approved twice, and cannot change inactive or unsupported records.
        assert page.evaluate('''() => {
          const snapshot=JSON.stringify(db);
          for(const [command,id,fields] of [
            ['grant',22,{days:30,plan:'Premium'}],['grant',1,{days:1,plan:'Premium'}],
            ['extend',1,{}],['payment',999,{decision:'Paid'}],['price','Starter',{price:55}],
            ['reactivate',1,{}],['suspend',1,{reason:'    '}]
          ]){
            try{applyChange(command,id,{reason:'Sample',...fields});return false}catch{}
          }
          return snapshot===JSON.stringify(db)
        }''')
        assert loc('.stats button').count()==4
        income = loc('.stat strong').first.inner_text()
        loc('#period').select_option("7")
        assert loc('.stat strong').first.inner_text()!=income
        loc('#chartCursor').focus()
        page.keyboard.press('ArrowLeft')
        assert loc('#tip').is_visible()
        click('queue','main')
        assert loc('#matches').inner_text()=='4 records'
        click('payment','main')
        click('dismiss','dialog')
        assert loc('#matches').inner_text()=='4 records'
        click('payment','main')
        loc('[name=decision]').select_option("Paid")
        loc('form button.primary').click()
        assert loc('dialog').is_visible()
        apply()
        assert loc('#matches').inner_text()=='3 records'
        open_page('Overview')
        loc('#period').select_option("30")
        assert loc('.stat strong').first.inner_text()!=income
        click('inbox','header')
        click('payment','dialog')
        loc('[name=decision]').select_option('Needs info')
        apply()
        click('inbox','header')
        click('payment','dialog')
        loc('[name=decision]').select_option('Rejected')
        apply()
        open_page('Hosts')
        assert loc('tbody tr').count()==12
        click('more','main')
        assert loc('tbody tr').count()==24
        loc('#query').fill('zzzz')
        assert loc('.empty').is_visible()
        click('clear','main')
        loc('#query').fill('Acacia Stays')
        assert loc('tbody tr').count()==1
        click('host','main')
        with page.expect_download() as d:
            click('downloadHost','dialog')
        data=json.loads(d.value.path().read_text())
        assert data['workspace']['id']==1 and all(p['host']==1 for p in data['properties'])
        click('suspend','dialog')
        click('cancelEdit','dialog')
        assert loc('#panelTitle').inner_text()=='Acacia Stays'
        assert loc('dialog [data-cmd=suspend]').count()==1
        click('grant','dialog')
        loc('[name=plan]').select_option('Pro')
        loc('[name=days]').select_option('90')
        apply('Sample <b>reason</b>')
        assert 'Pro' in loc('tbody').inner_text()
        assert '2027' in page.evaluate('expiryLabel(db.hosts[0].end)')
        click('host','main')
        assert '<b>reason</b>' in loc('dialog').inner_text()
        click('suspend','dialog')
        apply()
        assert 'Suspended' in loc('tbody').inner_text()
        click('host','main')
        assert loc('dialog [data-cmd=grant]').count()==0
        click('reactivate','dialog')
        apply()
        click('host','main')
        click('cancel','dialog')
        apply()
        assert 'Starter' in loc('tbody').inner_text()
        open_page('Overview')
        loc('main [data-cmd=queue]').nth(1).click()
        assert loc('#filter').input_value()=='Ending soon'
        assert loc('#matches').inner_text()=='5 records'
        click('host','main')
        click('extend','dialog')
        apply()
        assert loc('#matches').inner_text()=='4 records'
        loc('#filter').select_option('Trial')
        assert loc('#matches').inner_text()=='5 records'
        open_page('Overview')
        assert loc('.queue .item strong').nth(1).inner_text()=='4'
        open_page('Subscriptions')
        loc('#query').fill('Palm Stays')
        click('host','main')
        click('stop','dialog')
        apply()
        assert 'Off' in loc('tbody').inner_text()
        open_page('Plans')
        click('price','main')
        loc('[name=price]').fill('3200')
        apply()
        assert '3,200' in loc('main').inner_text()
        open_page('Reports')
        with page.expect_download() as d:
            click('export','main')
        assert len(d.value.path().read_text().splitlines())==31
        open_page('Audit')
        assert '3,200' in loc('main').inner_text()
        open_page('Settings')
        loc('#density').check()
        assert loc('main.compact').count()==1
        click('find','header')
        loc('#searchall').fill('acacia stays')
        click('host','dialog')
        assert loc('#panelTitle').inner_text()=='Acacia Stays'
        page.keyboard.press('Escape')
        click('reset','main')
        click('confirmReset','dialog')
        assert loc('.stat strong').first.inner_text()==income
        assert loc('.queue .item strong').first.inner_text()=='4'
        print('Interactions passed at',width,flush=True)
    assert not requests,requests
    assert not errors,errors[:3]
    print('No external requests or page errors')
    page.close()

if __name__=='__main__':
    with TemporaryDirectory() as tmp, sync_playwright() as pw:
        path=Path(tmp)/'test.html'
        build(path)
        b=pw.chromium.launch()
        run(b,path)
        b.close()
