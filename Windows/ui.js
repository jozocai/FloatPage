'use strict';

const uiBridge = window.fp;
const $ = id => document.getElementById(id);
const all = selector => document.querySelectorAll(selector);
const control = action => document.querySelector('[data-action="' + action + '"]');
const panels = {
  menu: ['更多设置', 'more'], favorites: ['编辑常用网站', 'star'],
  guide: ['快捷键与手势', 'keyboard'], tabs: ['所有标签页', 'layers'],
  proxy: ['网络代理', 'network']
};
let state;
let proxyMode;
let noticeTimer;
let confirmingReset = false;
let restoreFocus;

function element(tag, text, cls) {
  const node = document.createElement(tag);
  if (text) node.textContent = text;
  if (cls) node.className = cls;
  return node;
}
function icon(id) {
  const ns = 'http://www.w3.org/2000/svg';
  const svg = document.createElementNS(ns, 'svg');
  const use = document.createElementNS(ns, 'use');
  svg.setAttribute('viewBox', '0 0 24 24');
  svg.setAttribute('aria-hidden', 'true');
  use.setAttribute('href', '#' + id);
  svg.append(use);
  return svg;
}
function pressed(button, active) {
  button.setAttribute('aria-pressed', String(active));
}
function key(id) {
  return state.commands.find(command => command.id === id)?.key || '';
}
function hint(button, title, shortcut) {
  button.title = title + (shortcut ? '  (' + shortcut + ')' : '');
  button.setAttribute('aria-label', title);
}
for (const node of all('[data-icon]')) {
  node.prepend(icon(node.dataset.icon));
  if (node.title) hint(node, node.title);
}
function tabElement(tab, listed) {
  const selected = state.current === tab.id;
  const row = element('div', '', listed ? 'tabRow' : 'tab');
  row.classList.toggle('current', selected);
  const pick = element('button', '', 'pick');
  const title = tab.title || '浮页';
  if (tab.temporary) pick.append(icon('clock'));
  pick.append(element('span', title));
  pick.title = (tab.temporary ? '临时会话 · ' : '') + title;
  if (selected) pick.setAttribute('aria-current', 'page');
  pick.onclick = () => uiBridge.action('select', tab.id);
  const close = element('button', '', 'closeTab');
  close.append(icon('x'));
  hint(close, '关闭标签页 · ' + title, selected && key('close'));
  close.onclick = () => uiBridge.action('close', tab.id);
  row.onauxclick = event => {
    if (event.button === 1) uiBridge.action('close', tab.id);
  };
  row.append(pick, close);
  return row;
}
// Only show complete tabs. The down arrow keeps every tab reachable.
let tabStart = 0;
function fitTabs() {
  if (!state || state.panel || state.borderless) return;
  const tabs = $('tabs');
  const space = $('titlebar').clientWidth - tabs.offsetLeft -
    document.querySelector('.caption').offsetWidth -
    parseFloat(getComputedStyle(document.querySelector('#titlebar .spacer')).minWidth) - 60;
  const limit = Math.max(2, Math.floor(space / 104));
  const active = state.tabs.findIndex(tab => state.current === tab.id);
  tabStart = Math.max(0, Math.min(tabStart, active, state.tabs.length - limit), active - limit + 1);
  Array.from(tabs.children).forEach((tab, i) => {
    tab.hidden = i < tabStart || i >= tabStart + limit;
  });
}
window.addEventListener('resize', fitTabs);

function showSites(list) {
  $('sites').replaceChildren(...list.map((site,index) => {
    const row = element('div', '', 'site');
    row.append(element('small', String(index+1)));
    for (const field of ['name','url']) {
      const input = element('input');
      input.name = field;
      input.value = site[field];
      input.maxLength = field === 'name' ? 64 : 16384;
      input.placeholder = field === 'name' ? '网站名称' : 'https://';
      input.setAttribute('aria-label', '第 ' + (index+1) + ' 项' + (field === 'name' ? '名称' : '网址'));
      input.spellcheck = false;
      row.append(input);
    }
    return row;
  }));
}
function selectMode(mode) {
  proxyMode = mode;
  for (const node of all('[data-mode]')) pressed(node, node.dataset.mode === mode);
  $('endpoint').hidden = mode !== 'custom';
  $('proxyHelp').textContent = {
    system: '浮页将使用 Windows 系统的网络代理设置。',
    clash: '通过本机 127.0.0.1:7897 连接。请先运行 Clash 并确认端口。',
    custom: '请输入代理服务器的主机名或 IP 地址，无需填写协议前缀。'
  }[mode];
}

function populateGuide() {
  $('commands').replaceChildren();
  let previous;
  for (const command of state.commands) {
    if (command.group !== previous) {
      previous = command.group;
      $('commands').append(element('h2', previous));
    }
    const row = element('div', '', 'row');
    const button = element('button');
    button.dataset.record = command.id;
    row.append(element('span', command.title), button);
    $('commands').append(row);
  }
}
function updateGuide() {
  const buttons = all('#commands button');
  state.commands.forEach((command, index) => {
    const button = buttons[index];
    const recording = command.id === state.recording;
    button.textContent = recording ? '请按组合键…' : command.key || '未设置';
    pressed(button, recording);
    hint(button, command.title + ' · ' + button.textContent);
  });
  $('reset').disabled = !!state.recording;
  $('save').textContent = state.recording ? '取消录制' : '完成';
}
function confirmReset(confirming) {
  confirmingReset = confirming;
  $('reset').textContent = confirming ? '确认全部恢复' : '恢复默认';
  $('cancel').hidden = state.panel === 'guide' && !confirming;
  $('save').hidden = confirming;
}
function openPanel(panel) {
  const visible = panel === 'tabs' ? 'tabList' : panel;
  for (const node of all('.panel')) node.hidden = node.id !== visible;
  $('panelTitle').textContent = panels[panel][0];
  $('panelIcon').replaceChildren(icon(panels[panel][1]));
  $('scroll').scrollTop = 0;
  $('actions').hidden = panel === 'menu' || panel === 'tabs';
  $('reset').hidden = panel === 'proxy';
  $('save').textContent = panel === 'proxy' ? '应用' : '保存';
  confirmReset(false);
  if (panel === 'favorites') showSites(state.favorites);
  if (panel === 'proxy') {
    $('host').value = state.proxy.host;
    $('port').value = state.proxy.port;
    $('protocol').value = state.proxy.type;
    selectMode(state.proxy.mode);
  }
  if (panel === 'guide') populateGuide();
  $('overlay').querySelector('header button').focus({preventScroll:true});
}

function render(next) {
  const old = state;
  state = next;
  const {panel, borderless, current, tabs, proxy, mobile, stealth} = state;
  const changedPanel = old?.panel !== panel;
  if (changedPanel && !old?.panel && panel) restoreFocus = document.activeElement;
  document.documentElement.classList.toggle('dark', state.dark);
  $('overlay').hidden = !panel;
  $('handle').hidden = !borderless || !!panel;
  $('titlebar').hidden = borderless && !panel;
  $('brandName').hidden = !panel;
  $('tabs').hidden = !!panel;
  control('new').hidden = !!panel;
  $('allTabs').hidden = !!panel || tabs.length < 2;
  $('navigation').hidden = $('controls').hidden = !!panel || borderless;
  const maximize = control('maximize');
  maximize.replaceChildren(icon(state.maximized ? 'restore' : 'square'));
  hint(maximize, state.maximized ? '向下还原' : '最大化');
  const changedTabs = current !== old?.current || JSON.stringify(tabs) !== JSON.stringify(old?.tabs)
    || key('close') !== old?.commands.find(c => c.id === 'close')?.key;
  if (changedTabs) {
    $('tabs').replaceChildren(...tabs.map(tab => tabElement(tab, false)));
  }
  if (panel === 'tabs' && (changedPanel || changedTabs)) {
    $('tabList').replaceChildren(...tabs.map(tab => tabElement(tab, true)));
  }
  if (changedTabs || changedPanel || old?.borderless) fitTabs();
  const address = $('address');
  if (state.url !== old?.url || current !== old?.current) {
    if (document.activeElement !== address || current !== old?.current) address.value = state.url;
  }
  hint(address, '搜索或输入网址', key('focus'));
  control('back').disabled = !state.canBack;
  control('forward').disabled = !state.canForward;
  $('navigation').classList.toggle('loading', state.loading);
  const reload = control('reload');
  reload.replaceChildren(icon(state.loading ? 'x' : 'reload'));
  hint(reload, state.loading ? '停止载入' : '重新载入', key('reload'));
  for (const id of ['back','forward','new','home']) {
    const command = state.commands.find(c => c.id === id);
    if (command) hint(control(id), command.title, command.key);
  }
  pressed($('phone'), mobile);
  pressed($('desktop'), !mobile);
  hint($('phone'), '切换到 iPhone', key('phone'));
  hint($('desktop'), '切换到 Windows 桌面模式', key('desktop'));
  pressed(control('stealth'), stealth);
  hint(control('stealth'), stealth ? '退出置顶隐身' : '置顶并在鼠标移出时隐藏', key('stealth'));
  const clash = proxy.mode === 'clash';
  pressed(control('clash'), clash);
  hint(control('clash'), clash ? '关闭 Clash 并跟随系统' : '开启 Clash 代理', key('clash'));
  hint(control('borderless'), '进入无边框模式', key('borderless'));
  hint($('handle').querySelector('button'), '退出无边框模式', key('borderless'));
  if (!$('opacity').matches(':active')) {
    $('opacity').value = state.opacity;
    $('percent').value = state.opacity + '%';
  }
  $('opacity').title = '窗口不透明度 ' + state.opacity + '%';
  if (changedPanel) {
    $('notice').hidden = true;
    if (panel) openPanel(panel);
    else if (old?.panel) restoreFocus?.focus({preventScroll:true});
  }
  if (panel === 'menu') {
    for (const button of all('[data-theme]')) pressed(button, button.dataset.theme === state.theme);
    $('proxyName').textContent = clash ? 'Clash' : proxy.mode === 'system' ? '跟随系统' : proxy.type.toUpperCase();
    for (const id of ['external','guide','fresh']) $(id+'Key').textContent = key(id);
    control('external').disabled = !state.url;
  }
  if (panel === 'guide') updateGuide();
  if (panel === 'tabs' && changedPanel) document.querySelector('#tabList .current')?.scrollIntoView({block:'nearest'});
  $('error').hidden = !state.error;
  $('error').textContent = state.error || '';
}

document.addEventListener('click', event => {
  const button = event.target.closest('button');
  if (!button || button.disabled || !state) return;
  const {action, panel, theme, mode, record} = button.dataset;
  if (confirmingReset && button !== $('reset')) {
    confirmReset(false);
    if (button === $('cancel')) return;
  }
  if (action) uiBridge.action(action);
  else if (panel !== undefined) uiBridge.action('panel', panel);
  else if (theme) uiBridge.action('theme', theme);
  else if (mode) selectMode(mode);
  else if (record) uiBridge.action('record', state.recording === record ? '' : record);
  else if (button === $('phone') || button === $('desktop')) uiBridge.action('mobile', button === $('phone'));
  else if (button === $('reset')) {
    if (state.panel === 'favorites') showSites(state.defaults);
    else if (!confirmingReset) confirmReset(true);
    else {
      confirmReset(false);
      uiBridge.action('resetKeys');
    }
  } else if (button === $('save')) {
    if (state.panel === 'guide') uiBridge.action(state.recording ? 'record' : 'panel', '');
    else $(state.panel).requestSubmit();
  }
});
$('favorites').onsubmit = event => {
  event.preventDefault();
  uiBridge.action('favorites', Array.from(all('.site'), row => ({
    name: row.querySelector('[name=name]').value, url: row.querySelector('[name=url]').value
  })));
};
$('proxy').onsubmit = event => {
  event.preventDefault();
  const port = $('port').value.trim();
  uiBridge.action('proxy', {
    mode:proxyMode, type:$('protocol').value, host:$('host').value,
    port:/^\d+$/.test(port) ? Number(port) : 0
  });
};
$('navigation').onsubmit = event => {
  event.preventDefault();
  const value = $('address').value.trim();
  if (value) {
    $('address').blur();
    uiBridge.action('navigate', value);
  }
};
$('address').onblur = () => { $('address').value = state?.url || ''; };
$('address').onkeydown = event => {
  if (event.key === 'Escape' && !event.isComposing) $('address').blur();
};
$('opacity').oninput = event => {
  $('percent').value = event.target.value + '%';
  uiBridge.action('opacity', Number(event.target.value));
};
uiBridge.onState(render);
uiBridge.onFocus(() => {
  $('address').focus();
  $('address').select();
});
uiBridge.onNotice(text => {
  $('notice').textContent = text;
  $('notice').hidden = !text;
  clearTimeout(noticeTimer);
  noticeTimer = setTimeout(() => { $('notice').hidden = true; }, 3500);
});
uiBridge.action('ready');
