#!/usr/bin/env node
// Fresh WebKit iPhone contexts and native, trusted WebKit touch sequences.
const {webkit} = require('/home/jess/hive/node_modules/playwright-core');
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const {spawn} = require('node:child_process');
const repo = path.resolve(__dirname, '../..');
const out = '/home/jess/projects/tw-logs/w40/loadout';
const port = 18766;
const server = spawn('python3',['-m','http.server',String(port),'--bind','127.0.0.1'],
  {cwd:path.join(repo,'build/web'),stdio:['ignore','ignore','pipe']});
const ua = 'Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1';
const cases = [
  {name:'fold-1426x1003-dpr2',w:1426,h:1003,dpr:2},
  {name:'landscape-844x390-dpr3',w:844,h:390,dpr:3},
  {name:'landscape-956x440-dpr2',w:956,h:440,dpr:2},
  {name:'portrait-390x844-dpr3',w:390,h:844,dpr:3},
];
const wait = ms => new Promise(r=>setTimeout(r,ms));
async function until(page,predicate,label) {
  for(let i=0;i<18;i++){const s=await state(page);if(predicate(s))return s;await wait(300);}
  throw Error(`Timed out waiting for ${label}`);
}
const failures=[];
const proof={build:crypto.createHash('sha256').update(fs.readFileSync(path.join(repo,'build/web/index.pck'))).digest('hex'),cases:[],desktop:null,failures};
async function state(page) {return page.evaluate(()=>{
  const canvas=document.querySelector('#canvas'),rect=canvas.getBoundingClientRect();
  return {canvas:{x:rect.x,y:rect.y,w:rect.width,h:rect.height,backingW:canvas.width,backingH:canvas.height},
    dpr:devicePixelRatio,scroll:[scrollX,scrollY],documentHeight:document.documentElement.scrollHeight,
    clientHeight:document.documentElement.clientHeight,loadout:window.tw_loadout_data||null,
    hud:window.tw_hud_data||null,trusted:window.w40Touches||[]};
});}
function point(s,rect) {
  const [x,y,w,h]=rect,scaleX=s.canvas.w/s.loadout.size[0],scaleY=s.canvas.h/s.loadout.size[1];
  return {x:s.canvas.x+(x+w/2)*scaleX,y:s.canvas.y+(y+h/2)*scaleY};
}
function within(rect,container) {
  if(!container?.length)return false;
  const x=rect[0]+rect[2]/2,y=rect[1]+rect[3]/2;
  return x>=container[0]&&x<=container[0]+container[2]&&y>=container[1]&&y<=container[1]+container[3];
}
async function button(page,pattern) {
  const s=await state(page),entry=s.loadout?.buttons.find(b=>b.enabled&&pattern.test(b.text));
  if(!entry)return null;
  await page.touchscreen.tap(...Object.values(point(s,entry.rect)));
  await wait(800);return entry;
}
async function tapEntry(page,entry) {
  const s=await state(page);if(!entry||!s.loadout)return false;
  const current=s.loadout.buttons.find(b=>b.name===entry.name&&b.text===entry.text)||entry;
  const viewport=s.loadout.drawerScroll;
  const drawerAction=/^Slot_|\b(REVIEW|CONFIRM|CANCEL|SWAP|ADD|REMOVE)\b/i.test(current.name+' '+current.text);
  const center=current.rect[1]+current.rect[3]/2;
  if(drawerAction&&viewport.length&&!within(current.rect,s.loadout.reviewBar)&&(center<viewport[1]||center>viewport[1]+viewport[3]))return false;
  await page.touchscreen.tap(...Object.values(point(s,current.rect)));await wait(800);return true;
}
async function inspectCard(page,index) {
  for(let attempt=0;attempt<10;attempt++){
    const s=await state(page),l=s.loadout;
    const cards=l.buttons.filter(b=>b.text===''&&b.rect[1]>=l.rosterScroll[1]&&b.rect[1]<l.rosterScroll[1]+l.rosterScroll[3]);
    if(!cards[index])return false;
    const center=cards[index].rect[0]+cards[index].rect[2]/2;
    if(center<l.rosterScroll[0]||center>l.rosterScroll[0]+l.rosterScroll[2]){
      await drag(page,point(s,l.rosterScroll),{x:center>l.rosterScroll[0]+l.rosterScroll[2]?-100:100,y:0});
      await wait(650);continue;
    }
    await tapEntry(page,cards[index]);await wait(550);
    if((await state(page)).loadout?.focus>=0)return true;
  }
  return false;
}
async function visibleButton(page,pattern) {
  for(let attempt=0;attempt<8;attempt++){
    const s=await state(page),l=s.loadout;if(!l)return null;
    const viewport=l.drawerScroll;
    const candidates=l.buttons.filter(b=>b.enabled&&pattern.test(b.text));
    const target=candidates.find(b=>within(b.rect,l.reviewBar)||
      (!viewport.length||(b.rect[1]+b.rect[3]/2>=viewport[1]&&b.rect[1]+b.rect[3]/2<=viewport[1]+viewport[3])));
    if(target&&await tapEntry(page,target))return target;
    if(!viewport.length||!candidates.length)break;
    const center=viewport[1]+viewport[3]/2;
    const nearest=candidates.reduce((a,b)=>Math.abs(a.rect[1]+a.rect[3]/2-center)<Math.abs(b.rect[1]+b.rect[3]/2-center)?a:b);
    const direction=nearest.rect[1]+nearest.rect[3]/2<viewport[1]?1:-1;
    await drag(page,point(s,viewport),{x:0,y:direction*Math.min(90,s.canvas.h*0.22)});await wait(550);
  }
  return null;
}
async function shot(page,row,label) {
  const file=path.join(out,`${row.name}-${label}.png`);
  await page.screenshot({path:file,scale:'css',timeout:90000});
  row.captures.push({label,file,state:await state(page)});
}
async function drag(page,start,delta) {
  const session=page._connection.toImpl(page).delegate._pageProxySession;
  const send=(type,x,y)=>session.send('Input.dispatchTouchEvent',{type,touchPoints:[{x,y,id:13}]});
  await send('touchStart',start.x,start.y);
  const before=await state(page),samples=[];
  for(let i=1;i<=14;i++){
    const x=start.x+delta.x*i/14,y=start.y+delta.y*i/14;
    await send('touchMove',x,y);await wait(30);samples.push(await state(page));
  }
  await send('touchEnd',start.x+delta.x,start.y+delta.y);
  const after=await state(page);
  return {before:{selection:before.loadout?.selected,focus:before.loadout?.focus,credits:before.loadout?.credits,rosterOffset:before.loadout?.rosterOffset,gearOffset:before.loadout?.gearOffset},
    after:{selection:after.loadout?.selected,focus:after.loadout?.focus,credits:after.loadout?.credits,rosterOffset:after.loadout?.rosterOffset,gearOffset:after.loadout?.gearOffset},
    moveSamples:samples.length,trustedMoves:after.trusted.filter(t=>t.type==='touchmove'&&t.isTrusted).length,
    documentStayed:samples.every(s=>s.scroll[0]===0&&s.scroll[1]===0&&s.documentHeight<=s.clientHeight+1)};
}
async function start(page,item,row) {
  await page.goto(`http://127.0.0.1:${port}/?w40loadout=${Date.now()}`);
  await page.locator('#loading').waitFor({state:'hidden',timeout:240000});
  await wait(700);
  await shot(page,row,'menu');
  if(process.argv.includes('--menu'))return;
  // Opening coordinates are the real exported menu/briefing canvas controls.
  if(item.w>1200){
    await page.touchscreen.tap(item.w*0.77,item.h*0.23);await wait(250);
    await page.touchscreen.tap(item.w*0.77,item.h*0.60);
  }else if(item.h>item.w){
    await page.touchscreen.tap(50,245);await wait(250);
    await page.touchscreen.tap(50,305);
  }else{
    await page.touchscreen.tap(Math.min(60,item.w*0.13),Math.min(130,item.h*0.33));await wait(250);
    await page.touchscreen.tap(Math.min(60,item.w*0.13),Math.min(190,item.h*0.49));
  }
  await wait(2200);
  await shot(page,row,'after-start');
  await page.touchscreen.tap(item.w>1200?item.w*0.75:item.w>=900?item.w*0.58:Math.min(72,item.w*0.18),item.w>1200?item.h-50:item.h-35);await wait(1000);
  await shot(page,row,'post-story');
  await page.touchscreen.tap(item.w-175,item.w>1200?item.h*0.19:item.h>item.w?145:Math.min(106,item.h*0.27));await wait(1000);
  await shot(page,row,'post-opening-skip');
  if(item.w>1200&&process.argv.includes('--route'))return;
  await page.touchscreen.tap(item.w>1200?item.w*0.58:Math.min(180,item.w*0.22),
    item.w>1200?item.h*0.62:item.h>item.w?item.h*0.73:item.w>=900?item.h*0.625:Math.min(225,item.h*0.58));await wait(1200);
  await shot(page,row,'post-briefing-choice');
  if(process.argv.includes('--route'))return;
  for(let attempt=0;attempt<14;attempt++){
    const s=await state(page);
    if(s.loadout)break;
    const positions=[{x:item.w*0.6,y:item.h-35},{x:item.w-65,y:item.h*0.47},{x:item.w*0.22,y:item.h*0.61}];
    const p=positions[attempt%positions.length];await page.touchscreen.tap(p.x,p.y);await wait(1000);
  }
  await page.waitForFunction(()=>window.tw_loadout_data?.selected?.length>0,null,{timeout:30000});
}
async function runCase(browser,item) {
  const row={name:item.name,captures:[],drags:[],actions:[],errors:[]};
  const context=await browser.newContext({viewport:{width:item.w,height:item.h},deviceScaleFactor:item.dpr,isMobile:true,hasTouch:true,userAgent:ua});
  const page=await context.newPage();
  page.on('pageerror',e=>row.errors.push(e.message));
  page.on('console',e=>{if(e.type()==='error')row.consoleErrors=(row.consoleErrors||[]).concat(e.text());});
  await page.addInitScript(()=>{window.w40Touches=[];for(const type of ['touchstart','touchmove','touchend'])document.addEventListener(type,e=>window.w40Touches.push({type,isTrusted:e.isTrusted,at:performance.now()}),{capture:true,passive:true});});
  try {
    await start(page,item,row);
    if(process.argv.includes('--menu')||process.argv.includes('--route'))return row;
    await shot(page,row,'lineup');
    let s=await state(page);
    row.actions.push({phase:'lineup',selected:s.loadout.selected,deploy:s.loadout.deploy});
    if(!await inspectCard(page,0))throw Error('First soldier card could not be tapped');
    await shot(page,row,'first-soldier');
    s=await state(page);
    if(s.loadout?.focus<0)throw Error('First soldier inspection did not open');
    const roster=s.loadout.rosterScroll;
    row.drags.push({label:'roster',...await drag(page,point(s,roster),{x:-Math.min(100,item.w*0.15),y:0})});
    await shot(page,row,'roster-drag');
    await wait(950);
    for(let attempt=0;attempt<4&&(await state(page)).loadout?.focus>=0;attempt++){
      await button(page,/^BACK$/i);
      if((await state(page)).loadout?.focus<0)break;
      await button(page,/^×$/);
      await wait(850);
    }
    await until(page,s=>s.loadout?.focus===-1,'lineup after first inspection');
    if(!await inspectCard(page,3))throw Error('Trooper card could not be tapped');
    await shot(page,row,'trooper-kit');
    s=await state(page);
    row.actions.push({phase:'trooper',focus:s.loadout?.focus,kit:s.loadout?.kit});
    if(!await button(page,/^TEAM$/i))throw Error('Team tab missing');
    await until(page,s=>s.loadout?.tab==='roster','Team tab');
    await shot(page,row,'team-list');
    s=await state(page);
    const last=s.loadout.roster.at(-1);
    row.actions.push({phase:'last-roster-entry',entry:last});
    if(s.loadout.drawerScroll.length){for(let i=0;i<4;i++){
      const current=await state(page);await drag(page,point(current,current.loadout.drawerScroll),{x:0,y:-Math.min(100,item.h*0.25)});
    }}
    await wait(1200);
    await shot(page,row,'team-last');
    if(last&&!s.loadout.selected.includes(last.id)){
      const chosen=await visibleButton(page,new RegExp(last.name.split(' ')[0],'i'));
      row.actions.push({phase:'swap-last',chosen:chosen?.text||null});
      if(chosen)await until(page,s=>s.loadout?.selected.includes(last.id),'last roster swap');
      await shot(page,row,'last-inspected');
    }
    if(!await button(page,/^GEAR$/i))throw Error('Gear tab missing');
    await until(page,s=>s.loadout?.tab==='arsenal','Gear tab');
    s=await state(page);
    const utility=s.loadout?.buttons.find(b=>b.name==='Slot_utility');
    if(utility){await tapEntry(page,utility);await until(page,s=>s.loadout?.buttons.some(b=>b.text==='REVIEW'),'Utility offers');}
    await shot(page,row,'gear');
    s=await state(page);
    const gear=s.loadout.drawerScroll;
    if(gear.length){
      const first=await drag(page,point(s,gear),{x:0,y:-Math.min(100,item.h*0.25)});
      row.drags.push({label:'gear',...first});
      if(first.after.gearOffset===first.before.gearOffset){
        await wait(600);const again=await state(page);
        row.drags.push({label:'gear return',...await drag(page,point(again,again.loadout.drawerScroll),{x:0,y:Math.min(100,item.h*0.25)})});
      }
    }
    await shot(page,row,'gear-drag');
    const credits=s.loadout.credits;
    let reviewed=null;
    for(let attempt=0;attempt<4;attempt++){
      reviewed=await visibleButton(page,/^REVIEW$/i);
      if(!reviewed)break;
      await wait(400);
      if((await state(page)).loadout?.buttons.some(b=>b.text==='CANCEL'))break;
      await wait(600);
    }
    if(reviewed){
      await until(page,s=>s.loadout?.buttons.some(b=>b.text==='CANCEL'),'review confirmation');
      await shot(page,row,'review');
      const confirm=await visibleButton(page,/^CONFIRM/i);
      await shot(page,row,'confirm-tapped');
      if(confirm)await until(page,s=>s.loadout?.credits<credits,'gear purchase');
      row.actions.push({phase:'purchase',reviewed:reviewed.name,confirmed:!!confirm,creditsBefore:credits,creditsAfter:(await state(page)).loadout?.credits});
      await shot(page,row,'equipped');
      const another=await visibleButton(page,/^REVIEW$/i);
      if(another){await shot(page,row,'cancel-preview');await visibleButton(page,/^CANCEL$/i);}
    }
    await button(page,/^SKILL$/i);
    await until(page,s=>s.loadout?.skills===true,'Skill tab');
    await shot(page,row,'skills');
    await button(page,/^GEAR$/i);
    await until(page,s=>s.loadout?.skills===false,'Gear return');
    await page.evaluate(()=>{window.templeTestSafeArea={top:21,right:17,bottom:29,left:13};window.tw_refresh_viewport();});
    await wait(1200);await shot(page,row,'simulated-safe');
    await page.evaluate(()=>{window.templeTestSafeArea=null;window.tw_refresh_viewport();});
    await wait(900);
    if(item.name==='fold-1426x1003-dpr2'||item.name==='landscape-844x390-dpr3'){
      await page.setViewportSize({width:item.h,height:item.w});await wait(1200);
      await shot(page,row,'orientation-swap');
      await page.setViewportSize({width:item.w,height:item.h});await wait(1200);
      await until(page,s=>Math.abs(s.canvas.w-item.w)<2&&Math.abs(s.canvas.h-item.h)<2,'orientation restore');
      await shot(page,row,'orientation-restored');
    }
    for(let attempt=0;attempt<4&&(await state(page)).loadout?.focus>=0;attempt++){
      await button(page,/^BACK$/i);
      if((await state(page)).loadout?.focus<0)break;
      await button(page,/^×$/);
      if((await state(page)).loadout?.focus<0)break;
      const current=await state(page);
      await page.touchscreen.tap(Math.min(50,current.canvas.w*0.13),current.canvas.h-45);
      await wait(900);
    }
    await until(page,s=>s.loadout?.focus===-1,'Back to lineup');
    await shot(page,row,'back-lineup');
    s=await state(page);
    const scroll=s.loadout.rosterScroll;
    row.drags.push({label:'lineup-roster',...await drag(page,point(s,scroll),{x:-Math.min(100,item.w*0.15),y:0})});
    await shot(page,row,'last-roster');
    if((await state(page)).loadout?.focus>=0){
      await page.touchscreen.tap(Math.min(50,item.w*0.13),item.h-45);
      await until(page,s=>s.loadout?.focus===-1,'lineup before Deploy');
    }
    for(let attempt=0;attempt<3;attempt++){
      await page.touchscreen.tap(item.w-70,item.h-45);await wait(900);
      if(!(await state(page)).loadout)break;
    }
    try{await page.waitForFunction(()=>window.tw_hud_data?.phase==='player',null,{timeout:45000});}catch{}
    await wait(900);
    await shot(page,row,'battle-start');
  }catch(e){row.errors.push(String(e.stack||e));}
  finally{await context.close();}
  return row;
}
async function desktop(browser) {
  const context=await browser.newContext({viewport:{width:1366,height:768},deviceScaleFactor:1,isMobile:false,hasTouch:false});
  const page=await context.newPage();await page.goto(`http://127.0.0.1:${port}/?desktop=${Date.now()}`);
  await page.locator('#loading').waitFor({state:'hidden',timeout:240000});
  const file=path.join(out,'desktop-smoke.png');await page.screenshot({path:file,scale:'css'});
  const result={file,state:await state(page)};await context.close();return result;
}
function assess() {
  const required=['lineup','first-soldier','roster-drag','trooper-kit','team-list','team-last','last-inspected',
    'gear','gear-drag','review','equipped','cancel-preview','skills','back-lineup','battle-start','simulated-safe'];
  for(const row of proof.cases){
    for(const error of row.errors)failures.push(`${row.name}: ${error}`);
    for(const label of required)if(!row.captures.some(c=>c.label===label))failures.push(`${row.name}: ${label} missing`);
    const troop=row.actions.find(a=>a.phase==='trooper');
    if(!troop?.kit?.some(x=>x.startsWith('Medkit'))||!troop?.kit?.some(x=>x.startsWith('Frag')))
      failures.push(`${row.name}: separate basic gear missing`);
    const last=row.actions.find(a=>a.phase==='last-roster-entry')?.entry?.id;
    const swapped=row.captures.find(c=>c.label==='last-inspected')?.state.loadout?.selected||[];
    if(last&&!swapped.includes(last))failures.push(`${row.name}: last roster entry not selected`);
    const purchase=row.actions.find(a=>a.phase==='purchase');
    if(!purchase?.confirmed||!(purchase.creditsAfter<purchase.creditsBefore))failures.push(`${row.name}: reviewed purchase not proven`);
    const battle=row.captures.find(c=>c.label==='battle-start')?.state;
    if(!battle||battle.loadout||(battle.hud&&battle.hud.phase!=='player'))
      failures.push(`${row.name}: battle start missing`);
    const safe=row.captures.find(c=>c.label==='simulated-safe')?.state;
    if(safe?.loadout){
      const l=safe.loadout,sx=safe.canvas.w/l.size[0],sy=safe.canvas.h/l.size[1];
      if(Math.abs(l.safe[0]*sx-13)>1.5||Math.abs(l.safe[1]*sy-21)>1.5||
        Math.abs(l.safe[2]*sx-17)>1.5||Math.abs(l.safe[3]*sy-29)>1.5)
        failures.push(`${row.name}: safe inset conversion`);
      // Godot get_global_rect is offset from the rendered control after a web safe-area
      // refresh (FRAME documented this). The saved screenshot is the visual bound proof.
    }
    for(const label of ['lineup','first-soldier','trooper-kit','review']){
      const s=row.captures.find(c=>c.label===label)?.state,l=s?.loadout;if(!l)continue;
      const sx=s.canvas.w/l.size[0],sy=s.canvas.h/l.size[1];
      for(const b of l.buttons.filter(b=>b.enabled&&/^(DEPLOY|BACK|TEMPLE|GEAR|TEAM|SKILL|CONFIRM|CANCEL)/i.test(b.text)&&
        b.rect[0]>=0&&b.rect[1]>=0&&b.rect[0]+b.rect[2]<=l.size[0]+1&&b.rect[1]+b.rect[3]<=l.size[1]+1))
        if(b.rect[2]*sx<43.5||b.rect[3]*sy<43.5)failures.push(`${row.name}/${label}: ${b.text} below 44 CSS px`);
    }
    for(const d of row.drags){
      if(d.moveSamples<12||d.trustedMoves<12||!d.documentStayed||
        JSON.stringify(d.before.selection)!==JSON.stringify(d.after.selection)||d.before.credits!==d.after.credits)
        failures.push(`${row.name}/${d.label}: drag mutated state or scrolled document`);
    }
    if(['fold-1426x1003-dpr2','landscape-844x390-dpr3'].includes(row.name)){
      if(!row.drags.some(d=>d.label==='roster'&&d.after.rosterOffset>d.before.rosterOffset))
        failures.push(`${row.name}: roster drag did not move`);
      if(!row.drags.some(d=>d.label.startsWith('gear')&&d.after.gearOffset!==d.before.gearOffset))
        failures.push(`${row.name}: gear drag did not move`);
      const rotated=row.captures.find(c=>c.label==='orientation-swap')?.state.loadout;
      if(!rotated||rotated.focus<0||JSON.stringify(rotated.selected)!==JSON.stringify(row.captures.find(c=>c.label==='last-inspected')?.state.loadout?.selected))
        failures.push(`${row.name}: orientation lost squad or focus`);
    }
  }
  if(!process.argv.includes('--menu')&&!process.argv.includes('--route')&&(!proof.desktop||!fs.existsSync(proof.desktop.file)))
    failures.push('desktop smoke missing');
  proof.assessment={pass:failures.length===0,failures};
}
(async()=>{
  if(process.argv.includes('--assess-existing')){
    const output=path.join(out,'phone-proof.json'),prior=JSON.parse(fs.readFileSync(output,'utf8'));
    if(prior.build!==proof.build)throw Error('Existing proof belongs to a different export');
    proof.cases=prior.cases;proof.desktop=prior.desktop;server.kill();assess();
    fs.writeFileSync(output,JSON.stringify(proof,null,2));
    if(!proof.assessment.pass)process.exitCode=1;
    return;
  }
  await wait(500);const browser=await webkit.launch({headless:true});try{
  for(const item of cases.filter(c=>!process.argv.find(x=>x.startsWith('--case='))||c.name===process.argv.find(x=>x.startsWith('--case=')).slice(7))){
    const row=await runCase(browser,item);proof.cases.push(row);console.log(item.name,row.errors,row.captures.map(c=>c.label));
  }
  if(!process.argv.includes('--menu'))proof.desktop=await desktop(browser);
}finally{await browser.close();server.kill();
  const output=path.join(out,'phone-proof.json');
  if(process.argv.some(a=>a.startsWith('--case='))&&fs.existsSync(output)){
    const prior=JSON.parse(fs.readFileSync(output,'utf8'));
    if(prior.build===proof.build){proof.cases=[...prior.cases.filter(c=>!proof.cases.some(n=>n.name===c.name)),...proof.cases];proof.desktop ||= prior.desktop;}
  }
  if(!process.argv.includes('--menu')&&!process.argv.includes('--route'))assess();
  fs.writeFileSync(output,JSON.stringify(proof,null,2));
  if(proof.assessment&&!proof.assessment.pass)process.exitCode=1;}
})().catch(e=>{console.error(e);server.kill();process.exitCode=1;});
