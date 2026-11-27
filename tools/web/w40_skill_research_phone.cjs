#!/usr/bin/env node
// Real worktree export only. The interactive plan records every trusted browser input.
// Pinned proof runtime: /home/jess/hive/node_modules/playwright-core 1.61.1 (WebKit 2311).
process.env.PLAYWRIGHT_SKIP_VALIDATE_HOST_REQUIREMENTS ||= '1'; // Only missing libav: game does not play video.
const {webkit, chromium} = require('/home/jess/hive/node_modules/playwright-core');
const playwrightVersion = require('/home/jess/hive/node_modules/playwright-core/package.json').version;
if (playwrightVersion !== '1.61.1') throw Error(`Proof requires Playwright 1.61.1, found ${playwrightVersion}`);
const {spawn,execFileSync} = require('node:child_process');
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const readline = require('node:readline');
const repo = path.resolve(__dirname, '../..');
const arg = (k,d) => process.argv.find(v=>v.startsWith(`--${k}=`))?.split('=').slice(1).join('=') || d;
const output = arg('output','/home/jess/projects/tw-logs/w40/trees');
const port = Number(arg('port','18746'));
const name = arg('case','844x390-dpr3');
const width = Number(arg('width','844')), height = Number(arg('height','390')), dpr = Number(arg('dpr','3'));
const desktop = process.argv.includes('--desktop');
const UA = 'Mozilla/5.0 (iPhone; CPU iPhone OS 18_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.5 Mobile/15E148 Safari/604.1';
fs.mkdirSync(output,{recursive:true});
const logPath=path.join(output,`${name}-input.jsonl`), errorPath=path.join(output,`${name}-console.jsonl`);
const write = (p,row)=>fs.appendFileSync(p,JSON.stringify({at:new Date().toISOString(),...row})+'\n');
const wait = ms=>new Promise(r=>setTimeout(r,ms));
let browser, context, page, server, count=0;
async function metrics() {
  return page.evaluate(()=>{
    const canvas=document.getElementById('canvas'), rect=canvas?.getBoundingClientRect();
    const viewport=window.visualViewport;
    const raw=window.tw_w40_research||window.tw_w40_skill||window.tw_hud_rects?.()||window.tw_hud_data||null;
    const sx=rect&&raw?.root?rect.width/raw.root[0]:1, sy=rect&&raw?.root?rect.height/raw.root[1]:1;
    const controls=raw?.controls?.map(v=>({...v,x:rect.x+v.x*sx,y:rect.y+v.y*sy,w:v.w*sx,h:v.h*sy}));
    const labels=raw?.labels?.map(v=>({...v,x:rect.x+v.x*sx,y:rect.y+v.y*sy,w:v.w*sx,h:v.h*sy,font_size:v.font_size*sy}));
    const bounds=raw?.bounds?{x:rect.x+raw.bounds[0]*sx,y:rect.y+raw.bounds[1]*sy,w:raw.bounds[2]*sx,h:raw.bounds[3]*sy}:null;
    return {scrollX,scrollY,innerWidth,innerHeight,dpr:devicePixelRatio,
      document:{height:document.documentElement.scrollHeight,clientHeight:document.documentElement.clientHeight,width:document.documentElement.scrollWidth,clientWidth:document.documentElement.clientWidth},
      visualViewport:viewport?{offsetLeft:viewport.offsetLeft,offsetTop:viewport.offsetTop,pageLeft:viewport.pageLeft,pageTop:viewport.pageTop,width:viewport.width,height:viewport.height,scale:viewport.scale}:null,
      canvas:rect?{x:rect.x,y:rect.y,w:rect.width,h:rect.height,backingWidth:canvas.width,backingHeight:canvas.height}:null,
      runtime:raw?{...raw,controls,labels,bounds}:null,touchEvents:window.__w40Touches||[]};
  });
}
async function capture(label) {
  const base=path.join(output,`${name}-${label}`);
  await page.screenshot({path:base+'-viewport.png',timeout:120000});
  await page.screenshot({path:base+'-full.png',fullPage:true,timeout:120000});
  const m=await metrics();fs.writeFileSync(base+'-rects.json',JSON.stringify(m,null,2));
  write(logPath,{kind:'capture',label,metrics:m});
  return {label,viewport:base+'-viewport.png',runtime:m.runtime?{screen:m.runtime.screen,scroll:m.runtime.scroll,points:m.runtime.points,nodes:m.runtime.nodes,selected:m.runtime.selected,active:m.runtime.active,queue:m.runtime.queue,credits:m.runtime.credits,bounds:m.runtime.bounds}:null};
}
async function drag(from,to,label='drag') {
  const session=page._connection?.toImpl?.(page)?.delegate?._pageProxySession;
  if (!session) {write(logPath,{kind:'criterion-unpassed',reason:'Trusted WebKit page proxy touch injection unavailable'});throw Error('Trusted WebKit protocol unavailable');}
  const before=await metrics();const start=Date.now();
  await session.send('Input.dispatchTouchEvent',{type:'touchStart',touchPoints:[{x:from.x,y:from.y,id:0}]});
  const injectionStart=Date.now(), pending=[];
  for(let i=1;i<=14;i++){
    await wait(Math.max(0,injectionStart+i*25-Date.now()));
    const at={x:Math.round(from.x+(to.x-from.x)*i/14),y:Math.round(from.y+(to.y-from.y)*i/14),id:0};
    pending.push(session.send('Input.dispatchTouchEvent',{type:'touchMove',touchPoints:[at]}));
  }
  // Ordered WebKit protocol messages; final coordinates required, never an empty array.
  await wait(Math.max(0,injectionStart+380-Date.now()));
  pending.push(session.send('Input.dispatchTouchEvent',{type:'touchEnd',touchPoints:[{x:to.x,y:to.y,id:0}]}));
  await Promise.all(pending);
  const duration=Date.now()-start; await wait(500);const after=await metrics();
  const touches=after.touchEvents.slice(before.touchEvents.length);
  const eventDuration=touches.length>1?touches.at(-1).at-touches[0].at:null;
  const result={kind:'finger-drag',label,from,to,duration,eventDuration,moveSamples:14,before,during:touches.filter(x=>x.type==='touchmove').map(x=>({at:x.at,metrics:x.geometry})),after,isTrusted:touches.length>0&&touches.every(x=>x.isTrusted),browserEvents:touches};
  write(logPath,result); fs.writeFileSync(path.join(output,`${name}-${label}-gesture.json`),JSON.stringify(result,null,2));
  return {duration,eventDuration,isTrusted:result.isTrusted,events:touches.length,scrollBefore:before.runtime?.scroll,scrollAfter:after.runtime?.scroll,pageBefore:[before.scrollX,before.scrollY],pageAfter:[after.scrollX,after.scrollY]};
}
async function perform(action) {
  write(logPath,{kind:'input',action});
  if(action.type==='tap'){
    let x=action.x,y=action.y;
    if(action.name||action.text){const m=await metrics();const b=m.runtime?.controls?.find(c=>(!action.name||c.name===action.name)&&(!action.text||c.text===action.text));if(!b)throw Error('Missing control '+JSON.stringify(action));x=b.x+b.w/2;y=b.y+b.h/2;}
    if(desktop)await page.mouse.click(x,y);else await page.touchscreen.tap(x,y);
  }else if(action.type==='drag') return drag(action.from,action.to,action.label||`drag-${count++}`);
  else if(action.type==='shot')return capture(action.label||`shot-${count++}`);
  else if(action.type==='state'){const m=await metrics();if(!action.full){m.touchEventCount=m.touchEvents.length;delete m.touchEvents;if(m.runtime)delete m.runtime.labels;}return m;}
  else if(action.type==='resize')await page.setViewportSize({width:action.width,height:action.height});
  else if(action.type==='key')await page.keyboard.press(action.key);
  else if(action.type==='wait')await wait(action.ms||1000);
  else if(action.type==='reload')await page.reload({waitUntil:'domcontentloaded'});
  else if(action.type==='quit'){await cleanup();return {closed:true};}
  else throw Error('Unknown action '+action.type);
  await wait(action.wait??1200);return {ok:true};
}
async function cleanup(){
  if(context){await context.tracing.stop({path:path.join(output,`${name}-trace.zip`)}).catch(()=>{});context=null;}
  if(browser){await browser.close();browser=null;}if(server){server.kill();server=null;}
}
(async()=>{
  if(!fs.existsSync(path.join(repo,'build/web/index.pck')))throw Error('Export this worktree first');
  server=spawn('python3',['-m','http.server',String(port),'--bind','127.0.0.1'],{cwd:path.join(repo,'build/web'),stdio:['ignore','ignore','pipe']});
  server.stderr.on('data',d=>write(errorPath,{kind:'http',message:String(d)}));
  await wait(700);if(server.exitCode!==null)throw Error('Own proof port unavailable');
  browser=await (desktop?chromium:webkit).launch({headless:true});
  context=await browser.newContext({viewport:{width,height},deviceScaleFactor:dpr,isMobile:!desktop,hasTouch:!desktop,...(!desktop?{userAgent:UA}:{}),ignoreHTTPSErrors:true});
  await context.tracing.start({screenshots:true,snapshots:true,sources:true});
  await context.addInitScript(()=>{window.__w40Touches=[];for(const type of ['touchstart','touchmove','touchend','touchcancel'])addEventListener(type,e=>window.__w40Touches.push({type,isTrusted:e.isTrusted,at:performance.now(),geometry:{scrollX,scrollY,documentHeight:document.documentElement.scrollHeight,clientHeight:document.documentElement.clientHeight,dpr:devicePixelRatio,visualViewport:visualViewport?{offsetLeft:visualViewport.offsetLeft,offsetTop:visualViewport.offsetTop,width:visualViewport.width,height:visualViewport.height,scale:visualViewport.scale}:null,canvas:(()=>{const c=document.getElementById('canvas'),r=c?.getBoundingClientRect();return r?{x:r.x,y:r.y,w:r.width,h:r.height,backingWidth:c.width,backingHeight:c.height}:null})()},touches:[...e.changedTouches].map(t=>({x:t.clientX,y:t.clientY,id:t.identifier}))}),{passive:true,capture:true});});
  page=await context.newPage();
  page.on('console',m=>write(errorPath,{kind:'console',type:m.type(),message:m.text()}));
  page.on('pageerror',e=>write(errorPath,{kind:'pageerror',message:String(e)}));
  const identity={repo,branch:execFileSync('git',['branch','--show-current'],{cwd:repo,encoding:'utf8'}).trim(),head:execFileSync('git',['rev-parse','HEAD'],{cwd:repo,encoding:'utf8'}).trim(),dirty:execFileSync('git',['diff','--name-only'],{cwd:repo,encoding:'utf8'}).trim().split('\n'),pckSHA256:crypto.createHash('sha256').update(fs.readFileSync(path.join(repo,'build/web/index.pck'))).digest('hex'),playwright:require('/home/jess/hive/node_modules/playwright-core/package.json').version,browser:browser.version(),engine:desktop?'chromium':'webkit',width,height,dpr,isMobile:!desktop,hasTouch:!desktop,userAgent:!desktop?UA:'desktop default',port,hostValidation:'skipped missing gstreamer1.0-libav only'};
  fs.writeFileSync(path.join(output,`${name}-identity.json`),JSON.stringify(identity,null,2));
  await page.goto(`http://127.0.0.1:${port}/?w40_proof=1`,{waitUntil:'domcontentloaded'});
  await page.locator('#loading').waitFor({state:'hidden',timeout:240000});await wait(3000);
  console.log(JSON.stringify({ready:true,identity,shot:await capture('title')}));
  const plan=arg('plan','');
  if(plan){for(const action of JSON.parse(fs.readFileSync(plan,'utf8')))console.log(JSON.stringify(await perform(action)));await cleanup();}
  else{const rl=readline.createInterface({input:process.stdin});for await(const line of rl){try{const result=await perform(JSON.parse(line));console.log(JSON.stringify(result));if(result?.closed){rl.close();break;}}catch(e){console.error(JSON.stringify({error:String(e)}));write(errorPath,{kind:'harness',error:String(e)});}}}
})().catch(async e=>{console.error(e);await cleanup();process.exitCode=1;});
