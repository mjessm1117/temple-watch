#!/usr/bin/env node
const {chromium} = require('/home/jess/hive/node_modules/playwright-core');
const {spawn} = require('node:child_process');
const fs = require('node:fs');
const path = require('node:path');

const out = process.argv[2];
const shots = process.argv[3];
const port = 18648;
const url = `http://127.0.0.1:${port}/`;
const wait = ms => new Promise(resolve => setTimeout(resolve, ms));
const server = spawn('python3', ['-m', 'http.server', String(port), '--bind', '127.0.0.1'],
  {cwd: out, stdio: 'ignore'});

async function ready() {
  for (let i = 0; i < 50; i++) {
    if (server.exitCode !== null) throw Error('Local Web server exited');
    try { if ((await fetch(url)).ok) return; } catch (_) {}
    await wait(100);
  }
  throw Error('Local Web server did not start');
}

async function run() {
  await ready();
  const browser = await chromium.launch({headless: true,
    executablePath: process.env.W48_CHROME_BIN || '/usr/bin/google-chrome',
    args: ['--use-gl=angle', '--use-angle=swiftshader', '--enable-webgl',
      '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist']});
  try {
    const context = await browser.newContext({viewport: {width: 844, height: 390},
      isMobile: true, hasTouch: true, deviceScaleFactor: 2});
    const page = await context.newPage();
    const errors = [];
    page.on('pageerror', error => errors.push(error.message));
    page.on('console', message => {if (message.type() === 'error') errors.push(message.text());});
    await page.goto(url, {waitUntil: 'domcontentloaded'});
    try {
      await page.locator('#loading').waitFor({state: 'hidden', timeout: 60000});
    } catch (error) {
      await page.screenshot({path: path.join(shots, 'loading-failure-844x390.png')});
      const loading = await page.locator('#loading').innerText();
      throw Error(`Loader stuck: ${loading}; browser errors: ${errors.join(' | ')}; ${error.message}`);
    }
    await page.waitForFunction(() => window.tw_frame_data?.scene === 'menu', null, {timeout: 30000});
    await page.screenshot({path: path.join(shots, 'menu-844x390.png'), scale: 'css'});
    const point = await page.evaluate(() => {
      const frame = window.tw_frame_data;
      const control = frame.controls.find(item => item.enabled && /DIRECT RESCUE/i.test(item.text));
      if (!control) return null;
      const rect = document.querySelector('#canvas').getBoundingClientRect();
      const [sx, sy] = frame.gameToCss;
      return {x: rect.x + (control.rect[0] + control.rect[2] / 2) * sx,
        y: rect.y + (control.rect[1] + control.rect[3] / 2) * sy};
    });
    if (!point) throw Error('Direct Rescue control absent from menu');
    await page.touchscreen.tap(point.x, point.y);
    await page.waitForFunction(() => window.tw_frame_data?.scene === 'rescue' &&
      window.tw_hud_data?.stale === false && window.tw_hud_data?.phase === 'player',
      null, {timeout: 120000});
    await wait(1200);
    await page.screenshot({path: path.join(shots, 'battle-844x390.png'), scale: 'css'});
    const state = await page.evaluate(() => ({scene: window.tw_frame_data?.scene,
      phase: window.tw_hud_data?.phase, turn: window.tw_hud_data?.turn,
      controls: window.tw_hud_data?.controls?.length}));
    if (errors.length) throw Error(`Browser errors: ${errors.join(' | ')}`);
    fs.writeFileSync(path.join(shots, 'boot.json'), JSON.stringify({engine: 'Chromium',
      viewport: '844x390', touch: true, state, errors}, null, 2) + '\n');
    console.log(`Web boot PASS: ${JSON.stringify(state)}`);
    await context.close();
  } finally { await browser.close(); }
}

run().catch(error => {console.error(error); process.exitCode = 1;})
  .finally(() => server.kill());
