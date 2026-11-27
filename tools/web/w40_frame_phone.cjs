#!/usr/bin/env node
// W40 WebKit proof. Playwright-core 1.61.1; native WebKit touch uses its internal page proxy.
const {webkit} = require('/home/jess/hive/node_modules/playwright-core');
const {spawn, execFileSync} = require('node:child_process');
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const repo = path.resolve(__dirname, '../..');
const logs = '/home/jess/projects/tw-logs/w40/frame';
const port = Number(process.env.W40_PORT || 18649);
const cases = [
  {name:'fold-1426x1003-dpr2',width:1426,height:1003,dpr:2},
  {name:'landscape-844x390-dpr3',width:844,height:390,dpr:3},
  {name:'landscape-956x440-dpr2',width:956,height:440,dpr:2},
  {name:'portrait-390x844-dpr3',width:390,height:844,dpr:3}
];
const only = process.argv.find(x=>x.startsWith('--case='))?.slice(7);
const desktopOnly = process.argv.includes('--desktop-only');
const targetingOnly = process.argv.includes('--targeting-only');
const wait = ms => new Promise(resolve=>setTimeout(resolve,ms));
const server = spawn('python3',['-m','http.server',String(port),'--bind','127.0.0.1'],
  {cwd:path.join(repo,'build/web'),stdio:'ignore'});
const ua = 'Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1';
fs.mkdirSync(logs,{recursive:true});
const result = {driver:'playwright-core 1.61.1',browser:'WebKit',commit:execFileSync('git',['rev-parse','HEAD'],{cwd:repo,encoding:'utf8'}).trim(),
  pckSha256:crypto.createHash('sha256').update(fs.readFileSync(path.join(repo,'build/web/index.pck'))).digest('hex'), cases:[],desktop:null,targetingDiagnostic:null};
async function measure(page) {
  return page.evaluate(()=>{
    const c=document.querySelector('#canvas'), r=c.getBoundingClientRect(), v=window.visualViewport;
    return {scrollX:scrollX,scrollY:scrollY,documentHeight:document.documentElement.scrollHeight,
      clientHeight:document.documentElement.clientHeight,bodyHeight:document.body.scrollHeight,
      visualViewport:v?{offsetLeft:v.offsetLeft,offsetTop:v.offsetTop,width:v.width,height:v.height,scale:v.scale}:null,
      canvas:{x:r.x,y:r.y,width:r.width,height:r.height,backingWidth:c.width,backingHeight:c.height},
      dpr:devicePixelRatio,frame:window.tw_frame_data||null,hud:window.tw_hud_data||null,
      trustedTouches:window.w40TrustedTouches||[]};
  });
}
function controlPoint(state, pattern) {
  const [sx,sy]=state.frame?.gameToCss||[1,1];
  const item=state.frame?.controls?.find(c=>c.enabled && pattern.test(c.text)&&
    c.rect[0]*sx>=-1&&c.rect[1]*sy>=-1&&
    (c.rect[0]+c.rect[2])*sx<=state.canvas.width+1&&
    (c.rect[1]+c.rect[3])*sy<=state.canvas.height+1);
  if(!item)return null;
  const [x,y,w,h]=item.rect;
  return {x:state.canvas.x+(x+w/2)*sx,y:state.canvas.y+(y+h/2)*sy,text:item.text,rect:[x*sx,y*sy,w*sx,h*sy]};
}
async function tap(page,pattern) {
  const start=Date.now();
  while(Date.now()-start<3000){const point=controlPoint(await measure(page),pattern);
    if(point){await page.touchscreen.tap(point.x,point.y);await wait(500);return point;}
    await wait(150);
  }
  return null;
}
async function capture(page,row,label) {
  const value=await measure(page);
  const [sx,sy]=value.frame?.gameToCss||[1,1];
  const hudTargets=(value.hud?.controls||[]).map(c=>({name:c.name,text:c.text,
    cssRect:[c.x*sx,c.y*sy,c.w*sx,c.h*sy],clipped:c.clipped}));
  const targetAudit={count:hudTargets.length,minimumCssWidth:hudTargets.length?Math.min(...hudTargets.map(c=>c.cssRect[2])):null,
    minimumCssHeight:hudTargets.length?Math.min(...hudTargets.map(c=>c.cssRect[3])):null,
    below44:hudTargets.filter(c=>c.cssRect[2]<43.5||c.cssRect[3]<43.5),targets:hudTargets};
  const stem=path.join(logs,`${row.name}-${label}`);
  await page.screenshot({path:stem+'-viewport.png',fullPage:false,scale:'css',timeout:90000});
  await page.screenshot({path:stem+'-full.png',fullPage:true,scale:'css',timeout:90000});
  row.captures.push({label,files:[stem+'-viewport.png',stem+'-full.png'],targetAudit,measure:value});
  return value;
}
async function drag(page,start,delta,label) {
  const session=page._connection.toImpl(page).delegate._pageProxySession;
  const samples=[],steps=14,id=13;
  const send=(type,x,y)=>session.send('Input.dispatchTouchEvent',{type,touchPoints:[{x,y,id}]});
  await send('touchStart',start.x,start.y);
  samples.push({type:'start',x:start.x,y:start.y,measure:await measure(page)});
  for(let i=1;i<=steps;i++){
    const x=start.x+delta.x*i/steps,y=start.y+delta.y*i/steps;
    await send('touchMove',x,y);
    await wait(30);
    samples.push({type:'move',x,y,measure:await measure(page)});
  }
  const final={x:start.x+delta.x,y:start.y+delta.y};
  await send('touchEnd',final.x,final.y); // WebKit requires final coordinates.
  samples.push({type:'end',...final,measure:await measure(page)});
  const travel=samples.some(s=>s.measure.scrollX!==0||s.measure.scrollY!==0||
    Math.abs(s.measure.visualViewport?.offsetTop||0)>0.5||Math.abs(s.measure.visualViewport?.offsetLeft||0)>0.5);
  const trusted=samples.at(-1).measure.trustedTouches;
  return {label,path:samples,zeroDocumentTravel:!travel,
    trustedMoveCount:trusted.filter(x=>x.type==='touchmove'&&x.isTrusted).length,
    inputEffect:{before:samples[0].measure.hud?.cameraDragSerial,after:samples.at(-1).measure.hud?.cameraDragSerial,
      selectedBefore:samples[0].measure.hud?.selected,selectedAfter:samples.at(-1).measure.hud?.selected,
      actionBefore:samples[0].measure.hud?.action,actionAfter:samples.at(-1).measure.hud?.action,
      turnBefore:samples[0].measure.hud?.turn,turnAfter:samples.at(-1).measure.hud?.turn,
      resultBefore:samples[0].measure.hud?.missionResult,resultAfter:samples.at(-1).measure.hud?.missionResult}};
}
function mapPoint(state,edge) {
  if(!state.hud?.mapRect)return null;
  const [x,y,w,h]=state.hud.mapRect,[sx,sy]=state.frame.gameToCss;
  return edge==='bottom'?{x:state.canvas.x+(x+w*0.5)*sx,y:state.canvas.y+(y+h-20)*sy}:
    {x:state.canvas.x+(x+w-50)*sx,y:state.canvas.y+(y+h*0.5)*sy};
}
async function targetingProbe(page,row) {
  for(let unit=0;unit<5;unit++){
    let state=await measure(page);
    if(state.frame?.scene!=='rescue'||state.hud?.phase!=='player')break;
    const action=state.hud?.controls?.find(c=>['shoot','strike'].includes(c.ability));
    if(action){
      const [sx,sy]=state.frame.gameToCss;
      await page.touchscreen.tap(state.canvas.x+(action.x+action.w/2)*sx,
        state.canvas.y+(action.y+action.h/2)*sy);
      await wait(700);
      state=await measure(page);
      const cancel=state.frame?.controls?.find(c=>c.name==='AimCancel'&&c.enabled);
      row.steps.push({step:'visible combat ability',unit,ability:action.ability,aimVisible:Boolean(cancel)});
      if(cancel){await capture(page,row,'targeting-modal');
        const point=controlPoint(state,/^CANCEL$/i);
        if(point)await page.touchscreen.tap(point.x,point.y);
        return true;}
    }
    await tap(page,/^MORE$/i);
    state=await measure(page);
    let shoot=controlPoint(state,/\bSHOOT\b|\bSHOT\b/i);
    if(!shoot){await tap(page,/^Other \(/i);state=await measure(page);
      shoot=controlPoint(state,/\bSHOOT\b|\bSHOT\b/i);}
    row.steps.push({step:'targeting candidates',unit,shoot:shoot?.text,
      controls:state.frame?.controls?.filter(c=>c.enabled).map(c=>c.text)});
    if(shoot){
      await page.touchscreen.tap(shoot.x,shoot.y);await wait(700);
      state=await measure(page);
      const cancel=state.frame?.controls?.find(c=>c.name==='AimCancel'&&c.enabled);
      row.steps.push({step:'targeting attempt',unit,shoot,action:state.hud?.action,aimVisible:Boolean(cancel)});
      if(cancel){await capture(page,row,'targeting-modal');
        const point=controlPoint(state,/^CANCEL$/i);
        if(point)await page.touchscreen.tap(point.x,point.y);
        return true;}
    }
    await tap(page,/BACK TO BATTLE/i);
    state=await measure(page);
    const next=state.hud?.controls?.find(c=>c.name==='UnitNext');
    if(!next)break;
    const [sx,sy]=state.frame.gameToCss;
    await page.touchscreen.tap(state.canvas.x+(next.x+next.w/2)*sx,state.canvas.y+(next.y+next.h/2)*sy);
    await wait(400);
  }
  row.steps.push({step:'targeting modal not reached'});
  return false;
}
async function finishMission(page,row) {
  let choiceAttempts=0;
  let stalled=0;
  let targetingProbed=false;
  for(let attempt=0;attempt<8;attempt++){
    let state=await measure(page);
    if(state.frame?.scene!=='rescue'||state.hud?.missionResult)break;
    if(state.hud?.turnDecision?.visible){
      if(!row.captures.some(c=>c.label==='turn-decision'))await capture(page,row,'turn-decision');
      try{await page.waitForFunction(()=>window.tw_hud_data?.phase==='player'&&
        !window.tw_hud_data?.playingEnemyEvents&&!window.tw_hud_data?.cinematic,null,{timeout:45000});}catch{}
      state=await measure(page);
      if(state.hud?.turnDecision?.visible&&!row.captures.some(c=>c.label==='turn-decision-ready'))
        await capture(page,row,'turn-decision-ready');
      if(state.hud?.phase!=='player'||state.hud?.playingEnemyEvents||state.hud?.cinematic){
        row.steps.push({step:'turn decision waiting for combat presentation',phase:state.hud?.phase,
          cinematic:state.hud?.cinematic,enemy:state.hud?.playingEnemyEvents});break;}
      const [x,y,w,h]=state.hud.turnDecision.bounds,[sx,sy]=state.frame.gameToCss;
      const choice=state.frame.controls.find(c=>c.enabled&&c.rect[0]>=x&&c.rect[1]>=y&&
        c.rect[0]+c.rect[2]<=x+w+2&&c.rect[1]+c.rect[3]<=y+h+2);
      if(choice){const p=controlPoint(state,new RegExp(choice.text.replace(/[.*+?^${}()|[\]\\]/g,'\\$&'),'i'));
        if(p){await page.touchscreen.tap(p.x,p.y);row.steps.push({step:'turn decision choice',control:p});await wait(1500);
          const after=await measure(page);
          if(after.hud?.turnDecision?.visible&&++choiceAttempts>=2){row.steps.push({step:'turn decision tap not accepted'});break;}
          if(!after.hud?.turnDecision?.visible&&!targetingProbed){targetingProbed=true;await targetingProbe(page,row);}
          continue;}}
      row.steps.push({step:'turn decision visible but no ready choice',decision:state.hud.turnDecision});break;
    }
    const before=state.hud?.turn;
    let end=controlPoint(state,/^END TURN$|^CONFIRM$/i);
    if(!end){await wait(1500);continue;}
    await page.touchscreen.tap(end.x,end.y);await wait(450);
    state=await measure(page);
    const armed={endConfirm:state.hud?.endConfirm,endTurnArmed:state.hud?.endTurnArmed,
      phase:state.hud?.phase,busy:state.hud?.inputBusy};
    if(state.hud?.endConfirm||state.hud?.endTurnArmed){end=controlPoint(state,/^CONFIRM$|^END TURN$/i);
      if(end)await page.touchscreen.tap(end.x,end.y);}
    row.steps.push({step:'end turn',from:before,armed});
    try{await page.waitForFunction(prior=>window.tw_frame_data?.scene!=='rescue'||
      window.tw_hud_data?.turn>prior||window.tw_hud_data?.missionResult||
      window.tw_hud_data?.turnDecision?.visible,before,{timeout:45000});}catch{}
    await wait(700);
    state=await measure(page);
    if(state.frame?.scene==='rescue'&&state.hud?.turn===before&&
      !state.hud?.turnDecision?.visible&&!state.hud?.missionResult){
      row.steps.push({step:'end turn did not progress',turn:before,phase:state.hud?.phase,
        endConfirm:state.hud?.endConfirm,endTurnArmed:state.hud?.endTurnArmed});
      if(++stalled>=2)break;
      attempt--;await wait(1800);continue;
    }
    stalled=0;
  }
  let state=await measure(page);
  if(state.hud?.missionResult)await capture(page,row,'battle-outcome');
  if(state.hud?.missionResult&&state.frame?.scene==='rescue'){
    const next=controlPoint(state,/RETURN|CONTINUE|TEMPLE|DEBRIEF/i);
    if(next){await page.touchscreen.tap(next.x,next.y);row.steps.push({step:'leave battle result',control:next});await wait(2500);}
    state=await measure(page);
  }
  if(state.frame?.scene!=='rescue')await capture(page,row,'result-screen');
  row.steps.push({step:'mission outcome audit',scene:state.frame?.scene,missionResult:state.hud?.missionResult,
    stale:state.hud?.stale,activeScene:state.hud?.activeScene});
}
async function caseRun(browser,item) {
  const row={name:item.name,viewport:[item.width,item.height],dpr:item.dpr,errors:[],captures:[],drags:[],steps:[]};
  const context=await browser.newContext({viewport:{width:item.width,height:item.height},deviceScaleFactor:item.dpr,
    isMobile:true,hasTouch:true,userAgent:ua});
  const page=await context.newPage();
  page.on('pageerror',e=>row.errors.push('pageerror: '+e.message));
  page.on('console',e=>{if(e.type()==='error')row.errors.push('console: '+e.text());});
  await page.addInitScript(()=>{window.w40TrustedTouches=[];
    for(const type of ['touchstart','touchmove','touchend'])document.addEventListener(type,e=>{
      window.w40TrustedTouches.push({type,isTrusted:e.isTrusted,at:performance.now(),x:e.changedTouches[0]?.clientX,y:e.changedTouches[0]?.clientY});
    },{capture:true,passive:true});});
  try {
    await page.goto(`http://127.0.0.1:${port}/?w40=${Date.now()}`,{waitUntil:'domcontentloaded'});
    await page.locator('#loading').waitFor({state:'hidden',timeout:240000});
    await page.waitForFunction(()=>window.tw_frame_data?.scene==='menu',null,{timeout:30000});
    let state=await capture(page,row,'menu');
    const menuStart=controlPoint(state,/^START$|New Campaign/i);
    row.steps.push({step:'fresh menu',scene:state.frame.scene,start:menuStart});
    const start={x:Math.min(item.width-18,Math.max(18,item.width*0.5)),y:item.height-18};
    row.drags.push(await drag(page,start,{x:0,y:-70},'menu bottom upward'));
    row.drags.push(await drag(page,{x:18,y:item.height*0.6},{x:0,y:70},'menu side downward'));
    if(menuStart)await page.touchscreen.tap(menuStart.x,menuStart.y);
    await wait(1200);
    state=await capture(page,row,'after-start');
    // Progress using visible buttons only; these are real game inputs, not injected Godot events.
    for(let pass=0;pass<10;pass++){
      state=await measure(page);
      const scene=state.frame?.scene||'';
      if(!scene){await wait(700);continue;}
      if(scene==='rescue')break;
      if(scene==='squad'){
        const point={x:item.width-75,y:item.height-45,text:'visible DEPLOY > (bottom right)'};
        row.steps.push({step:'visible deploy',control:point,
          reportedDeploy:state.frame.controls.filter(c=>/DEPLOY/i.test(c.text)).map(c=>c.rect)});
        await page.touchscreen.tap(point.x,point.y);
        try{await page.waitForFunction(()=>window.tw_frame_data?.scene==='rescue',null,{timeout:12000});}catch{}
        await wait(700);continue;
      }
      if(['opening','briefing','dialogue','squad'].includes(scene)){
        if(!row.captures.some(c=>c.label===scene))await capture(page,row,scene);
      }
      const choice=[/AS BRIEFED/i,/DEPLOY/i,/SKIP STORY/i,/SKIP/i,/CONTINUE/i,/NEXT/i,/ACCEPT/i]
        .map(p=>controlPoint(state,p)).find(Boolean);
      if(!choice){
        await page.mouse.move(item.width*0.6,item.height*0.5);
        await page.mouse.wheel(0,620);
        await wait(450);
        const scrolled=await measure(page);
        const revealed=[/AS BRIEFED/i,/DEPLOY/i,/CONTINUE/i,/NEXT/i,/ACCEPT/i,/TAP TO ADVANCE/i]
          .map(p=>controlPoint(scrolled,p)).find(Boolean);
        if(revealed){row.steps.push({step:'scroll to control',scene,control:revealed});
          await page.touchscreen.tap(revealed.x,revealed.y);await wait(1200);continue;}
        row.steps.push({step:'route stopped',scene,controls:scrolled.frame?.controls?.map(c=>c.text)});break;
      }
      row.steps.push({step:'tap',scene,control:choice});
      await page.touchscreen.tap(choice.x,choice.y);
      if(/As briefed|DEPLOY/i.test(choice.text)){
        try{await page.waitForFunction(prior=>window.tw_frame_data?.scene&&
          window.tw_frame_data.scene!==prior,scene,{timeout:12000});}catch{}
      }
      await wait(900);
    }
    state=await measure(page);
    if(state.frame?.scene==='rescue'&&state.hud&&!state.hud.stale){
      await capture(page,row,'battle');
      for(const [edge,dy] of [['bottom',-65],['side',65]]){
        const current=await measure(page),point=mapPoint(current,edge);
        if(point)row.drags.push(await drag(page,point,{x:0,y:dy},`battle ${edge} ${dy<0?'up':'down'}`));
      }
      await capture(page,row,'battle-after-drags');
      await tap(page,/^MORE$/i);
      await capture(page,row,'more-actions');
      const target=await tap(page,/SHOOT|STRIKE/i);
      if(target){await wait(400);await capture(page,row,'targeting-modal');}
      else await tap(page,/BACK TO BATTLE/i);
      row.steps.push({step:'battle reached',target});
      if(item.name==='landscape-844x390-dpr3')await finishMission(page,row);
    } else row.steps.push({step:'battle missing',scene:state.frame?.scene});
    await page.evaluate(()=>{window.templeTestSafeArea={top:21,right:17,bottom:29,left:13};window.tw_refresh_viewport();});
    await wait(700);
    await capture(page,row,'simulated-safe-insets');
    const resized={width:item.height,height:item.width};
    await page.setViewportSize(resized);
    await wait(900);
    await capture(page,row,'live-orientation-resize');
  }catch(error){row.errors.push(String(error.stack||error));}
  finally{await context.close();}
  return row;
}
async function desktopRun(browser) {
  const context=await browser.newContext({viewport:{width:1366,height:768},deviceScaleFactor:1,isMobile:false,hasTouch:false});
  const page=await context.newPage(),pageExceptions=[],consoleErrors=[];
  page.on('pageerror',e=>pageExceptions.push(e.message));
  page.on('console',e=>{if(e.type()==='error')consoleErrors.push(e.text());});
  try{await page.goto(`http://127.0.0.1:${port}/?desktop=${Date.now()}`);
    await page.locator('#loading').waitFor({state:'hidden',timeout:240000});
    await page.keyboard.press('Tab');await page.mouse.move(400,300);
    const m=await measure(page);
    await page.screenshot({path:path.join(logs,'desktop-smoke.png'),scale:'css'});
    return {mode:m.frame?.mode,scene:m.frame?.scene,canvas:m.canvas,pageExceptions,consoleErrors};
  }finally{await context.close();}
}
async function targetingRun(browser) {
  const row={name:'direct-rescue-targeting',errors:[],captures:[],drags:[],steps:[]};
  const context=await browser.newContext({viewport:{width:844,height:390},deviceScaleFactor:3,
    isMobile:true,hasTouch:true,userAgent:ua});
  const page=await context.newPage();
  page.on('pageerror',e=>row.errors.push(e.message));
  try{
    await page.goto(`http://127.0.0.1:${port}/?direct=${Date.now()}`);
    await page.locator('#loading').waitFor({state:'hidden',timeout:240000});
    await page.waitForFunction(()=>window.tw_frame_data?.scene==='menu',null,{timeout:30000});
    await capture(page,row,'direct-menu');
    const direct=await tap(page,/DIRECT RESCUE/i);
    row.steps.push({step:'direct rescue',control:direct});
    await page.waitForFunction(()=>window.tw_frame_data?.scene==='rescue'&&window.tw_hud_data?.stale===false,
      null,{timeout:90000});
    await wait(1200);
    await capture(page,row,'direct-battle');
    await targetingProbe(page,row);
    await capture(page,row,'targeting-final');
  }catch(error){row.errors.push(String(error.stack||error));}
  finally{await context.close();}
  return row;
}
function assess(proof) {
  const failures=[];
  for(const item of cases){
    const row=proof.cases.find(c=>c.name===item.name);
    if(!row){failures.push(`${item.name}: missing case`);continue;}
    const menu=row.captures.find(c=>c.label==='menu')?.measure;
    const battle=row.captures.find(c=>c.label==='battle');
    const safe=row.captures.find(c=>c.label==='simulated-safe-insets')?.measure;
    const resize=row.captures.find(c=>c.label==='live-orientation-resize')?.measure;
    if(!menu||!battle)failures.push(`${item.name}: menu or battle capture missing`);
    for(const c of row.captures){
      const m=c.measure,v=m.visualViewport;
      if(Math.abs(m.canvas.width-v.width)>0.6||Math.abs(m.canvas.height-v.height)>0.6||
        Math.abs(m.canvas.backingWidth-Math.round(m.canvas.width*m.dpr))>1||
        Math.abs(m.canvas.backingHeight-Math.round(m.canvas.height*m.dpr))>1)
        failures.push(`${item.name}/${c.label}: canvas and viewport mismatch`);
      if(c.targetAudit.below44.length)failures.push(`${item.name}/${c.label}: HUD target below 44 CSS px`);
      if(c.files.some(file=>!fs.existsSync(file)))failures.push(`${item.name}/${c.label}: screenshot missing`);
    }
    if(safe&&JSON.stringify(safe.frame?.safeRect)!==JSON.stringify([13,21,item.width-30,item.height-50]))
      failures.push(`${item.name}: simulated safe rect mismatch`);
    if(resize&&(resize.canvas.width!==item.height||resize.canvas.height!==item.width))
      failures.push(`${item.name}: live resize mismatch`);
    if(row.drags.length<4)failures.push(`${item.name}: native drag missing`);
    for(const drag of row.drags){
      if(!drag.zeroDocumentTravel||drag.trustedMoveCount<14||drag.path.filter(s=>s.type==='move').length<12)
        failures.push(`${item.name}/${drag.label}: touch trust or document travel`);
      if(drag.label.startsWith('battle')&&
        (drag.inputEffect.selectedBefore!==drag.inputEffect.selectedAfter||
          drag.inputEffect.actionBefore!==drag.inputEffect.actionAfter||
          drag.inputEffect.turnBefore!==drag.inputEffect.turnAfter))
        failures.push(`${item.name}/${drag.label}: tactical state changed`);
    }
    if(['fold-1426x1003-dpr2','landscape-844x390-dpr3'].includes(item.name)){
      if(battle?.measure.frame?.mode!=='touch')failures.push(`${item.name}: battle not touch layout`);
      if(row.drags.filter(d=>d.label.startsWith('battle')&&d.inputEffect.after>d.inputEffect.before).length<2)
        failures.push(`${item.name}: both map drags must move camera`);
    }
  }
  const outcome=proof.cases.find(c=>c.name==='landscape-844x390-dpr3');
  const result=outcome?.captures.find(c=>c.label==='result-screen')?.measure;
  if(!result||result.frame.scene==='rescue'||result.hud?.stale!==true||
    result.hud?.activeScene!==result.frame.scene)
    failures.push('real mission outcome: scene identity/stale snapshot missing');
  const decision=outcome?.captures.find(c=>c.label==='turn-decision')?.measure;
  if(!decision?.hud?.turnDecision?.visible||!decision.hud.turnDecision.ready||
    decision.hud.turnDecision.bounds.length!==4)
    failures.push('turn decision: visibility, readiness or bounds missing');
  if(!outcome?.captures.some(c=>c.label==='targeting-modal')&&
    !proof.targetingDiagnostic?.captures.some(c=>c.label==='targeting-modal'))
    failures.push('targeting modal capture missing');
  if(proof.desktop?.mode!=='desktop'||proof.desktop?.pageExceptions?.length)
    failures.push('desktop mouse/keyboard smoke failed');
  return {pass:failures.length===0,failures};
}
(async()=>{
  await wait(500);
  const browser=await webkit.launch({headless:true});
  result.browserVersion=browser.version();
  try{for(const item of cases.filter(x=>!desktopOnly&&!targetingOnly&&(!only||x.name===only))){
    const row=await caseRun(browser,item);result.cases.push(row);
    console.log(item.name,row.steps.at(-1),row.errors.length,'drags',row.drags.length);
  }
  if((!only&&!targetingOnly)||desktopOnly)result.desktop=await desktopRun(browser);
  if(targetingOnly)result.targetingDiagnostic=await targetingRun(browser);
  }finally{await browser.close();server.kill();
    const output=path.join(logs,'phone-proof.json');
    if((only||desktopOnly||targetingOnly)&&fs.existsSync(output)){
      const prior=JSON.parse(fs.readFileSync(output,'utf8'));
      if(prior.pckSha256===result.pckSha256){
        result.cases=[...prior.cases.filter(x=>!result.cases.some(y=>y.name===x.name)),...result.cases];
        result.desktop ||= prior.desktop;
        result.targetingDiagnostic ||= prior.targetingDiagnostic;
      }
    }
    result.assessment=assess(result);
    fs.writeFileSync(output,JSON.stringify(result,null,2));
    if(!result.assessment.pass)process.exitCode=1;
  }
})().catch(error=>{console.error(error);server.kill();process.exitCode=1;});
