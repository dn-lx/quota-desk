// Takes the Microsoft Store screenshots (1920x1080) from the preview, with sample data only.
// Usage: npm run build, then npm run preview -- --host 127.0.0.1 --port 4217 --strictPort, then node store-screenshots.mjs
import { readFile } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
import { chromium } from 'playwright-core';

const target = process.argv[2] ?? 'http://127.0.0.1:4217/';
const output = new URL('../../packaging/store/',import.meta.url);
const images = new URL('../../docs/images/',import.meta.url);
const programFiles = process.env['ProgramFiles(x86)'] || 'C:/Program Files (x86)';
const browser = await chromium.launch({executablePath:programFiles+'/Microsoft/Edge/Application/msedge.exe',headless:true});
const uri = data => 'data:image/png;base64,'+data.toString('base64');
const file = name => fileURLToPath(new URL(name+'.png',output));
const image = async name => uri(await readFile(new URL(name,images)));

async function open(style, height = 660) {
  const page = await browser.newPage({viewport:{width:440,height},deviceScaleFactor:2,reducedMotion:'reduce',colorScheme:'dark'});
  // All providers signed in, and no "Source: Preview" line.
  await page.route('**/*.js',async route => {
    const response = await route.fetch();
    const code = await response.text();
    const ready = code.replace('Stale / sign in again','Current').replace(/Source:(["'`])Preview\1/,'Source:""');
    if (ready.length === code.length) throw new Error('The sample data has changed.');
    await route.fulfill({response,body:ready});
  });
  await page.goto(target);
  if (style !== 'Modern') {
    await page.getByRole('button',{name:'Style',exact:true}).click();
    await page.getByRole('dialog',{name:'Choose a style'}).getByRole('button',{name:style,exact:true}).click();
  }
  return page;
}
async function widget(style) {
  const page = await open(style);
  const data = await page.locator('#note').screenshot({omitBackground:true});
  await page.close();
  return uri(data);
}
async function details(tab) {
  const page = await open('Modern',790);
  await page.getByRole('button',{name:'Codex / ChatGPT subscription details'}).click();
  const dialog = page.getByRole('dialog',{name:'Codex / ChatGPT subscription details',exact:true});
  await dialog.getByRole('tab',{name:tab}).click();
  // The sample outage at a real company does not belong in a Store picture.
  await page.addStyleTag({content:'#note{visibility:hidden}.details-health,.details-incident{display:none}'});
  const data = await dialog.screenshot({omitBackground:true});
  await page.close();
  return uri(data);
}
async function gallery() {
  const page = await open('Modern');
  await page.getByRole('button',{name:'Style',exact:true}).click();
  // Only the chooser, so the corners stay transparent.
  await page.addStyleTag({content:'#note{visibility:hidden}'});
  const data = await page.getByRole('dialog',{name:'Choose a style'}).screenshot({omitBackground:true});
  await page.close();
  return uri(data);
}
async function shot(name, title, text, pictures, direction = 'row') {
  const page = await browser.newPage({viewport:{width:1920,height:1080}});
  await page.setContent(`<style>
    body{margin:0;width:1920px;height:1080px;display:flex;align-items:center;justify-content:center;gap:48px;
      background:linear-gradient(135deg,#1d4e6b,#24324f 55%,#3a2f5c);font-family:"Segoe UI",sans-serif;color:#fff}
    div{width:430px;flex:none}section{display:flex;flex-direction:${direction};align-items:center;gap:48px}h1{font-size:54px;line-height:1.12;margin:0 0 20px}p{font-size:26px;line-height:1.4;margin:0;color:#dbe6f2}
    img{filter:drop-shadow(0 18px 36px #0008)}</style>
    <div><h1>${title}</h1><p>${text}</p></div><section>${pictures.map(([src,width])=>`<img src="${src}" width="${width}">`).join('')}</section>`);
  await page.waitForFunction(()=>[...document.images].every(img=>img.complete && img.naturalWidth>0));
  await page.screenshot({path:file(name)});
  await page.close();
}

try {
  const [modern,paper,cyberpunk,quota,overview,choose,mini,taskbar] = await Promise.all([
    widget('Modern'),widget('Paper'),widget('Cyberpunk'),details('Quota'),details('Overview'),gallery(),image('mini.png'),image('taskbar.png')]);
  await Promise.all([
    shot('1-widget','Your AI limits at a glance','Usage and reset times of your subscriptions in one desktop widget.',[[modern,680]]),
    shot('2-details','See if it will last','Remaining share, reset time and pace for each limit, plus tokens and estimated cost.',[[quota,520],[overview,520]]),
    shot('3-styles','17 styles','Pick the one that fits your desktop.',[[choose,430],[paper,370],[cyberpunk,370]]),
    shot('4-mini','Small when you want it','A mini widget that floats on your screen or sits on the taskbar.',[[mini,860],[taskbar,860]],'column'),
  ]);
  const page = await browser.newPage({viewport:{width:300,height:300}});
  await page.setContent(`<style>body{margin:0}</style><img src="${await image('icon.png')}" width="300" height="300" style="display:block">`);
  await page.screenshot({path:file('icon-300'),omitBackground:true});
} finally { await browser.close(); }
