// Requires playwright-core and installed Chrome. Only accepts showcase loopback origins.
const {chromium} = require('playwright-core');
const {readFileSync} = require('node:fs');
const {X509Certificate, createHash} = require('node:crypto');
const assert = require('node:assert/strict');
const cert = new X509Certificate(readFileSync(process.argv[2]));
const pin = createHash('sha256').update(cert.publicKey.export({
  type: 'spki', format: 'der'
})).digest('base64');

async function measure(browser, origin, login, expected) {
  const user = JSON.parse(readFileSync(login, 'utf8'));
  assert.equal(user.email, 'demo@example.com');
  const page = await browser.newPage({viewport: {width: 1200, height: 820}});
  const session = await page.context().newCDPSession(page);
  const heap = async () => (await session.send('Runtime.getHeapUsage')).usedSize;
  const mib = n => (n / 1048576).toFixed(1);
  let pages = 0;
  const errors = [];
  page.on('response', r => {
    if (r.url().includes('/snapshot/history')) pages++;
    if (r.status() >= 400) errors.push(r.status());
  });
  page.on('pageerror', () => errors.push('page error'));
  page.on('console', e => { if (e.type() === 'error') errors.push('console error'); });
  page.on('requestfailed', () => errors.push('request failed'));
  const response = await page.goto(origin);
  if (origin.startsWith('https')) {
    assert.equal(response.headers()['strict-transport-security'], 'max-age=31536000');
  }
  await page.waitForTimeout(3500);
  await session.send('HeapProfiler.collectGarbage');
  const initial = await heap();
  await page.mouse.click(520,373);
  await page.keyboard.insertText(user.email);
  await page.mouse.click(550,436);
  await page.keyboard.insertText(user.password);
  const ready = page.waitForResponse(r => new URL(r.url()).pathname.endsWith('/analytics/overview') && r.ok(), {timeout: 90000});
  let peak = initial, samples = 0, done = false;
  const sampling = (async () => {
    while (!done) {
      peak = Math.max(peak, await heap());
      samples++;
      await new Promise(resolve => setTimeout(resolve, 100));
    }
  })();
  try {
    await page.mouse.click(607,514);
    await ready;
    await page.waitForTimeout(2000);
  } finally {
    done = true;
    await sampling;
  }
  await session.send('HeapProfiler.collectGarbage');
  console.log({origin, pages, samples, initialMiB:mib(initial),
    sampledPeakMiB:mib(peak), retainedMiB:mib(await heap())});
  assert.equal(pages, expected);
  assert.deepEqual(errors, []);
  if (origin.startsWith('https')) {
    const refreshCookie = async () => (await page.context().cookies()).find(c => c.name === 'fin_refresh');
    const cookie = await refreshCookie();
    assert.ok(cookie && cookie.secure && cookie.httpOnly && cookie.sameSite === 'Strict');
    const restored = page.waitForResponse(r => new URL(r.url()).pathname.endsWith('/analytics/overview') && r.ok());
    await page.setViewportSize({width:390, height:844});
    await page.reload();
    await restored;
    const rotated = await refreshCookie();
    assert.ok(rotated && rotated.value !== cookie.value);
    await page.waitForTimeout(1200);
    const logout = page.waitForResponse(r => r.url().endsWith('/auth/logout') && r.ok());
    await page.mouse.click(344, 27);
    await logout;
    await page.waitForTimeout(600);
    assert.ok(!(await refreshCookie()));
    assert.deepEqual(errors, []);
    console.log('Secure refresh rotation and mobile logout passed');
  }
  await page.close();
}

(async () => {
  const browser = await chromium.launch({channel:'chrome', headless:false,
    args:['--new-window','--ignore-certificate-errors-spki-list='+pin]});
  try {
    await measure(browser, 'http://127.0.0.1:8039', process.argv[3], 0);
    await measure(browser, 'https://127.0.0.1:8443', process.argv[4], 25);
  } finally {
    await browser.close();
  }
})().catch(e => {console.error(e);process.exitCode = 1;});
