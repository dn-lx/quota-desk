import assert from 'node:assert/strict';
import { mkdir } from 'node:fs/promises';
import { chromium } from 'playwright-core';

const target = process.argv[2] ?? 'http://127.0.0.1:4217/';
const output = process.argv[3] ?? '../../.orchestra/tauri-previews';
const edge = process.env.PROGRAMFILES_X86 || process.env['ProgramFiles(x86)'] || 'C:/Program Files (x86)';
const styles = ['Modern','Neon Noir','Brick','Cartoon','Terminal','Paper','High Contrast','Starship','Old Age','Aurora','Cyberpunk','Liquid Glass','Holographic','Black & Gold','Minimal','Futuristic HUD'];
const browser = await chromium.launch({executablePath:edge+'/Microsoft/Edge/Application/msedge.exe',headless:true});
await mkdir(output,{recursive:true});
try {
  const page = await browser.newPage({viewport:{width:430,height:608},reducedMotion:'reduce'});
  const faults = [];
  page.on('pageerror',err=>faults.push(err.message));
  page.on('requestfailed',req=>faults.push(req.url()+' '+req.failure()?.errorText));
  await page.goto(target);
  const control = page.getByRole('button',{name:'Style'});
  await control.press('Enter');
  const dialog = page.getByRole('dialog',{name:'Choose a style'});
  await dialog.waitFor();
  await dialog.screenshot({path:output+'/Style gallery.png'});
  await page.keyboard.press('Escape');
  assert.equal(await dialog.isVisible(),false);
  assert.equal(await control.evaluate(e=>document.activeElement===e),true);

  for (const style of styles) {
    await control.click();
    await dialog.getByRole('button',{name:new RegExp('^'+style+'(?: On)?$')}).click();
    assert.equal(await page.locator('.provider').count(),4);
    assert.equal(await page.locator('.quota').count(),11);
    if (['Neon Noir','Holographic','Futuristic HUD'].includes(style)) {
      assert.equal(await page.locator('.dial').count(),4);
      assert.equal(await page.locator('.dial').first().textContent(),'Peak 37%');
    }
    assert.equal(await control.evaluate(e=>document.activeElement===e),true);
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
  assert.ok(await page.locator('footer').evaluate(e=>e.getBoundingClientRect().bottom<=innerHeight));
  await page.locator('#note').screenshot({path:output+'/Narrow.png'});
  await page.setViewportSize({width:375,height:480});
  await control.press('Enter');
  assert.ok(await dialog.evaluate(e=>e.scrollHeight<=e.clientHeight+1));
  assert.equal(await dialog.getByRole('button').count(),styles.length+1);
  await page.keyboard.press('Escape');
  await page.getByRole('button',{name:'Refresh usage'}).click();
  assert.match(await page.getByRole('status').textContent(),/Last checked/);
  assert.deepEqual(faults,[]);
  console.log('Sixteen themes passed contrast and no-scroll checks. Gallery, Escape, focus, narrow layout and refresh passed.');
} finally { await browser.close(); }
