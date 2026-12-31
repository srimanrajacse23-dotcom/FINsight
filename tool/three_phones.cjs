// Only run against the disposable loopback launcher. Never print bearer tokens.
const {chromium}=require('playwright-core');
const {readFileSync}=require('node:fs');
const {X509Certificate,createHash,randomUUID}=require('node:crypto');
const assert=require('node:assert/strict');
const origin=process.argv.includes('--isolated') ? 'https://127.0.0.1:8461' : 'https://127.0.0.1:8460';
const cert=new X509Certificate(readFileSync(process.argv[2]));
const pin=createHash('sha256').update(cert.publicKey.export({type:'spki',format:'der'})).digest('base64');
const users=JSON.parse(readFileSync(process.argv[3],'utf8'));
const browsers=[],errors=[];
const wait=ms=>new Promise(resolve=>setTimeout(resolve,ms));
const listen=(page,path)=>page.waitForResponse(r=>new URL(r.url()).pathname==='/api/v1/'+path&&r.ok(),{timeout:30000});
async function phone(user,index){
  const profile=['personal','merchant','business','freelancer'][index];
  assert.equal(user.email,(index===3?'business':profile)+'@example.com');
  const browser=await chromium.launch({channel:'chrome',headless:false,args:['--new-window','--ignore-certificate-errors-spki-list='+pin,'--disable-background-timer-throttling','--disable-renderer-backgrounding','--window-position='+(index*280)+',30']});
  browsers.push(browser);
  const p=await browser.newPage({viewport:{width:1200,height:820}});
  p.on('pageerror',e=>errors.push(e.name));
  p.on('console',m=>{if(m.type()==='error'&&!m.text().includes('Failed to load resource'))errors.push(m.text().slice(0,90))});
  const coldStart = process.argv.includes('--cold-start') && index === 0;
  let probes=0, logins=0;
  if(coldStart){
    await p.route(origin+'/ready', async route=>{
      assert.equal(route.request().method(),'GET');
      assert.equal(route.request().headers().authorization,undefined);
      if(++probes===1) return route.fulfill({status:502,body:'Sleeping instance'});
      return route.continue();
    });
    p.on('request',r=>{if(r.url()===origin+'/api/v1/auth/login')logins++;});
  }
  await p.goto(origin);
  await p.waitForResponse(r=>r.url().endsWith('/auth/refresh'),{timeout:8000}).catch(()=>{});
  await wait(1700);
  const login=listen(p,'auth/login'), pulse=listen(p,'pulse');
  await p.mouse.click(520,373);
  await p.keyboard.insertText(user.email);
  await p.mouse.click(550,436);
  await p.keyboard.insertText(user.password);
  await p.mouse.click(607,514);
  const auth=await (await login).json();
  assert.equal(auth.user.id,user.uid);
  await pulse;
  if(coldStart){
    assert.ok(probes>=2,'Readiness must recover before login');
    assert.equal(logins,1,'Do not replay a login');
    console.log('Gateway recovery and single login verified');
  }
  const api=async(path,body,status=200)=>{
    const result=await p.evaluate(async({token,path,body})=>{
      const res=await fetch('/api/v1/'+path,{method:body?'POST':'GET',headers:{Authorization:'Bearer '+token,'Content-Type':'application/json'},body:JSON.stringify(body)});
      return {status:res.status,data:await res.json()};
    },{token:auth.access,path,body});
    assert.equal(result.status,status,path+' returned '+result.status);
    return result.data;
  };
  await p.setViewportSize({width:390,height:844});
  await p.goto(origin+'/#/dashboard/'+profile+'/home');
  await wait(1600);
  console.log(profile,'signed in and polling');
  return {p,api,profile};
}
async function transfer(payer,receiver,invoice){
  const amount=invoice?10000:27500;
  const source=(await payer.api('wallet/home')).accounts.sort((a,b)=>b.balance-a.balance)[0];
  const baseline=await receiver.api('pulse');
  const daily=(await receiver.api('work/'+receiver.profile)).daily;
  const qr=await receiver.api('wallet/receive',{note:'Mobile demo',profile:receiver.profile,amount,invoice});
  const status=()=>receiver.api('wallet/request/'+qr.reference);
  assert.equal((await status()).state,'pending');
  await payer.api('wallet/request/'+qr.reference,undefined,404);
  const id=randomUUID().replaceAll('-','');
  const order={kind:'recipient',code:qr.code,account:source.key,amount,id};
  await payer.api('wallet/review',order);
  const refreshed=listen(receiver.p,'insights/'+receiver.profile);
  await payer.api('payments/'+id+'/confirm',{});
  await refreshed;
  assert.equal((await status()).state,'paid');
  await payer.api('payments/'+id+'/confirm',{});
  await payer.api('wallet/review',{...order,id:'retry'+id.slice(0,20)},409);
  assert.equal((await receiver.api('pulse')).count,baseline.count+1);
  assert.equal((await receiver.api('work/'+receiver.profile)).daily,daily+amount);
  assert.equal((await payer.api('wallet/home')).accounts.find(a=>a.key===source.key).balance,source.balance-amount);
  console.log(receiver.profile,'settled once, refreshed automatically and reconciled');
}
(async()=>{
  try{
    if(process.argv.includes('--profiles')){
      const exercise=require('./profile_journeys.cjs');
      for (const index of [0,1,2,3]) {
        const session=await phone(users[Math.min(index,2)],index);
        await exercise(session,origin);
        await Promise.race([browsers.at(-1).close(), wait(5000)]);
        browsers.pop();
      }
      assert.deepEqual(errors,[]);
      console.log('Four isolated Chrome journeys passed');
      return;
    }
    const phones=[];
    for(let i=0;i<3;i++)phones.push(await phone(users[i],i));
    const [payer,shop,studio]=phones;
    if(process.argv.includes('--household')){
      const {id:owner,month,plans}=await payer.api('household');
      const {id:member}=await shop.api('household');
      let revision=plans[0].revision;
      const act=(phone,action,extra={})=>phone.api('household',{owner,month,action,revision:revision++,...extra});
      await act(payer,'budget',{amount:80000});
      await act(payer,'invite',{member,label:'Guest'});
      assert.equal((await studio.api('household')).plans.length,1);
      await act(shop,'join');
      await act(shop,'expense',{label:'Dinner',amount:23500});
      assert.equal((await payer.api('household')).plans[0].spent,23500);
      await act(payer,'remove',{member});
      assert.equal((await shop.api('household')).plans.length,1);
      for(const profile of ['personal','business','merchant','freelancer']){
        const reply=await studio.api('household/coach/'+profile,{question:'Forecast',decline:25,extra:10000});
        assert.ok(reply.evidence.length);
        if(reply.estimate){
          const e=reply.estimate;
          assert.equal(e.net,Math.floor(e.income*0.75)-e.costs-10000);
        }
      }
      console.log('Household shared, revoked and four Coach scenarios checked');
    }
    const quote=await payer.api('market/gold');
    console.log('Gold quote',quote.status,quote.asOf);
    assert.ok(quote.price>0);
    await transfer(payer,shop);
    const invoices=async()=>(await studio.api('planner/business')).items;
    const invoice=(await invoices()).find(i=>i.kind==='invoice'&&i.remaining>10000);
    assert.ok(invoice);
    await transfer(payer,studio,invoice.id);
    assert.equal((await invoices()).find(i=>i.id===invoice.id).remaining,invoice.remaining-10000);
    studio.profile='freelancer';
    await studio.p.goto(origin+'/#/dashboard/freelancer/home');
    await wait(1500);
    const docs=(await studio.api('studio/freelancer')).docs;
    const open=Object.keys(docs).find(id=>!docs[id].returned && docs[id].amount-docs[id].paid>=10000);
    assert.ok(open,'Expected seeded freelance invoice');
    await transfer(payer,studio,open);
    await payer.p.bringToFront();
    await payer.p.goto(origin+'/#/dashboard/personal/plan');
    await wait(1500);
    await payer.p.screenshot({path:'build/qa-plan.png'});
    const market=listen(payer.p,'market/gold');
    await payer.p.mouse.click(89,214);
    await market;
    await wait(800);
    await payer.p.screenshot({path:'build/qa-metal.png'});
    await payer.p.mouse.click(191,557);
    await wait(400);
    await payer.p.screenshot({path:'build/qa-purity.png'});
    await payer.p.mouse.move(180,560);
    await payer.p.mouse.wheel(0,275);
    await wait(800);
    await payer.p.screenshot({path:'build/qa-calculator.png'});
    await shop.p.bringToFront();
    await shop.p.context().setOffline(true);
    await wait(4500);
    await shop.p.screenshot({path:'build/qa-offline.png'});
    const online=listen(shop.p,'insights/merchant');
    await shop.p.context().setOffline(false);
    await online;
    console.log('Reconnect refreshed Merchant');
    if(process.argv.includes('--publish')){
      const current=(await shop.api('pulse')).build;
      const {execFileSync}=require('node:child_process');
      execFileSync('tool/phones.sh',['publish'],{timeout:180000});
      const latest=(await shop.api('pulse')).build;
      assert.notEqual(current,latest);
      await wait(5500);
      for(const phone of phones)assert.equal((await phone.api('pulse')).build,latest);
    }
    await shop.p.mouse.click(172,16);
    await wait(900);
    await shop.p.screenshot({path:'build/qa-join.png'});
    if(process.argv.includes('--publish')){
      const restored=listen(shop.p,'pulse');
      await shop.p.mouse.click(252,635);
      await restored;
      await wait(1400);
      assert.equal(await shop.p.evaluate(()=>performance.getEntriesByType('navigation')[0].type),'reload');
      console.log('Updated build reloaded and authenticated');
    }
    assert.deepEqual(errors,[]);
    console.log('All three sessions verified');
  }finally{for(const b of browsers)await Promise.race([b.close(), wait(5000)]);}
})().then(()=>process.exit(0),e=>{console.error(e);process.exit(1)});
