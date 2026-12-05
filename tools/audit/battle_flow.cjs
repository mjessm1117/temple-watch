#!/usr/bin/env node
// WebKit/touch campaign-to-result probe; never mutates game code or remote site.
process.env.PLAYWRIGHT_SKIP_VALIDATE_HOST_REQUIREMENTS = '1';
const {webkit}=require('/home/jess/hive/node_modules/playwright-core');
const fs=require('node:fs');
const path=require('node:path');
const size=process.argv[2]||'844x390';
const [width,height]=size.split('x').map(Number);
const out=path.resolve('docs/screenshots/local/2026-12-05-audit');
const delay=ms=>new Promise(r=>setTimeout(r,ms));
async function snap(page,name) {
  await page.screenshot({path:path.join(out,`${name}-${size}.png`),scale:'css'});
  const s=await page.evaluate(()=>({scene:window.tw_frame_data?.scene,phase:window.tw_hud_data?.phase,
    turn:window.tw_hud_data?.turn,status:window.tw_hud_data?.status,
    objectiveDetail:window.tw_hud_data?.objectiveDetail,endConfirm:window.tw_hud_data?.endConfirm,
    inputBusy:window.tw_hud_data?.inputBusy,actionScroll:window.tw_hud_data?.actionScroll,
    controls:window.tw_frame_data?.controls?.map(c=>({text:c.text,rect:c.rect,enabled:c.enabled})),
    scrollY,scrollHeight:document.body.scrollHeight,innerHeight}));
  console.log(JSON.stringify({name,...s})); return s;
}
async function control(page,re) {
  const p=await page.evaluate(expr=>{const f=window.tw_frame_data,c=f.controls.find(c=>c.enabled&&new RegExp(expr,'i').test(c.text));
    if(!c)return null;const r=document.querySelector('#canvas').getBoundingClientRect();return {text:c.text,x:r.x+(c.rect[0]+c.rect[2]/2)*f.gameToCss[0],y:r.y+(c.rect[1]+c.rect[3]/2)*f.gameToCss[1]};},re);
  if(!p)throw Error(`missing ${re}`);
  await page.touchscreen.tap(p.x,p.y);await delay(350);
  console.log(JSON.stringify({tap:p.text,x:p.x,y:p.y}));
}
(async()=>{
  fs.mkdirSync(out,{recursive:true});
  const browser=await webkit.launch();
  try {
  const context=await browser.newContext({viewport:{width,height},deviceScaleFactor:3,isMobile:true,hasTouch:true});
  const page=await context.newPage(); const errors=[];
  page.on('pageerror',e=>errors.push(String(e)));
  page.on('console',m=>{if(m.type()==='error'&&errors.length<30)errors.push(m.text())});
  const t0=Date.now();
  await page.goto('https://mjessm1117.github.io/temple-watch-play/?fps=1',{waitUntil:'domcontentloaded'});
  await page.locator('#loading').waitFor({state:'hidden',timeout:120000});
  await page.waitForFunction(()=>window.tw_frame_data?.scene==='menu',null,{timeout:30000});
  console.log(JSON.stringify({event:'menu',elapsedMs:Date.now()-t0,errors}));
  await snap(page,'menu'); await control(page,'^START$');await snap(page,'opening');
  await control(page,'SKIP STORY');await snap(page,'briefing');
  await control(page,'^SKIP$');await snap(page,'briefing-decision');
  await control(page,'As briefed');await snap(page,'squad');
  await control(page,'DEPLOY');
  await page.waitForFunction(()=>window.tw_hud_data?.phase==='player',null,{timeout:90000});
  console.log(JSON.stringify({event:'battle',elapsedMs:Date.now()-t0}));
  await delay(1500);await snap(page,'battle-start');
  try { await control(page,'^MORE$'); await snap(page,'battle-more'); } catch(e) { console.log(JSON.stringify({exploreError:String(e)})); }
  try { await control(page,'^>$'); await snap(page,'battle-next-unit'); } catch(e) { console.log(JSON.stringify({exploreError:String(e)})); }
  for(let n=1;n<=9;n++){
    const a=await snap(page,`turn-${n}-before`);
    if(a.scene!=='rescue')break;
    if(a.phase!=='player'||a.inputBusy) await page.waitForFunction(()=>
      (window.tw_hud_data?.phase==='player'&&!window.tw_hud_data?.inputBusy)||window.tw_frame_data?.scene!=='rescue',null,{timeout:120000});
    if((await page.evaluate(()=>window.tw_frame_data?.scene))!=='rescue')break;
    let advanced=false;
    for(let attempt=0;attempt<40;attempt++){
      const before=await page.evaluate(()=>({scene:window.tw_frame_data?.scene,turn:window.tw_hud_data?.turn,
        phase:window.tw_hud_data?.phase,busy:window.tw_hud_data?.inputBusy,confirm:window.tw_hud_data?.endConfirm}));
      if(before.scene!=='rescue'||before.turn>a.turn){advanced=true;break;}
      if(before.phase==='player'&&!before.busy){
        try { await control(page,before.confirm?'^END TURN\\?$':'^END TURN$'); }
        catch(e) { console.log(JSON.stringify({touchRetry:String(e),turn:a.turn,attempt})); }
      }
      await delay(1500);
    }
    if(!advanced)throw Error(`Turn ${a.turn} did not advance after 40 touch checks`);
    await page.waitForFunction(previous=>
      (window.tw_hud_data?.turn>previous&&window.tw_hud_data?.phase==='player'&&!window.tw_hud_data?.inputBusy)||window.tw_frame_data?.scene!=='rescue',a.turn,{timeout:120000});
    const b=await snap(page,`turn-${n}-after`);
    if(b.scene!=='rescue')break;
  }
  await page.waitForFunction(()=>window.tw_frame_data?.scene && window.tw_frame_data.scene!=='rescue',null,{timeout:30000});
  await delay(750);
  await snap(page,'result');
  console.log(JSON.stringify({event:'end',elapsedMs:Date.now()-t0,errors}));
  } finally {
    const closeTimeout=setTimeout(()=>process.exit(1),6000);
    await browser.close();
    clearTimeout(closeTimeout);
  }
})().catch(e=>{console.error(e);process.exitCode=1});
