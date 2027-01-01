// Called only by the disposable loopback launcher in three_phones.cjs.
const assert = require('node:assert/strict');
const { randomUUID } = require('node:crypto');

module.exports = async function exercise({p, profile, api}, origin) {
  p.setDefaultTimeout(20000);
  const wait = ms => p.waitForTimeout(ms);
  const control = (role, name) => p.getByRole(role, {name, exact: typeof name === 'string'}).first();
  async function press(name, role='button') {
    await control(role,name).evaluate(node => node.click());
    await wait(520);
  }
  async function optIn() {
    if (!process.env.FINSIGHT_TEST_GROQ_FALLBACK) return;
    const toggle = p.getByRole('switch', {name:/Groq/}).or(p.getByRole('checkbox',{name:/Groq/})).first();
    await toggle.waitFor();
    assert.equal(await toggle.getAttribute('aria-checked'),'false');
    await toggle.evaluate(node=>node.click());
    await wait(520);
    assert.equal(await toggle.getAttribute('aria-checked'),'true');
  }
  async function verifyCoach(response) {
    const result=await response;
    if(process.env.FINSIGHT_TEST_GROQ_FALLBACK)assert.equal(result.request().postDataJSON().groq,true);
    assert.match((await result.json()).source,/FLAN-T5/);
  }
  async function checkChat() {
    if(!process.env.FINSIGHT_TEST_CHAT)return;
    await press('Open Coach chat');
    await control('button','Clear chat').waitFor();
    const result=p.waitForResponse(r=>r.url().endsWith('/coach/chat'));
    await press('What is my forecast?', 'checkbox');
    const response=await result;
    assert.equal(response.request().postDataJSON().profile,profile);
    assert.equal(response.request().postDataJSON().consent,false);
    assert.equal(response.status(),200);
    assert.match(response.headers()['content-type'],/ndjson/);
    await p.locator('[aria-label*="FLAN-T5"]').or(p.getByText(/FLAN-T5/)).first().waitFor({state:'attached'});
    await control('button','Send question').waitFor();
    await press('Clear chat');
    await press('Back');
    console.log(profile,'chat opened, received fallback and cleared');
  }
  const show = async tab => {
    const url = origin+'/#/dashboard/'+profile+'/'+tab;
    await p.goto(url);
    await p.waitForURL(url);
    await wait(950);
    await control('button','Financial review').waitFor();
  };
  async function select(names) {
    for (const name of names) {
      await press(name,'checkbox');
      assert.equal(await control('checkbox',name).getAttribute('aria-checked'),'true',name);
    }
    console.log(profile,'selected', names.join(', '));
  }
  await p.locator('flt-semantics-placeholder').evaluate(node => node.click());
  await control('button','Financial review').waitFor();
  assert.equal(await p.locator('input[type=password]').count(),0,'Dormant sign-in field');
  await p.screenshot({path:'build/journey-'+profile+'.png'});
  await press('Trends');
  await select(['Money in','Money out','Net']);
  await p.screenshot({path:'build/flow-'+profile+'.png'});
  await press('Close');
  if(profile==='personal'){
    const before=await api('wallet/home');
    const total=data=>data.accounts.reduce((n,a)=>n+a.balance,0);
    const tag='Test '+randomUUID().slice(0,8);
    await press('Add Income');
    await p.keyboard.insertText('43.21');
    await p.keyboard.press('Tab');
    await p.keyboard.insertText(tag);
    await p.context().setOffline(true);
    try {
      await press('Save draft');
    } finally {
      await p.context().setOffline(false);
    }
    await show('track');
    await press(/^Drafts · 1/);
    const synced=p.waitForResponse(r=>r.url().endsWith('/continuity') && r.ok());
    await press('Sync drafts');
    await synced;
    const drafts=(await api('continuity')).drafts;
    assert.equal(drafts.length,1);
    assert.equal(drafts[0].description,tag);
    assert.equal(total(await api('wallet/home')),total(before));
    console.log('Offline draft synced without posting');
    await press(new RegExp(tag));
    const saved=p.waitForResponse(r=>r.url().endsWith('/transactions')&&r.request().method()==='POST');
    await press('Save transaction');
    const result=await saved;
    assert.ok(result.ok(),'Posting failed '+result.status());
    assert.equal((await api('continuity')).drafts.length,0);
    assert.equal(result.request().postDataJSON().description,tag);
    assert.equal(total(await api('wallet/home')),total(before)+4321);
    console.log('Income posted and reconciled');
    await show('track');
    await press(new RegExp(tag));
    await press('Reverse');
    const reversed=p.waitForResponse(r=>new URL(r.url()).pathname.endsWith('/reverse')&&r.request().method()==='POST');
    await press('Confirm reversal');
    assert.ok((await reversed).ok(),'Reversal failed');
    assert.equal(total(await api('wallet/home')),total(before));
    console.log('Reversal restored the original total');
    await press('Next page');
    await press('Previous page');
    await press('Reports & analytics');
    await select(['Week','Quarter','Year','Month']);
    await press('Forecast accuracy');
    await press('Back');
    await press('Back');
    await show('plan');
    await select(['Budgets','Bills','Goals','Insurance','What if']);
    for(const name of ['Loan planner','Net worth']){
      await press(name);
      await press('Back');
    }
    await press('Virtual gold');
    await control('heading',/Gold market/).waitFor();
    await press('Back');
    await show('pay');
    await press('Hide balances');
    await press('Show balances');
    await show('coach');
    await checkChat();
    await optIn();
    const inference=process.env.FINSIGHT_COACH==='hybrid' && p.waitForResponse(r=>r.url().endsWith('/coach/query') && r.ok());
    await press('Analyse spending');
    if(inference)await verifyCoach(inference);
  }else{
    await show('pay');
    await select({
      merchant:['Overview','People','Products','Stock','Sales','Closing','Insights'],
      business:['Overview','People','Invoices','Statements','Journal'],
      freelancer:['Overview','Clients','Projects','Time','Invoices','Insights']
    }[profile]);
    await show('track');
    await control('button','Refresh').waitFor();
    await show('plan');
    await select([/^Reserve ·/,/^Main ·/]);
    for(const name of ['New account','Transfer','Reconcile','Income','Expense']){
      await press(name);
      await press('Cancel');
    }
    console.log(profile,'account forms opened and cancelled');
    await show('coach');
    await press('Ask Coach & explore scenarios');
    await checkChat();
    await optIn();
    const inference=process.env.FINSIGHT_COACH==='hybrid' && p.waitForResponse(r=>r.url().endsWith('/work-coach/'+profile)&&r.ok()&&r.request().postDataJSON()?.question==='Income');
    await press('Income','checkbox');
    if(inference)await verifyCoach(inference);
    await press('Back');
  }
  await show('home');
  if(profile==='personal'){
    await press(/^Receipts & review/);
    await control('button','Choose receipt image').waitFor();
    await press('Back');
    await press(/^Personal planning/);
    for(const name of ['Subscriptions','Reserve','Debts'])await press(name,'tab');
    await press('Back');
  }
  if(profile==='business'||profile==='freelancer'){
    await press(profile==='business'?'Payroll & operations':'Proposals & retainers');
    console.log(profile,'operations opened');
    await press('Back');
  }
  await press('Search records');
  await control('button','Find records').waitFor();
  await press('Back');
  await press(/^Money centre · Calendar/);
  await select(['Alerts','Search','Reports','Coach']);
  await press('Coach scenarios');
  const forecast=p.waitForResponse(r=>r.url().endsWith('/household/coach/'+profile)&&r.ok());
  await press('Ask Coach');
  assert.equal((await (await forecast).json()).topic,'forecast');
  await press('Back');
  await select(['Vault','Calendar']);
  await press('Back');
  await press('Account settings');
  if(profile!=='merchant'){
    const path={personal:'portfolio',business:'year/',freelancer:'contracts'}[profile];
    const loaded=p.waitForResponse(r=>r.url().includes('/review-tools/'+path)&&r.ok());
    await press({personal:/Portfolio & markets/,business:/Financial year & GST/,freelancer:/Contract signatures/}[profile]);
    await loaded;
    await press('Back');
    console.log('Review opened',profile);
  }
  if(profile==='personal'){
    await press(/^Family budget/);
    await control('button','Set limit').waitFor();
    await press('Back');
    await press(/^Bills & reviews/);
    await control('button','Refresh').waitFor();
    await press('Back');
    console.log('Family budget and commitments opened');
  }
  await press(/worksheets/i);
  await control('button','Add record').waitFor();
  const sheet=await api('desk/'+profile);
  assert.equal(Object.keys(sheet.forms).length,{personal:18,business:7,freelancer:7,merchant:6}[profile]);
  await press('Back');
  assert.deepEqual(sheet.scenarios, {
    personal:['Net worth','Investment benchmark','Gold accumulation','Warranty','Financial milestone','Life change','Group split','Emergency reserve','Household budget','Savings challenge','Credit usage','Recurring investment','Retirement','Debt strategies'],
    business:['Break even','Cash runway','Working capital'],
    freelancer:['Client risk','Capacity'],
    merchant:['Supplier comparison','Price change']
  }[profile]);
  for (const kind of sheet.scenarios) assert.ok(sheet.forms[kind]?.length > 1,kind);
  console.log(profile,'planning worksheets loaded');
  await press(/^Personalise/);
  await press('Move down');
  await press('Dark appearance','switch');
  await press(/^Bahasa Melayu/,'switch');
  await control('switch','Paparan gelap').waitFor();
  await p.screenshot({path:'build/night-'+profile+'.png'});
  await press(/^Bahasa Melayu/,'switch');
  await press('Back');
  await press('Log out');
  await press('Cancel');
  await press('Log out');
  await press('Log out');
  await control('button','Log in').waitFor();
  console.log(profile,'signed out');
};
