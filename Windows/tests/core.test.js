'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const core = require('../core');

test('addresses, search and local endpoints',()=>{
  assert.equal(core.address(' example.org:8888/path?x=1&y=2 '),'https://example.org:8888/path?x=1&y=2');
  assert.equal(core.address('localhost:8888'),'http://localhost:8888/');
  assert.equal(core.address('[::1]:1234'),'http://[::1]:1234/');
  assert.equal(core.address('127.0.0.1/a'),'http://127.0.0.1/a');
  assert.equal(core.address('C++ & 浮页'),'https://www.bing.com/search?q='+encodeURIComponent('C++ & 浮页'));
  assert.equal(core.address('关键词',false),null);
  for (const invalid of ['','file:///C:/private','javascript:alert(1)','ftp://host.com','about:blank',
    'https://bad host/','https://login:pass@site.com','data:text/html,hi','test@example.com',
    'https://[::','localhost:99999','https://example.org:0','//example.org','C:\\Users\\test']) {
    assert.equal(core.address(invalid),null,invalid);
  }
});
test('favorite changes are atomic and persist as plain text',()=>{
  const sites=core.defaults.map((s,i)=>({name:' 浮页 '+i+' ',url:'test'+i+'.example.org'}));
  const parsed=core.favorites(sites);
  assert.equal(parsed[4].url,'https://test4.example.org/');
  assert.equal(parsed[0].name,'浮页 0');
  assert.deepEqual(core.settings({favorites:parsed}).favorites,parsed);
  for(const invalid of [null,[],sites.slice(1),[...sites,sites[0]], [...sites.slice(1),{name:'',url:'site.org'}],
    [{name:'网页',url:'search'},...sites.slice(1)]]) {
    assert.throws(()=>core.favorites(invalid));
    assert.deepEqual(core.settings({favorites:invalid}).favorites,core.defaults);
  }
});
test('proxy modes preserve custom settings, including IPv6',()=>{
  const custom=core.proxySettings({mode:'custom',type:'socks5',host:'::1',port:'1080'});
  const preset=core.settings({proxy:{...custom,mode:'clash'}}).proxy;
  const system=core.proxySettings({mode:'system'},custom);
  assert.equal(core.proxyConfig(custom).proxyRules,'socks5://[::1]:1080');
  assert.equal(core.proxyConfig(preset).proxyRules,'http://127.0.0.1:7897');
  assert.deepEqual(core.proxyConfig(system),{mode:'system'});
  assert.deepEqual(core.settings({proxy:system}).proxy,system);
  assert.deepEqual(core.proxySettings({...system,mode:'custom'}),custom);
  assert.equal(core.settings({keys:{clash:'Ctrl+Shift+P'}}).commands.find(c=>c.id==='toggleProxy').key,'Ctrl+Shift+P');
  for(const host of ['name@host.com','http://host','127.0.0.1;direct://','-bad.test','999.0.0.1',' '])
    assert.throws(()=>core.proxySettings({...custom,host}));
  for(const port of [0,65536,'8.2','abc',-1]) assert.throws(()=>core.proxySettings({...custom,port}));
});
test('shortcuts handle shift, IME and clear/rebind without duplicates',()=>{
  const shortcut=code=>core.keyCombo({code,control:true,shift:true,key:'文'});
  const initial=core.commands.map(c=>c.key).filter(Boolean);
  assert.equal(core.commands.length,21);
  assert.ok(initial.every(core.validCombo));
  assert.equal(initial.length,new Set(initial).size);
  assert.equal(shortcut('KeyJ'),'Ctrl+Shift+J');
  assert.equal(shortcut('BracketLeft'),'Ctrl+Shift+[');
  assert.equal(shortcut('Tab'),'Ctrl+Shift+Tab');
  for (const value of ['Ctrl+C','Ctrl+V','Alt+Tab','Tab','Ctrl+bogus','Shift+J'])
    assert.equal(core.validCombo(value),false);
  assert.deepEqual(core.shortcuts({borderless:'Ctrl+Shift+H'}),core.commands);
  assert.equal(core.shortcuts({borderless:'Ctrl+Shift+K'})[0].key,'Ctrl+Shift+K');
  assert.equal(core.shortcuts({borderless:''})[0].key,'');
});
test('redirect protection only counts changes of the two recognized domains within 15 seconds',()=>{
  const g = new core.RedirectGuard();
  const a='https://www.rednote.com/', b='https://xiaohongshu.com/explore';
  for (const t of [0,500,1000,1500]) {
    assert.equal(g.blocks(t%1000?b:a,t),false);
    assert.equal(g.blocks(t%1000?b:a,t),false);
  }
  assert.equal(g.blocks(a,1700),true);
  assert.equal(g.blocks('https://rednote.com.example.org/',1800),false);
  for(let i=0;i<10;i++) assert.equal(g.blocks(i%2?b:a,i*5001),false);
});
test('corrupt preference files fall back safely',()=>{
  assert.deepEqual(core.settings(null),core.settings());
  assert.deepEqual(core.settings({theme:'strange',mobile:1,opacity:0,keys:{new:123}}),core.settings());
});
