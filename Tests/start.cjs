// With Playwright and its browser binaries installed, run node Tests/start.cjs
// or pass a single engine name, e.g. node Tests/start.cjs webkit.
// Set START_SCREENSHOTS to a directory for optional layout captures.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { pathToFileURL } = require('node:url');
const { chromium, webkit } = require('playwright');

const file = path.join(__dirname, '../Resources/Start.html');
const engines = { chromium, webkit };
const captures = process.env.START_SCREENSHOTS;
if (captures) fs.mkdirSync(captures, { recursive: true });

const defaults = [
  { name: 'Google', url: 'https://www.google.com/' },
  { name: '哔哩哔哩', url: 'https://www.bilibili.com/' },
  { name: '知乎', url: 'https://www.zhihu.com/' },
  { name: '小红书', url: 'https://www.xiaohongshu.com/explore' },
  { name: '大众点评', url: 'https://www.dianping.com/' }
];

async function checkFavorites(page, engine) {
  const anchors = page.locator('nav a');
  const getSites = () => anchors.evaluateAll(links =>
    links.map(a => ({ name: a.textContent.trim(), url: a.href })));
  const getIcons = () => anchors.evaluateAll(links =>
    links.map(a => a.querySelector('svg')?.outerHTML || a.querySelector('.tile').dataset.initial));
  const update = sites => page.evaluate(value => window.setFavorites(value), sites);
  const icons = await getIcons();
  assert.deepEqual(await getSites(), defaults);
  assert.ok(icons.every(value => value.startsWith('<svg')));
  const edit = page.getByRole('button', { name: '编辑常用网站' });
  await page.setViewportSize({ width: 360, height: 235 });
  await edit.click();
  assert.deepEqual(await page.evaluate(() => window.edits), ['edit']);

  const custom = [
    { name: '发现', url: 'https://www.xiaohongshu.com/explore' },
    { name: '工作室与所有项目资料', url: 'https://work.example.org/' },
    { name: '👩🏽‍💻编程', url: 'http://localhost:3000/docs?type=a&lang=b' },
    { name: '地图', url: 'https://maps.google.com/' },
    { name: '旅行', url: 'https://travel.example.com/' }
  ];
  assert.equal(await update(custom), true);
  assert.deepEqual(await getSites(), custom);
  assert.deepEqual(await getIcons(), [icons[3], '工', '👩🏽‍💻', icons[0], '旅']);
  assert.deepEqual(await anchors.evaluateAll(links => links.map(a => a.title)),
    custom.map(site => site.name + '\n' + site.url));
  assert.ok(await anchors.nth(1).locator('.name').evaluate(label =>
    label.scrollWidth > label.clientWidth && getComputedStyle(label).textOverflow === 'ellipsis'));
  assert.ok(await anchors.evaluateAll(links => links.every(a => a.scrollWidth <= a.clientWidth + 1)));
  if (captures) {
    await page.mouse.move(1, 1);
    for (const [width, height, colorScheme] of [[360, 235, 'dark'], [474, 510, 'light']]) {
      await page.setViewportSize({width, height});
      await page.emulateMedia({colorScheme});
      await page.screenshot({ path: path.join(captures, `custom-${engine}-${width}x${height}-${colorScheme}.png`) });
    }
  }

  // Keep real links so browser and native modifier-click handling sees the destination.
  await page.evaluate(() => {
    window.clicks = [];
    document.addEventListener('click', event => {
      const link = event.target.closest('nav a');
      if (!link) return;
      clicks.push([event.defaultPrevented, event.metaKey, event.ctrlKey, link.href]);
      event.preventDefault();
    });
  });
  await anchors.nth(1).dispatchEvent('click', { metaKey: true });
  await anchors.nth(1).dispatchEvent('click', { ctrlKey: true });
  assert.deepEqual(await page.evaluate(() => window.clicks), [
    [false, true, false, custom[1].url], [false, false, true, custom[1].url]
  ]);

  const literal = '<img src=x onerror=alert(1)>';
  const second = [{name: literal, url: 'https://google.com.example.org/'}, ...defaults.slice(1)];
  assert.equal(await update(second), true);
  assert.deepEqual(await getSites(), second);
  assert.deepEqual(await getIcons(), ['<', ...icons.slice(1)]);
  assert.equal(await page.locator('nav img').count(), 0);
  for (const bad of ['javascript:alert(1)', 'data:text/html,abc', 'file:///local',
                     'https://name:password@example.org/', 'http://name@example.org/',
                     'https://[', '//example.org/', '/relative']) {
    assert.equal(await update([...custom.slice(0, 4), {name: '无效', url: bad}]), false);
  }
  for (const bad of [null, [], custom.slice(1), [...custom, defaults[0]],
                     [null, ...custom.slice(1)], [{name: '  ', url: custom[0].url}, ...custom.slice(1)]]) {
    assert.equal(await update(bad), false);
  }
  assert.deepEqual(await getSites(), second, 'Reject malformed updates without partially applying them');
  for (const sites of [defaults, custom, defaults]) assert.equal(await update(sites), true);
  assert.deepEqual(await getSites(), defaults);
  assert.deepEqual(await getIcons(), icons);
  await edit.press('Enter');
  assert.deepEqual(await page.evaluate(() => window.edits), ['edit', 'edit']);
}

async function check(name) {
  assert.ok(name in engines, 'Choose chromium or webkit');
  const executablePath = process.env[name.toUpperCase() + '_EXECUTABLE_PATH'];
  const browser = await engines[name].launch({ executablePath });
  try {
    const page = await browser.newPage();
    const errors = [], requests = [];
    page.on('pageerror', error => errors.push(error.message));
    await page.route(/^https?:/, route => {
      requests.push(route.request().url());
      return route.fulfill({ status: 200, body: 'OK' });
    });
    // Chromium policy on managed machines can block all file:// URLs.
    if (name === 'webkit') await page.goto(pathToFileURL(file).href);
    else await page.setContent(fs.readFileSync(file, 'utf8'));
    assert.equal(await page.title(), '浮页');
    assert.equal(await page.locator('footer#stealthKey').textContent(), '置顶隐身  ⇧⌘H');

    for (const [width, height] of [
      [360, 235], [375, 510], [390, 580], [393, 510], [430, 510], [474, 510], [900, 660]
    ]) {
      await page.setViewportSize({ width, height });
      for (const colorScheme of ['light', 'dark']) {
        const label = `${name}-${width}x${height}-${colorScheme}`;
        await page.emulateMedia({ colorScheme });
        const fits = await page.evaluate(() =>
          document.documentElement.scrollHeight <= innerHeight &&
          document.documentElement.scrollWidth <= innerWidth &&
          [...document.querySelectorAll('input, button, nav a, nav svg, nav .name')].every(element => {
            const r = element.getBoundingClientRect();
            return r.width > 0 && r.height > 0 && r.left >= 0 && r.top >= 0 &&
              r.right <= innerWidth && r.bottom <= innerHeight &&
              element.contains(document.elementFromPoint(r.x + r.width / 2, r.y + r.height / 2)) &&
              (!element.matches('nav a, .name') || element.scrollWidth <= element.clientWidth + 1);
          }));
        assert.ok(fits, 'Overflow at ' + label);
        assert.equal(await page.evaluate(() => matchMedia('(prefers-color-scheme: dark)').matches),
          colorScheme === 'dark', label);
        if (captures) await page.screenshot({ path: path.join(captures, 'start-' + label + '.png') });
      }
    }

    await page.evaluate(() => {
      window.sent = [];
      window.edits = [];
      window.webkit = { messageHandlers: {
        openAddress: { postMessage: value => sent.push(value) },
        editFavorites: { postMessage: value => edits.push(value) }
      }};
    });
    await checkFavorites(page, name);
    const input = page.locator('input');
    await input.fill('   ');
    await input.press('Enter');
    await input.fill(' 测试 C++ & 网页 ');
    await input.press('Enter');
    const url = 'https://example.org/doc?a=1&b=2';
    await input.fill(url);
    await page.locator('form button').click();
    assert.deepEqual(await page.evaluate(() => window.sent), ['测试 C++ & 网页', url]);
    assert.deepEqual(requests, [], 'Native start page must work offline');

    await page.evaluate(() => { delete window.webkit; });
    const text = '测试 & 搜索';
    await input.fill(text);
    const target = 'https://www.bing.com/search?q=' + encodeURIComponent(text);
    await Promise.all([page.waitForURL(target, { timeout: 5000 }), input.press('Enter')]);
    assert.deepEqual(requests, [target]);
    assert.deepEqual(errors, []);
    console.log(name, browser.version(), 'passed');
  } finally {
    await browser.close();
  }
}

(async () => {
  for (const name of process.argv.length > 2 ? process.argv.slice(2) : Object.keys(engines)) {
    await check(name);
  }
})().catch(error => {
  console.error(error);
  process.exitCode = 1;
});
