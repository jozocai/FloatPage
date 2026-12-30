'use strict';
const {isIP} = require('node:net');

const defaults = [
  {name:'Google', url:'https://www.google.com/'},
  {name:'哔哩哔哩', url:'https://www.bilibili.com/'},
  {name:'知乎', url:'https://www.zhihu.com/'},
  {name:'小红书', url:'https://www.xiaohongshu.com/explore'},
  {name:'大众点评', url:'https://www.dianping.com/'}
];
const groups = {
  '窗口': [
    ['borderless', '无边框模式', 'Ctrl+Shift+J'],
    ['stealth', '置顶隐身', 'Ctrl+Shift+H'],
    ['opaque', '恢复完全不透明', 'Ctrl+0'],
    ['reveal', '显示浮页并恢复工具栏', ''],
    ['guide', '快捷键与手势', 'Ctrl+/']
  ],
  '标签页': [
    ['new', '新建标签页', 'Ctrl+T'], ['close', '关闭当前标签页', 'Ctrl+W'],
    ['prev', '上一个标签页', 'Ctrl+Shift+Tab'], ['next', '下一个标签页', 'Ctrl+Tab'],
    ['prevAlt', '上一个标签页（备用）', 'Ctrl+Shift+['],
    ['nextAlt', '下一个标签页（备用）', 'Ctrl+Shift+]']
  ],
  '网页浏览': [
    ['focus', '前往地址栏', 'Ctrl+L'], ['home', '回到开始页', 'Ctrl+Shift+L'],
    ['back', '后退', 'Alt+Left'], ['forward', '前进', 'Alt+Right'],
    ['reload', '重新载入或停止', 'Ctrl+R'], ['external', '在默认浏览器中打开', 'Ctrl+O'],
    ['fresh', '用临时会话打开小红书', '']
  ],
  '设备与网络': [
    ['desktop', '切换到电脑模式', 'Ctrl+1'], ['phone', '切换到 iPhone', 'Ctrl+2'],
    ['toggleProxy', '切换 Proxy', '']
  ]
};
const commands = Object.entries(groups).flatMap(([group, items]) =>
  items.map(([id,title,key]) => ({id,title,group,key})));
const keys = {Slash:'/', Period:'.', Comma:',', Minus:'-', Equal:'=', Quote:"'", Semicolon:';',
  Backslash:'\\', BracketLeft:'[', BracketRight:']', Backquote:String.fromCharCode(96), Tab:'Tab',
  ArrowLeft:'Left', ArrowRight:'Right', ArrowUp:'Up', ArrowDown:'Down'};
const reserved = new Set(['Ctrl+C','Ctrl+V','Ctrl+X','Ctrl+Z','Ctrl+Shift+Z','Ctrl+Y','Ctrl+A',
  'Ctrl+Shift+V','Alt+Tab','Alt+Shift+Tab','Ctrl+Alt+Tab','Ctrl+Alt+Shift+Tab']);
function keyCombo(input) {
  if (input.meta || (!input.control && !input.alt)) return '';
  const code = input.code || '';
  const key = /^(Key[A-Z]|Digit[0-9])$/.test(code) ? code.slice(-1) : Object.hasOwn(keys,code) && keys[code];
  if (!key) return '';
  return [input.control && 'Ctrl',input.alt && 'Alt',input.shift && 'Shift',key].filter(Boolean).join('+');
}
function validCombo(value) {
  if (typeof value !== 'string' || reserved.has(value)) return false;
  const m = value.match(/^(?:Ctrl\+(?:Alt\+)?|Alt\+)(?:Shift\+)?([^+]+)$/);
  return !!m && (/^[A-Z0-9]$/.test(m[1]) || Object.values(keys).includes(m[1]));
}
function shortcuts(saved) {
  if (!saved || typeof saved !== 'object') return commands;
  const mapped = commands.map(c => ({...c, key: Object.hasOwn(saved,c.id) ? saved[c.id] : c.key}));
  const used = mapped.map(c=>c.key).filter(k=>k!=='');
  return used.every(validCombo) && new Set(used).size === used.length ? mapped : commands;
}

function webURL(raw) {
  if (typeof raw !== 'string' || raw.length > 16384 || !/^https?:\/\/[^/?#@\s\\]+(?:[/?#]|$)/i.test(raw) ||
      /[\x00-\x1f\\]/.test(raw)) return null;
  try {
    const u = new URL(raw);
    if (u.username || u.password || u.port==='0' || !u.hostname) return null;
    return u.href;
  } catch { return null; }
}
function address(value, allowSearch=true) {
  const s = typeof value==='string' ? value.trim() : '';
  if (!s || s.length>16384 || /^[\\/]/.test(s)) return null;
  if (/^https?:\/\//i.test(s)) return webURL(s);
  const hostPort = s.split(/[/?#]/,1)[0];
  const local = /^(?:localhost|127\.0\.0\.1|\[::1\])(?::\d+)?$/i.test(hostPort);
  const hostLike = local || hostPort.includes('.') || hostPort.startsWith('[');
  if (/^[a-z][\w+.-]*:/i.test(s) && !(hostLike && /:\d+$/.test(hostPort))) return null;
  if (!/\s/.test(s)) {
    if (hostPort.includes('@')) return null;
    if (hostLike) return webURL((local?'http://':'https://')+s);
  }
  return allowSearch ? 'https://www.bing.com/search?q='+encodeURIComponent(s) : null;
}
function favorites(list) {
  if (!Array.isArray(list) || list.length!==5) throw new Error('请填写五个网站。');
  return list.map((item,i) => {
    const name = typeof item?.name==='string' ? item.name.trim() : '';
    if (!name || name.length>64 || /[\x00-\x1f]/.test(name)) throw new Error('第 '+(i+1)+' 项需要简短的单行名称。');
    const url=address(item?.url,false);
    if (!url) throw new Error('请检查第 '+(i+1)+' 项的网址，仅支持 HTTP 和 HTTPS。');
    return {name,url};
  });
}

const baseProxy={mode:'system',type:'http',host:'127.0.0.1',port:7897};
function proxySettings(p, prior=baseProxy) {
  if (!p || !['system','custom'].includes(p.mode)) throw new Error('代理类型无效。');
  if (p.mode!=='custom') return {...prior, mode:p.mode};
  const port=Number(p.port);
  const host=typeof p.host==='string' ? p.host.trim().toLowerCase() : '';
  const addr=host.startsWith('[')&&host.endsWith(']') ? host.slice(1,-1) : host;
  const domain=host.length<=253 && !/^[.\d]+$/.test(host) && host.split('.').every(s =>
    /^[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?$/.test(s));
  if ((!domain && !isIP(addr)) || !/^\d+$/.test(String(p.port)) || !Number.isInteger(port) ||
      port<1 || port>65535 || !['http','socks5'].includes(p.type)) {
    throw new Error('请填写有效的主机名或 IP 和端口（1–65535）。');
  }
  return {mode:'custom',type:p.type,host:isIP(addr)===6?'['+addr+']':addr,port};
}
function proxyConfig(proxy) {
  if (proxy.mode==='system') return {mode:'system'};
  const {type,host,port} = proxy;
  return {mode:'fixed_servers',proxyRules:type+'://'+host+':'+port};
}
function settings(data={}) {
  let sites=defaults, proxy=baseProxy;
  try { sites=favorites(data?.favorites); } catch {}
  try {
    const saved=proxySettings({...data.proxy,mode:'custom'});
    // A 2.5.0 fixed preset remains on its original local endpoint after upgrading.
    proxy=data.proxy.mode==='clash' ? {...baseProxy,mode:'custom'} : proxySettings(data.proxy,saved);
  } catch {}
  const keys=data?.keys;
  const savedKeys=keys && Object.hasOwn(keys,'clash') && !Object.hasOwn(keys,'toggleProxy') ?
    {...keys,toggleProxy:keys.clash} : keys;
  return {theme:['system','dark','light'].includes(data?.theme) ? data.theme : 'system',
    opacity:Number.isInteger(data?.opacity)&&data.opacity>=20&&data.opacity<=100?data.opacity:100,
    mobile:data?.mobile===true, favorites:sites,proxy,commands:shortcuts(savedKeys)};
}
class RedirectGuard {
  constructor() { this.reset(); }
  reset() { this.last=''; this.times=[]; }
  blocks(url,now=Date.now()) {
    const host=new URL(url).hostname.replace(/\.$/,'').split('.').slice(-2).join('.');
    if (!['xiaohongshu.com','rednote.com'].includes(host)) { this.reset(); return false; }
    if (this.last && host!==this.last) {
      this.times=this.times.filter(t=>t<=now && now-t<=15000);
      this.times.push(now);
    }
    this.last=host;
    return this.times.length>=4;
  }
}
module.exports={defaults,commands,keyCombo,validCombo,shortcuts,webURL,address,favorites,
  proxySettings,proxyConfig,settings,RedirectGuard};
