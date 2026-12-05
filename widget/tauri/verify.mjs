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
  const page = await browser.newPage({viewport:{width:480,height:660},reducedMotion:'reduce'});
  const faults = [];
  page.on('pageerror',err=>faults.push(err.message));
  page.on('requestfailed',req=>faults.push(req.url()+' '+req.failure()?.errorText));
  await page.goto(target);
  const control = page.getByRole('button',{name:'Style', exact:true});
  await control.press('Enter');
  const dialog = page.getByRole('dialog',{name:'Choose a style'});
  await dialog.waitFor();
  await dialog.screenshot({path:output+'/Style gallery.png'});
  await dialog.getByRole('button',{name:/^Cyberpunk/}).hover();
  assert.equal(await page.locator('#style-name').textContent(),'Cyberpunk');
  await page.keyboard.press('Escape');
  assert.equal(await dialog.isVisible(),false);
  assert.equal(await page.locator('#style-name').textContent(),'Modern');
  assert.equal(await control.evaluate(e=>document.activeElement===e),true);

  for (const style of styles) {
    await control.click();
    await dialog.getByRole('button',{name:new RegExp('^'+style+'(?: On)?$')}).click();
    assert.equal(await page.locator('.provider').count(),4);
    assert.equal(await page.locator('.quota').count(),11);
    assert.equal(await page.getByText(/^Peak \d/).count(),0);
    await page.waitForFunction(()=>document.activeElement?.id==='styles',null,{timeout:1000});
    const result = await page.evaluate(()=>{
      const body = document.querySelector('#note');
      const box = body.getBoundingClientRect();
      const last = document.querySelector('footer').getBoundingClientRect();
      const text = [...document.querySelectorAll('h1,h2,.quota-name,.reset,.usage strong')];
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
      return {fit:box.right<=innerWidth && last.bottom<=innerHeight+1,clipped,min};
    });
    assert.ok(result.fit && !result.clipped && result.min>=4.5, style+' '+JSON.stringify(result));
    await page.locator('#note').screenshot({path:output+'/'+style+'.png'});
  }
  await page.setViewportSize({width:375,height:530});
  assert.equal(await page.evaluate(()=>document.documentElement.scrollWidth>innerWidth),false);
  assert.ok(await page.locator('#note footer').evaluate(e=>e.getBoundingClientRect().bottom<=innerHeight));
  await page.locator('#note').screenshot({path:output+'/Narrow.png'});
  await page.setViewportSize({width:375,height:480});
  await control.press('Enter');
  assert.ok(await dialog.evaluate(e=>e.scrollHeight<=e.clientHeight+1));
  assert.equal(await dialog.getByRole('button').count(),styles.length+1);
  await page.keyboard.press('Escape');
  await page.getByRole('button',{name:'Refresh usage'}).click();
  assert.match(await page.getByRole('status').textContent(),/Last checked/);
  assert.deepEqual(faults,[]);
  await page.addInitScript(() => { window.open = url => { window.openedSignIn = url; return null; }; });
  await page.setViewportSize({width:480,height:660});
  await page.goto(new URL('?fixture=auth',target).href);
  const signIn = page.getByRole('button',{name:'Sign in to Claude',exact:true});
  assert.match(await signIn.textContent(),/Sign in again/);
  await signIn.press('Enter');
  assert.equal(await page.evaluate(()=>window.openedSignIn),'https://code.claude.com/docs/en/authentication#log-in-to-claude-code');
  await control.click();
  await dialog.getByRole('button',{name:'Neon Noir',exact:true}).click();
  await page.locator('#note').screenshot({path:output+'/Claude sign-in.png'});

  const codexDetails = page.getByRole('button',{name:'Codex / ChatGPT subscription details'});
  await codexDetails.press('Enter');
  const details = page.getByRole('dialog',{name:'Codex / ChatGPT'});
  assert.equal(await details.getByText('76% remaining',{exact:true}).count(),1);
  assert.equal(await details.getByText('Resets Wed 2 Dec, 04:16',{exact:true}).count(),2);
  await details.screenshot({path:output+'/Subscription details.png'});
  await page.keyboard.press('Escape');
  assert.equal(await details.isVisible(),false);
  await page.waitForFunction(()=>document.activeElement?.getAttribute('aria-label')==='Codex / ChatGPT subscription details');

  await page.setViewportSize({width:480,height:1000});
  await page.goto(new URL('?fixture=catalog',target).href);
  const loadedLogos = async () => {
    const logos = page.locator('.provider img');
    assert.equal(await logos.count(),15);
    await page.waitForFunction(()=>[...document.querySelectorAll('.provider img')].every(img=>img.complete && img.naturalWidth>0));
    return logos.evaluateAll(images=>images.map(img=>img.currentSrc));
  };
  const darkLogos = await loadedLogos();
  await control.click();
  await dialog.getByRole('button',{name:'Paper',exact:true}).click();
  const lightLogos = await loadedLogos();
  assert.notEqual(darkLogos[0],lightLogos[0]);
  assert.notEqual(darkLogos[3],lightLogos[3]);
  assert.notEqual(darkLogos[6],lightLogos[6]);
  await page.locator('#note').screenshot({path:output+'/Light provider catalog.png'});
  assert.deepEqual(Object.values(catalog).sort(),Object.keys(signIns).sort());
  for (const [name,id] of Object.entries(catalog)) {
    await page.getByRole('button',{name:name+' subscription details',exact:true}).click();
    const subscription = page.getByRole('dialog',{name,exact:true});
    await subscription.getByRole('button',{name:'Sign in to '+name,exact:true}).press('Enter');
    assert.equal(await page.evaluate(()=>window.openedSignIn),signIns[id].url);
    await page.keyboard.press('Escape');
    if (!['codex','claude','agy','copilot'].includes(id)) {
      await page.getByRole('button',{name:'Sign in to '+name,exact:true}).click();
      assert.equal(await page.evaluate(()=>window.openedSignIn),signIns[id].url);
    }
  }
  await page.setViewportSize({width:640,height:674});
  await page.goto(new URL('?view=styles&style=Paper',target).href);
  const chooser = page.locator('#styles-window');
  assert.equal(await chooser.getByRole('button',{pressed:true}).getAttribute('aria-label'),'Paper');
  assert.equal(await chooser.locator('.theme-choice').count(),17);
  assert.ok(await chooser.locator('#choices').evaluate(e=>e.scrollHeight<=e.clientHeight+1 && parseFloat(getComputedStyle(e).rowGap)>=10));
  await chooser.screenshot({path:output+'/Styles Paper.png'});
  await page.goto(new URL('?view=styles&style=Neon+Noir',target).href);
  await chooser.screenshot({path:output+'/Styles Neon Noir.png'});
  assert.deepEqual(faults,[]);
  console.log('Seventeen themes passed contrast and widget fit checks. Live preview, Escape revert, focus, narrow layout and refresh passed.');
  console.log('Details and sign-in passed for all 15 providers. Light and dark logos and standalone Style chooser rendered.');
} finally { await browser.close(); }
