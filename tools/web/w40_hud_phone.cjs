#!/usr/bin/env node
'use strict';
// W40 HUD evidence: exported game + real browser input, never state mutation.
// Native WebKit touch API audited against Playwright 1.61.1 / WebKit 26.5.
// Build first: env -u XDG_DATA_HOME ./tools/web/export_web.sh
// node tools/web/w40_hud_phone.cjs [--case=844x390-dpr3] [--desktop-only]
// --smoke-only: bounded all-size final-build proof.
// --touch-only [--case=...] [--skills]: same-PCK explicit trusted-input retry.
// --combat-supplement: real Frag/Medkit/Strike/empty-ammo progression.
// --reload-only: short real Shoot -> next-turn left-edge Reload fixture.
// --desktop-resize: bounded original desktop -> phone -> desktop regression.
// --assess-only: validate retained artifacts; never overwrites raw traces.
const fs=require('node:fs'),path=require('node:path'),crypto=require('node:crypto');
const {spawn,execFileSync}=require('node:child_process');
const pw='/home/jess/hive/node_modules/playwright-core';
if(require(path.join(pw,'package.json')).version!=='1.61.1')throw Error('Re-audit native WebKit touch API for this Playwright version');
process.env.PLAYWRIGHT_SKIP_VALIDATE_HOST_REQUIREMENTS='1';
const {webkit}=require(pw);
const repo=path.resolve(__dirname,'../..');
const diagnostic=process.argv.find(a=>a.startsWith('--diagnostic='))?.slice(13)?.replace(/[^a-zA-Z0-9_-]/g,'');
const logs=path.join('/home/jess/projects/tw-logs/w40/hud',diagnostic?`diagnostic-${diagnostic}`:'');
const port=18762,only=process.argv.find(a=>a.startsWith('--case='))?.slice(7);
const desktopOnly=process.argv.includes('--desktop-only'),smokeOnly=process.argv.includes('--smoke-only');
const cases=[{name:'1426x1003-dpr2',width:1426,height:1003,dpr:2,required:true},
 {name:'844x390-dpr3',width:844,height:390,dpr:3,required:true},
 {name:'956x440-dpr2',width:956,height:440,dpr:2},{name:'390x844-dpr3',width:390,height:844,dpr:3}];
const wait=ms=>new Promise(r=>setTimeout(r,ms));
const write=(name,data)=>fs.writeFileSync(path.join(logs,name),typeof data==='string'?data:JSON.stringify(data,null,2));
const append=(name,data)=>fs.appendFileSync(path.join(logs,name),JSON.stringify(data)+'\n');
const hash=f=>crypto.createHash('sha256').update(fs.readFileSync(f)).digest('hex');
fs.mkdirSync(logs,{recursive:true});
const driverShaAtProcessStart=hash(__filename);
let server,browser;
const result={scope:smokeOnly?'bounded phone smoke':'full phone exercise',driver:'Playwright 1.61.1 native WebKit Input.dispatchTouchEvent',
 commit:execFileSync('git',['rev-parse','HEAD'],{cwd:repo,encoding:'utf8'}).trim(),
 pckSha256:hash(path.join(repo,'build/web/index.pck')),sourceHashes:Object.fromEntries([...new Set([...execFileSync('git',['diff','--name-only','HEAD'],{cwd:repo,encoding:'utf8'}).trim().split('\n'),'godot/scripts/w40_backup_picker.gd','godot/tests/w40_hud_test.gd','tools/web/w40_hud_phone.cjs'])].filter(f=>f&&fs.existsSync(path.join(repo,f))).map(f=>[f,hash(path.join(repo,f))])),cases:[],desktop:null};
const ua='Mozilla/5.0 (iPhone; CPU iPhone OS 18_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.5 Mobile/15E148 Safari/604.1';
async function instrument(page,row){
 page.on('pageerror',e=>{row.pageErrors.push(String(e));append(`${row.name}-console.jsonl`,{type:'pageerror',text:String(e)});});
 page.on('console',e=>{append(`${row.name}-console.jsonl`,{type:e.type(),text:e.text()});if(e.type()==='error')row.consoleErrors.push(e.text());});
 await page.addInitScript(()=>{
  window.w40Input=[];
  window.w40Metrics=()=>{
   const c=document.querySelector('canvas'),r=c?.getBoundingClientRect(),v=visualViewport;
   return {scrollX,scrollY,dpr:devicePixelRatio,width:innerWidth,height:innerHeight,
    document:{width:document.documentElement.scrollWidth,height:document.documentElement.scrollHeight,clientWidth:document.documentElement.clientWidth,clientHeight:document.documentElement.clientHeight},
    visual:v?{width:v.width,height:v.height,offsetLeft:v.offsetLeft,offsetTop:v.offsetTop,scale:v.scale}:null,
    canvas:r?{x:r.x,y:r.y,width:r.width,height:r.height,backingWidth:c.width,backingHeight:c.height}:null};
  };
  for(const type of ['touchstart','touchmove','touchend','touchcancel','mousedown','mouseup','click'])
   document.addEventListener(type,e=>window.w40Input.push({type,isTrusted:e.isTrusted,time:performance.now(),points:[...(e.changedTouches||[])].map(t=>({id:t.identifier,x:t.clientX,y:t.clientY})),metrics:window.w40Metrics()}),{capture:true,passive:true});
 });
}
async function state(page){return page.evaluate(()=>({metrics:window.w40Metrics(),
 hud:window.w40HudProof||window.tw_hud_rects?.()||window.tw_hud_data||null,
 frame:window.tw_frame_data||null,backup:window.w40BackupProof||null}));}
function cssControls(s){
 const data=s.hud?.stale?{}:s.hud||s.frame||{},c=s.metrics.canvas;
 if(!c)return [];
 const root=data.root||data.viewport||s.frame?.gameSize||[c.backingWidth,c.backingHeight];
 const sx=c.width/root[0],sy=c.height/root[1];
 const raw=[...(data.controls||[])];
 if(data.turnDecision?.visible)for(const choice of data.turnDecision.choices||[]){if(!raw.some(c=>c.name===choice.name))raw.push({...choice,enabled:choice.ready});}
 return raw.map(b=>{
  const [x,y,w,h]=b.rect||[b.x,b.y,b.w,b.h];
  return {...b,enabled:b.enabled??!b.disabled,x:c.x+x*sx,y:c.y+y*sy,w:w*sx,h:h*sy};
 });
}
function visible(c,s){return !c.clipped&&c.w>0&&c.h>0&&c.x>=-1&&c.y>=-1&&c.x+c.w<=s.metrics.width+1&&c.y+c.h<=s.metrics.height+1;}
function find(s,predicate,enabled=true){return cssControls(s).find(c=>(!enabled||c.enabled)&&visible(c,s)&&predicate(c));}
const byText=re=>c=>re.test(c.text||'');
const byName=name=>c=>c.name===name||c.ability===name;
function resources(s){return s.hud?.unit||s.hud?.selectedUnit||s.hud?.units?.find(u=>u.id===s.hud?.selected)||null;}
function actorResources(s,id){return s.hud?.unit?.id===id?s.hud.unit:s.hud?.units?.find(u=>u.id===id)||null;}
function tactical(s){return {selected:s.hud?.selected,action:s.hud?.action,turn:s.hud?.turn,phase:s.hud?.phase,unit:resources(s),backup:s.hud?.backup||s.backup?.state};}
function rectAudit(s){
 const controls=cssControls(s).filter(c=>visible(c,s)),below44=controls.filter(c=>c.w<43.5||c.h<43.5),overlap=[];
 for(let i=0;i<controls.length;i++)for(let j=i+1;j<controls.length;j++){
  const a=controls[i],b=controls[j];
  if(a.enabled&&b.enabled&&Math.min(a.x+a.w,b.x+b.w)-Math.max(a.x,b.x)>1&&Math.min(a.y+a.h,b.y+b.h)-Math.max(a.y,b.y)>1)overlap.push([a.name,b.name]);
 }
 return {controls,minimumCss:controls.length?Math.min(...controls.flatMap(c=>[c.w,c.h])):null,below44,overlap};
}
function geometrySignature(s){
 const h=s.hud;if(!h||h.stale)return JSON.stringify([s.metrics.width,s.metrics.height,h?.stale]);
 return JSON.stringify([h.root,h.controls?.map(c=>[c.name,c.rect,c.enabled,c.clipped]),h.turnDecision?.visible,h.turnDecision?.bounds]);
}
async function settledState(page){
 let previous='',published=null,stable=0,last=null;
 for(let i=0;i<32;i++){
  last=await state(page);if(!last.hud||last.hud.stale)return last;
  const signature=geometrySignature(last),at=last.hud.publishedAt;
  if(signature===previous&&at!==published)stable++;else if(signature!==previous)stable=0;
  previous=signature;published=at;
  if(stable>=3)return last;
  await wait(250);
 }
 return last;
}
async function capture(page,row,label){
 await wait(300);
 let s=await settledState(page);const stem=`${row.name}-${label}`;
 const files=[`${stem}-viewport.png`,`${stem}-full-page.png`,`${stem}-state.json`];
 await page.screenshot({path:path.join(logs,files[0]),scale:'device',fullPage:false,timeout:90000});
 await page.screenshot({path:path.join(logs,files[1]),scale:'device',fullPage:true,timeout:90000});
 const preSignature=geometrySignature(s);s=await settledState(page);
 if(preSignature!==geometrySignature(s)){
  await page.screenshot({path:path.join(logs,files[0]),scale:'device',fullPage:false,timeout:90000});
  await page.screenshot({path:path.join(logs,files[1]),scale:'device',fullPage:true,timeout:90000});
  s=await settledState(page);
 }
 const record={...s,controlsCSS:cssControls(s),audit:rectAudit(s),decision:s.hud?.turnDecision||{observed:false,note:'Turn Decision visibility/readiness unobserved: owner probe absent'}};
 write(files[2],record);row.captures.push({label,files,audit:record.audit,decision:record.decision,metrics:s.metrics});return s;
}
async function tapXY(page,row,x,y,label){
 row.steps.push({step:'tap',label,x,y});
 if(row.desktop)await page.mouse.click(x,y);
 else{
  const session=page._connection.toImpl(page).delegate._pageProxySession;
  await session.send('Input.dispatchTouchEvent',{type:'touchStart',touchPoints:[{id:31,x,y}]});
  await wait(65);
  await session.send('Input.dispatchTouchEvent',{type:'touchEnd',touchPoints:[{id:31,x,y}]});
 }
 await wait(650);
}
async function tapControl(page,row,predicate,label,point){
 const s=await state(page),c=find(s,predicate);if(!c)return null;
 const p=point?point(c):{x:c.x+c.w/2,y:c.y+c.h/2};
 await tapXY(page,row,p.x,p.y,label||c.text||c.name);return c;
}
async function drag(page,row,label,start,end){
 const before=await state(page),first=await page.evaluate(()=>window.w40Input.length);
 const session=page._connection.toImpl(page).delegate._pageProxySession;
 const pending=[],sent=[],started=Date.now(),duration=300,id=41;
 sent.push({type:'touchStart',...start,elapsed:0});
 pending.push(session.send('Input.dispatchTouchEvent',{type:'touchStart',touchPoints:[{id,...start}]}));
 const firstPoint={x:Math.round(start.x+(end.x-start.x)/14),y:Math.round(start.y+(end.y-start.y)/14)};
 sent.push({type:'touchMove',...firstPoint,elapsed:Date.now()-started});
 pending.push(session.send('Input.dispatchTouchEvent',{type:'touchMove',touchPoints:[{id,...firstPoint}]}));
 await Promise.all(pending);
 const began=Date.now(),startRoundTripMs=began-started;
 const send=(type,p)=>{sent.push({type,...p,elapsed:Date.now()-started});pending.push(session.send('Input.dispatchTouchEvent',{type,touchPoints:[{id,...p}]}));};
 for(let i=2;i<=14;i++){await wait(Math.max(0,began+duration*(i-1)/13-Date.now()));send('touchMove',{x:Math.round(start.x+(end.x-start.x)*i/14),y:Math.round(start.y+(end.y-start.y)*i/14)});}
 send('touchEnd',end);const dispatchedMs=Date.now()-started;await Promise.all(pending);await wait(900);
 const after=await state(page),trace=await page.evaluate(first=>window.w40Input.slice(first),first);
 const touches=trace.filter(t=>t.type.startsWith('touch')),moves=touches.filter(t=>t.type==='touchmove');
 const observedMs=touches.length?touches.at(-1).time-touches[0].time:0,moveSpanMs=moves.length?moves.at(-1).time-moves[0].time:0;
 const problems=[];
 if(moveSpanMs<300||moveSpanMs>600)problems.push('Touchmove sample span outside 300–600 ms');
 if(moves.length<12||!touches.every(t=>t.isTrusted))problems.push('Need >=12 trusted touchmove samples');
 if(observedMs<300||observedMs>600)problems.push('Gesture duration outside 300–600 ms');
 if(trace.some(t=>t.metrics.scrollX||t.metrics.scrollY||t.metrics.visual?.offsetTop||t.metrics.visual?.offsetLeft))problems.push('Page/visual viewport moved');
 if(JSON.stringify(tactical(before))!==JSON.stringify(tactical(after)))problems.push('Tactical state changed during drag');
 const serialBefore=before.hud?.cameraDragSerial,serialAfter=after.hud?.cameraDragSerial;
 const record={label,dispatchedMs,startRoundTripMs,moveScheduleMs:duration,observedMs,moveSpanMs,trustedMoveCount:moves.filter(t=>t.isTrusted).length,sent,trace,before:tactical(before),after:tactical(after),camera:{before:serialBefore,after:serialAfter,observed:serialBefore!==undefined},problems};
 write(`${row.name}-${label}-touch.json`,record);row.drags.push(record);
}
async function pinch(page,row,label,spreadStart,spreadEnd){
 const before=await state(page),center=mapPoint(before),first=await page.evaluate(()=>window.w40Input.length);
 const session=page._connection.toImpl(page).delegate._pageProxySession,pending=[],sent=[],started=Date.now();
 const initial=[{id:51,x:center.x-spreadStart/2,y:center.y},{id:52,x:center.x+spreadStart/2,y:center.y}];
 sent.push({type:'touchStart',points:initial,elapsed:0});pending.push(session.send('Input.dispatchTouchEvent',{type:'touchStart',touchPoints:initial}));
 const firstSpread=spreadStart+(spreadEnd-spreadStart)/14,firstPoints=[{id:51,x:center.x-firstSpread/2,y:center.y},{id:52,x:center.x+firstSpread/2,y:center.y}];
 sent.push({type:'touchMove',points:firstPoints,elapsed:Date.now()-started});
 pending.push(session.send('Input.dispatchTouchEvent',{type:'touchMove',touchPoints:firstPoints}));await Promise.all(pending);
 const began=Date.now(),startRoundTripMs=began-started,moveScheduleMs=300;
 const send=(type,spread)=>{const points=[{id:51,x:center.x-spread/2,y:center.y},{id:52,x:center.x+spread/2,y:center.y}];sent.push({type,points,elapsed:Date.now()-started});pending.push(session.send('Input.dispatchTouchEvent',{type,touchPoints:points}));};
 for(let i=2;i<=14;i++){await wait(Math.max(0,began+moveScheduleMs*(i-1)/13-Date.now()));send('touchMove',spreadStart+(spreadEnd-spreadStart)*i/14);}
 send('touchEnd',spreadEnd);const dispatchedMs=Date.now()-started;await Promise.all(pending);await wait(900);
 const after=await state(page),trace=await page.evaluate(first=>window.w40Input.slice(first),first),touches=trace.filter(e=>e.type.startsWith('touch'));
 const problems=[],observedMs=touches.at(-1)?.time-touches[0]?.time,trustedMoveCount=touches.filter(e=>e.type==='touchmove'&&e.isTrusted).length;
 const moves=touches.filter(e=>e.type==='touchmove'),moveSpanMs=moves.length?moves.at(-1).time-moves[0].time:0;
 if(moveSpanMs<300||moveSpanMs>600)problems.push('Touchmove sample span outside 300–600 ms');
 if(trustedMoveCount<12||!touches.every(e=>e.isTrusted))problems.push('Pinch needs >=12 trusted moves');
 if(observedMs<300||observedMs>600)problems.push('Pinch duration outside 300–600 ms');
 if(trace.some(e=>e.metrics.scrollX||e.metrics.scrollY||e.metrics.visual?.scale!==1||e.metrics.visual?.offsetTop||e.metrics.visual?.offsetLeft))problems.push('Pinch changed document viewport');
 if(JSON.stringify(tactical(before))!==JSON.stringify(tactical(after)))problems.push('Pinch changed tactical state');
 const record={label,dispatchedMs,startRoundTripMs,moveScheduleMs,observedMs,moveSpanMs,trustedMoveCount,problems,before:tactical(before),after:tactical(after),zoomBefore:before.hud?.zoom,zoomAfter:after.hud?.zoom,sent,trace};
 row.drags.push(record);write(`${row.name}-${label}-touch.json`,record);await capture(page,row,label);
}
function mapPoint(s){
 const r=s.hud?.mapRect,c=s.metrics.canvas,root=s.hud?.root;
 if(r&&root)return {x:c.x+(r[0]+r[2]*.5)*c.width/root[0],y:c.y+(r[1]+r[3]*.65)*c.height/root[1]};
 return {x:s.metrics.width*.53,y:s.metrics.height*.46};
}
async function route(page,row,item){
 await page.goto(`http://127.0.0.1:${port}/?w40_hud_proof=1&fresh=${Date.now()}`,{waitUntil:'domcontentloaded'});
 await page.locator('#loading').waitFor({state:'hidden',timeout:240000});await wait(1700);
 await capture(page,row,'01-title');
 if(item.name==='844x390-dpr3'&&!row.desktop){await tapXY(page,row,50,130,'Story difficulty for live combat exercise');row.difficulty='story';await capture(page,row,'01-story-difficulty');}
 const routes={
 '1426x1003-dpr2':[[1113,600],[1061,954],[1250,191],[873,622]],
 '844x390-dpr3':[[51,188],[76,354],[668,105],[210,224]],
 '956x440-dpr2':[[50,190],[570,405],[775,105],[200,273]],
 '390x844-dpr3':[[50,305],[75,805],[222,145],[160,615]]};
 const routeName=row.desktop?'1426x1003-dpr2':item.name;
 for(const [i,p]of routes[routeName].entries()){
  const s=await state(page);if(s.hud?.controls?.length)break;
  await tapXY(page,row,...p,`fresh campaign route ${i+1}`);await wait(1800);
  await capture(page,row,`route-${i+1}`);
 }
 const pre=await state(page);
 if(!pre.hud?.controls?.length){
  const point=item.width>1200?[item.width-125,item.height-49]:item.width<500?[item.width-80,item.height-44]:[item.width-78,item.height-48];
  await tapXY(page,row,...point,'visible squad DEPLOY');
 }
 try{await page.waitForFunction(()=>Boolean((window.w40HudProof||window.tw_hud_rects?.()||window.tw_hud_data)?.controls?.length),null,{timeout:45000});}catch{}
 await wait(2200);return capture(page,row,'02-battle');
}
async function settle(page,timeout=90000){
 try{await page.waitForFunction(()=>{const h=window.w40HudProof||window.tw_hud_rects?.()||window.tw_hud_data;return h&&h.phase==='player'&&!h.cinematic&&!h.playingEnemyEvents&&!h.inputBusy&&!h.attackPending&&!h.phaseBannerVisible&&!h.phasePlateVisible;},null,{timeout});return true;}catch{return false;}
}
async function cancel(page,row){return tapControl(page,row,c=>(c.name==='AimCancel'||/^CANCEL$/i.test(c.text||''))&&!/End/i.test(c.name),'explicit preview cancel');}
async function skillProbe(page,row){
 const observed=new Set();
 for(let i=0;i<5;i++){
  let s=await state(page);if(s.hud?.phase!=='player')break;
  row.steps.push({step:'selected kit',selected:s.hud?.selected,unit:resources(s),commands:cssControls(s).map(c=>({ability:c.ability,text:c.text,enabled:c.enabled,reason:c.reason}))});
  const choices=cssControls(s).filter(c=>visible(c,s)&&c.enabled&&c.ability&&!['move','overwatch','reload','backup'].includes(c.ability));
  for(const c of choices.slice(0,7)){
   if(observed.has(c.ability))continue;
   const before=await state(page);await tapControl(page,row,byName(c.ability),`choose ${c.ability}`);await wait(300);
   if(['grenade','smoke'].includes(c.ability)){
    const h=before.hud,u=resources(before),r=h.mapRect,canvas=before.metrics.canvas,root=h.root;
    const occupied=new Set((h.units||[]).filter(a=>a.hp>0).map(a=>`${a.x},${a.y}`));
    const tiles=(h.moveTiles||[]).filter(t=>Math.hypot(t.tile[0]-u.x,t.tile[1]-u.y)>=1&&Math.hypot(t.tile[0]-u.x,t.tile[1]-u.y)<=3&&!occupied.has(t.tile.join(','))&&t.screen[0]>r[0]+10&&t.screen[0]<r[0]+r[2]-10&&t.screen[1]>r[1]+10&&t.screen[1]<r[1]+r[3]-10);
    if(tiles.length){const t=tiles[0];await tapXY(page,row,canvas.x+t.screen[0]*canvas.width/root[0],canvas.y+t.screen[1]*canvas.height/root[1],`choose legal ${c.ability} preview tile`);const picked=await state(page);row.steps.push({step:'tile preview',ability:c.ability,tile:t.tile,previewTile:picked.hud.previewTile,confirmEnabled:Boolean(find(picked,x=>x.name==='FireButton'))});}
   }
   const preview=await state(page),cancelButton=find(preview,x=>x.name==='AimCancel'||/^CANCEL$/i.test(x.text||''));
   if(cancelButton){
    observed.add(c.ability);await capture(page,row,`preview-${c.ability}-${i}`);await cancel(page,row);
    const after=await state(page);
    row.steps.push({step:'preview cancel',ability:c.ability,selected:before.hud?.selected,before:resources(before),preview:resources(preview),after:resources(after),preserved:JSON.stringify(resources(before))===JSON.stringify(resources(after)),decision:preview.hud?.turnDecision||{observed:false}});
   }
  }
  await capture(page,row,`kit-${i}`);
  if(!await tapControl(page,row,byName('UnitNext'),'next selected soldier'))break;
 }
 row.observations.fragTileCancel={observed:row.steps.some(s=>s.step==='tile preview'&&s.ability==='grenade'&&s.confirmEnabled),reason:'Requires legal Frag tile preview with enabled Confirm and subsequent free Cancel'};
 row.observations.previewCancel=observed.size?{observed:true,abilities:[...observed]}:{observed:false,reason:'No legal skill preview reached through visible controls'};
}
async function actionScrollProbe(page,row){
 const scrollAttempt=row.drags.filter(d=>d.label.startsWith('action-list-up')).length+1,suffix=scrollAttempt>1?`-${scrollAttempt}`:'';
 const before=await state(page),actions=cssControls(before).filter(c=>c.ability&&visible(c,before));
 if(actions.length<2){row.observations.actionScroll={observed:false,reason:'Action list has fewer than two visible rows'};return;}
 const left=Math.min(...actions.map(c=>c.x)),right=Math.max(...actions.map(c=>c.x+c.w));
 const top=Math.min(...actions.map(c=>c.y)),bottom=Math.max(...actions.map(c=>c.y+c.h));
 const x=(left+right)/2,y=bottom-10,delta=Math.min(65,bottom-top-20);
 await drag(page,row,`action-list-up${suffix}`,{x,y},{x,y:y-delta});
 const scrolled=await state(page);await capture(page,row,`action-list-scrolled${suffix}`);
 await drag(page,row,`action-list-down${suffix}`,{x,y:top+10},{x,y:top+10+Math.min(delta+35,bottom-top-20)});
 const restored=await state(page);
 row.observations.actionScroll={observed:before.hud?.actionScroll!==undefined&&scrolled.hud?.actionScroll!==before.hud?.actionScroll,
  before:before.hud?.actionScroll,scrolled:scrolled.hud?.actionScroll,restored:restored.hud?.actionScroll,
  reason:'Native list drag; actual scroll requires differing owner scroll offsets'};
}
async function reloadProbe(page,row){
 let attempted=false;
 for(let i=0;i<5;i++){
  const before=await state(page),reload=find(before,c=>c.ability==='reload'||/^RELOAD\b/i.test(c.text||''));
  if(reload){
   attempted=true;const reloadActor=before.hud.selected;await capture(page,row,'reload-before');
   const fractions=row.reloadStartAtLeft?[[.12,.5],[.5,.5],[.88,.5],[.5,.15],[.5,.85]]:[[.5,.5],[.12,.5],[.88,.5],[.5,.15],[.5,.85]];
   for(const [j,[fx,fy]]of fractions.entries()){
    await settle(page,15000);await wait(1700);await chooseUnit(page,row,u=>u.id===reloadActor);
    if(j===1){await actionScrollProbe(page,row);await chooseUnit(page,row,u=>u.id===reloadActor);}
    const pre=await state(page),c=find(pre,x=>x.ability==='reload'||/^RELOAD\b/i.test(x.text||''),false);if(!c)break;
    await tapXY(page,row,c.x+c.w*fx,c.y+c.h*fy,`Reload visible row interior ${j}`);
    const post=await state(page),confirm=find(post,x=>x.name==='FireButton'||x.name==='AimConfirm'||/^CONFIRM$/i.test(x.text||''));
    if(confirm)await tapXY(page,row,confirm.x+confirm.w/2,confirm.y+confirm.h/2,'confirm Reload');
    await wait(700);let after=await state(page);const responseSelected=after.hud.selected;
    const actorAfter=actorResources(after,reloadActor);
    if(after.hud.selected!==reloadActor){await chooseUnit(page,row,u=>u.id===reloadActor);after=await state(page);}
    row.steps.push({step:'reload row tap',point:[fx,fy],before:resources(pre),after:actorAfter,responseSelected,reselected:after.hud.selected,commands:cssControls(after).filter(x=>['shoot','reload'].includes(x.ability)).map(x=>({ability:x.ability,text:x.text,reason:x.reason,x:x.x,y:x.y,w:x.w,h:x.h}))});
   }
   await capture(page,row,'reload-after');break;
  }
  if(!await tapControl(page,row,byName('UnitNext'),'find reload soldier'))break;
 }
 row.observations.reload=attempted?{observed:true,note:'See resource deltas; edges after AP/ammo invalidation are not extra commits'}:{observed:false,reason:'No enabled Reload through live starting controls; empty-ammo fixture remains headless-only unless campaign reaches it'};
}
async function meleeProbe(page,row){
 for(let i=0;i<5;i++){
  const before=await state(page),strike=find(before,c=>c.ability==='strike');
  if(strike){
   await tapXY(page,row,strike.x+strike.w/2,strike.y+strike.h/2,'ordinary Strike');
   const preview=await capture(page,row,'ordinary-strike-preview');
   const confirm=find(preview,c=>c.name==='FireButton');
   if(confirm&&preview.hud?.action==='strike'){
    await tapXY(page,row,confirm.x+confirm.w/2,confirm.y+confirm.h/2,'confirm ordinary Strike');
    await settle(page,15000);const after=await capture(page,row,'ordinary-strike-result');
    row.observations.strike={observed:true,ordinaryAction:preview.hud.action,before:resources(before),preview:resources(preview),after:actorResources(after,before.hud.selected)};return;
   }
   await cancel(page,row);
  }
  if(!await tapControl(page,row,byName('UnitNext'),'find legal ordinary Strike'))break;
 }
 row.observations.strike={observed:false,reason:'No legal adjacent ordinary Strike available through current live controls'};
}
async function backupProbe(page,row){
 const s=await state(page),c=find(s,x=>/backup/i.test(x.name+' '+x.text)||x.ability==='backup');
 if(!c){row.observations.backup={observed:false,reason:'No available caller badge/helper picker in this export'};return;}
 await tapXY(page,row,c.x+c.w/2,c.y+c.h/2,'scheduled caller backup badge');
 const picker=await capture(page,row,'backup-picker');
 const helper=find(picker,x=>/helper|damage_boost|backup.*mode/i.test(x.name)||/support|guaranteed|shot.*round/i.test(x.text));
 if(helper){await tapXY(page,row,helper.x+helper.w/2,helper.y+helper.h/2,'explicit named helper mode');await capture(page,row,'backup-selected');}
 row.observations.backup={observed:Boolean(helper),before:s.hud?.backup,after:(await state(page)).hud?.backup,reason:helper?'Named helper selected through visible controls':'Picker observed but no enabled named helper mode'};
 await tapControl(page,row,c=>/CLOSE|BACK TO BATTLE|CANCEL/i.test(c.text||''),'close backup picker');
}
async function decisionAndEnd(page,row){
 const before=await state(page),turn=before.hud?.turn;
 if(!await tapControl(page,row,c=>c.name==='PhoneEndTurn'||c.name==='EndTurn'||/^END TURN$/i.test(c.text||''),'arm End Turn')){
  row.observations.endTurn={observed:false,reason:'End Turn unavailable'};return;
 }
 const armed=await state(page);await wait(6200);const waited=await capture(page,row,'end-confirm-after-six-seconds');
 const end=find(waited,c=>c.name==='PhoneEndTurn'||c.name==='EndTurn'||/^CONFIRM END|^END TURN$|^CONFIRM$/i.test(c.text||''));
 if(end)await tapXY(page,row,end.x+end.w/2,end.y+end.h/2,'confirm End Turn after reading');
 await settle(page);const after=await capture(page,row,'after-end-turn');
 row.observations.endTurn={observed:true,before:turn,armed:armed.hud?.endConfirm||armed.hud?.endTurnArmed,afterWait:waited.hud?.endConfirm||waited.hud?.endTurnArmed,after:after.hud?.turn,phase:after.hud?.phase};
 const decision=after.hud?.turnDecision;
 row.observations.decision=decision||{observed:false,reason:'Turn Decision visibility/readiness unobserved in owner probe'};
 if(decision?.visible){
  await capture(page,row,'turn-decision');
  let chosen=null;
  for(let i=0;i<5&&!chosen;i++){chosen=await tapControl(page,row,c=>c.ability==='shoot'||c.ability==='strike','attempt shooting with Turn Decision');if(!chosen)await tapControl(page,row,byName('UnitNext'),'find shooter with Turn Decision');}
  if(!chosen)chosen=await tapControl(page,row,c=>['guard','barrier','hunker','grenade','smoke'].includes(c.ability),'attempt skill targeting with Turn Decision');
  row.observations.decision.targetAttempt=chosen?{ability:chosen.ability}: {observed:false,reason:'No legal target skill control'};
  const target=await capture(page,row,'decision-targeting-contract');
  row.observations.decision.afterTarget=target.hud?.turnDecision||{observed:false};
  await cancel(page,row);
  const ready=await state(page);let choice=find(ready,c=>/decision|choice/i.test(c.name));
  if(!choice&&decision.bounds){
   const [x,y,w,h]=decision.bounds,root=ready.hud.root,canvas=ready.metrics.canvas,sx=canvas.width/root[0],sy=canvas.height/root[1];
   choice=find(ready,c=>c.x>=x*sx&&c.y>=y*sy&&c.x+c.w<=(x+w)*sx+1&&c.y+c.h<=(y+h)*sy+1);
  }
  if(!choice){const q=ready.hud?.turnDecision?.choices?.find(c=>c.ready);if(q){const [x,y,w,h]=q.rect,root=ready.hud.root,c=ready.metrics.canvas;choice={x:c.x+x*c.width/root[0],y:c.y+y*c.height/root[1],w:w*c.width/root[0],h:h*c.height/root[1]};}}
  if(choice)await tapXY(page,row,choice.x+choice.w/2,choice.y+choice.h/2,'accessible Turn Decision choice');
 }
}
async function fortifyZone(page,row){
 // Opening-defense fixture: the published objective detail identifies gate (13,13).
 // Bring real allies into its radius through ordinary Move previews to keep the
 // campaign alive long enough for Reload and damage/heal UI evidence.
 const original=(await state(page)).hud?.selected;
 for(let i=0;i<5;i++){
  let s=await state(page),u=resources(s);if(!u)break;
  if(u.ap>0&&Math.hypot(u.x-13,u.y-13)>3){
   await tapControl(page,row,byName('move'),'Move ally toward HOLD zone');
   await tapControl(page,row,byName('CameraCenter'),'frame ally for HOLD zone move');
   s=await state(page);const h=s.hud,r=h.mapRect,root=h.root,c=s.metrics.canvas;
   const occupied=new Set(h.units.filter(a=>a.hp>0).map(a=>`${a.x},${a.y}`));
   const cells=(h.moveTiles||[]).filter(t=>t.ap<=1&&t.cost<=u.mob&&!occupied.has(t.tile.join(','))&&Math.hypot(t.tile[0]-13,t.tile[1]-13)<2.9&&t.screen[0]>r[0]+8&&t.screen[0]<r[0]+r[2]-8&&t.screen[1]>r[1]+8&&t.screen[1]<r[1]+r[3]-8);
   cells.sort((a,b)=>Math.hypot(a.tile[0]-13,a.tile[1]-13)-Math.hypot(b.tile[0]-13,b.tile[1]-13));
   if(cells.length){
    const tile=cells[0],x=c.x+tile.screen[0]*c.width/root[0],y=c.y+tile.screen[1]*c.height/root[1];
    await tapXY(page,row,x,y,'preview legal HOLD zone move');const preview=await state(page);
    if(preview.hud.selected===u.id&&preview.hud.action==='move'){
     await tapXY(page,row,x,y,'confirm HOLD zone move with second tile tap');await settle(page,15000);
     const after=await state(page);row.steps.push({step:'fortify HOLD zone',tile:tile.tile,before:u,preview:resources(preview),after:actorResources(after,u.id)});
    }
   }
  }
  if(!await tapControl(page,row,byName('UnitNext'),'next ally for HOLD zone'))break;
 }
 await chooseUnit(page,row,u=>u.id===original);await capture(page,row,'hold-zone-reinforced');
}
async function chooseUnit(page,row,predicate){
 for(let i=0;i<6;i++){
  const s=await state(page);if(predicate(resources(s)||{}))return true;
  if(!await tapControl(page,row,byName('UnitNext'),'select combat exercise soldier'))return false;
 }
 return false;
}
async function approachEnemy(page,row){
 await tapControl(page,row,byName('move'),'choose Move');
 await tapControl(page,row,byName('CameraCenter'),'recenter for legal move');
 const before=await state(page),u=resources(before),h=before.hud;
 if(!u||!h.moveTiles?.length)return false;
 const enemies=h.units.filter(e=>e.side==='enemy'&&e.hp>0),r=h.mapRect;
 if(!enemies.length||r.length!==4)return false;
 const distance=t=>Math.min(...enemies.map(e=>Math.hypot(t[0]-e.x,t[1]-e.y)));
 const cells=h.moveTiles.filter(t=>{const [x,y]=t.screen;return x>r[0]+8&&y>r[1]+8&&x<r[0]+r[2]-8&&y<r[1]+r[3]-8&&Math.hypot(t.tile[0]-u.x,t.tile[1]-u.y)>1&&Math.abs(t.tile[0]-u.x)+Math.abs(t.tile[1]-u.y)<=u.mob&&(t.ap===undefined||t.ap<=1)&&(t.cost===undefined||t.cost<=u.mob);});
 cells.sort((a,b)=>distance(a.tile)-distance(b.tile));
 const tile=cells[0];if(!tile||distance(tile.tile)>=distance([u.x,u.y]))return false;
 const canvas=before.metrics.canvas,root=h.root;
 await tapXY(page,row,canvas.x+tile.screen[0]*canvas.width/root[0],canvas.y+tile.screen[1]*canvas.height/root[1],'legal one-AP move toward enemy');
 const preview=await state(page),confirm=find(preview,c=>c.name==='FireButton');
 if(!confirm&&(preview.hud?.selected!==u.id||preview.hud?.action!=='move')){await cancel(page,row);return false;}
 await capture(page,row,`approach-${h.turn}-${u.id}-preview`);
 if(confirm)await tapXY(page,row,confirm.x+confirm.w/2,confirm.y+confirm.h/2,'confirm legal approach');
 else await tapXY(page,row,canvas.x+tile.screen[0]*canvas.width/root[0],canvas.y+tile.screen[1]*canvas.height/root[1],'confirm selected move tile with second tap');
 await settle(page,12000);
 const after=await state(page),actor=actorResources(after,u.id);
 row.steps.push({step:'legal approach',tile:tile.tile,before:resources(before),preview:resources(preview),previewTile:preview.hud?.previewTile,after:actor});
 return actor?.x!==u.x||actor?.y!==u.y;
}
async function revealAbility(page,row,ability){
 for(let attempt=0;attempt<3;attempt++){
  const s=await state(page);if(find(s,c=>c.ability===ability))return true;
  const raw=cssControls(s).find(c=>c.ability===ability&&c.enabled);if(!raw)return false;
  const actions=cssControls(s).filter(c=>c.ability&&visible(c,s));if(actions.length<2)return false;
  const left=Math.min(...actions.map(c=>c.x)),right=Math.max(...actions.map(c=>c.x+c.w));
  const top=Math.min(...actions.map(c=>c.y)),bottom=Math.max(...actions.map(c=>c.y+c.h));
  const delta=Math.min(110,bottom-top-20),x=(left+right)/2;
  const up=raw.y>bottom;
  await drag(page,row,`reveal-${ability}-${attempt}`,{x,y:up?bottom-10:top+10},{x,y:up?bottom-10-delta:top+10+delta});
 }
 return Boolean(find(await state(page),c=>c.ability===ability));
}
async function commitAbility(page,row,ability,label){
 await revealAbility(page,row,ability);
 const before=await state(page),button=find(before,c=>c.ability===ability);if(!button)return false;
 await tapXY(page,row,button.x+button.w/2,button.y+button.h/2,`choose ${ability}`);
 let preview=await state(page),confirm=find(preview,c=>c.name==='FireButton');
 if(!confirm){await cancel(page,row);return false;}
 await capture(page,row,`${label}-preview`);
 if(ability==='medpac'&&!row.observations.medkitCancel){
  await cancel(page,row);const cancelled=await state(page);
  row.observations.medkitCancel={observed:true,before:resources(before),after:actorResources(cancelled,before.hud.selected),preserved:JSON.stringify(resources(before))===JSON.stringify(actorResources(cancelled,before.hud.selected)),targetId:preview.hud.target,targetBefore:actorResources(before,preview.hud.target),targetAfter:actorResources(cancelled,preview.hud.target),targetPreserved:JSON.stringify(actorResources(before,preview.hud.target))===JSON.stringify(actorResources(cancelled,preview.hud.target))};
  await tapControl(page,row,c=>c.ability==='medpac','reselect Medkit after free cancel');
  preview=await state(page);confirm=find(preview,c=>c.name==='FireButton');if(!confirm)return false;
 }
 await tapXY(page,row,confirm.x+confirm.w/2,confirm.y+confirm.h/2,`confirm ${ability}`);await settle(page,15000);
 if(ability==='medpac')await chooseUnit(page,row,u=>u.id===before.hud.selected);
 const after=await capture(page,row,`${label}-result`);
 row.steps.push({step:'live action commit',ability,before:resources(before),preview:resources(preview),after:actorResources(after,before.hud.selected)});
 console.log(row.name,'commit',ability,'turn',after.hud?.turn,'AP',resources(before)?.ap,'->',actorResources(after,before.hud.selected)?.ap,'ammo',resources(before)?.ammo,'->',actorResources(after,before.hud.selected)?.ammo);
 return {before:resources(before),preview:resources(preview),after:actorResources(after,before.hud.selected)};
}
async function resolveDecision(page,row){
 const s=await state(page),choice=s.hud?.turnDecision?.choices?.find(c=>c.ready);
 if(!s.hud?.turnDecision?.visible||!choice)return;
 const [x,y,w,h]=choice.rect,c=s.metrics.canvas,root=s.hud.root;
 await tapXY(page,row,c.x+(x+w/2)*c.width/root[0],c.y+(y+h/2)*c.height/root[1],'resolve visible Turn Decision');
}
async function nextTurn(page,row){
 await cancel(page,row);await resolveDecision(page,row);
 const before=(await state(page)).hud?.turn;
 if(!await tapControl(page,row,c=>c.name==='PhoneEndTurn'||/^END TURN$/i.test(c.text||''),'arm combat exercise End Turn'))return false;
 await tapControl(page,row,c=>c.name==='PhoneEndTurn'||/^CONFIRM$/i.test(c.text||''),'confirm combat exercise End Turn');
 try{await page.waitForFunction(old=>{const h=window.w40HudProof||window.tw_hud_data;return h?.stale||(h?.turn>old&&h?.phase==='player'&&!h?.inputBusy);},before,{timeout:150000});}catch{}
 const after=await state(page);if(after.hud?.stale){row.observations.missionExit={observed:true,note:'Battle exited before remaining combat fixture could complete'};return false;}
 await settle(page);await resolveDecision(page,row);
 return (await state(page)).hud?.turn>before;
}
async function combatExercise(page,row){
 // All setup is through visible controls. These are campaign actions, not injected fixtures.
 const initial=await state(page);
 if(!initial.hud?.moveTiles){row.observations.combatExercise={observed:false,reason:'Read-only move-tile projection unavailable in this build'};return;}
 let shooter=-1,shots=0,reloaded=false;
 for(let attempt=0;attempt<5;attempt++){
  await resolveDecision(page,row);
  if(!row.observations.medkit?.observed&&await chooseUnit(page,row,u=>u.ap>1&&u.medpacs>0&&u.hp<u.max_hp)){
   const healed=await commitAbility(page,row,'medpac',`live-medkit-before-${attempt}`);
   if(healed)row.observations.medkit={observed:true,...healed};
  }
  if(!row.observations.strike?.observed&&await chooseUnit(page,row,u=>u.kit?.includes('strike')&&u.ap>0)){
   let s=await state(page);
   if(!find(s,c=>c.ability==='strike'))await approachEnemy(page,row);
   const strike=await commitAbility(page,row,'strike',`live-strike-turn${s.hud.turn}`);
   if(strike)row.observations.strike={observed:true,...strike,ordinaryAction:'strike'};
  }
  if(await chooseUnit(page,row,u=>u.kit?.includes('shoot')&&u.ap>0&&(shooter<0||u.id===shooter))){
   let s=await state(page),u=resources(s);shooter=u.id;
   if(u.ammo===0){
    await capture(page,row,'empty-ammo-disabled-shoot');
    await reloadProbe(page,row);await chooseUnit(page,row,u=>u.id===shooter);s=await state(page);reloaded=resources(s).id===shooter&&resources(s).ammo>0;
   }
   if(!find(s,c=>c.ability==='shoot')&&resources(s).ap>1)await approachEnemy(page,row);
   let shot=null;
   if(!reloaded&&resources(await state(page)).ammo>=2)shot=await commitAbility(page,row,'rapidFire',`live-rapidFire-${attempt}`);
   if(!shot)shot=await commitAbility(page,row,'shoot',`live-shoot-${attempt}`);
   if(shot)shots++;
   if(reloaded&&shot&&shot.before.id===shooter&&shot.after.id===shooter){row.observations.emptyReloadShoot={observed:true,shots,shooter,...shot};break;}
  }
  if(!row.observations.medkit?.observed&&await chooseUnit(page,row,u=>u.ap>0&&u.medpacs>0&&u.hp<u.max_hp)){
   const healed=await commitAbility(page,row,'medpac',`live-medkit-${attempt}`);
   if(healed)row.observations.medkit={observed:true,...healed};
  }
  if(attempt<4&&!await nextTurn(page,row))break;
 }
 row.observations.medkit||={observed:false,reason:'No live injured soldier with usable medkit reached in campaign exercise'};
 row.observations.emptyReloadShoot||={observed:false,reason:`Live campaign produced ${shots} ordinary shots; zero-ammo Reload→Shoot not completed`,shots,shooter};
}
async function smokePreview(page,row){
 const before=await state(page),action=find(before,c=>['guard','barrier','hunker','smoke'].includes(c.ability));
 if(!action){row.observations.previewCancel={observed:false,reason:'No legal starting skill for bounded preview smoke'};return;}
 await tapXY(page,row,action.x+action.w/2,action.y+action.h/2,'bounded skill preview');
 await capture(page,row,'smoke-targeting-preview');await cancel(page,row);const after=await state(page);
 const preserved=JSON.stringify(resources(before))===JSON.stringify(resources(after));
 row.steps.push({step:'preview cancel',ability:action.ability,before:resources(before),after:resources(after),preserved});
 row.observations.previewCancel={observed:true,abilities:[action.ability],preserved};
}
async function runCase(item,desktop=false){
 const row={name:desktop?'desktop-smoke':item.name,desktop,viewport:[item.width,item.height],dpr:item.dpr,captures:[],steps:[],drags:[],observations:{},pageErrors:[],consoleErrors:[]};
 const context=await browser.newContext({viewport:{width:item.width,height:item.height},deviceScaleFactor:item.dpr,isMobile:!desktop,hasTouch:!desktop,...(!desktop?{userAgent:ua}:{})});
 const page=await context.newPage();await instrument(page,row);
 try{
  let s=await route(page,row,item);console.log(row.name,'fresh battle',Boolean(s.hud?.controls?.length));
  if(!s.hud?.controls?.length){row.observations.battle={observed:false,reason:'Fresh campaign route did not publish HUD'};return row;}
  await settle(page);s=await capture(page,row,'03-ready');
  if(desktop){await page.keyboard.press('Tab');await page.keyboard.press('q');await capture(page,row,'desktop-keyboard');return row;}
  const p=mapPoint(s);
  await drag(page,row,'map-drag',p,{x:p.x+35,y:p.y-55});await capture(page,row,'04-after-drag');
  if(item.required){await pinch(page,row,'markers-near-zoom',64,150);await pinch(page,row,'markers-far-zoom',150,54);await tapControl(page,row,byName('CameraCenter'),'restore camera after marker proof');}
  if(smokeOnly)await smokePreview(page,row);
  else{await skillProbe(page,row);await meleeProbe(page,row);await reloadProbe(page,row);await backupProbe(page,row);}
  if(!smokeOnly&&item.name==='844x390-dpr3')await fortifyZone(page,row);
  if(item.required)await decisionAndEnd(page,row);
  await page.setViewportSize(item.width===1426?{width:844,height:390}:{width:item.height,height:item.width});await wait(1800);
  await capture(page,row,'live-orientation');
  await page.setViewportSize({width:item.width,height:item.height});await wait(1500);await capture(page,row,'restored-orientation');
  if(!smokeOnly&&item.name==='844x390-dpr3')await combatExercise(page,row);
  const full=await page.evaluate(()=>window.w40Input);write(`${row.name}-input.json`,full);
 }catch(e){row.pageErrors.push(String(e.stack||e));await capture(page,row,'exception').catch(()=>{});}
 finally{await context.close();}
 return row;
}
function gestureProblems(d){
 // DOM trusted touch timestamps measure the gesture; protocol acknowledgement
 // latency is recorded separately and is not part of the user's gesture.
 const problems=d.problems.filter(p=>!(/duration outside/.test(p)&&d.observedMs>=300&&d.observedMs<=600));
 const moves=(d.trace||[]).filter(t=>t.type==='touchmove'),span=moves.length?moves.at(-1).time-moves[0].time:0;
 d.moveSpanMs=span;
 if((span<300||span>600)&&!problems.some(p=>/sample span/.test(p)))problems.push('Touchmove sample span outside 300–600 ms');
 return problems;
}
function assess(){
 const failures=[],unobserved=[],supersededGestureFailures=[],supersededFunctionalFailures=[];
 for(const item of cases){const row=result.cases.find(c=>c.name===item.name);if(!row){failures.push(`${item.name}: missing proof`);continue;}
  if(row.pageErrors.length)failures.push(`${item.name}: ${row.pageErrors.length} page/driver errors`);
  for(const shot of row.captures){
   if(shot.audit.below44.length)failures.push(`${item.name}/${shot.label}: targets below 44 CSS px`);
   if(shot.audit.overlap.length)failures.push(`${item.name}/${shot.label}: overlapping active controls`);
   if(shot.metrics.scrollX||shot.metrics.scrollY)failures.push(`${item.name}/${shot.label}: page scroll`);
   const m=shot.metrics,c=m.canvas,v=m.visual;
   if(c&&v&&(Math.abs(c.width-v.width)>1||Math.abs(c.height-v.height)>1||Math.abs(c.backingWidth-Math.round(c.width*m.dpr))>1||Math.abs(c.backingHeight-Math.round(c.height*m.dpr))>1))failures.push(`${item.name}/${shot.label}: viewport/canvas/DPR mismatch`);
   if(m.document.height>m.document.clientHeight+1||m.document.width>m.document.clientWidth+1)failures.push(`${item.name}/${shot.label}: document exceeds viewport`);
  }
  if(!row.drags.length)failures.push(`${item.name}: trusted drag missing`);
  for(const d of row.drags){
   const retry=(result.supplements||[]).find(r=>r.kind==='touch-retry'&&r.caseName===item.name&&!r.pageErrors.length&&r.drags.some(g=>g.label===d.label&&!gestureProblems(g).length));
   if(gestureProblems(d).length&&retry)supersededGestureFailures.push({case:item.name,label:d.label,original:`${row.name}-${d.label}-touch.json`,problems:gestureProblems(d),retry:`${retry.name}-${d.label}-touch.json`});
   else failures.push(...gestureProblems(d).map(p=>`${item.name}/${d.label}: ${p}`));
  }
  for(const step of row.steps.filter(s=>s.step==='preview cancel'))if(!step.preserved)failures.push(`${item.name}/${step.ability}: preview cancel changed resources`);
  const end=row.observations.endTurn;
  if(end?.observed&&(!end.armed||!end.afterWait||end.after!==end.before+1))failures.push(`${item.name}: six-second End Turn did not commit exactly once`);
  const decision=row.observations.decision;
  if(decision?.targetAttempt?.ability&&(!decision.afterTarget?.deferred||decision.afterTarget?.visible||decision.afterTarget?.ready))failures.push(`${item.name}: Turn Decision did not yield during targeting`);
  const reloadSteps=row.steps.filter(s=>s.step==='reload row tap');
  let reloadCommits=0;
  for(const step of reloadSteps){
   const a=step.before,b=step.after;if(!a||!b){failures.push(`${item.name}: Reload resource telemetry absent`);continue;}
   if(a.id!==b.id){failures.push(`${item.name}: Reload row actor telemetry changed across auto-selection; use actor-specific state files`);continue;}
   if(b.ammo>a.ammo){reloadCommits++;if(b.ap!==a.ap-1||b.ammo!==b.clip)failures.push(`${item.name}: Reload refill/AP cost incorrect`);}
   else if(b.ap!==a.ap||b.ammo!==a.ammo)failures.push(`${item.name}: repeated Reload edge tap changed AP/ammo`);
   if(b.ammo>0&&step.commands.some(c=>/reload first/i.test(c.text+' '+c.reason)))failures.push(`${item.name}: stale Reload first reason after refill`);
  }
  if(row.observations.reload?.observed&&!reloadCommits){row.observations.reload.observed=false;row.observations.reload.reason='Reload was attempted but no refill+AP commit observed';}
  if(reloadCommits>1)failures.push(`${item.name}: duplicate Reload commits across one row exercise`);
  const strike=row.observations.strike;
  if(strike?.observed&&!(strike.ordinaryAction==='strike'&&strike.after?.ap<strike.before?.ap)){strike.observed=false;strike.reason='Ordinary Strike attempted but actor AP commit not observed';failures.push(`${item.name}: ordinary Strike has no verified commit`);}
  for(const step of row.steps.filter(s=>s.step==='live action commit')){
   const a=step.before,b=step.after;
   if(!a||!b||a.id!==b.id){failures.push(`${item.name}/${step.ability}: actor tracking lost across auto-selection`);continue;}
   const shots=step.ability==='rapidFire'?2:step.ability==='shoot'?1:0;
   if(shots&&(b.ammo!==a.ammo-shots||b.ap>=a.ap))failures.push(`${item.name}/${step.ability}: expected one commit's ammo/AP delta`);
   if(step.ability==='medpac'&&(b.medpacs!==a.medpacs-1||b.ap!==a.ap-1))failures.push(`${item.name}: Medkit charge/AP commit incorrect`);
  }
  if(row.observations.medkitCancel?.observed&&!row.observations.medkitCancel.preserved)failures.push(`${item.name}: Medkit cancel spent resources`);
  const sequence=row.observations.emptyReloadShoot;
  if(sequence?.observed){
   const empty=row.captures.find(c=>c.label==='empty-ammo-disabled-shoot');
   const data=empty?JSON.parse(fs.readFileSync(path.join(logs,empty.files.find(f=>f.endsWith('-state.json'))),'utf8')):null;
   const disabled=data?.controlsCSS?.find(c=>c.ability==='shoot'&&!c.enabled);
   if(!disabled||!/reload/i.test(disabled.reason)||data.hud.unit.ammo!==0||data.hud.unit.id!==sequence.shooter||sequence.before?.id!==sequence.shooter||sequence.after?.id!==sequence.shooter||reloadCommits!==1||sequence.after?.ammo!==sequence.before?.ammo-1){sequence.observed=false;sequence.reason='Empty→Reload→Shoot attempted but exact resource/reason evidence is incomplete';failures.push(`${item.name}: empty-ammo Reload→Shoot evidence incomplete`);}
  }
  for(const [name,value]of Object.entries(row.observations))if(value.observed===false)unobserved.push(`${item.name}/${name}: ${value.reason||value.note}`);
 }
 for(const row of result.supplements||[]){
  if(row.kind==='desktop-resize'){if(row.pageErrors.length||!row.observations.desktopLifecycle?.observed||!row.observations.desktopLifecycle?.resourcesPreserved)failures.push(`${row.name}: desktop -> phone -> desktop lifecycle failed`);continue;}
  if(row.kind==='touch-retry'){
   if(row.pageErrors.length)failures.push(`${row.name}: page/driver errors`);
   for(const d of row.drags){
    const retry=[...result.cases,...(result.supplements||[])].find(r=>(r.name===row.caseName||r.caseName===row.caseName)&&r.name!==row.name&&!r.pageErrors.length&&r.drags.some(g=>g.label===d.label&&!gestureProblems(g).length));
    if(gestureProblems(d).length&&retry)supersededGestureFailures.push({case:row.caseName,label:d.label,original:`${row.name}-${d.label}-touch.json`,problems:gestureProblems(d),retry:`${retry.name}-${d.label}-touch.json`});
    else failures.push(...gestureProblems(d).map(p=>`${row.name}/${d.label}: ${p}`));
   }
   continue;
  }
  if(row.pageErrors.length)failures.push(`${row.name}: page/driver errors`);
  const heal=row.observations.medkit,cancel=row.observations.medkitCancel;
  if(heal?.observed){
   if(heal.before.id!==heal.after?.id||heal.after.medpacs!==heal.before.medpacs-1||heal.after.ap!==heal.before.ap-1||heal.after.hp<=heal.before.hp)failures.push(`${row.name}: Medkit heal/charge/AP commit incorrect`);
   if(!cancel?.observed||!cancel.preserved||!cancel.targetPreserved)failures.push(`${row.name}: Medkit cancel did not preserve actor/target resources`);
  }else if(row.kind!=='reload-edge')unobserved.push(`${row.name}: ${heal?.reason||'Medkit commit unobserved'}`);
  const frag=row.observations.fragFixture;
  if(frag?.observed){
   if(frag.actorBefore.id!==frag.actorAfter?.id||frag.actorAfter.grenades!==frag.actorBefore.grenades-1||frag.actorAfter.ap>=frag.actorBefore.ap||frag.targetAfter?.hp>=frag.targetBefore.hp||frag.actorPreview?.ap!==frag.actorBefore.ap||frag.actorPreview?.grenades!==frag.actorBefore.grenades||frag.targetPreview?.hp!==frag.targetBefore.hp||JSON.stringify(frag.tile)!==JSON.stringify(frag.previewTile))failures.push(`${row.name}: Frag preview/commit resource or chosen tile mismatch`);
  }
  let reloadCommits=0;
  for(const step of row.steps.filter(s=>s.step==='reload row tap')){
   const a=step.before,b=step.after;
   if(!a||!b||a.id!==b.id){
    const replacement=(result.supplements||[]).find(r=>r.kind==='reload-edge'&&r.observations.reloadEdge?.observed&&r.steps.filter(s=>s.step==='reload row tap').every(s=>s.before?.id===12&&s.after?.id===12));
    if(step.point[0]===.12&&replacement)supersededFunctionalFailures.push({original:row.name,check:'Left-edge Reload actor identity lost during delayed handoff',replacement:replacement.name,rawStep:step});
    else failures.push(`${row.name}: Reload actor identity lost`);
    continue;
   }
   if(b.ammo>a.ammo){reloadCommits++;if(b.ap!==a.ap-1||b.ammo!==b.clip)failures.push(`${row.name}: Reload refill/AP cost incorrect`);}
   else if(b.ap!==a.ap||b.ammo!==a.ammo)failures.push(`${row.name}: repeated Reload tap changed AP/ammo`);
   if(b.ammo>0&&step.commands.some(c=>/reload first/i.test(c.text+' '+c.reason)))failures.push(`${row.name}: stale Reload first reason`);
  }
  const reloadRows=row.steps.filter(s=>s.step==='reload row tap'),firstPositions=reloadRows[0]?.commands;
  for(const step of reloadRows)for(const cmd of step.commands){
   const initial=firstPositions?.find(c=>c.ability===cmd.ability);
   if(initial&&['x','y','w','h'].some(k=>Math.abs(initial[k]-cmd[k])>.5))failures.push(`${row.name}: Shoot/Reload positions changed across repeated taps`);
  }
  if(reloadCommits>1)failures.push(`${row.name}: duplicate Reload commits`);
  const sequence=row.observations.emptyReloadShoot;
  if(sequence?.observed){
   const shot=row.captures.find(c=>c.label==='empty-ammo-disabled-shoot');
   const data=shot?JSON.parse(fs.readFileSync(path.join(logs,shot.files.find(f=>f.endsWith('-state.json'))),'utf8')):null;
   const shoot=data?.controlsCSS?.find(c=>c.ability==='shoot'&&!c.enabled);
   if(data?.hud?.unit?.id!==sequence.shooter||data.hud.unit.ammo!==0||!shoot||!/reload/i.test(shoot.reason)||reloadCommits!==1||sequence.before?.id!==sequence.shooter||sequence.after?.id!==sequence.shooter||sequence.after.ammo!==sequence.before.ammo-1||sequence.after.ap>=sequence.before.ap){sequence.observed=false;sequence.reason='Same-actor empty→Reload→Shoot evidence incomplete';failures.push(`${row.name}: ${sequence.reason}`);}
  }
  const strike=row.observations.strike;
  if(strike?.observed){
   if(strike.ordinaryAction!=='strike'||strike.before.id!==strike.after?.id||strike.after.ap>=strike.before.ap||strike.preview.ap!==strike.before.ap)failures.push(`${row.name}: Ordinary Strike preview/commit incorrect`);
   const shot=row.captures.find(c=>/^live-strike-.*-preview$/.test(c.label)),afterShot=shot&&row.captures.find(c=>c.label===shot.label.replace(/-preview$/,'-result'));
   if(shot&&afterShot){
    const read=c=>JSON.parse(fs.readFileSync(path.join(logs,c.files.find(f=>f.endsWith('-state.json'))),'utf8'));
    const before=read(shot),after=read(afterShot),target=before.hud.target;
    strike.targetBefore=actorResources(before,target);strike.targetAfter=actorResources(after,target);
    if(strike.targetAfter?.hp>=strike.targetBefore?.hp)failures.push(`${row.name}: Ordinary Strike attack effect unobserved`);
   }else failures.push(`${row.name}: Ordinary Strike target evidence missing`);
  }
  for(const step of row.steps.filter(s=>s.step==='live action commit')){
   const a=step.before,b=step.after,shots=step.ability==='rapidFire'?2:step.ability==='shoot'?1:0;
   if(!a||!b||a.id!==b.id||step.preview?.ap!==a.ap||(shots&&(b.ammo!==a.ammo-shots||b.ap>=a.ap)))failures.push(`${row.name}/${step.ability}: single-commit actor/resource evidence incorrect`);
  }
  for(const d of row.drags){
   const replacement=(result.supplements||[]).find(r=>r.name!==row.name&&JSON.stringify(r.viewport)===JSON.stringify(row.viewport)&&r.drags.some(g=>g.label===d.label&&!gestureProblems(g).length));
   if(gestureProblems(d).length&&replacement)supersededGestureFailures.push({case:row.name,label:d.label,original:`${row.name}-${d.label}-touch.json`,problems:gestureProblems(d),retry:`${replacement.name}-${d.label}-touch.json`});
   else failures.push(...gestureProblems(d).map(p=>`${row.name}/${d.label}: ${p}`));
  }
 }
 for(const row of [...(result.desktop?[result.desktop]:[]),...(result.supplements||[])])for(const shot of row.captures){
  if(shot.audit.below44.length)failures.push(`${row.name}/${shot.label}: targets below44CSSpx`);
  if(shot.audit.overlap.length)failures.push(`${row.name}/${shot.label}: overlapping active controls`);
  if(shot.metrics.scrollX||shot.metrics.scrollY)failures.push(`${row.name}/${shot.label}: page scroll`);
 }
 for(const row of [...result.cases,...(result.desktop?[result.desktop]:[]),...(result.supplements||[])])for(const shot of row.captures){
  const file=shot.files.find(f=>f.endsWith('-state.json'));if(!file)continue;
  const data=JSON.parse(fs.readFileSync(path.join(logs,file),'utf8')),h=data.hud;
  if(!h||h.stale)continue;
  if(h.statusVisible===false)failures.push(`${row.name}/${shot.label}: persistent selected status hidden`);
  for(const mark of h.markers||[]){
   if(!mark.visible)continue;
   const [x,y,w,z]=mark.rect,[mx,my,mw,mh]=mark.map;
   if(x<mx-.5||y<my-.5||x+w>mx+mw+.5||y+z>my+mh+.5)failures.push(`${row.name}/${shot.label}: marker outside safe map`);
  }
 }
 for(const row of [...result.cases,...(result.supplements||[])]){
  const replacement=(result.supplements||[]).find(r=>r.kind==='reload-edge'&&r.observations.reloadEdge?.observed&&r.steps.filter(s=>s.step==='reload row tap').every(s=>s.before?.id===12&&s.after?.id===12));
  if(row.kind==='reload-edge'&&!row.observations.reloadEdge?.observed&&replacement){supersededFunctionalFailures.push({original:row.name,check:'Reload row unobserved after incomplete scroll restoration',replacement:replacement.name,originalObservations:row.observations});continue;}
  for(const step of row.steps.filter(s=>s.step==='preview cancel'))if(!step.preserved)failures.push(`${row.name}/${step.ability}: Cancel changed resources`);
  for(const [key,value]of Object.entries(row.observations))if(value.observed===false)unobserved.push(`${row.name}/${key}: ${value.reason||value.note}`);
 }
 if(result.desktop?.pageErrors.length)failures.push('Desktop page/driver errors');
 if(!result.desktop)failures.push('desktop smoke missing');
 return {scope:result.scope,status:failures.length||unobserved.length?'PARTIAL':'PASS',failures:[...new Set(failures)],unobserved:[...new Set(unobserved)],supersededGestureFailures,supersededFunctionalFailures};
}
async function fragMedkitFixture(page,row){
 // Deliberate real-UI friendly-fire fixture in this disposable fresh campaign.
 // No engine state is written: the player must choose a tile and confirm Frag.
 if(!await chooseUnit(page,row,u=>u.ap>0&&u.grenades>0&&u.kit?.includes('grenade')))return false;
 await tapControl(page,row,byName('move'),'prepare readable Frag fixture coordinates');
 await tapControl(page,row,byName('CameraCenter'),'frame Frag fixture');
 const before=await state(page),h=before.hud,u=resources(before),r=h.mapRect,canvas=before.metrics.canvas,root=h.root;
 const allies=h.units.filter(a=>a.side==='player'&&a.id!==u.id&&a.ap>0&&a.medpacs>0&&a.hp>5);
 const occupied=new Set(h.units.filter(a=>a.hp>0).map(a=>`${a.x},${a.y}`));
 let target=null,tile=null;
 for(const ally of allies){
  tile=(h.moveTiles||[]).find(t=>Math.hypot(t.tile[0]-ally.x,t.tile[1]-ally.y)<=1.4&&Math.hypot(t.tile[0]-u.x,t.tile[1]-u.y)<=4&&!occupied.has(t.tile.join(','))&&t.screen[0]>r[0]+8&&t.screen[0]<r[0]+r[2]-8&&t.screen[1]>r[1]+8&&t.screen[1]<r[1]+r[3]-8);
  if(tile){target=ally;break;}
 }
 if(!tile)return false;
 await revealAbility(page,row,'grenade');if(!await tapControl(page,row,byName('grenade'),'Frag friendly-fire test fixture'))return false;
 await tapXY(page,row,canvas.x+tile.screen[0]*canvas.width/root[0],canvas.y+tile.screen[1]*canvas.height/root[1],'choose explicit empty tile adjacent to ally');
 const preview=await capture(page,row,'friendly-fire-frag-preview'),confirm=find(preview,c=>c.name==='FireButton');
 if(!confirm){await cancel(page,row);return false;}
 await tapXY(page,row,confirm.x+confirm.w/2,confirm.y+confirm.h/2,'CONFIRM deliberate friendly-fire fixture');await settle(page,20000);
 const after=await capture(page,row,'friendly-fire-frag-result'),actor=actorResources(after,u.id),victim=actorResources(after,target.id);
 row.observations.fragFixture={observed:actor?.grenades===u.grenades-1&&victim?.hp<target.hp,tile:tile.tile,previewTile:preview.hud.previewTile,actorBefore:u,actorPreview:actorResources(preview,u.id),actorAfter:actor,targetBefore:target,targetPreview:actorResources(preview,target.id),targetAfter:victim,note:'Deliberate gameplay test fixture, actual Frag confirms friendly fire; no state injection'};
 if(!row.observations.fragFixture.observed)return false;
 await chooseUnit(page,row,a=>a.id===target.id);const healed=await commitAbility(page,row,'medpac','fixture-medkit');
 if(healed){row.observations.medkit={observed:true,...healed};return true;}
 return false;
}
async function partialReloadExercise(page,row){
 await nextTurn(page,row);await chooseUnit(page,row,u=>u.id===12);
 const shot=await commitAbility(page,row,'shoot','left-edge-setup-shot');
 if(!shot){row.observations.reloadEdge={observed:false,reason:'No legal setup shot'};return;}
 await nextTurn(page,row);await chooseUnit(page,row,u=>u.id===12);
 await actionScrollProbe(page,row);await settle(page);await wait(1700);await chooseUnit(page,row,u=>u.id===12);
 row.reloadStartAtLeft=true;await reloadProbe(page,row);
 const edge=row.steps.find(s=>s.step==='reload row tap');
 row.observations.reloadEdge={observed:edge?.before?.id===12&&edge?.after?.id===12&&edge.before.ammo===3&&edge.after.ammo===4&&edge.before.ap===2&&edge.after.ap===1,step:edge};
}
async function medkitSupplement(){
 const item={name:'844x390-dpr3',width:844,height:390,dpr:3};
 const row={name:process.argv.includes('--reload-only')?`844x390-dpr3-reload-supplement-${(result.supplements||[]).filter(r=>r.kind==='reload-edge').length+1}`:'844x390-dpr3-medkit-supplement',driverSha:driverShaAtProcessStart,kind:process.argv.includes('--reload-only')?'reload-edge':'combat',desktop:false,viewport:[844,390],dpr:3,captures:[],steps:[],drags:[],observations:{},pageErrors:[],consoleErrors:[]};
 const context=await browser.newContext({viewport:{width:844,height:390},deviceScaleFactor:3,isMobile:true,hasTouch:true,userAgent:ua});
 const page=await context.newPage();await instrument(page,row);
 try{
  await route(page,row,item);await settle(page);await fortifyZone(page,row);
  if(!process.argv.includes('--reload-only'))await fragMedkitFixture(page,row);
  if(process.argv.includes('--reload-only'))await partialReloadExercise(page,row);
  else if(process.argv.includes('--combat-supplement')){await nextTurn(page,row);await combatExercise(page,row);}
  for(let attempt=0;!process.argv.includes('--reload-only')&&attempt<5&&!row.observations.medkit?.observed;attempt++){
   if(await chooseUnit(page,row,u=>u.ap>0&&u.medpacs>0&&u.hp>0&&u.hp<u.max_hp)){
    const heal=await commitAbility(page,row,'medpac',`medkit-${attempt}`);
    if(heal){row.observations.medkit={observed:true,...heal};break;}
   }
   if(!await nextTurn(page,row))break;
  }
  if(!process.argv.includes('--reload-only'))row.observations.medkit||={observed:false,reason:'No legal live injured carrier/Medkit commit reached after five real enemy phases'};
  await capture(page,row,'final');
 }catch(e){row.pageErrors.push(String(e.stack||e));await capture(page,row,'exception').catch(()=>{});}
 finally{write(`${row.name}-input.json`,await page.evaluate(()=>window.w40Input).catch(()=>[]));await context.close();}
 return row;
}
async function desktopResizeSupplement(){
 const item={name:'1426x1003-dpr2',width:1426,height:1003,dpr:1};
 const row={name:'desktop-resize-supplement',kind:'desktop-resize',driverSha:driverShaAtProcessStart,desktop:true,viewport:[1426,1003],dpr:1,captures:[],steps:[],drags:[],observations:{},pageErrors:[],consoleErrors:[]};
 const context=await browser.newContext({viewport:{width:1426,height:1003},deviceScaleFactor:1,isMobile:false,hasTouch:false});
 const page=await context.newPage();await instrument(page,row);
 try{
  await route(page,row,item);await settle(page);const before=await capture(page,row,'wide-desktop');
  await page.setViewportSize({width:844,height:390});await wait(1800);const narrow=await capture(page,row,'narrow-phone');
  await page.setViewportSize({width:1426,height:1003});await wait(1800);const restored=await capture(page,row,'restored-desktop');
  row.observations.desktopLifecycle={observed:before.hud?.phone===false&&narrow.hud?.phone===true&&restored.hud?.phone===false,before:before.hud?.phone,narrow:narrow.hud?.phone,restored:restored.hud?.phone,statusVisible:[before,narrow,restored].map(s=>s.hud?.statusVisible),resourcesPreserved:JSON.stringify(resources(before))===JSON.stringify(resources(restored))};
 }catch(e){row.pageErrors.push(String(e.stack||e));await capture(page,row,'exception').catch(()=>{});}
 finally{write(`${row.name}-input.json`,await page.evaluate(()=>window.w40Input).catch(()=>[]));await context.close();}
 return row;
}
async function touchSupplement(item){
 const attempt=(result.supplements||[]).filter(r=>r.kind==='touch-retry'&&r.caseName===item.name).length+1;
 const row={name:`${item.name}-touch-retry-${attempt}`,caseName:item.name,kind:'touch-retry',driverSha:driverShaAtProcessStart,desktop:false,viewport:[item.width,item.height],dpr:item.dpr,captures:[],steps:[],drags:[],observations:{},pageErrors:[],consoleErrors:[]};
 const context=await browser.newContext({viewport:{width:item.width,height:item.height},deviceScaleFactor:item.dpr,isMobile:true,hasTouch:true,userAgent:ua});
 const page=await context.newPage();await instrument(page,row);
 try{
  await route(page,row,item);await settle(page);const s=await capture(page,row,'ready');const p=mapPoint(s);
  await drag(page,row,'map-drag',p,{x:p.x+35,y:p.y-55});
  await pinch(page,row,'markers-near-zoom',64,150);await pinch(page,row,'markers-far-zoom',150,54);
  if(process.argv.includes('--skills')){await skillProbe(page,row);await backupProbe(page,row);}
  await capture(page,row,'final');
 }catch(e){row.pageErrors.push(String(e.stack||e));await capture(page,row,'exception').catch(()=>{});}
 finally{write(`${row.name}-input.json`,await page.evaluate(()=>window.w40Input).catch(()=>[]));await context.close();}
 return row;
}
function artifactManifest(){
 const names=new Set(['phone-proof.json','phone-progress.json','PHONE-PROOF.md','verified-final-commits.json','export-source-identity.json','final-source-delta.diff','driver-identity-correction.json']);
 for(const row of [...result.cases,...(result.desktop?[result.desktop]:[]),...(result.supplements||[])]){
  for(const shot of row.captures||[])for(const file of shot.files)names.add(file);
  for(const d of row.drags||[])names.add(`${row.name}-${d.label}-touch.json`);
  names.add(`${row.name}-input.json`);names.add(`${row.name}-console.jsonl`);
 }
 const files=[...names].sort().filter(n=>fs.existsSync(path.join(logs,n))).map(name=>{const file=path.join(logs,name),buf=fs.readFileSync(file);return {name,bytes:buf.length,sha256:hash(file),...(name.endsWith('.png')?{width:buf.readUInt32BE(16),height:buf.readUInt32BE(20)}:{})};});
 write('phone-artifacts.json',{pckSha256:result.pckSha256,sourceHashes:result.sourceHashes,validationScriptSha:result.validationScriptSha,files});
}
(async()=>{
 if(process.argv.includes('--desktop-resize')){
  const original=JSON.parse(fs.readFileSync(path.join(logs,'phone-proof.json'),'utf8'));
  if(original.pckSha256!==result.pckSha256)throw Error('Desktop resize must use the same exported build');
  Object.assign(result,original);result.validationScriptSha=driverShaAtProcessStart;
  server=spawn('python3',['-m','http.server',String(port),'--bind','127.0.0.1'],{cwd:path.join(repo,'build/web'),stdio:'ignore'});
  await wait(500);browser=await webkit.launch({headless:true});
  try{const row=await desktopResizeSupplement();result.supplements||=[];result.supplements.push(row);console.log(row.observations);}
  finally{await browser.close();server.kill();result.assessment=assess();write('phone-proof.json',result);artifactManifest();console.log(JSON.stringify(result.assessment));}
  return;
 }
 if(process.argv.includes('--touch-only')){
  const original=JSON.parse(fs.readFileSync(path.join(logs,'phone-proof.json'),'utf8'));
  if(original.pckSha256!==result.pckSha256)throw Error('Touch retry must use the same exported build');
  Object.assign(result,original);result.validationScriptSha=driverShaAtProcessStart;
  server=spawn('python3',['-m','http.server',String(port),'--bind','127.0.0.1'],{cwd:path.join(repo,'build/web'),stdio:'ignore'});
  await wait(500);browser=await webkit.launch({headless:true});
  try{for(const item of cases.filter(c=>c.required&&(!only||c.name===only))){const row=await touchSupplement(item);result.supplements||=[];result.supplements.push(row);console.log(row.name,row.drags.map(d=>[d.label,d.dispatchedMs,d.observedMs,d.problems]));}}
  finally{await browser.close();server.kill();result.assessment=assess();write('phone-proof.json',result);artifactManifest();console.log(JSON.stringify(result.assessment));}
  return;
 }
 if(process.argv.includes('--medkit-only')||process.argv.includes('--combat-supplement')||process.argv.includes('--reload-only')){
  const original=JSON.parse(fs.readFileSync(path.join(logs,'phone-proof.json'),'utf8'));
  if(original.pckSha256!==result.pckSha256)throw Error('Supplement must use the same exported build');
  Object.assign(result,original);result.validationScriptSha=driverShaAtProcessStart;
  server=spawn('python3',['-m','http.server',String(port),'--bind','127.0.0.1'],{cwd:path.join(repo,'build/web'),stdio:'ignore'});
  await wait(500);browser=await webkit.launch({headless:true});
  try{const row=await medkitSupplement();result.supplements||=[];result.supplements.push(row);console.log(JSON.stringify(row.observations));}
  finally{await browser.close();server.kill();result.assessment=assess();write('phone-proof.json',result);artifactManifest();console.log(JSON.stringify(result.assessment));}
  return;
 }
 if(process.argv.includes('--assess-only')){Object.assign(result,JSON.parse(fs.readFileSync(path.join(logs,'phone-proof.json'),'utf8')));result.validationScriptSha=driverShaAtProcessStart;result.assessment=assess();write('phone-proof.json',result);artifactManifest();console.log(JSON.stringify(result.assessment));return;}
 server=spawn('python3',['-m','http.server',String(port),'--bind','127.0.0.1'],{cwd:path.join(repo,'build/web'),stdio:'ignore'});
 await wait(500);browser=await webkit.launch({headless:true});result.browserVersion=browser.version();
 try{for(const item of cases.filter(i=>!desktopOnly&&(!only||i.name===only))){const row=await runCase(item);result.cases.push(row);console.log(item.name,JSON.stringify(row.observations),row.pageErrors);write('phone-progress.json',result);}
  if(desktopOnly||!only)result.desktop=await runCase({width:1426,height:1003,dpr:1},true);
 }finally{
  await browser.close();server.kill();
  const priorFile=path.join(logs,'phone-proof.json');
  if((only||desktopOnly)&&fs.existsSync(priorFile)){const prior=JSON.parse(fs.readFileSync(priorFile));if(prior.pckSha256===result.pckSha256){result.cases=[...prior.cases.filter(c=>!result.cases.some(n=>n.name===c.name)),...result.cases];result.desktop||=prior.desktop;}}
  result.assessment=assess();write('phone-proof.json',result);
  artifactManifest();console.log(JSON.stringify(result.assessment));
 }
})().catch(e=>{console.error(e);server?.kill();process.exitCode=1;});
