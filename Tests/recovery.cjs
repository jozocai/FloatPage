// Run with node Tests/recovery.cjs after installing Playwright and WebKit.
const assert = require('node:assert/strict');
const path = require('node:path');
const { pathToFileURL } = require('node:url');
const { webkit } = require('playwright');

const file = pathToFileURL(path.join(__dirname, '../Resources/Redirect.html')).href;
const links = [
  ['小红书', 'https://www.xiaohongshu.com/explore'],
  ['RedNote', 'https://www.rednote.com/'],
  ['临时会话', 'floatpage://fresh-xhs']
];

async function check() {
  const browser = await webkit.launch({ executablePath: process.env.WEBKIT_EXECUTABLE_PATH });
  try {
    const page = await browser.newPage();
    const errors = [], requests = [];
    page.on('pageerror', error => errors.push(error.message));
    page.on('console', message => {
      if (message.type() === 'error') errors.push(message.text());
    });
    await page.route(/^https?:/, route => {
      requests.push(route.request().url());
      return route.fulfill({ status: 200, body: 'OK' });
    });
    await page.goto(file);
    assert.equal(await page.title(), '小红书跳转已暂停');
    assert.equal(await page.locator('script, iframe, form, [onclick]').count(), 0);
    assert.deepEqual(await page.locator('a').evaluateAll(nodes =>
      nodes.map(link => [link.textContent.trim(), link.getAttribute('href')])), links);
    assert.equal(await page.evaluate(() => getComputedStyle(document.body).display), 'grid',
      'The CSP hash must match the inline stylesheet');

    for (const [width, height] of [[360, 234], [390, 510], [474, 510], [900, 650]]) {
      await page.setViewportSize({ width, height });
      for (const colorScheme of ['light', 'dark']) {
        await page.emulateMedia({ colorScheme });
        const fits = await page.evaluate(() =>
          document.documentElement.scrollHeight <= innerHeight &&
          document.documentElement.scrollWidth <= innerWidth &&
          [...document.querySelectorAll('svg, h1, p, a, footer')].every(node => {
            const r = node.getBoundingClientRect();
            return r.width > 0 && r.height > 0 && r.left >= 0 && r.top >= 0 &&
              r.right <= innerWidth && r.bottom <= innerHeight;
          }));
        assert.ok(fits, `Recovery page overflow at ${width}x${height} in ${colorScheme} mode`);
      }
    }
    assert.deepEqual(requests, [], 'The recovery page must load offline');
    // The native navigation delegate handles the third link inside FloatPage.
    for (const [index, [, url]] of links.slice(0, 2).entries()) {
      await page.goto(file);
      await Promise.all([
        page.waitForURL(url, { timeout: 5000 }),
        page.locator('a').nth(index).click()
      ]);
    }
    assert.deepEqual(requests, links.slice(0, 2).map(([, url]) => url));
    assert.deepEqual(errors, []);
    console.log('Recovery page passed in WebKit', browser.version());
  } finally {
    await browser.close();
  }
}

check().catch(error => {
  console.error(error);
  process.exitCode = 1;
});
