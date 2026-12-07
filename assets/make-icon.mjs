// Renders assets/icon.svg into the Windows icon and the README image: node assets/make-icon.mjs
import { readFile, writeFile } from 'node:fs/promises';
import { createRequire } from 'node:module';
const { chromium } = createRequire(new URL('../widget/tauri/verify.mjs', import.meta.url))('playwright-core');
const browser = await chromium.launch({channel:'msedge'});
const page = await browser.newPage();
async function render(file, size) {
  const svg = (await readFile(new URL(file, import.meta.url), 'utf8')).replace('width="512" height="512"', `width="${size}" height="${size}"`);
  await page.setViewportSize({width:size, height:size});
  await page.setContent('<style>html,body{margin:0}svg{display:block}</style>' + svg);
  return page.screenshot({omitBackground:true});
}
const sizes = [16, 20, 24, 32, 40, 48, 64, 128, 256];
const images = [];
for (const size of sizes) images.push(await render(size <= 24 ? 'icon-small.svg' : 'icon.svg', size));
const header = Buffer.alloc(6 + 16 * sizes.length);
header.writeUInt16LE(1, 2);
header.writeUInt16LE(sizes.length, 4);
let offset = header.length;
sizes.forEach((size, index) => {
  const at = 6 + 16 * index;
  header.writeUInt8(size % 256, at);
  header.writeUInt8(size % 256, at + 1);
  header.writeUInt16LE(1, at + 4);
  header.writeUInt16LE(32, at + 6);
  header.writeUInt32LE(images[index].length, at + 8);
  header.writeUInt32LE(offset, at + 12);
  offset += images[index].length;
});
await writeFile(new URL('../widget/tauri/src-tauri/icons/icon.ico', import.meta.url), Buffer.concat([header, ...images]));
await writeFile(new URL('../docs/images/icon.png', import.meta.url), await render('icon.svg', 256));
await browser.close();
