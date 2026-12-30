// Optional integration test. Install Playwright alongside Electron before running this file.
// All page loads use bundled resources, a loopback server, or the local mock proxy.
const { _electron: electron } = require('playwright');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const http = require('node:http');
const os = require('node:os');

const profile = fs.mkdtempSync(path.join(os.tmpdir(), 'floatpage-test-'));
const delay = ms => new Promise(resolve=>setTimeout(resolve,ms));
const server = http.createServer((req,res)=>{
  res.setHeader('Content-Type','text/html; charset=utf-8');
  res.end('<!doctype html><title>Fixture</title><a target="_blank" href="/next">New tab</a>');
});
let app, page;
async function start() {
  const args = ['--user-data-dir='+profile, path.resolve(__dirname,'..')];
  if (process.env.ELECTRON_TEST_FLAGS) args.unshift(...process.env.ELECTRON_TEST_FLAGS.split(' '));
  app = await electron.launch({args, executablePath:process.env.ELECTRON_BINARY || require('electron'),timeout:20000});
  page = await app.firstWindow();
  page.setDefaultTimeout(5000);
  await page.waitForSelector('#tabs .current');
  await until(()=>content('!!document.getElementById("stealthKey")'));
}
const content = code => app.evaluate(({BrowserWindow},code)=>
  BrowserWindow.getAllWindows()[0].contentView.children[0].webContents.executeJavaScript(code),code);
async function until(fn,message='timed out waiting for page state') {
  for(let i=0;i<100;++i) {
    if (await fn()) return;
    await delay(50);
  }
  throw new Error(message);
}
async function capture(name) {
  if (!process.env.SCREENSHOTS) return;
  await delay(200);
  const image=await app.evaluate(async({BrowserWindow})=>
    (await BrowserWindow.getAllWindows()[0].capturePage()).toPNG().toString('base64'));
  fs.writeFileSync(path.join(process.env.SCREENSHOTS,name+'.png'),Buffer.from(image,'base64'));
  const contentImage=await app.evaluate(async({BrowserWindow})=>{
    const child=BrowserWindow.getAllWindows()[0].contentView.children[0];
    return child.getVisible() ? (await child.webContents.capturePage()).toPNG().toString('base64') : '';
  });
  if (contentImage) fs.writeFileSync(path.join(process.env.SCREENSHOTS,name+'-page.png'),Buffer.from(contentImage,'base64'));
}
const click = selector => page.locator(selector).click();
const input = (keyCode,modifiers,toolbar=false) => app.evaluate(({BrowserWindow},{keyCode,modifiers,toolbar})=>{
  const win=BrowserWindow.getAllWindows()[0];
  const wc=toolbar?win.webContents:win.contentView.children[0].webContents;
  win.focus();
  wc.focus();
  for (const type of ['keyDown','keyUp']) wc.sendInputEvent({type,keyCode,modifiers});
},{keyCode,modifiers,toolbar});
async function run() {
  await new Promise(ok=>server.listen(0,'127.0.0.1',ok));
  const port=server.address().port;
  const url='http://127.0.0.1:'+port+'/';
  await start();
  await until(()=>content('document.querySelector("footer").innerText.includes("Ctrl+Shift+H")'));
  await capture('home');
  await content('document.getElementById("editFavorites").click()');
  await page.waitForSelector('#sites input');
  await capture('favorites');
  await page.locator('#sites input[name=name]').first().fill('测试');
  await page.locator('#sites input[name=url]').first().fill('javascript:bad');
  await click('#save');
  await page.waitForSelector('#error:visible');
  await page.locator('#sites input[name=url]').first().fill(url);
  await click('#save');
  await until(()=>content('document.querySelector("nav a").textContent.trim()==="测试"'));
  console.log('Edited favorites, rejected invalid URL and updated existing home page.');
  await input('T',['control']);
  await page.waitForSelector('#tabs .tab:nth-child(2)');
  await until(()=>content('document.querySelector("nav a")?.textContent.trim()==="测试"'));
  await input('Tab',['control'],true);
  await page.waitForSelector('#tabs .tab:first-child.current');
  await input('J',['control','shift'],true);
  await page.waitForSelector('#handle:visible');
  await input('J',['control','shift']);
  await page.waitForSelector('#handle',{state:'hidden'});
  await click('#phone');
  await page.waitForSelector('#phone[aria-pressed=true]');
  assert.equal((await app.evaluate(({BrowserWindow})=>BrowserWindow.getAllWindows()[0].getSize()))[0],390);
  await content('document.querySelector("nav a").click()');
  await until(()=>content('document.title==="Fixture"'));
  assert.equal(await content('navigator.userAgent.includes("iPhone")'),true);
  assert.equal(await content('typeof window.fp + typeof window.webkit + typeof window.require'),'undefinedundefinedundefined');
  await input('J',['control','shift']);
  await page.waitForSelector('#handle:visible');
  await click('#handle button');
  await page.waitForSelector('#handle',{state:'hidden'});
  await content('document.querySelector("a").click()');
  await page.waitForSelector('#tabs .tab:nth-child(3)');
  await until(()=>content('location.pathname==="/next"'));
  await input('W',['control']);
  await page.waitForSelector('#tabs .tab:nth-child(3)',{state:'detached'});
  await click('#desktop');
  await until(()=>content('!navigator.userAgent.includes("iPhone")'));
  console.log('Tabs, isolated page, popup, iPhone and desktop modes, borderless shortcuts passed.');
  await click('[data-action=home]');
  await until(()=>content('!!document.getElementById("stealthKey")'));
  await click('[data-panel=menu]');
  await page.waitForSelector('#menu:visible');
  assert.equal(await page.locator('#menu [data-panel=proxy], #menu [data-action=toggleProxy]').count(),0);
  assert.doesNotMatch(await page.innerText('#menu'), /代理|Proxy/i);
  assert.equal(await page.locator('#controls [data-action=toggleProxy]').count(),1);
  await capture('menu');
  await click('[data-theme=dark]');
  await click('[data-panel=guide]');
  await click('[data-record=toggleProxy]');
  await input('P',['control','shift'],true);
  await until(()=>page.locator('[data-record=toggleProxy]').innerText().then(s=>s==='Ctrl+Shift+P'));
  await click('[data-record=borderless]');
  await input('H',['control','shift'],true);
  await page.waitForSelector('#error:visible');
  await input('K',['control','shift'],true);
  await until(()=>page.locator('[data-record=borderless]').innerText().then(s=>s==='Ctrl+Shift+K'));
  await click('#save');
  await input('K',['control','shift'],true);
  await page.waitForSelector('#handle:visible');
  await click('#handle button');
  await capture('dark');
  await click('[data-action=toggleProxy]');
  await page.waitForSelector('[data-action=toggleProxy][aria-pressed=true]');
  const route=()=>app.evaluate(({BrowserWindow})=>BrowserWindow.getAllWindows()[0].contentView.children[0].webContents.session.resolveProxy('https://example.invalid/'));
  assert.equal(await route(),'PROXY 127.0.0.1:7897');
  await page.click('#controls [data-action=toggleProxy]',{button:'right'});
  await page.waitForSelector('#port:focus');
  assert.equal(await page.inputValue('#port'),'7897');
  await page.fill('#port','65536');
  await click('#save');
  await page.waitForSelector('#error:visible');
  assert.equal(await route(),'PROXY 127.0.0.1:7897');
  await page.fill('#port',String(port));
  await click('#save');
  await page.waitForSelector('#overlay',{state:'hidden'});
  assert.equal(await route(),'PROXY 127.0.0.1:'+port);
  await click('[data-action=toggleProxy]');
  await page.waitForSelector('[data-action=toggleProxy][aria-pressed=false]');
  await click('[data-action=toggleProxy]');
  await page.waitForSelector('[data-action=toggleProxy][aria-pressed=true]');
  assert.equal(await route(),'PROXY 127.0.0.1:'+port);
  await page.fill('#address','http://floatpage.invalid/local');
  await page.keyboard.press('Enter');
  await until(()=>content('document.title==="Fixture" && location.hostname==="floatpage.invalid"'));
  await click('[data-action=home]');
  await until(()=>content('!!document.getElementById("stealthKey")'));
  await click('[data-action=toggleProxy]');
  await page.waitForSelector('[data-action=toggleProxy][aria-pressed=false]');
  console.log('Shortcut conflicts, port validation, toggles and a page through a local HTTP proxy passed.');
  await app.close(); app=null;
  await start();
  await until(()=>content('document.querySelector("nav a")?.textContent.trim()==="测试"'));
  await page.waitForSelector('html.dark');
  await page.click('[data-action=toggleProxy]',{button:'right'});
  await page.waitForSelector('#port:focus');
  assert.equal(await page.inputValue('#port'),String(port));
  await click('#reset');
  assert.equal(await page.inputValue('#port'),'7897');
  await click('#cancel');
  await click('[data-action=toggleProxy]');
  await page.waitForSelector('[data-action=toggleProxy][aria-pressed=true]');
  assert.equal(await route(),'PROXY 127.0.0.1:'+port);
  await input('K',['control','shift'],true);
  await page.waitForSelector('#handle:visible');
  await input('P',['control','shift']);
  await until(()=>page.getAttribute('#controls [data-action=toggleProxy]','aria-pressed').then(value=>value==='false'));
  await input('P',['control','shift']);
  await until(()=>page.getAttribute('#controls [data-action=toggleProxy]','aria-pressed').then(value=>value==='true'));
  assert.equal(await route(),'PROXY 127.0.0.1:'+port);
  console.log('Only the toolbar offers Proxy. Its shortcut still works in borderless mode.');
  console.log('Restart preserved homepage, proxy, theme and shortcuts.');
}
run().catch(e=>{ console.error(e);process.exitCode=1; }).finally(async()=>{
  server.close();
  if (app) await app.close();
  fs.rmSync(profile,{force:true,recursive:true,maxRetries:3});
});
