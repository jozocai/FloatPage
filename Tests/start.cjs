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
    assert.deepEqual(await page.locator('nav a').evaluateAll(links =>
      links.map(link => [link.textContent.trim(), link.href])), [
      ['Google', 'https://www.google.com/'],
      ['哔哩哔哩', 'https://www.bilibili.com/'],
      ['知乎', 'https://www.zhihu.com/'],
      ['小红书', 'https://www.xiaohongshu.com/explore'],
      ['大众点评', 'https://www.dianping.com/']
    ]);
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
          [...document.querySelectorAll('input, button, nav a, nav svg')].every(element => {
            const r = element.getBoundingClientRect();
            return r.width > 0 && r.height > 0 && r.left >= 0 && r.top >= 0 &&
              r.right <= innerWidth && r.bottom <= innerHeight &&
              (!element.matches('nav a') || element.scrollWidth <= element.clientWidth + 1);
          }));
        assert.ok(fits, 'Overflow at ' + label);
        assert.equal(await page.evaluate(() => matchMedia('(prefers-color-scheme: dark)').matches),
          colorScheme === 'dark', label);
        if (captures) await page.screenshot({ path: path.join(captures, 'start-' + label + '.png') });
      }
    }

    await page.evaluate(() => {
      window.sent = [];
      window.webkit = { messageHandlers: { openAddress: { postMessage: value => sent.push(value) } } };
    });
    const input = page.locator('input');
    await input.fill('   ');
    await input.press('Enter');
    await input.fill(' 测试 C++ & 网页 ');
    await input.press('Enter');
    const url = 'https://example.org/doc?a=1&b=2';
    await input.fill(url);
    await page.locator('button').click();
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
