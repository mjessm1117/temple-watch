#!/usr/bin/env node
'use strict';
// W40 BACKUP phone evidence. This is a real Godot export, browser input only.
// Private native touch API pinned to playwright-core 1.61.1 / WebKit 2311 (26.5).
// Run: node tools/web/w40_backup_phone.cjs [--no-build] [--case=844x390-dpr3]
// UI criteria remain unpassed until HUD/LOADOUT consumers expose the new features.
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const {spawn, execFileSync} = require('node:child_process');
const pwPath = '/home/jess/hive/node_modules/playwright-core';
const pinnedVersion = '1.61.1';
const version = require(path.join(pwPath, 'package.json')).version;
if (version !== pinnedVersion) throw Error(`Native WebKit touch driver requires audited Playwright ${pinnedVersion}; found ${version}. Re-audit or obtain physical iOS proof.`);
process.env.PLAYWRIGHT_SKIP_VALIDATE_HOST_REQUIREMENTS = '1';
const {webkit} = require(pwPath);
const repo = path.resolve(__dirname, '../..');
const output = '/home/jess/projects/tw-logs/w40/backup';
const port = Number(process.argv.find(a => a.startsWith('--port='))?.slice(7) || 18764);
const only = process.argv.find(a => a.startsWith('--case='))?.slice(7);
const desktopOnly = process.argv.includes('--desktop-only');
const ua = 'Mozilla/5.0 (iPhone; CPU iPhone OS 18_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.5 Mobile/15E148 Safari/604.1';
const cases = [
  {name:'1426x1003-dpr2',width:1426,height:1003,dpr:2,required:true},
  {name:'844x390-dpr3',width:844,height:390,dpr:3,required:true},
  {name:'956x440-dpr2',width:956,height:440,dpr:2},
  {name:'390x844-dpr3',width:390,height:844,dpr:3}
];
const wait = ms => new Promise(resolve => setTimeout(resolve, ms));
const write = (name, data) => fs.writeFileSync(path.join(output,name), typeof data === 'string' ? data : JSON.stringify(data,null,2));
const append = (name, data) => fs.appendFileSync(path.join(output,name), JSON.stringify({at:new Date().toISOString(),...data})+'\n');
const hash = name => crypto.createHash('sha256').update(fs.readFileSync(name)).digest('hex');
const git = args => execFileSync('git',args,{cwd:repo,encoding:'utf8'}).trim();
fs.mkdirSync(output,{recursive:true});
let browser, server;
const results=desktopOnly&&fs.existsSync(path.join(output,'phone-measurements.json'))?JSON.parse(fs.readFileSync(path.join(output,'phone-measurements.json'),'utf8')).filter(r=>r.name!=='desktop-smoke'):[];
const artifacts=[];
process.once('SIGTERM',async()=>{
  write('phone-interrupted.json',{at:new Date().toISOString(),note:'Capture interrupted; artifacts are diagnostic, not final acceptance evidence.',results,artifacts});
  if(server)server.kill();
  if(browser)await browser.close().catch(()=>{});
  process.exit(143);
});
async function instrument(page, name) {
  page._w40Errors=[];
  page.on('console', m => {append(`${name}-console.jsonl`,{type:m.type(),text:m.text()});if(m.type()==='error')page._w40Errors.push(m.text());});
  page.on('pageerror', e => {append(`${name}-console.jsonl`,{type:'pageerror',text:String(e)});page._w40Errors.push(String(e));});
  await page.addInitScript(() => {
    window.w40PhoneInput = [];
    window.w40PhoneDOM = () => {
      const rect = document.querySelector('canvas')?.getBoundingClientRect();
      const v = window.visualViewport;
      const c = document.querySelector('canvas');
      return {url:location.href,userAgent:navigator.userAgent,maxTouchPoints:navigator.maxTouchPoints,scrollX,scrollY,document:{scrollWidth:document.documentElement.scrollWidth,scrollHeight:document.documentElement.scrollHeight,clientWidth:document.documentElement.clientWidth,clientHeight:document.documentElement.clientHeight},body:{scrollHeight:document.body?.scrollHeight,clientHeight:document.body?.clientHeight},visualViewport:v?{offsetLeft:v.offsetLeft,offsetTop:v.offsetTop,pageLeft:v.pageLeft,pageTop:v.pageTop,width:v.width,height:v.height,scale:v.scale}:null,canvas:c?{css:rect.toJSON(),backingWidth:c.width,backingHeight:c.height}:null,dpr:devicePixelRatio,innerWidth,innerHeight,safe:window.templeSafeArea,simulatedSafe:window.templeTestSafeArea||null};
    };
    for (const type of ['touchstart','touchmove','touchend','touchcancel','mousedown','mouseup','keydown','keyup']) {
      document.addEventListener(type,e => window.w40PhoneInput.push({type:e.type,isTrusted:e.isTrusted,time:performance.now(),key:e.key,touches:e.touches?.length,changed:[...(e.changedTouches||[])].map(t=>({id:t.identifier,x:t.clientX,y:t.clientY})),metrics:window.w40PhoneDOM()}),{capture:true});
    }
  });
}
async function state(page) {
  return page.evaluate(() => ({metrics:window.w40PhoneDOM?.(),hud:window.tw_hud_rects?.()||null,backup:window.w40BackupProof||null}));
}
function controls(s) {
  const source = s.hud?.controls ? s.hud : s.backup;
  const raw = source?.controls || [];
  const root = source?.root || source?.viewport || [s.metrics.canvas.backingWidth,s.metrics.canvas.backingHeight];
  const c = s.metrics.canvas.css;
  return raw.map(r => {
    const box=r.rect || [r.x,r.y,r.w,r.h];
    return {...r,x:c.x+box[0]*c.width/root[0],y:c.y+box[1]*c.height/root[1],w:box[2]*c.width/root[0],h:box[3]*c.height/root[1],units:'CSS px'};
  });
}
async function screenshot(page, label) {
  for (const fullPage of [false,true]) {
    const filename=`${label}-${fullPage?'full-page':'viewport'}.png`;
    await page.screenshot({path:path.join(output,filename),fullPage,scale:'device',timeout:120000});
    artifacts.push(filename);
  }
  const data=await state(page);
  data.controlsCSS=data.metrics?.canvas?controls(data):[];
  write(`${label}-state.json`,data);artifacts.push(`${label}-state.json`);
  return data;
}
async function tap(page,x,y,label) {
  append('phone-input-trace.jsonl',{action:'tap',x,y,label});
  const session=page._connection.toImpl(page).delegate._pageProxySession;
  await session.send('Input.dispatchTouchEvent',{type:'touchStart',touchPoints:[{x,y,id:31}]});
  await wait(75);
  await session.send('Input.dispatchTouchEvent',{type:'touchEnd',touchPoints:[{x,y,id:31}]});
  await wait(1300);
}
async function pressControl(page, predicate, label) {
  const c=controls(await state(page)).find(predicate);
  if (!c) return false;
  await tap(page,c.x+c.w/2,c.y+c.h/2,label||c.name||c.text);
  return true;
}
async function route(page,item,desktop=false) {
  await page.goto(`http://127.0.0.1:${port}/?w40_backup_probe=1`,{waitUntil:'domcontentloaded'});
  await page.locator('#loading').waitFor({state:'hidden',timeout:240000});
  await wait(1600);
  await screenshot(page,`${item.name}-01-title`);
  // Audited coordinates for this checkout's real title/briefing/loadout screens.
  const paths={
    '1426x1003-dpr2':[[1113,600],[1061,954],[1250,191],[873,622]],
    '844x390-dpr3':[[51,188],[76,354],[668,105],[210,224]],
    '956x440-dpr2':[[50,190],[570,405],[775,105],[200,273]],
    '390x844-dpr3':[[50,305],[75,805],[222,145],[160,615]]
  };
  const routeKey=desktop?'1426x1003-dpr2':item.name;
  for (const [i,p] of paths[routeKey].entries()) {
    if (desktop) {await page.mouse.click(...p);await wait(1500);}
    else await tap(page,...p,`route-${i+1}`);
    await wait(2500);
    const routeShot=`${item.name}-route-${i+1}.png`;
    await page.screenshot({path:path.join(output,routeShot),scale:'css',timeout:120000});
    artifacts.push(routeShot);
  }
  await screenshot(page,`${item.name}-02-loadout`);
  // Capture the actual troop equipment inspector; no direct game-state changes.
  if (item.width>=800) {
    const troop=item.width>1200?[470,848]:[530,item.height-165];
    if(desktop){await page.mouse.click(...troop);await wait(1000);}
    else await tap(page,...troop,'troop-loadout-inspector');
    await screenshot(page,`${item.name}-03-troop-gear`);
  }
  const deploy=item.width>1200?[1301,954]:item.width<500?[310,800]:[item.width-78,item.height-48];
  if(desktop){await page.mouse.click(...deploy);await wait(1300);}
  else await tap(page,...deploy,'deploy');
  await page.waitForFunction(() => Boolean(window.w40BackupProof || window.tw_hud_rects?.()),null,{timeout:90000});
  await page.waitForFunction(() => {
    const s=window.tw_hud_rects?.()||window.w40BackupProof;
    return s && !s.cinematic && !s.attackPending && !s.playingEnemyEvents && !s.inputBusy && !s.phaseBannerVisible && !s.phasePlateVisible;
  },null,{timeout:60000});
  await wait(2500);
  return screenshot(page,`${item.name}-04-battle-before-drag`);
}
function backupState(s) { return s.backup?.state || s.backup?.backup || null; }
function camera(s) { return s.backup?.camera || s.backup?.pivot || null; }
function actors(s) { return s.backup?.units || []; }
function tactic(s) {
  return {action:s.hud?.action??s.backup?.action,target:s.backup?.target,selected:s.hud?.selected??s.backup?.selected,turn:s.hud?.turn??s.backup?.turn,backup:backupState(s),units:actors(s).map(u=>({id:u.id,ap:u.ap,ammo:u.ammo,hp:u.hp,x:u.x,y:u.y,medpacs:u.medpacs,grenades:u.grenades,charges:u.charges}))};
}
function frameIssues(m) {
  const issues=[];
  if(m.scrollX!==0||m.scrollY!==0)issues.push('page scroll is nonzero');
  if(m.document.scrollHeight>m.document.clientHeight+1)issues.push('document taller than client viewport');
  if(m.document.scrollWidth>m.document.clientWidth+1)issues.push('document wider than client viewport');
  if(m.visualViewport?.offsetTop||m.visualViewport?.offsetLeft)issues.push('visual viewport offset is nonzero');
  const c=m.canvas?.css,v=m.visualViewport;
  if(c&&v&&(Math.abs(c.bottom-v.height)>1||Math.abs(c.right-v.width)>1||Math.abs(c.top)>1||Math.abs(c.left)>1))issues.push('canvas does not fill visual viewport (trailing band risk)');
  return issues;
}
async function nativeDrag(page,item,label) {
  const before=await state(page);
  const first=await page.evaluate(()=>window.w40PhoneInput.length);
  const w=page.viewportSize().width,h=page.viewportSize().height;
  const start={id:41,x:Math.round(w*.59),y:Math.round(h*.58)};
  const end={id:41,x:Math.round(w*.73),y:Math.round(h*.42)};
  const session=page._connection.toImpl(page).delegate._pageProxySession;
  if(!session?.send)throw Error('Pinned driver cannot provide trusted WebKit touch; physical iOS proof required');
  const path=[],pending=[];const began=Date.now();
  function send(type,p) {
    path.push({type,...p,elapsedMs:Date.now()-began});
    // FIFO protocol messages preserve contact order. Awaiting every acknowledgment
    // serializes on software-rendered frames and stretches a finger gesture.
    pending.push(session.send('Input.dispatchTouchEvent',{type,touchPoints:[p]}));
  }
  await send('touchStart',start);
  const samples=14,duration=420;
  for(let i=1;i<=samples;i++) {
    await wait(Math.max(0,began+duration*i/samples-Date.now()));
    await send('touchMove',{id:start.id,x:Math.round(start.x+(end.x-start.x)*i/samples),y:Math.round(start.y+(end.y-start.y)*i/samples)});
  }
  // End MUST contain final coordinates in WebKit. Empty touchPoints is not a release.
  await send('touchEnd',end);
  const durationMs=Date.now()-began;
  await Promise.all(pending);
  const deliveryMs=Date.now()-began;
  await wait(1000);
  const after=await screenshot(page,`${item.name}-${label}-after`);
  const trace=await page.evaluate(first=>window.w40PhoneInput.slice(first),first);
  const touches=trace.filter(e=>e.type.startsWith('touch'));
  const eventDurationMs=touches.length?touches.at(-1).time-touches[0].time:0;
  const touchMoves=touches.filter(e=>e.type==='touchmove').length;
  const trusted=touches.length>=16&&touches.every(e=>e.isTrusted);
  const beforeTactic=tactic(before),afterTactic=tactic(after);
  const unchanged=JSON.stringify(beforeTactic)===JSON.stringify(afterTactic);
  const camBefore=camera(before),camAfter=camera(after);
  const pan=camBefore!==null&&camAfter!==null&&JSON.stringify(camBefore)!==JSON.stringify(camAfter);
  const failures=[];
  if(!trusted)failures.push('native touch trace incomplete or untrusted');
  if(touchMoves<12)failures.push(`only ${touchMoves} native touchmove events`);
  if(durationMs<300||durationMs>600)failures.push(`dispatch duration ${durationMs}ms outside 300–600ms`);
  if(eventDurationMs<300||eventDurationMs>600)failures.push(`observed DOM touch duration ${eventDurationMs}ms outside 300–600ms`);
  if(!pan)failures.push(camBefore===null?'camera telemetry absent: intended pan effect unverified':'finger drag did not pan battle');
  if(!unchanged)failures.push('tactical state changed during drag');
  if(!backupState(before)||!backupState(after))failures.push('backup state absent: call preservation unverified');
  const frames=[before.metrics,...touches.map(e=>e.metrics),after.metrics];
  const frameFailures=[...new Set(frames.flatMap(frameIssues))];failures.push(...frameFailures);
  const result={label,simulatedSafeArea:before.metrics.simulatedSafe,nativeMethod:'page._connection.toImpl(page).delegate._pageProxySession.send(Input.dispatchTouchEvent)',playwright:version,durationMs,eventDurationMs,deliveryMs,path,trace,before,after,checks:{trusted,touchMoves,pan,unchanged,frameFailures},failures};
  write(`${item.name}-${label}-native-drag.json`,result);artifacts.push(`${item.name}-${label}-native-drag.json`);
  append('phone-input-trace.jsonl',{action:'native-finger-drag',case:item.name,label,path,durationMs,trusted,touchMoves});
  return result;
}
async function checkBackupUI(page,item) {
  let current=await state(page);
  const result={status:'unpassed',reason:'HUD helper picker and portrait caller badge not integrated in this checkout',before:current};
  // Select the troop through the real UI so its granted kit can be inspected.
  // Selection must not replace the scheduled caller.
  const callerBefore=backupState(current)?.caller_id;
  const directTroop=await pressControl(page,c=>/rhal/i.test(c.text||''),'select troop Rhal');
  if(!directTroop) {
    await pressControl(page,c=>c.name==='UnitNext','next squad member');
    await pressControl(page,c=>c.name==='UnitNext','next squad member');
  }
  result.troopState=await state(page);
  result.selectionPreservedCaller=callerBefore!==undefined && callerBefore===backupState(result.troopState)?.caller_id;
  // Open the real skill drawer when present. Never arm through JS or game injection.
  await pressControl(page,c=>c.text==='MORE'||c.name==='More','open skills');
  await screenshot(page,`${item.name}-07-backup-ui`);
  current=await state(page);
  result.controlsCSS=controls(current);
  const backupControl=result.controlsCSS.find(c=>c.ability==='backup'||c.name==='MoreAbility_backup'||/backup/i.test(c.name));
  result.backupControl=backupControl||null;
  result.helperControls=result.controlsCSS.filter(c=>/^BackupHelper|^W40BackupHelper/.test(c.name));
  result.badgeControls=result.controlsCSS.filter(c=>/BackupCaller|CallerBadge/i.test(c.name));
  // No automatic helper choice, proof-only state mutation, or invented UI success.
  result.nonDefaultHelperSelected=false;
  result.orderedCallerHelperResults=false;
  result.unchangedHelperAP=false;
  result.callerBadgeMoved=false;
  result.loadoutBasicKitVisible=false;
  result.battleKitAbilities=result.controlsCSS.filter(c=>/medpac|frag|grenade/i.test(c.ability+' '+c.text));
  result.after=await state(page);
  await pressControl(page,c=>c.name==='MoreBackToBattle','close skills');
  return result;
}
async function endTurnEvidence(page,item) {
  const before=await state(page);
  const oldTurn=tactic(before).turn;
  const end=controls(before).find(c=>c.name==='PhoneEndTurn'||c.text==='END TURN');
  if(!end)return {status:'unpassed',reason:'End Turn control missing',before};
  await tap(page,end.x+end.w/2,end.y+end.h/2,'end turn');
  const prompted=await state(page);
  const phase=prompted.hud?.phase||prompted.backup?.phase;
  if(tactic(prompted).turn===oldTurn && phase==='player' && !(prompted.hud?.playingEnemyEvents||prompted.backup?.playingEnemyEvents)) {
    await tap(page,end.x+end.w/2,end.y+end.h/2,'confirm end turn');
  }
  const advanced=await page.waitForFunction(old=>{
    const s=window.tw_hud_rects?.()||window.w40BackupProof;
    return s&&s.turn>old&&!s.playingEnemyEvents&&!s.cinematic&&!s.attackPending;
  },oldTurn,{timeout:60000}).then(()=>true).catch(()=>false);
  await wait(1200);
  const after=await screenshot(page,`${item.name}-08-next-player-turn`);
  return {status:advanced?'engine state observed; portrait badge still unpassed':'unpassed',before,prompted,after,advanced,
    turnDelta:tactic(after).turn-oldTurn,callerBefore:backupState(before)?.caller_id,callerAfter:backupState(after)?.caller_id};
}
async function runCase(item) {
  const context=await browser.newContext({viewport:{width:item.width,height:item.height},deviceScaleFactor:item.dpr,isMobile:true,hasTouch:true,userAgent:ua});
  const page=await context.newPage();await instrument(page,item.name);
  const result={name:item.name,required:!!item.required,viewport:{width:item.width,height:item.height},dpr:item.dpr,isMobile:true,hasTouch:true,userAgent:ua,failures:[]};
  try {
    const initial=await route(page,item);
    result.initial=initial;
    const measured=controls(initial);
    result.measuredControls=measured;
    result.smallTargets=measured.filter(c=>!c.disabled&&(c.w<44||c.h<44));
    result.targetMeasurementUnits='CSS px';
    if(result.smallTargets.length)result.failures.push(`${result.smallTargets.length} visible controls below 44 CSS px`);
    result.normalDrag=await nativeDrag(page,item,'05-normal');
    result.failures.push(...result.normalDrag.failures);
    // All four insets are deliberately nonzero. This is a simulation, not iOS hardware evidence.
    const safe={top:24,right:16,bottom:34,left:20};
    await page.evaluate(safe=>{window.templeTestSafeArea=safe;window.tw_refresh_viewport?.();},safe);await wait(1600);
    const safeState=await screenshot(page,`${item.name}-06-simulated-safe-before`);
    result.safeControlsOutside=controls(safeState).filter(c=>c.x<safe.left||c.y<safe.top||c.x+c.w>item.width-safe.right||c.y+c.h>item.height-safe.bottom);
    if(result.safeControlsOutside.length)result.failures.push(`${result.safeControlsOutside.length} controls outside simulated safe insets`);
    result.safeDrag=await nativeDrag(page,item,'06-simulated-safe');
    result.failures.push(...result.safeDrag.failures.map(f=>'safe simulation: '+f));
    await page.evaluate(()=>{window.templeTestSafeArea={};window.tw_refresh_viewport?.();});await wait(800);
    result.backupUI=await checkBackupUI(page,item);
    result.failures.push(result.backupUI.reason);
    result.endTurn=await endTurnEvidence(page,item);
    const beforeResize=await state(page);
    await page.setViewportSize({width:item.height,height:item.width});await wait(1800);
    const afterResize=await screenshot(page,`${item.name}-08-live-orientation`);
    result.liveResize={before:beforeResize,after:afterResize,failures:frameIssues(afterResize.metrics)};
    result.failures.push(...result.liveResize.failures.map(f=>'orientation: '+f));
  } catch(e) {
    result.failures.push(String(e));
    await screenshot(page,`${item.name}-failure`).catch(()=>{});
  } finally {
    write(`${item.name}-input-events.json`,await page.evaluate(()=>window.w40PhoneInput||[]).catch(()=>[]));
    artifacts.push(`${item.name}-input-events.json`,`${item.name}-console.jsonl`);
    result.consoleErrors=page._w40Errors;
    if(result.consoleErrors.length)result.failures.push(`${result.consoleErrors.length} console/page errors (see evidence)`);
    await context.close();
  }
  results.push(result);write('phone-measurements.json',results);
  console.log(JSON.stringify({name:result.name,failures:result.failures}));
}
async function desktopSmoke() {
  const item={name:'desktop-smoke',width:1426,height:1003,dpr:1};
  const context=await browser.newContext({viewport:{width:item.width,height:item.height},deviceScaleFactor:1,isMobile:false,hasTouch:false});
  const page=await context.newPage();await instrument(page,item.name);
  const result={name:item.name,failures:[]};
  try {
    await route(page,item,true);
    const before=await state(page);
    await page.keyboard.press('Tab');await wait(1200);
    const afterTab=await state(page);
    await page.keyboard.press('q');await wait(1200);
    const afterRotate=await state(page);
    const next=controls(afterRotate).find(c=>/Next|next/i.test(c.name+' '+c.text));
    if(next){await page.mouse.click(next.x+next.w/2,next.y+next.h/2);await wait(1000);}
    else{await page.mouse.move(700,500);await page.mouse.down({button:'right'});await page.mouse.move(760,520,{steps:8});await page.mouse.up({button:'right'});await wait(800);}
    const afterMouse=await screenshot(page,'desktop-smoke-final');
    result.before=before;result.afterTab=afterTab;result.afterRotate=afterRotate;result.afterMouse=afterMouse;
    result.keyboardSelectedChanged=tactic(before).selected!==tactic(afterTab).selected;
    result.keyboardCameraChanged=JSON.stringify(afterTab.backup?.camera_position)!==JSON.stringify(afterRotate.backup?.camera_position);
    result.mouseChanged=JSON.stringify(afterRotate.backup?.camera_position)!==JSON.stringify(afterMouse.backup?.camera_position)||tactic(afterRotate).selected!==tactic(afterMouse).selected;
    if(!result.keyboardSelectedChanged)result.failures.push('Tab selection not verified');
    if(!result.keyboardCameraChanged)result.failures.push('Q rotation not verified');
    if(!result.mouseChanged)result.failures.push('mouse control change not verified');
  }catch(e){result.failures.push(String(e));await screenshot(page,'desktop-smoke-failure').catch(()=>{});}
  write('desktop-smoke.json',result);await context.close();results.push(result);
}
function artifactInventory() {
  const names=fs.readdirSync(output).filter(name=>name!=='phone-artifacts.json'&&/^(?:phone-|desktop-|native-driver-|1426x1003-|844x390-|956x440-|390x844-|PHONE-PROOF)/.test(name)&&fs.statSync(path.join(output,name)).isFile()).sort();
  const files=names.map(name=>{
    const filename=path.join(output,name),bytes=fs.readFileSync(filename);
    const entry={name,bytes:bytes.length,sha256:crypto.createHash('sha256').update(bytes).digest('hex')};
    if(name.endsWith('.png')) {
      entry.pixelWidth=bytes.readUInt32BE(16);entry.pixelHeight=bytes.readUInt32BE(20);
      entry.kind=name.includes('-full-page')?'full-page PNG':name.includes('-viewport')?'viewport PNG':'route PNG';
      entry.screenshotScale=name.includes('-route-')?'CSS':'device';
      const item=cases.find(c=>name.startsWith(c.name));
      if(item){entry.dpr=item.dpr;entry.cssViewport=name.includes('live-orientation')?[item.height,item.width]:[item.width,item.height];}
      else if(name.startsWith('desktop-')){entry.dpr=1;entry.cssViewport=[1426,1003];}
    }else if(name.endsWith('-state.json'))entry.kind='rectangles and runtime state';
    else if(/native-drag|input-events|input-trace/.test(name))entry.kind='input trace and metrics';
    else if(/identity|export-source/.test(name))entry.kind='build/runtime identity';
    else if(/console/.test(name))entry.kind='console';
    else if(name.endsWith('.md'))entry.kind='notes';
    else entry.kind='log or measurement';
    return entry;
  });
  write('phone-artifacts.json',{schema:1,generatedAt:new Date().toISOString(),root:output,engineCommit:git(['rev-parse','HEAD']),finalHarnessSHA256:hash(__filename),files,acceptanceIncomplete:true,requiredMissing:['HUD non-default helper selection','ordered caller/helper results through HUD with helper AP unchanged','caller portrait badge moves at turn boundary','LOADOUT basic kit display'],note:'Linux WebKit emulation. Safe insets are simulated. Diagnostic subdirectories are excluded. See PHONE-PROOF.md for measured failures and execution identities.'});
}
if(process.argv.includes('--manifest-only')) {artifactInventory();process.exit(0);}
(async()=>{
  if(!process.argv.includes('--no-build')) {
    const buildLog=fs.openSync(path.join(output,'phone-export.log'),'w');
    try{execFileSync('env',['-u','XDG_DATA_HOME','./tools/web/export_web.sh'],{cwd:repo,stdio:['ignore',buildLog,buildLog],timeout:600000});}
    finally{fs.closeSync(buildLog);}
  }
  const build=['index.html','index.js','index.wasm','index.pck'].map(name=>({name,sha256:hash(path.join(repo,'build/web',name)),size:fs.statSync(path.join(repo,'build/web',name)).size}));
  const identity={at:new Date().toISOString(),repo,branch:git(['branch','--show-current']),commit:git(['rev-parse','HEAD']),dirty:git(['status','--short']),build,playwright:version,pinnedPlaywright:pinnedVersion,webkitExecutable:webkit.executablePath(),url:`http://127.0.0.1:${port}/`,sourceHarnessSHA256:hash(__filename),host:'Linux WebKit automation; not physical iOS'};
  write(desktopOnly?'desktop-build-identity.json':'phone-build-identity.json',identity);
  const serverLog=fs.openSync(path.join(output,'phone-server.log'),'a');
  server=spawn('python3',['-m','http.server',String(port),'--bind','127.0.0.1'],{cwd:path.join(repo,'build/web'),stdio:['ignore',serverLog,serverLog]});
  await wait(500);
  if(server.exitCode!==null)throw Error(`Own build server failed (port ${port})`);
  browser=await webkit.launch({headless:true});identity.browserVersion=browser.version();write(desktopOnly?'desktop-build-identity.json':'phone-build-identity.json',identity);
  if(!desktopOnly)for(const item of cases.filter(c=>!only||c.name===only))await runCase(item);
  if(!only||desktopOnly)await desktopSmoke();
})().catch(e=>{results.push({name:'harness',failures:[String(e),e.stack]});console.error(e);process.exitCode=1;}).finally(async()=>{
  write('phone-measurements.json',results);
  artifactInventory();
  if(browser)await browser.close();if(server)server.kill();
  if(results.some(r=>r.failures?.length))process.exitCode=1;
});
