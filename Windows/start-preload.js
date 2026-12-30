'use strict';
const {contextBridge, ipcRenderer} = require('electron');

// The main process independently checks the exact local URL and frame.
// A remote page receives no Electron API and cannot read saved favorites.
if (process.isMainFrame && location.protocol==='file:') {
  if (location.pathname.endsWith('/Start.html')) {
    contextBridge.exposeInMainWorld('webkit', {messageHandlers:{
      openAddress: {postMessage: value => ipcRenderer.send('local','navigate',value)},
      editFavorites: {postMessage: () => ipcRenderer.send('local','edit')}
    }});
  }
  ipcRenderer.on('local-prefs', (_event,prefs) => {
    if (location.href!==prefs.url) return;
    const label = document.getElementById('stealthKey');
    if (label) {
      label.textContent = prefs.key ? '置顶隐身  '+prefs.key : '置顶隐身';
      contextBridge.executeInMainWorld({
        func: (expected,sites) => location.href===expected && window.setFavorites(sites),
        args:[prefs.url,prefs.sites]
      });
    }
    const reload = document.getElementById('reloadKey');
    if (reload) reload.textContent = prefs.key ? '按 '+prefs.key+' 重试原地址。' : '点击刷新重试原地址。';
  });
}
