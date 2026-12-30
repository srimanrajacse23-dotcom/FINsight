// Requires playwright-core and installed Chrome. Only accepts showcase loopback origins.
const {chromium} = require('playwright-core');
const {readFileSync} = require('node:fs');
const {X509Certificate, createHash} = require('node:crypto');
const assert = require('node:assert/strict');
const cert = new X509Certificate(readFileSync(process.argv[2]));
const pin = createHash('sha256').update(cert.publicKey.export({
  type: 'spki', format: 'der'
})).digest('base64');

async function qualifyProfiles(page, origin) {
  const wait = ms => page.waitForTimeout(ms);
  const route = (profile, tab) => origin + '/#/dashboard/' + profile + '/' + tab;
  const tap = async (x,y) => { await page.mouse.click(x,y); await wait(450); };
  const read = path => page.waitForResponse(r =>
    new URL(r.url()).pathname === '/api/v1/' + path && r.ok(), {timeout:15000});
  for (const profile of ['personal','business','freelancer','merchant']) {
    const overview = read('insights/' + profile);
    await page.goto(route(profile,'home'));
    await wait(900);
    await page.waitForURL(route(profile,'home'),{timeout:6000});
    const review = read('insights/' + profile + '/review');
    await tap(214,28);
    const summary = await (await overview).json();
    const data = await (await review).json();
    assert.equal(summary.profile, profile);
    const sum = index => Object.values(data.days).reduce((a,row) => a + row[index],0);
    assert.equal(sum(0),summary.totals.income);
    assert.equal(sum(1),summary.totals.expenses);
    assert.equal(sum(0)-sum(1),summary.totals.net);
    await wait(550);
    await tap(28,28);
    for (const [i,tab] of ['pay','track','plan','coach','home'].entries()) {
      await tap([116,195,273,350,39][i],802);
      await page.waitForURL(route(profile,tab),{timeout:5000});
      assert.ok((await page.screenshot()).length>5000,profile+' '+tab+' rendered');
    }
    console.log(profile, 'review reconciled and five destinations opened');
  }
  await page.goto(route('personal','home'));
  await wait(1050);
  await page.keyboard.press('Control+k');
  await wait(800);
  await tap(115,228);
  await page.keyboard.insertText('Archive');
  const first = read('insights/personal/search');
  await page.keyboard.press('Enter');
  const results = await (await first).json();
  assert.equal(results.items.length,20);
  assert.equal(results.more,true);
  await wait(600);
  const next = read('insights/personal/search');
  await tap(143,478);
  const second = await (await next).json();
  assert.equal(second.items.length,20);
  assert.equal(new Set([...results.items,...second.items].map(r=>r.id)).size,40);
  await tap(28,28);
  console.log('Archive search returned 40 distinct records across two pages');
}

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
  const snapshot = page.waitForResponse(r => r.url().endsWith('/snapshot?compact=true&paged=true&lean=true&schedules=true') && r.ok());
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
  const dashboard = await (await snapshot).json();
  assert.equal(dashboard.transactions.length, expected);
  assert.equal(pages, 0);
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
    if (process.argv.includes('--release')) {
      await qualifyProfiles(page,origin);
      const bearer = await (await restored).request().headerValue('authorization');
      assert.ok(bearer?.startsWith('Bearer '));
      const samples = await page.evaluate(async authorization => {
        const profiles = ['personal','business','freelancer','merchant'];
        const timings = [];
        for (let round = 0; round < 12; round++) {
          await Promise.all(profiles.map(async profile => {
            const start = performance.now();
            const response = await fetch('/api/v1/insights/'+profile, {
              headers:{authorization}, cache:'no-store', redirect:'error',
              signal:AbortSignal.timeout(15000)
            });
            if (!response.ok) throw Error('Dashboard HTTP '+response.status);
            const data = await response.json();
            if (data.profile !== profile || data.totals.income-data.totals.expenses !== data.totals.net)
              throw Error('Dashboard reconciliation failed');
            timings.push(performance.now()-start);
          }));
        }
        return timings.sort((a,b)=>a-b);
      },bearer);
      assert.equal(samples.length,48);
      console.log('48 authenticated dashboard reads, concurrency 4, p95',Math.ceil(samples[45]),'ms');
    } else {
    const search = async (action, term, offset) => {
      const match = page.waitForResponse(r => r.url().endsWith('/history/search') && r.ok());
      await action();
      const response = await match;
      const request = response.request().postDataJSON();
      assert.equal(request.term, term);
      assert.equal(request.offset, offset);
      const {transactions, more, total} = await response.json();
      assert.equal(transactions.length, 20);
      assert.equal(more, offset+20 < total);
      if (term === 'stress') assert.equal(total, 5000);
      await page.waitForTimeout(650);
      return transactions.map(t => t.id);
    };
    await search(() => page.mouse.click(195, 802), '', 0);
    const first = await search(async () => {
      await page.mouse.click(140, 311);
      await page.keyboard.insertText('stress');
    }, 'stress', 0);
    const second = await search(() => page.mouse.click(263, 456), 'stress', 20);
    assert.ok(second.every(id => !first.includes(id)));
    const last = await search(() => page.mouse.click(312, 456), 'stress', 4980);
    const expected = Array.from({length:5000}, (_,i) => 'stress'+i).sort();
    assert.deepEqual(last, expected.slice(-20));
    const back = await search(() => page.mouse.click(77, 456), 'stress', 0);
    assert.deepEqual(back, first);
    assert.equal(pages, 0);
    console.log('Compact dashboard and mobile pages 1, 2, 250 and 1 passed');
    if (process.argv.includes('--history')) {
      const payments = async (x,y,offset) => {
        const next = page.waitForResponse(r => r.url().includes('/history/payments?') && r.ok());
        await page.mouse.click(x,y);
        const response = await next;
        assert.equal(Number(new URL(response.url()).searchParams.get('offset')),offset);
        const result = await response.json();
        assert.equal(result.total,42);
        await page.waitForTimeout(700);
        return result.payments;
      };
      const pending = await payments(115,802,0);
      assert.equal(pending[0].status,'pending');
      await page.mouse.move(211,440);
      await page.mouse.wheel(0,520);
      await page.waitForTimeout(700);
      const middle = await payments(254,512,20);
      const end = await payments(254,512,40);
      assert.equal(end.length,2);
      assert.equal(new Set([...pending,...middle,...end].map(p=>p.id)).size,42);
      assert.ok(end.every(p=>p.due && p.frequency && p.status==='successful'));
      console.log('42 distinct payment records, including a pending review and 41 completed schedules');
    }
    }
    const logout = page.waitForResponse(r => r.url().endsWith('/auth/logout') && r.ok());
    await page.mouse.click(355, 27);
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
    if (process.argv.includes('--release')) {
      await measure(browser, 'https://127.0.0.1:8458', process.argv[3], 10);
      return;
    }
    await measure(browser, 'http://127.0.0.1:8039', process.argv[3], 146);
    await measure(browser, 'https://127.0.0.1:8443', process.argv[4], 10);
  } finally {
    await browser.close();
  }
})().catch(e => {console.error(e);process.exitCode = 1;});
