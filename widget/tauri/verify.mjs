import assert from 'node:assert/strict';
import { mkdir } from 'node:fs/promises';
import { chromium } from 'playwright-core';
import catalog from '../providers.json' with {type:'json'};
import signIns from '../provider-sign-in.json' with {type:'json'};

const target = process.argv[2] ?? 'http://127.0.0.1:4217/';
const output = process.argv[3] ?? '../../.orchestra/tauri-previews';
const edge = process.env.PROGRAMFILES_X86 || process.env['ProgramFiles(x86)'] || 'C:/Program Files (x86)';
const styles = ['Modern','Neon Noir','Brick','Cartoon','Terminal','Paper','High Contrast','Starship','Old Age','Aurora','Cyberpunk','Liquid Glass','Holographic','Black & Gold','Minimal','Futuristic HUD','Windows'];
const browser = await chromium.launch({executablePath:edge+'/Microsoft/Edge/Application/msedge.exe',headless:true});
await mkdir(output,{recursive:true});
try {
  const page = await browser.newPage({viewport:{width:440,height:660},reducedMotion:'reduce',colorScheme:'dark'});
  const faults = [];
  page.on('pageerror',err=>faults.push(err.message));
  page.on('requestfailed',req=>faults.push(req.url()+' '+req.failure()?.errorText));
  await page.goto(target);
  const control = page.getByRole('button',{name:'Style', exact:true});
  const hero = page.locator('#tightest');
  const countdown = /^(?:\d+m|\d+h \d+m|\d+d \d+h|due)$/;
  const backgrounds = () => page.evaluate(()=>
    [document.documentElement,document.body].map(node=>getComputedStyle(node).backgroundColor));
  const transparent = 'rgba(0, 0, 0, 0)';
  assert.deepEqual(await backgrounds(),[transparent,transparent]);
  assert.equal(await page.locator('#note').evaluate(e=>e.getBoundingClientRect().width),440);
  assert.equal(await page.locator('.masthead').evaluate(e=>e.getBoundingClientRect().height),44);
  assert.equal(await page.locator('.masthead .tools button svg').count(),6);
  assert.equal(await control.getAttribute('title'),'Style');
  assert.equal(await hero.getByRole('heading').textContent(),'Tightest limit');
  assert.equal(await hero.locator('.hero-title').textContent(),'Antigravity · Gemini / weekly');
  assert.match(await hero.locator('.hero-ring').textContent(),/^70%/);
  assert.match(await hero.locator('.hero-summary').textContent(),/^70% used · resets in \d+d \d+h, [A-Z][a-z]{2} \d{2}:\d{2}$/);
  // Every row sits the same way, with or without a day caption: same height, bar level with its name.
  const rows = await page.locator('.quota').evaluateAll(nodes=>nodes.map(row=>{
    const middle = node=>{ const box = node.getBoundingClientRect(); return box.top+box.height/2; };
    return {height:row.getBoundingClientRect().height,off:middle(row.querySelector('.meter'))-middle(row.querySelector('.quota-name'))};
  }));
  assert.equal(new Set(rows.map(row=>row.height)).size,1,JSON.stringify(rows));
  assert.ok(rows.every(row=>Math.abs(row.off)<=1),JSON.stringify(rows));
  // An early projection is worded as a maybe, with an icon, on the row it belongs to.
  assert.equal(await page.locator('.run-out').count(),1);
  assert.match(await page.locator('.provider[data-provider="Codex / ChatGPT"] .run-out.early').textContent(),/^May run out about [A-Za-z]{3} \d{2}:\d{2} · early estimate$/);
  assert.equal(await page.locator('.run-out svg').count(),1);
  assert.equal(await page.locator('#guide').isVisible(),false);
  const antigravity = page.locator('.provider[data-provider="Antigravity"]');
  assert.equal(await antigravity.locator('.quota-divider').count(),1);
  assert.equal(await antigravity.getByText('not started',{exact:true}).getAttribute('title'),'Reset time unavailable');
  const copilot = page.locator('.provider[data-provider="GitHub Copilot"]');
  assert.match(await copilot.locator('.shared-reset').textContent(),/^monthly · \d+d$/);
  assert.match(await copilot.locator('.shared-reset').getAttribute('title'),/^Resets /);
  assert.deepEqual(await copilot.locator('.reset').allTextContents(),['','','']);
  const codex = page.locator('.provider[data-provider="Codex / ChatGPT"]');
  const codexResets = await codex.locator('.reset').evaluateAll(nodes=>nodes.map(node=>node.title));
  assert.ok(codexResets.every(reset=>reset.startsWith('Resets ')));
  assert.ok((await codex.locator('.reset').allTextContents()).every(reset=>countdown.test(reset)));
  assert.match(await page.locator('#status').textContent(),/^Updated just now$/);
  assert.equal(await page.locator('#note footer').getByText('Refreshes every 5 min').count(),1);

  await control.press('Enter');
  const dialog = page.getByRole('dialog',{name:'Choose a style'});
  await dialog.waitFor();
  assert.equal(await dialog.evaluate(e=>getComputedStyle(e,'::backdrop').backgroundColor),transparent);
  assert.equal(await dialog.getByText('Hover to preview on the widget. Click to apply.').count(),1);
  assert.equal(await dialog.getByRole('button',{pressed:true,name:'Modern'}).locator('.theme-check').isVisible(),true);
  await dialog.screenshot({path:output+'/Style gallery.png'});
  await dialog.getByRole('button',{name:/^Cyberpunk/}).hover();
  assert.equal(await page.locator('#style-name').textContent(),'Cyberpunk');
  await page.keyboard.press('Escape');
  await dialog.waitFor({state:'hidden'});
  await page.waitForFunction(()=>document.querySelector('#style-name')?.textContent==='Modern' &&
    document.activeElement?.id==='styles');
  assert.equal(await page.locator('#style-name').textContent(),'Modern');
  assert.equal(await control.evaluate(e=>document.activeElement===e),true);

  const checkFit = async style => {
    const result = await page.evaluate(()=>{
      const body = document.querySelector('#note');
      const box = body.getBoundingClientRect();
      const last = document.querySelector('footer').getBoundingClientRect();
      const text = [...document.querySelectorAll('#note h1,#note h2,.quota-name,.reset,.usage strong,.hero-title,.provider-name,.run-out,#guide p,#guide button')];
      const clipped = text.some(e=>e.scrollWidth>e.clientWidth+1);
      const root = getComputedStyle(document.documentElement);
      const css = key=>root.getPropertyValue('--'+key).trim().slice(1);
      const luminance = hex => [0,2,4].map(i=>parseInt(hex.slice(i,i+2),16)/255)
        .map(n=>n<=.04045?n/12.92:((n+.055)/1.055)**2.4)
        .reduce((a,b,i)=>a+b*[.2126,.7152,.0722][i],0);
      const ratio = (a,b) => (Math.max(luminance(a),luminance(b))+.05)/(Math.min(luminance(a),luminance(b))+.05);
      const providerTones=[...document.querySelectorAll('.provider')].map(e=>getComputedStyle(e).getPropertyValue('--provider').trim().slice(1));
      const min=Math.min(...['ink','muted','warn'].map(key=>ratio(css(key),css('card'))),...providerTones.map(tone=>ratio(tone,css('card'))),
        ...['header-ink','header-muted','accent'].map(key=>ratio(css(key),css('surface'))));
      const list = document.querySelector('#providers');
      return {fit:box.width===440 && box.right<=innerWidth && last.bottom<=innerHeight+1 &&
        list.scrollHeight<=list.clientHeight+1,clipped,min};
    });
    assert.ok(result.fit && !result.clipped && result.min>=4.5, style+' '+JSON.stringify(result));
  };
  for (const style of styles) {
    await control.click();
    await dialog.getByRole('button',{name:style,exact:true}).click();
    assert.equal(await page.locator('.provider').count(),4);
    assert.equal(await page.locator('.quota').count(),11);
    assert.equal(await page.locator('#style-name').textContent(),style);
    await page.waitForFunction(()=>document.activeElement?.id==='styles',null,{timeout:1000});
    await checkFit(style);
    await page.locator('#note').screenshot({path:output+'/'+style+'.png'});
  }
  await page.emulateMedia({colorScheme:'light'});
  await page.locator('html[data-light=true]').waitFor({state:'attached'});
  await checkFit('Windows light');
  assert.deepEqual(await backgrounds(),[transparent,transparent]);
  await page.setViewportSize({width:375,height:530});
  assert.equal(await page.evaluate(()=>document.documentElement.scrollWidth>innerWidth),false);
  assert.ok(await page.locator('#note footer').evaluate(e=>e.getBoundingClientRect().bottom<=innerHeight));
  assert.ok(await page.locator('#providers').evaluate(e=>e.scrollWidth<=e.clientWidth));
  await page.locator('#note').screenshot({path:output+'/Narrow.png'});
  await page.setViewportSize({width:375,height:480});
  await control.press('Enter');
  assert.ok(await dialog.evaluate(e=>e.scrollHeight<=e.clientHeight+1));
  assert.ok(await dialog.locator('#choices').evaluate(e=>getComputedStyle(e).gridTemplateColumns.split(' ').length===4));
  assert.equal(await dialog.getByRole('button').count(),styles.length+1);
  await page.keyboard.press('Escape');
  await page.getByRole('button',{name:'Refresh usage'}).click();
  assert.match(await page.getByRole('status').textContent(),/Last checked/);
  assert.deepEqual(faults,[]);
  await page.addInitScript(() => { window.open = url => { window.openedSignIn = url; return null; }; });
  await page.setViewportSize({width:440,height:660});
  await page.goto(new URL('?fixture=auth',target).href);
  const signIn = page.getByRole('button',{name:'Sign in to Claude',exact:true});
  assert.equal(await page.locator('.provider[data-provider="Claude"]').getByText('Out of date').count(),1);
  assert.match(await page.locator('.provider[data-provider="Claude"] .quota.warn strong').textContent(),/^92%/);
  assert.equal(await hero.locator('.hero-title').textContent(),'Antigravity · Gemini / weekly');
  assert.match(await signIn.textContent(),/Sign in again/);
  await signIn.press('Enter');
  assert.equal(await page.evaluate(()=>window.openedSignIn),'https://code.claude.com/docs/en/authentication#log-in-to-claude-code');
  await control.click();
  await dialog.getByRole('button',{name:'Neon Noir',exact:true}).click();
  await page.locator('#note').screenshot({path:output+'/Claude sign-in.png'});

  const codexDetails = page.getByRole('button',{name:'Codex / ChatGPT subscription details'});
  await codexDetails.press('Enter');
  const details = page.getByRole('dialog',{name:'Codex / ChatGPT subscription details',exact:true});
  assert.equal(await details.getByText('100% remaining',{exact:true}).count(),1);
  assert.equal(await details.getByText('87% remaining',{exact:true}).count(),1);
  assert.equal(await details.getByText('Plus plan',{exact:true}).count(),1);
  assert.match(await details.locator('#details-meta').textContent(),/Checked \d{2}:\d{2} \((?:3|4) min ago\)/);
  assert.equal(await details.getByText(/^Should last until the reset · under pace \(0x\)$/).count(),1);
  assert.equal(await details.getByText(/^May run out about [A-Za-z]{3} \d{2}:\d{2}, 1h 28m before reset · early estimate$/).count(),1);
  // "day 1 of 7" already gives the length.
  assert.equal(await details.getByText('Window length 7 days',{exact:true}).count(),0);
  assert.equal(await details.locator('.elapsed-marker:not([hidden])').count(),1);
  // The incident first, then the limits, then the quiet facts.
  const top = selector=>details.locator(selector).first().evaluate(e=>e.getBoundingClientRect().top);
  assert.ok(await top('.details-health.incident') < await top('.details-quota'));
  assert.ok(await top('.details-quota') < await top('#details-meta'));
  assert.equal(await details.getByText(/Tightest limit|Soonest reset|Usage is current/).count(),0);
  assert.deepEqual(await details.locator('.details-reset').allTextContents(),
    await codex.locator('.reset').evaluateAll(nodes=>nodes.map(node=>node.title)));
  assert.equal(await details.getByText(/^Now: day \d of 7 · /).count(),1);
  assert.match(await codex.locator('.day-label').textContent(),/^Now: day \d of 7$/);
  await details.screenshot({path:output+'/Subscription details.png'});
  await page.setViewportSize({width:440,height:400});
  assert.ok(await details.evaluate(e=>e.clientHeight+2===innerHeight));
  assert.ok(await details.locator('#details-scroll').evaluate(e=>e.scrollHeight>e.clientHeight));
  const tabStrip = details.getByRole('tablist');
  await tabStrip.getByRole('tab',{name:'Months'}).waitFor();
  assert.deepEqual(await tabStrip.getByRole('tab').allTextContents(),['Quota','Overview','Models','Daily','Hours','Projects','Activity','Months']);
  const tab = name=>tabStrip.getByRole('tab',{name});
  const oneRow = async ()=>new Set(await tabStrip.getByRole('tab').evaluateAll(nodes=>nodes.map(node=>node.offsetTop))).size;
  const tabsFit = ()=>tabStrip.getByRole('tab').evaluateAll(nodes=>nodes.every(node=>
    node.scrollWidth<=node.clientWidth+1 && node.getBoundingClientRect().right<=innerWidth));
  assert.equal(await oneRow(),1);
  assert.ok(await tabsFit());
  await tab('Quota').focus();
  for (const [key,name] of [['ArrowRight','Overview'],['End','Months'],['ArrowRight','Quota'],['ArrowLeft','Months'],['Home','Quota']]) {
    await page.keyboard.press(key);
    assert.equal(await tab(name).getAttribute('aria-selected'),'true',key);
    assert.equal(await tab(name).evaluate(e=>document.activeElement===e && e.tabIndex===0),true,key);
    const panel = page.locator('#'+await tab(name).getAttribute('aria-controls'));
    assert.equal(await panel.getAttribute('role'),'tabpanel');
    assert.equal(await panel.getAttribute('aria-labelledby'),await tab(name).getAttribute('id'));
    assert.equal(await panel.isVisible(),true,key);
  }
  assert.equal(await tabStrip.locator('[tabindex="0"]').count(),1);
  await page.setViewportSize({width:375,height:480});
  assert.equal(await oneRow(),2);
  assert.ok(await tabsFit());
  await page.setViewportSize({width:440,height:400});
  await tab('Overview').click();
  assert.equal((await details.locator('#details-tokens').innerText()).split('$12.50').length-1,1);
  assert.equal((await details.locator('#details-tokens').innerText()).split('6.9m tokens').length-1,1);
  for (const [tab,text] of [['Overview','Cost per message'],['Models','preview-model'],['Daily',/Wed,? 2 Dec/],['Hours','14:00'],['Projects','preview-project'],['Activity','Longest stretch'],['Months','December 2026']]) {
    await tabStrip.getByRole('tab',{name:tab}).click();
    assert.equal(await details.locator('#token-view').getByText(text).count(),1,tab);
    assert.equal(await details.locator('#details-quota-panel').isVisible(),false,tab);
    await details.screenshot({path:output+'/Tab '+tab+'.png'});
  }
  await tabStrip.getByRole('tab',{name:'Quota'}).click();
  assert.equal(await details.locator('#details-tokens').isVisible(),false);
  await details.getByRole('button',{name:'Refresh usage',exact:true}).click();
  assert.equal(await details.getByText('Usage refreshed.',{exact:true}).count(),1);
  await page.keyboard.press('Escape');
  assert.equal(await details.isVisible(),false);
  await page.waitForFunction(()=>document.activeElement?.getAttribute('aria-label')==='Codex / ChatGPT subscription details');
  await antigravity.getByRole('button',{name:'Antigravity subscription details'}).press('Enter');
  const agyDetails = page.getByRole('dialog',{name:'Antigravity subscription details',exact:true});
  assert.deepEqual(await agyDetails.locator('.details-group > h3').allTextContents(),['Gemini','Claude+GPT']);
  await page.keyboard.press('Escape');
  await agyDetails.waitFor({state:'hidden'});
  await copilot.getByRole('button',{name:'GitHub Copilot subscription details'}).press('Enter');
  const copilotDetails = page.getByRole('dialog',{name:'GitHub Copilot subscription details',exact:true});
  assert.equal(await copilotDetails.locator('.elapsed-marker:not([hidden])').count(),1);
  assert.equal(await copilotDetails.getByText(/^Should last until the reset/).count(),0);
  await page.keyboard.press('Escape');
  await page.setViewportSize({width:440,height:660});

  await page.goto(new URL('?fixture=stale',target).href);
  assert.equal(await hero.getByRole('heading').textContent(),'Tightest limit · last known');
  assert.equal(await hero.locator('.hero-title').textContent(),'Claude · Weekly');
  assert.equal(await hero.locator('.hero-summary').textContent(),'92% used');
  assert.equal(await page.locator('.provider[data-provider="Claude"] .quota.warn .reset').textContent(),'-');
  await page.goto(new URL('?fixture=empty',target).href);
  assert.equal(await hero.isVisible(),false);
  await page.goto(new URL('?fixture=unavailable',target).href);
  const codexCard = page.locator('.provider[data-provider="Codex / ChatGPT"]');
  assert.equal(await codexCard.getByText('Usage unavailable',{exact:true}).count(),1);
  assert.equal(await codexCard.locator('.sign-in').count(),0);
  const guide = page.locator('#guide');
  assert.equal(await guide.locator('p').textContent(),'No usage could be read: check your connection, then refresh.');
  await guide.getByRole('button',{name:'Refresh now'}).press('Enter');
  assert.match(await page.locator('#status').textContent(),/Last checked/);
  assert.equal(await guide.getByRole('button',{name:'Refresh now'}).evaluate(e=>document.activeElement===e),true);
  // Guide states
  const visit = name=>page.goto(new URL('?fixture='+name,target).href);
  const guideText = ()=>guide.locator('p').textContent();
  const retry = 'No usage could be read: check your connection, then refresh.';
  const focusOn = selector=>page.evaluate(s=>document.activeElement===document.querySelector(s),selector);
  // Shown at both widths, whole and inside the window.
  const readable = async selector=>{
    for (const width of [440,375]) {
      await page.setViewportSize({width,height:660});
      const nodes = page.locator(selector);
      assert.ok(await nodes.count(),selector);
      assert.ok(await nodes.evaluateAll(all=>all.every(e=>{
        const box = e.getBoundingClientRect();
        return box.height>0 && box.left>=0 && box.right<=innerWidth && e.scrollWidth<=e.clientWidth+1 && e.scrollHeight<=e.clientHeight+1;
      })),selector+' at '+width);
    }
    await page.setViewportSize({width:440,height:660});
  };
  await visit('noncore');
  assert.equal(await guide.isVisible(),false);
  await page.getByRole('button',{name:'Refresh usage'}).click();
  assert.equal(await guideText(),retry);
  await visit('waiting');
  assert.equal(await guide.isVisible(),false);
  await visit('none');
  assert.equal(await guideText(),'No subscription is shown: choose which ones to follow in Settings.');
  await readable('#guide p, #guide button');
  await visit('mixed');
  assert.equal(await guideText(),retry);
  assert.deepEqual(await guide.getByRole('button').allTextContents(),['Refresh now']);
  await readable('#guide p, #guide button');
  await page.locator('#note').screenshot({path:output+'/Guide mixed.png'});
  await visit('several');
  assert.equal(await guideText(),'No usage to show yet: use the buttons on the cards below to sign in or set up.');
  assert.equal(await guide.getByRole('button').count(),0);
  assert.equal(await page.locator('.provider .sign-in').count(),4);
  await readable('#guide p');
  await page.locator('#note').screenshot({path:output+'/Guide several.png'});
  await visit('signin');
  assert.equal(await guide.getByRole('button').count(),0);
  await visit('node');
  assert.equal(await guideText(),'No usage could be read: Quota Desk needs Node.js, so install it, then refresh.');
  await readable('#guide p, #guide button');
  await visit('recover');
  await guide.getByRole('button',{name:'Refresh now'}).press('Enter');
  await guide.waitFor({state:'hidden'});
  assert.equal(await focusOn('.provider-trigger'),true);
  // No projection on a used-up limit or a stale reading.
  await visit('spent');
  assert.equal(await page.locator('.run-out').count(),0);
  await page.getByRole('button',{name:'Codex / ChatGPT subscription details'}).click();
  const open = page.locator('#details');
  assert.equal(await open.getByText('Used up until the reset',{exact:true}).count(),1);
  assert.equal(await open.getByText('Window length 5 hours',{exact:true}).isVisible(),true);
  await page.keyboard.press('Escape');
  // A failed refresh ends every projection.
  await visit('failing');
  assert.equal(await page.locator('.run-out').count(),3);
  await readable('.run-out, .run-out span');
  await page.getByRole('button',{name:'Codex / ChatGPT subscription details'}).click();
  assert.equal(await open.getByText(/^Runs out about [A-Za-z]{3} \d{2}:\d{2}, 1h 28m before reset · 1[.,]4x pace$/).count(),1);
  await page.keyboard.press('Escape');
  await page.getByRole('button',{name:'Refresh usage'}).click();
  assert.match(await page.locator('#status').textContent(),/^Refresh failed/);
  assert.equal(await page.locator('.run-out').count(),0);
  await page.getByRole('button',{name:'Codex / ChatGPT subscription details'}).click();
  assert.equal(await open.getByText(/Runs out|May run out|Should last/).count(),0);
  await page.keyboard.press('Escape');
  await visit('long');
  const long = page.locator('.quota-name[title="GPT-5.3-Codex-Spark / 5-hour"]');
  assert.equal(await long.textContent(),'GPT-5.3-Codex-Spark / 5-hour');
  assert.ok(await long.evaluate(e=>e.scrollWidth>e.clientWidth && getComputedStyle(e).textOverflow==='ellipsis'));
  assert.equal(new Set(await page.locator('.quota').evaluateAll(rows=>rows.map(row=>row.getBoundingClientRect().height))).size,1);
  await visit('one');
  assert.equal(await guideText(),'No usage to show yet: sign in to Codex / ChatGPT to see your limits.');
  await readable('#guide p, #guide button');
  await page.evaluate(()=>{ window.openedSignIn = undefined; });
  await guide.getByRole('button',{name:'Sign in to Codex / ChatGPT'}).press('Enter');
  assert.equal(await page.evaluate(()=>window.openedSignIn),signIns.codex.url);
  // End guide states
  // Both kinds of warning, in every theme.
  await page.goto(new URL('?fixture=runout',target).href);
  assert.equal(await page.locator('.provider .run-out:not(.early)').count(),1);
  assert.match(await page.locator('.provider .run-out:not(.early)').textContent(),/^Runs out about [A-Za-z]{3} \d{2}:\d{2}, before reset$/);
  assert.equal(await page.locator('.provider .run-out.early').count(),1);
  assert.equal(await hero.locator('.run-out.early').count(),1);
  for (const style of styles) {
    await control.click();
    await dialog.getByRole('button',{name:style,exact:true}).click();
    await page.waitForFunction(()=>document.activeElement?.id==='styles',null,{timeout:1000});
    await checkFit(style+' run-out');
  }
  await control.click();
  await dialog.getByRole('button',{name:'Modern',exact:true}).click();
  await page.goto(new URL('?fixture=missing',target).href);
  assert.equal(await page.locator('.provider[data-provider="Claude"]').getByText('8.03 USD left',{exact:true}).count(),1);
  assert.equal(await codexCard.getByText('Provider app not found',{exact:true}).count(),1);
  await page.locator('#note').screenshot({path:output+'/Provider app not found.png'});
  await page.evaluate(()=>{ window.openedSignIn = undefined; });
  await codexCard.getByRole('button',{name:'Set up Codex / ChatGPT',exact:true}).click();
  assert.equal(await page.evaluate(()=>window.openedSignIn),signIns.codex.url);

  await page.setViewportSize({width:440,height:1000});
  await page.goto(new URL('?fixture=catalog',target).href);
  const loadedLogos = async () => {
    const logos = page.locator('.provider img');
    assert.equal(await logos.count(),10);
    await page.waitForFunction(()=>[...document.querySelectorAll('.provider img')].every(img=>img.complete && img.naturalWidth>0));
    return logos.evaluateAll(images=>images.map(img=>img.currentSrc));
  };
  const darkLogos = await loadedLogos();
  await control.click();
  await dialog.getByRole('button',{name:'Paper',exact:true}).click();
  const lightLogos = await loadedLogos();
  assert.notEqual(darkLogos[0],lightLogos[0]);
  assert.notEqual(darkLogos[3],lightLogos[3]);
  assert.notEqual(darkLogos[4],lightLogos[4]);
  await page.locator('#note').screenshot({path:output+'/Light provider catalog.png'});
  assert.deepEqual(Object.values(catalog).sort(),Object.keys(signIns).sort());
  for (const [name,id] of Object.entries(catalog)) {
    await page.getByRole('button',{name:name+' subscription details',exact:true}).click();
    const subscription = page.getByRole('dialog',{name:name+' subscription details',exact:true});
    assert.equal(await subscription.getByRole('button',{name:/^Sign in/}).count(),0,name);
    await page.keyboard.press('Escape');
    if (!['codex','claude','agy','copilot'].includes(id)) {
      await page.getByRole('button',{name:'Sign in to '+name,exact:true}).click();
      assert.equal(await page.evaluate(()=>window.openedSignIn),signIns[id].url);
    }
  }
  await page.setViewportSize({width:640,height:674});
  await page.goto(new URL('?view=styles&style=Paper',target).href);
  const chooser = page.locator('#styles-window');
  assert.deepEqual(await backgrounds(),[transparent,transparent]);
  assert.equal(await chooser.getByRole('heading',{name:'Styles',exact:true}).count(),1);
  assert.equal(await chooser.getByRole('button',{pressed:true}).getAttribute('aria-label'),'Paper');
  assert.equal(await chooser.locator('.theme-choice').count(),17);
  assert.ok(await chooser.locator('#choices').evaluate(e=> {
    const style = getComputedStyle(e);
    return e.scrollHeight<=e.clientHeight+1 && parseFloat(style.rowGap)>=10 && style.gridTemplateColumns.split(' ').length===4;
  }));
  assert.equal(await chooser.locator('.mini-ring').count(),17);
  assert.equal(await chooser.locator('.mini-bar').count(),34);
  await chooser.screenshot({path:output+'/Styles Paper.png'});
  await page.goto(new URL('?view=styles&style=Neon+Noir',target).href);
  await chooser.screenshot({path:output+'/Styles Neon Noir.png'});
  assert.deepEqual(faults,[]);

  const live = await browser.newPage({viewport:{width:440,height:660}});
  await live.clock.install({time:new Date('2026-12-05T12:00:30Z')});
  await live.clock.pauseAt(new Date('2026-12-05T12:00:32Z'));
  await live.goto(target);
  const firstReset = live.locator('.provider').first().locator('.reset').first();
  const trigger = live.getByRole('button',{name:'Codex / ChatGPT subscription details',exact:true});
  await trigger.focus();
  assert.equal(await firstReset.textContent(),'4h 59m');
  await live.clock.runFor(30_000);
  assert.equal(await firstReset.textContent(),'4h 58m');
  assert.equal(await trigger.evaluate(e=>document.activeElement===e),true);
  await live.clock.runFor(60_000);
  assert.equal(await live.locator('#status').textContent(),'Updated 1 min ago');
  await live.close();
  console.log('Seventeen themes passed contrast and widget fit checks. Gallery preview, Escape, focus, narrow layout and refresh passed.');
  console.log('Tightest limit, reset countdowns, details and sign-in passed. The standalone Styles gallery fits all 17 themes.');
} finally { await browser.close(); }
