#!/usr/bin/env node
// Interactive, persistent WebKit phone audit. Commands on stdin: state, tap REGEX,
// xy X Y, shot NAME, wait MS, reload, quit. Outputs one JSON object per command.
process.env.PLAYWRIGHT_SKIP_VALIDATE_HOST_REQUIREMENTS='1';
const {webkit}=require('/home/jess/hive/node_modules/playwright-core');
const fs=require('node:fs');
const path=require('node:path');
const readline=require('node:readline');
let size=process.argv[2]||'844x390';
const [width,height]=size.split('x').map(Number);
const out=path.resolve('docs/screenshots/local/2026-12-05-audit');
const profile=path.resolve('/home/jess/projects/tw-logs/w52/audit',`webkit-profile-${process.argv[3]||size}`);
const pause=ms=>new Promise(r=>setTimeout(r,ms));
async function data(page){return page.evaluate(()=>{
  const f=window.tw_frame_data||{},h=window.w40HudProof||window.tw_hud_data||{};
  return {scene:f.scene,turn:h.turn,phase:h.phase,inputBusy:h.inputBusy,
    selected:h.selected,action:h.action,previewTile:h.previewTile,actionScroll:h.actionScroll,
    endConfirm:h.endConfirm,objective:h.objectiveDetail,units:h.units?.filter(u=>u.side==='player').map(u=>({name:u.name,hp:u.hp,max_hp:u.max_hp,ap:u.ap})),
    controls:(f.scene==='rescue'?h.controls:f.controls)?.map(c=>({name:c.name,text:c.text,ability:c.ability,enabled:c.enabled,clipped:c.clipped,rect:c.rect})),
    mapRect:h.mapRect,moveTiles:h.moveTiles?.length,scroll:{y:scrollY,height:document.body.scrollHeight,viewport:innerHeight}};
})}
async function run(){
  fs.mkdirSync(out,{recursive:true});
  const context=await webkit.launchPersistentContext(profile,{viewport:{width,height},deviceScaleFactor:3,isMobile:true,hasTouch:true});
  const page=context.pages()[0]||await context.newPage();
  const errors=[];
  page.on('pageerror',e=>{if(errors.length<30)errors.push(String(e))});
  page.on('console',m=>{if(m.type()==='error'&&errors.length<30)errors.push(m.text())});
  const t0=Date.now();
  await page.goto('https://mjessm1117.github.io/temple-watch-play/?fps=1',{waitUntil:'domcontentloaded',timeout:30000});
  await page.locator('#loading').waitFor({state:'hidden',timeout:120000});
  await page.waitForFunction(()=>window.tw_frame_data?.scene,null,{timeout:30000});
  console.log(JSON.stringify({event:'ready',ms:Date.now()-t0,state:await data(page),errors}));
  const rl=readline.createInterface({input:process.stdin,crlfDelay:Infinity});
  for await (const line of rl){
    const [command,...args]=line.trim().split(' ');
    const start=Date.now();
    try{
      if(command==='quit')break;
      if(command==='wait')await pause(Number(args[0]));
      if(command==='reload'){
        await page.reload({waitUntil:'domcontentloaded',timeout:30000});
        await page.locator('#loading').waitFor({state:'hidden',timeout:120000});
      }
      if(command==='resize'){
        const [nextWidth,nextHeight]=args[0].split('x').map(Number);
        await page.setViewportSize({width:nextWidth,height:nextHeight});
        size=args[0];
        await pause(500);
      }
      if(command==='xy')await page.touchscreen.tap(Number(args[0]),Number(args[1]));
      if(command==='tap'){
        const s=await data(page),expr=args.join(' ');
        const re=new RegExp(expr,'i');
        const c=s.controls?.find(c=>c.enabled&&[c.text,c.ability,c.name].some(value=>re.test(value||'')));
        if(!c)throw Error(`control /${expr}/ absent`);
        const f=await page.evaluate(()=>window.tw_frame_data),r=await page.locator('#canvas').boundingBox();
        await page.touchscreen.tap(r.x+(c.rect[0]+c.rect[2]/2)*f.gameToCss[0],r.y+(c.rect[1]+c.rect[3]/2)*f.gameToCss[1]);
      }
      await pause(250);
      if(command==='shot')await page.screenshot({path:path.join(out,`${args[0]}-${size}.png`),scale:'css'});
      console.log(JSON.stringify({command:line,ms:Date.now()-start,state:await data(page),errors:errors.slice(-3)}));
    }catch(e){console.log(JSON.stringify({command:line,error:String(e),state:await data(page)}));}
  }
  await Promise.race([context.close(),pause(5000)]);
  process.exit(0);
}
run().catch(e=>{console.error(e);process.exitCode=1});
