#!/usr/bin/env node
// Live Godot web export probe. Uses the same tw_frame_data bridge as w48_web_check.
process.env.PLAYWRIGHT_SKIP_VALIDATE_HOST_REQUIREMENTS = '1';
const { webkit } = require('/home/jess/hive/node_modules/playwright-core');
const fs = require('node:fs');
const path = require('node:path');
const size = process.argv[2] || '844x390';
const [width, height] = size.split('x').map(Number);
const actions = process.argv.slice(3);
const out = path.resolve('docs/screenshots/local/2026-12-05-audit');
const url = 'https://mjessm1117.github.io/temple-watch-play/?fps=1';
const pause = ms => new Promise(r => setTimeout(r, ms));
const filename = s => s.toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/^-|-$/g, '');

async function state(page) {
  return page.evaluate(() => {
    const f = window.tw_frame_data || {};
    const h = window.tw_hud_data || {};
    return {scene:f.scene, phase:h.phase, turn:h.turn, stale:h.stale,
      frameControls:(f.controls||[]).map(x=>({text:x.text,enabled:x.enabled,rect:x.rect})),
      hudControls:(h.controls||[]).map(x=>({text:x.text,enabled:x.enabled,rect:x.rect})),
      gameToCss:f.gameToCss, canvas:(()=>{const r=document.querySelector('#canvas')?.getBoundingClientRect();return r&&{x:r.x,y:r.y,width:r.width,height:r.height}})(),
      scroll:{x:scrollX,y:scrollY,body:document.body.scrollHeight,inner:innerHeight}};
  });
}
async function shot(page, tag) {
  await page.screenshot({path:path.join(out, `${filename(tag)}-${size}.png`), scale:'css'});
  const s = await state(page);
  console.log(JSON.stringify({tag,...s}));
}
async function tap(page, expression) {
  const started=Date.now();
  if (expression.startsWith('@')) {
    const [x,y]=expression.slice(1).split(',').map(Number);
    await page.touchscreen.tap(x,y); await pause(900);
    console.log(JSON.stringify({tap:'coordinate',x,y,elapsedMs:Date.now()-started})); return;
  }
  const s = await state(page);
  const controls = [...s.frameControls,...s.hudControls];
  const x = controls.find(c=>c.enabled && new RegExp(expression,'i').test(c.text));
  if (!x) throw Error(`control /${expression}/ missing; available: ${controls.map(c=>c.text).join(' | ')}`);
  const [rx,ry,rw,rh]=x.rect, [sx,sy]=s.gameToCss;
  const pos={x:s.canvas.x+(rx+rw/2)*sx,y:s.canvas.y+(ry+rh/2)*sy};
  await page.touchscreen.tap(pos.x,pos.y);
  await pause(900);
  console.log(JSON.stringify({tap:x.text,pos,rect:x.rect,elapsedMs:Date.now()-started}));
}
(async()=>{
  fs.mkdirSync(out,{recursive:true});
  const browser=await webkit.launch();
  try {
  const context=await browser.newContext({viewport:{width,height},deviceScaleFactor:3,isMobile:true,hasTouch:true});
  const page=await context.newPage();
  const errors=[];
  page.on('pageerror',e=>{if(errors.length<20)errors.push({type:'pageerror',message:String(e)})});
  page.on('console',m=>{if(m.type()==='error'&&errors.length<20)errors.push({type:'console',message:m.text()})});
  const start=Date.now();
  await page.goto(url,{waitUntil:'domcontentloaded',timeout:30000});
  await page.locator('#loading').waitFor({state:'hidden',timeout:120000});
  await page.waitForFunction(()=>window.tw_frame_data?.scene==='menu',null,{timeout:30000});
  console.log(JSON.stringify({loadMs:Date.now()-start,errors}));
  await shot(page,'menu');
  for(const a of actions){
    const stepStart=Date.now();
    await tap(page,a);await shot(page,a);
    console.log(JSON.stringify({step:a,stepElapsedMs:Date.now()-stepStart,totalElapsedMs:Date.now()-start}));
  }
  console.log(JSON.stringify({finalErrors:errors}));
  } finally {
    const closeTimeout=setTimeout(()=>process.exit(1),6000);
    await browser.close();
    clearTimeout(closeTimeout);
  }
})().catch(e=>{console.error(e);process.exitCode=1});
