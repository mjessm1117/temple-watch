#!/usr/bin/env node
const {webkit} = require('/home/jess/hive/node_modules/playwright-core');
const {spawn} = require('node:child_process');
const fs = require('node:fs');
const path = require('node:path');
const repo = path.resolve(__dirname, '../..');
const out = '/home/jess/projects/tw-logs/w40/camera';
const port = 18760;
const wait = ms => new Promise(resolve => setTimeout(resolve, ms));
const server = spawn('python3', ['-m', 'http.server', String(port), '--bind', '127.0.0.1'], {cwd:path.join(repo,'build/web'),stdio:'ignore'});
const cases = [
  {name:'fold-1426x1003-dpr2', width:1426,height:1003,dpr:2,required:true},
  {name:'phone-844x390-dpr3', width:844,height:390,dpr:3,required:true},
  {name:'smoke-956x440-dpr2', width:956,height:440,dpr:2},
  {name:'portrait-390x844-dpr3', width:390,height:844,dpr:3}
];
const ua = 'Mozilla/5.0 (iPhone; CPU iPhone OS 18_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.5 Mobile/15E148 Safari/604.1';
const snapshot = page => page.evaluate(() => {
  const canvas=document.querySelector('#canvas'), rect=canvas?.getBoundingClientRect();
  const vv=visualViewport;
  return {scroll:[scrollX,scrollY],viewport:{inner:[innerWidth,innerHeight],visual:vv?{width:vv.width,height:vv.height,offsetLeft:vv.offsetLeft,offsetTop:vv.offsetTop,scale:vv.scale}:null},canvas:rect?.toJSON(),canvasPixels:[canvas?.width,canvas?.height],dpr:devicePixelRatio,hud:window.tw_hud_rects?.()||null,camera:window.tw_camera40||null,touches:window.w40Touches?.length||0};
});
async function save(page,name) {
  await page.screenshot({path:path.join(out,name+'-viewport.png'),scale:'css',timeout:120000});
  await page.screenshot({path:path.join(out,name+'-full.png'),scale:'css',fullPage:true,timeout:120000});
}
async function route(page,item) {
  await page.goto(`http://127.0.0.1:${port}/`,{waitUntil:'domcontentloaded'});
  await page.locator('#loading').waitFor({state:'hidden',timeout:240000});
  await wait(1200);
  await save(page,item.name+'-title');
  const taps = item.width>1000 ? [[.06,.30],[.60,.75],[.82,.20],[.22,.50],[.55,.52],[.45,.10],[.91,.90]]
    : item.width>item.height ? [[.055,.43],[.60,.92],[.81,.41],[.21,.62],[.55,.62],[.44,.10],[.92,.90]]
    : [[.23,.43],[.60,.92],[.81,.41],[.21,.62],[.55,.62],[.44,.10],[.92,.90]];
  for(let i=0;i<taps.length;i++) {
    await page.touchscreen.tap(Math.round(item.width*taps[i][0]),Math.round(item.height*taps[i][1]));
    await wait(i===taps.length-1?4000:1300);
    if(process.argv.includes('--route-only')) await save(page,item.name+'-route-'+i);
    const s=await snapshot(page);
    if(s.hud?.controls?.length && s.hud?.phase==='player') return {tapCount:i+1,state:s};
    if(i===0 && !s.hud) {
      await page.touchscreen.tap(Math.round(item.width*.08),Math.round(item.height*.91));
      await wait(1600);
      if(process.argv.includes('--route-only')) await save(page,item.name+'-story-skip');
      await page.touchscreen.tap(Math.round(item.width*.79),Math.round(item.height*.27));
      await wait(1600);
      if(process.argv.includes('--route-only')) await save(page,item.name+'-vision-skip');
      const skipped=await snapshot(page);
      if(skipped.hud?.phase==='player') return {tapCount:2,state:skipped};
    }
  }
  if(item.width>1000) {
    await page.touchscreen.tap(Math.round(item.width*.79),Math.round(item.height*.80));
    await wait(3500);
    const direct=await snapshot(page);
    return {tapCount:taps.length+1,state:direct};
  }
  await save(page,item.name+'-route-failed');
  throw Error(item.name+' failed route: '+JSON.stringify((await snapshot(page)).hud));
}
function within(s) {return s.scroll[0]===0&&s.scroll[1]===0&&s.canvas&&Math.abs(s.canvas.width-s.viewport.visual.width)<2&&Math.abs(s.canvas.height-s.viewport.visual.height)<2;}
async function gesture(page,kind,points,make) {
  const session=page._connection.toImpl(page).delegate._pageProxySession;
  const before=await snapshot(page), started=Date.now(), framesBefore=await page.evaluate(()=>window.w40Frames||0);
  await session.send('Input.dispatchTouchEvent',{type:'touchStart',touchPoints:points});
  const during=[];
  const pending=[];
  for(let i=1;i<=12;i++) {
    const moved=make(i/12);
    pending.push(session.send('Input.dispatchTouchEvent',{type:'touchMove',touchPoints:moved}));
    await wait(12);
  }
  await Promise.all(pending);
  const sendingMs=Date.now()-started;
  if(sendingMs<380)await wait(380-sendingMs);
  during.push(await snapshot(page));
  const final=make(1);
  await session.send('Input.dispatchTouchEvent',{type:'touchEnd',touchPoints:final});
  await wait(260);
  const after=await snapshot(page), elapsed=Date.now()-started, framesAfter=await page.evaluate(()=>window.w40Frames||0);
  return {kind,points,final,moves:12,elapsedMs:elapsed,frames:framesAfter-framesBefore,before,during,after,scrollStable:[before,...during,after].every(within)};
}
async function runCase(browser,item) {
  const context=await browser.newContext({viewport:{width:item.width,height:item.height},deviceScaleFactor:item.dpr,isMobile:true,hasTouch:true,userAgent:ua});
  const page=await context.newPage(); page.setDefaultTimeout(120000);
  const consoleErrors=[],pageErrors=[],cameraLines=[];
  page.on('console',m=>{if(m.type()==='error')consoleErrors.push(m.text());if(m.text().includes('W40_CAMERA '))cameraLines.push(m.text());});
  page.on('pageerror',e=>pageErrors.push(String(e)));
  try {
    const routeResult=await route(page,item);
    await page.evaluate(()=>{
      window.w40Touches=[];window.w40Frames=0;
      const frame=()=>{window.w40Frames++;requestAnimationFrame(frame)};requestAnimationFrame(frame);
      for(const type of ['touchstart','touchmove','touchend','touchcancel'])document.addEventListener(type,e=>window.w40Touches.push({type,isTrusted:e.isTrusted,at:performance.now(),points:[...e.changedTouches].map(t=>({id:t.identifier,x:t.clientX,y:t.clientY})),scroll:[scrollX,scrollY]}),{capture:true});
    });
    await save(page,item.name+'-battle-before');
    if(process.argv.includes('--route-only')) return {routeResult};
    const s=await snapshot(page),r=s.canvas;
    const x=r.x+r.width*.58,y=r.y+r.height*.47;
    const pan=await gesture(page,'pan',[{x,y,id:1}],t=>[{x:x+75*t,y:y+28*t,id:1}]);
    await save(page,item.name+'-pan');
    const left={x:x-45,y,id:5},right={x:x+45,y,id:2};
    const pinch=await gesture(page,'pinch',[left,right],t=>[left,{x:right.x+(item.width>1000?-35:50)*t,y:right.y,id:2}]);
    await save(page,item.name+'-pinch');
    const twist=await gesture(page,'twist',[left,right],t=>[left,{x:right.x-22*t,y:right.y+48*t,id:2}]);
    await save(page,item.name+'-twist');
    const combined=await gesture(page,'combined',[left,right],t=>[left,{x:right.x+34*t,y:right.y+44*t,id:2}]);
    await save(page,item.name+'-combined');
    const tapBefore=await snapshot(page);
    const session=page._connection.toImpl(page).delegate._pageProxySession;
    const selected=tapBefore.camera?.selected_screen;
    const gameSize=tapBefore.camera?.viewport||tapBefore.hud?.root||[tapBefore.canvas.width,tapBefore.canvas.height];
    const tx=selected?tapBefore.canvas.x+selected[0]*tapBefore.canvas.width/gameSize[0]:x;
    const ty=selected?tapBefore.canvas.y+selected[1]*tapBefore.canvas.height/gameSize[1]:y;
    await session.send('Input.dispatchTouchEvent',{type:'touchStart',touchPoints:[{x:tx,y:ty,id:7}]});
    await wait(65);
    await session.send('Input.dispatchTouchEvent',{type:'touchEnd',touchPoints:[{x:tx,y:ty,id:7}]});
    await page.waitForFunction(()=>window.tw_camera40?.kind==='center_done',null,{timeout:10000}).catch(()=>{});
    await wait(200);
    const tapAfter=await snapshot(page);
    await save(page,item.name+'-tap');
    let safeInset=null,orientation=null;
    if(item.required) {
      await page.evaluate(()=>{window.templeTestSafeArea={top:12,right:36,bottom:24,left:36};window.tw_refresh_viewport();});
      await wait(450);safeInset=await snapshot(page);await save(page,item.name+'-safe-inset');
      if(item.width===844) {
        await page.setViewportSize({width:390,height:844});await wait(700);
        orientation=await snapshot(page);await save(page,item.name+'-orientation');
      }
    }
    const touches=await page.evaluate(()=>window.w40Touches);
    const result={item,route:routeResult.tapCount,gestures:[pan,pinch,twist,combined],tap:{point:[tx,ty],before:tapBefore,after:tapAfter},safeInset,orientation,touches,cameraLines,consoleErrors,pageErrors,playwright:require('/home/jess/hive/node_modules/playwright-core/package.json').version,build:fs.statSync(path.join(repo,'build/web/index.html')).mtime.toISOString()};
    fs.writeFileSync(path.join(out,item.name+'-trace.json'),JSON.stringify(result,null,2));
    return {case:item.name,route:routeResult.tapCount,gestures:result.gestures.map(g=>({kind:g.kind,elapsedMs:g.elapsedMs,frames:g.frames,scrollStable:g.scrollStable,before:g.before.camera,after:g.after.camera})),trusted:touches.length&&touches.every(t=>t.isTrusted),consoleErrors:consoleErrors.length,pageErrors:pageErrors.length};
  } finally {await context.close();}
}
async function smoke(browser,item,mobile=true) {
  const context=await browser.newContext({viewport:{width:item.width,height:item.height},deviceScaleFactor:item.dpr,isMobile:mobile,hasTouch:mobile,userAgent:mobile?ua:undefined});
  const page=await context.newPage(),errors=[];
  page.on('pageerror',e=>errors.push(String(e)));
  try {
    await page.goto(`http://127.0.0.1:${port}/`,{waitUntil:'domcontentloaded'});
    await page.locator('#loading').waitFor({state:'hidden',timeout:240000});
    await wait(500);await save(page,item.name+'-smoke');
    const state=await snapshot(page),result={case:item.name,smoke:true,state,pageErrors:errors};
    fs.writeFileSync(path.join(out,item.name+'-smoke.json'),JSON.stringify(result,null,2));
    return {case:item.name,smoke:true,scrollStable:within(state),pageErrors:errors.length};
  } finally {await context.close();}
}
(async()=>{
  fs.mkdirSync(out,{recursive:true});await wait(600);
  const browser=await webkit.launch({headless:true});
  try {
    const results=[];
    const selected=process.argv.find(a=>a.startsWith('--case='))?.slice(7);
    for(const item of cases.filter(c=>!selected||c.name.includes(selected))) {
      try {const result=item.required?await runCase(browser,item):await smoke(browser,item);results.push(result);console.log(JSON.stringify(result));}
      catch(error) {results.push({case:item.name,error:String(error)});console.error(item.name,error);}
    }
    if(!selected) {
      try {const desktop=await smoke(browser,{name:'desktop-1280x720-dpr1',width:1280,height:720,dpr:1},false);results.push(desktop);console.log(JSON.stringify(desktop));}
      catch(error) {results.push({case:'desktop',error:String(error)});console.error('desktop',error);}
    }
    fs.writeFileSync(path.join(out,'browser-summary.json'),JSON.stringify(results,null,2));
    if(results.some(r=>r.error))process.exitCode=1;
  } finally {await browser.close();}
})().catch(e=>{console.error(e);process.exitCode=1;}).finally(()=>server.kill());
