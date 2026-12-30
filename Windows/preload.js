'use strict';
const {contextBridge,ipcRenderer} = require('electron');

// Only the trusted toolbar gets this bridge, never a website or child frame.
if (process.isMainFrame && location.protocol==='file:') {
  const listen = channel => callback => {
    ipcRenderer.on(channel, (_event, data) => callback(data));
  };
  contextBridge.exposeInMainWorld('fp', {
    action: (name,value) => ipcRenderer.send('action',name,value),
    onState: listen('state'), onFocus: listen('focus-address'), onNotice: listen('notice')
  });
  // Do not hide the window while dragging the opacity slider.
  document.addEventListener('pointerdown', () => ipcRenderer.send('tracking',true), true);
  for (const event of ['pointerup','pointercancel','blur'])
    window.addEventListener(event, () => ipcRenderer.send('tracking',false),true);
}
