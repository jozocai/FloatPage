'use strict';
const {app, BrowserWindow, WebContentsView, Menu, Tray, ipcMain, session, nativeTheme, screen, shell} = require('electron');
const fs = require('node:fs');
const path = require('node:path');
const {pathToFileURL} = require('node:url');
const core = require('./core');

const resources = path.join(__dirname, app.isPackaged ? '.' : '..', 'Resources');
const home = pathToFileURL(path.join(resources,'Start.html')).href;
const recovery = pathToFileURL(path.join(resources,'Redirect.html')).href;
const toolbar = pathToFileURL(path.join(__dirname,'ui.html')).href;
const icon = path.join(__dirname,'FloatPage.ico');
const phoneUA = 'Mozilla/5.0 (iPhone; CPU iPhone OS 18_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.5 Mobile/15E148 Safari/604.1';
const profile = path.join(app.getPath('userData'),'settings.json');
const tabs = [];
let win, tray, prefs, normal, active, desktopUA, nextID=1;
let panel='', recording='', error='', borderless=false, stealth=false, hidden=false;
let tracking=false, resizing=false, hoverTimer, writeTimer, proxyBusy=false, desktopWidth=474;
const alive = () => win && !win.isDestroyed();
const canUse = tab => tab && !tab.wc.isDestroyed() && tabs.includes(tab);
const binding = id => prefs.commands.find(c=>c.id===id)?.key || '';

function readSettings() {
  try { return core.settings(JSON.parse(fs.readFileSync(profile,'utf8'))); }
  catch { return core.settings(); }
}
function save() {
  clearTimeout(writeTimer);
  writeTimer = setTimeout(writeNow,150);
}
function writeNow() {
  clearTimeout(writeTimer);
  if (!prefs) return;
  const {commands,...data} = prefs;
  data.keys=Object.fromEntries(commands.map(c=>[c.id,c.key]));
  try {
    fs.mkdirSync(path.dirname(profile), {recursive:true});
    fs.writeFileSync(profile+'.tmp', JSON.stringify(data),{mode:0o600});
    fs.renameSync(profile+'.tmp',profile);
  } catch { notice('无法写入本机设置。'); }
}
function send(channel,value) {
  if (alive() && win.webContents.getURL()===toolbar) win.webContents.send(channel,value);
}
function notice(text) { send('notice',text); }
function state() {
  if (!alive() || !canUse(active)) return;
  const wc=active.wc;
  send('state',{
    ...prefs, defaults:core.defaults,current:active.id,mobile:active.mobile,
    tabs:tabs.filter(canUse).map(t=>{
      const url=t.wc.getURL();
      const title = url===recovery ? '跳转已暂停' : core.webURL(url) ?
        (t.wc.getTitle() || new URL(url).hostname).slice(0,120) : '新标签页';
      return {id:t.id,title,temporary:t.temporary};
    }),
    url:core.webURL(wc.getURL()) || active.failed || '',loading:wc.isLoading(),
    canBack:wc.navigationHistory.canGoBack(),canForward:wc.navigationHistory.canGoForward(),
    maximized:win.isMaximized(),dark:nativeTheme.shouldUseDarkColors,
    stealth,borderless,panel,recording,error
  });
}
function localPrefs(t) {
  if (!canUse(t)) return;
  const url=t.wc.getURL();
  if (url===home) t.wc.send('local-prefs',{url,key:binding('stealth'),sites:prefs.favorites});
  if (url===recovery) t.wc.send('local-prefs',{url,key:binding('reload')});
}
function layout() {
  if (!alive() || !canUse(active)) return;
  const [width,height] = win.getContentSize();
  const y = borderless ? 18 : 80;
  active.view.setBounds({x:0,y,width,height:Math.max(1,height-y-(borderless?0:44))});
  active.view.setVisible(!panel);
}
function showPanel(next) {
  if (!['','menu','proxy','favorites','guide','tabs'].includes(next)) return;
  panel=next;
  error=recording='';
  layout();
  if (panel) win.webContents.focus();
  else if (canUse(active)) active.wc.focus();
  state();
}
function focusAddress() {
  borderless=false;
  showPanel('');
  win.webContents.focus();
  send('focus-address');
}
function setOpacity() {
  if (alive()) win.setOpacity(hidden ? 0 : prefs.opacity/100);
}
function hover() {
  if (!alive() || win.isMinimized()) return;
  const {x,y,width,height}=win.getBounds();
  const p=screen.getCursorScreenPoint();
  const inside=p.x>=x && p.x<x+width && p.y>=y && p.y<y+height;
  const conceal=stealth && !inside && !tracking && !resizing;
  if (hidden===conceal) return;
  hidden=conceal;
  win.setIgnoreMouseEvents(hidden);
  setOpacity();
}
function setStealth(value) {
  stealth=value;
  win.setAlwaysOnTop(stealth);
  clearInterval(hoverTimer);
  if (stealth) hoverTimer=setInterval(hover,33);
  hover();
  state();
}
function reveal() {
  if (!alive()) return;
  if (win.isMinimized()) win.restore();
  borderless=false;
  setStealth(false);
  showPanel('');
  win.show();
  win.focus();
}
function setWidth(mobile) {
  if (win.isMaximized() || win.isFullScreen()) return;
  const [width,height]=win.getSize();
  if (mobile) desktopWidth=width;
  win.setSize(mobile ? 390 : desktopWidth,height);
}
function select(t) {
  if (!canUse(t)) return;
  if (active!==t) {
    if (active) {
      win.contentView.removeChildView(active.view);
      if (t.mobile!==active.mobile) setWidth(t.mobile);
    }
    active=t;
    win.contentView.addChildView(t.view);
  }
  showPanel('');
}
function closeTab(t) {
  const index=tabs.indexOf(t);
  if (index<0) return;
  if (tabs.length===1) return win.close();
  tabs.splice(index,1);
  if (t===active) select(tabs[Math.min(index,tabs.length-1)]);
  if (!t.wc.isDestroyed()) t.wc.close();
  if (t.temporary && !tabs.some(x=>x.storage===t.storage)) {
    t.storage.closeAllConnections().catch(()=>{});
    t.storage.clearStorageData().catch(()=>{});
    t.storage.clearCache().catch(()=>{});
  }
  state();
}

function configureSession(storage) {
  storage.webRequest.onBeforeRequest((request,done)=>{
    if (request.resourceType==='mainFrame') {
      const t=tabs.find(tab=>tab.wc.id===request.webContentsId);
      if (t) t.method=request.method;
    }
    done({});
  });
  storage.setPermissionRequestHandler((_wc,_type,done)=>done(false));
  storage.setPermissionCheckHandler(()=>false);
  storage.on('will-download',(event,item)=>{
    // Local files and executable URL schemes cannot be opened by a page.
    if (!core.webURL(item.getURL())) event.preventDefault();
  });
}
async function setProxy(change) {
  if (proxyBusy) return;
  const next=core.proxySettings(change,prefs.proxy);
  const stores=new Set([normal,...tabs.map(t=>t.storage)]);
  proxyBusy=true;
  try {
    for (const storage of stores) await storage.setProxy(core.proxyConfig(next));
    await Promise.all([...stores].map(s=>s.closeAllConnections()));
    prefs.proxy=next;
    save();
    showPanel('');
    if (core.webURL(active.wc.getURL()) && !active.wc.isLoading() && active.method==='GET')
      active.wc.reloadIgnoringCache();
  } catch {
    await Promise.allSettled([...stores].map(s=>s.setProxy(core.proxyConfig(prefs.proxy))));
    throw new Error('切换代理失败，请检查设置。');
  } finally { proxyBusy=false; }
}
let temporaryID=0;
async function fresh() {
  if (proxyBusy) return;
  const storage=session.fromPartition('private-'+(++temporaryID),{cache:false});
  configureSession(storage);
  await storage.setProxy(core.proxyConfig(prefs.proxy));
  if (alive()) openTab(core.defaults[3].url,storage,active.mobile);
}
function load(t,url) {
  if (!canUse(t) || !(url===home || url===recovery || core.webURL(url))) return;
  t.failed='';
  t.method='GET';
  t.wc.loadURL(url).catch(()=>{}); // did-fail-load handles non-cancelled requests.
}
function visit(t,url) {
  t.guard.reset();
  t.retry='';
  t.original='';
  load(t,url);
}
function onNavigate(t,event) {
  const {url}=event;
  if (t.wc.getURL()===recovery && url==='floatpage://fresh-xhs') {
    event.preventDefault();
    if (active===t) action('fresh');
    return;
  }
  if (!core.webURL(url)) { event.preventDefault(); return; }
  if (t.guard.blocks(url)) {
    event.preventDefault();
    t.retry=t.original || url;
    setImmediate(()=>{ if (canUse(t) && t.retry) load(t,recovery); });
  }
}
function tabEvents(t) {
  const {wc}=t;
  wc.setWindowOpenHandler(({url,disposition})=>{
    if (core.webURL(url)) {
      setImmediate(()=>{
        if (canUse(t)) openTab(url,t.storage,t.mobile,disposition==='background-tab');
      });
    }
    return {action:'deny'};
  });
  wc.on('will-navigate', event=>onNavigate(t,event));
  wc.on('will-redirect', event=>{ if (event.isMainFrame) onNavigate(t,event); });
  wc.on('will-attach-webview',e=>e.preventDefault());
  wc.on('did-start-navigation', ({url,isMainFrame})=>{
    if (!isMainFrame) return;
    t.failed='';
    if (core.webURL(url)) {
      if (!t.original || !t.guard.last) t.original=url;
      t.guard.blocks(url);
    }
  });
  wc.on('dom-ready',()=>localPrefs(t));
  for (const name of ['did-start-loading','did-stop-loading','did-navigate','did-navigate-in-page','page-title-updated'])
    wc.on(name,state);
  wc.on('did-fail-load',(_event,code,_desc,url,main)=>{
    if (!main || code===-3 || !canUse(t)) return;
    t.failed=core.webURL(url) || '';
    if (t===active) notice('页面加载失败，请检查网络或代理后刷新。');
    state();
  });
  wc.on('render-process-gone',()=>{if (t===active) notice('页面已停止响应，按刷新重新载入。');});
  wc.on('before-input-event',handleKey);
  wc.on('context-menu',(_event,data)=>{
    if (active!==t || panel) return;
    const menu=[];
    if (core.webURL(data.linkURL)) {
      menu.push({label:'在新标签页中打开',click:()=>openTab(data.linkURL,t.storage,t.mobile)});
      menu.push({label:'复制链接',click:()=>require('electron').clipboard.writeText(data.linkURL)});
    }
    if (data.isEditable) menu.push({role:'cut',label:'剪切'});
    if (data.selectionText || data.isEditable) menu.push({role:'copy',label:'复制'});
    if (data.isEditable) menu.push({role:'paste',label:'粘贴'});
    if (!menu.length) menu.push({label:'后退',enabled:wc.navigationHistory.canGoBack(),click:()=>action('back')},
      {label:'重新载入',click:()=>action('reload')});
    Menu.buildFromTemplate(menu).popup({window:win});
  });
}
function openTab(url=home,storage=normal,mobile=active?.mobile ?? prefs.mobile,background=false) {
  const view=new WebContentsView({webPreferences:{session:storage,sandbox:true,contextIsolation:true,
    nodeIntegration:false,webSecurity:true,navigateOnDragDrop:false,webviewTag:false,
    preload:path.join(__dirname,'start-preload.js')}});
  const wc=view.webContents;
  const t={id:nextID++,view,wc,mobile,storage,temporary:storage!==normal,guard:new core.RedirectGuard()};
  wc.setUserAgent(mobile?phoneUA:desktopUA);
  tabs.push(t);
  tabEvents(t);
  if (!background) select(t);
  visit(t,url);
  if (!background && url===home && !borderless) focusAddress();
  state();
}

function changeKeys(list) {
  prefs.commands=list;
  recording=error='';
  save();
  tabs.forEach(localPrefs);
  state();
}
function handleKey(event,input) {
  if (input.type!=='keyDown' || !alive() || !canUse(active)) return;
  const key=core.keyCombo(input);
  if (recording) {
    event.preventDefault();
    if (input.isAutoRepeat || /^(Control|Alt|Shift|Meta)/.test(input.code)) return;
    if (input.code==='Escape') { recording=error=''; return state(); }
    const clear=input.code==='Delete' && !input.control && !input.alt && !input.shift;
    if (!clear && !core.validCombo(key)) {
      error='请搭配 Ctrl 或 Alt，避开系统和编辑快捷键。';
      return state();
    }
    const conflict=prefs.commands.find(c=>c.key===key && c.id!==recording);
    if (!clear && conflict) { error='该组合已用于「'+conflict.title+'」。'; return state(); }
    changeKeys(prefs.commands.map(c=>c.id===recording?{...c,key:clear?'':key}:c));
    return;
  }
  if (panel) {
    if (input.code==='Escape' || key==='Ctrl+W' || (key && key===binding('guide') && panel==='guide')) {
      event.preventDefault();
      showPanel('');
    }
    return;
  }
  const command=key && prefs.commands.find(c=>c.key===key);
  if (hidden && !['stealth','reveal'].includes(command?.id)) { event.preventDefault(); return; }
  if (!command) return;
  event.preventDefault();
  if (!input.isAutoRepeat) action(command.id);
}

async function dispatch(name,value) {
  if (name==='ready') return state();
  if (!alive() || !canUse(active)) return;
  const t=active;
  const {wc}=t;
  switch (name) {
    case 'minimize': win.minimize(); break;
    case 'maximize': win.isMaximized()?win.unmaximize():win.maximize(); break;
    case 'quit': return win.close();
    case 'panel': return showPanel(value);
    case 'guide': return showPanel('guide');
    case 'record':
      if (panel==='guide' && (value==='' || prefs.commands.some(c=>c.id===value))) {
        recording=value;
        error='';
      }
      break;
    case 'resetKeys': if (panel==='guide') changeKeys(core.commands); break;
    case 'theme':
      if (!['system','dark','light'].includes(value)) return;
      nativeTheme.themeSource=prefs.theme=value;
      save();
      break;
    case 'favorites':
      prefs.favorites=core.favorites(value);
      save();
      tabs.forEach(localPrefs);
      return showPanel('');
    case 'new': return openTab();
    case 'select': return select(tabs.find(t=>t.id===value));
    case 'close': return closeTab(value===undefined ? t : tabs.find(t=>t.id===value));
    case 'prev': case 'prevAlt': case 'next': case 'nextAlt': {
      const offset=name.startsWith('prev')?-1:1;
      return select(tabs[(tabs.indexOf(t)+offset+tabs.length)%tabs.length]);
    }
    case 'focus': return focusAddress();
    case 'home': visit(t,home); wc.focus(); break;
    case 'navigate': {
      const url=core.address(value);
      if (!url) return notice('请输入 HTTP 或 HTTPS 网址，或输入关键词搜索。');
      visit(t,url);
      wc.focus();
      break;
    }
    case 'back': case 'forward': {
      t.guard.reset();
      const history=wc.navigationHistory;
      if (name==='back' && history.canGoBack()) history.goBack();
      if (name==='forward' && history.canGoForward()) history.goForward();
      break;
    }
    case 'reload':
      if (wc.isLoading()) wc.stop();
      else if (wc.getURL()===recovery) visit(t,t.retry || home);
      else if (t.failed) visit(t,t.failed);
      else { t.guard.reset(); wc.reload(); }
      break;
    case 'external': {
      const url=core.webURL(wc.getURL());
      showPanel('');
      if (url) await shell.openExternal(url).catch(()=>notice('无法打开系统浏览器。'));
      break;
    }
    case 'fresh': return fresh();
    case 'reveal': return reveal();
    case 'stealth': return setStealth(!stealth);
    case 'opaque': case 'opacity':
      if (name==='opaque') value=100;
      if (!Number.isInteger(value) || value<20 || value>100) return;
      prefs.opacity=value;
      setOpacity();
      save();
      break;
    case 'borderless':
      borderless=!borderless;
      layout();
      wc.focus();
      break;
    case 'desktop': case 'phone': case 'mobile': {
      const mobile=name==='mobile'?value:name==='phone';
      if (typeof mobile!=='boolean' || t.mobile===mobile) return;
      setWidth(mobile);
      prefs.mobile=t.mobile=mobile;
      wc.setUserAgent(mobile?phoneUA:desktopUA);
      if (core.webURL(wc.getURL()) && t.method==='GET') wc.reloadIgnoringCache();
      save();
      break;
    }
    case 'toggleProxy': return setProxy({...prefs.proxy,mode:prefs.proxy.mode==='system'?'custom':'system'});
    case 'proxy': return setProxy(value);
    default: return;
  }
  state();
}
function action(name,value) {
  dispatch(name,value).catch(err=>{
    const message=['favorites','proxy'].includes(name)?err.message:'操作未完成，请重试。';
    if (panel) { error=message; state(); } else notice(message);
  });
}
function isUI(e) {
  return alive() && e.sender===win.webContents && e.senderFrame===win.webContents.mainFrame && e.senderFrame.url===toolbar;
}
ipcMain.on('action',(event,name,value)=>{ if (isUI(event)) action(name,value); });
ipcMain.on('tracking',(event,down)=>{ if (isUI(event)) tracking=down===true; });
ipcMain.on('local',(event,name,value)=>{
  if (!canUse(active) || active.wc!==event.sender || event.senderFrame!==active.wc.mainFrame ||
      event.senderFrame.url!==home || active.wc.getURL()!==home || panel) return;
  if (name==='edit') showPanel('favorites');
  if (name==='navigate' && typeof value==='string') action('navigate',value);
});

async function start() {
  prefs=readSettings();
  nativeTheme.themeSource=prefs.theme;
  normal=session.fromPartition('persist:web');
  configureSession(normal);
  await normal.setProxy(core.proxyConfig(prefs.proxy));
  desktopUA=normal.getUserAgent().replace(/ (?:Electron|FloatPage)\/\S+/gi,'');
  Menu.setApplicationMenu(null);
  win=new BrowserWindow({
    title:'浮页',show:false,frame:false,useContentSize:true,icon,
    width:prefs.mobile?390:desktopWidth,height:630,minWidth:360,minHeight:354,
    backgroundColor:nativeTheme.shouldUseDarkColors?'#1e2a31':'#f9fbfb',
    webPreferences:{partition:'toolbar',sandbox:true,nodeIntegration:false,contextIsolation:true,
      webviewTag:false,navigateOnDragDrop:false,preload:path.join(__dirname,'preload.js')}
  });
  win.webContents.on('will-navigate',event=>event.preventDefault());
  win.webContents.on('will-attach-webview',event=>event.preventDefault());
  win.webContents.setWindowOpenHandler(()=>({action:'deny'}));
  win.webContents.on('before-input-event',handleKey);
  win.on('resize',layout);
  for (const name of ['maximize','unmaximize','restore']) win.on(name,()=>{ layout(); hover(); state(); });
  win.on('blur',()=>{tracking=false;});
  win.on('app-command',(_event,command)=>{
    if (!panel && ['browser-backward','browser-forward'].includes(command))
      action(command==='browser-forward'?'forward':'back');
  });
  nativeTheme.on('updated',state);
  if (process.platform==='win32') {
    win.hookWindowMessage(0x0231,()=>{ resizing=true; });  // WM_ENTERSIZEMOVE
    win.hookWindowMessage(0x0232,()=>{ resizing=false; hover(); });
    tray=new Tray(icon);
    tray.setToolTip('浮页 · 双击恢复窗口');
    tray.setContextMenu(Menu.buildFromTemplate([
      {label:'显示浮页并恢复工具栏',click:reveal},
      {label:'恢复完全不透明',click:()=>action('opaque')},
      {label:'快捷键与手势',click:()=>{ reveal(); showPanel('guide'); }},
      {type:'separator'},{label:'退出浮页',click:()=>win.close()}
    ]));
    tray.on('double-click',reveal);
  }
  win.once('closed',()=>{
    clearInterval(hoverTimer);
    tray?.destroy();
    for (const t of tabs.splice(0)) if (!t.wc.isDestroyed()) t.wc.close();
    app.quit();
  });
  await win.loadURL(toolbar);
  setOpacity();
  win.show();
  openTab();
}

if (!app.requestSingleInstanceLock()) app.quit();
else {
  app.on('second-instance',reveal);
  app.on('before-quit',writeNow);
  app.whenReady().then(start).catch(err=>{
    console.error('FloatPage startup failed',err);
    app.exit(1);
  });
}
