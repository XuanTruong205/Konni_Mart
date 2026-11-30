import {test} from 'node:test';
import assert from 'node:assert/strict';
import {createHash,randomBytes,randomUUID} from 'node:crypto';
import {once} from 'node:events';
import {createApp} from './app.mjs';
import {allocatePaidLines} from './order-care.mjs';
import {openDatabase} from './db.mjs';
import {setAdmin} from './admin-auth.mjs';

test('discount allocation respects eligibility, rounding, and historical order totals',()=>{
  const lines=[{productId:'a',total:1001},{productId:'b',total:5001},{productId:'c',total:3333}];
  const paid=allocatePaidLines(lines,1001,lines.slice(1));
  assert.equal(paid.a,1001);assert.equal(Object.values(paid).reduce((n,p)=>n+p,0),8334);
});

async function fixture(t,stage=3){
  const db=openDatabase(':memory:');const token=randomBytes(32).toString('hex');
  const hash=createHash('sha256').update(token).digest('hex');
  db.prepare('INSERT INTO sessions VALUES(?,?)').run(hash,Date.now());
  await setAdmin(db,'admin@gmail.com','123456');
  const server=createApp({db,limits:false,careStage:stage}).listen(0,'127.0.0.1');
  await once(server,'listening');t.after(async()=>{await new Promise(resolve=>server.close(resolve));db.close();});
  const url='http://127.0.0.1:'+server.address().port+'/api';
  async function call(path,body,auth=token,key){
    const result=await fetch(url+path,{method:body?'POST':'GET',headers:{Authorization:'Bearer '+auth,'Content-Type':'application/json',...(key?{'Idempotency-Key':key}:{})},body:body?JSON.stringify(body):undefined});
    return {status:result.status,data:await result.json()};
  }
  const order=(await call('/orders',{items:[{productId:'tomato',quantity:6}],coupon:'VUON10',customer:{name:'Khách thử',phone:'0912345678',address:'12 Nguyễn Huệ, Thành phố Hồ Chí Minh'},paymentMethod:'cod'},token,randomUUID())).data;
  const path='/orders/'+order.id;
  function setStatus(status){db.prepare("UPDATE orders SET data=json_set(data,'$.status',?) WHERE id=?").run(status,order.id);}
  const admin=(await call('/admin/login',{email:'admin@gmail.com',password:'123456'})).data.token;
  return {db,call,path,setStatus,order,admin,token};
}
test('stage zero keeps history readable while preventing new reports',async t=>{
  const f=await fixture(t,0);assert.equal((await f.call(f.path+'/support')).data.stage,0);
  const r=await f.call(f.path+'/tickets',{category:'delivery'},f.token,randomUUID());assert.equal(r.status,403);
});
test('delivered discounted line refunds at most the paid merchandise amount',async t=>{
  const f=await fixture(t);f.setStatus('completed');
  const ret=quantity=>f.call(f.path+'/returns',{productId:'tomato',quantity,type:'refund',note:'Hàng bị hỏng'},f.token,randomUUID());
  assert.equal((await ret(1)).status,201);assert.equal((await ret(5)).status,201);assert.equal((await ret(1)).status,409);
  const rows=(await f.call(f.path+'/support')).data.returns;
  assert.equal(rows.reduce((sum,r)=>sum+r.refund_amount,0),f.order.subtotal-f.order.discount);
});
test('stale and expired offers never change the order and store can resolve the original item',async t=>{
  const f=await fixture(t);f.setStatus('confirmed');
  const url='/admin'+f.path+'/substitutions';
  const offer=async()=>(await f.call(url,{sourceId:'tomato',targetId:'carrot'},f.admin)).data.id;
  const first=await offer();f.db.prepare('UPDATE picking_offers SET expires=0 WHERE id=?').run(first);
  const decide=(id,decision)=>f.call(f.path+'/substitutions/'+id,{decision});
  assert.equal((await decide(first,'accepted')).status,409);
  const second=await offer();f.db.prepare("UPDATE products SET stock=0 WHERE id='carrot'").run();
  assert.equal((await decide(second,'accepted')).status,409);
  assert.equal((await decide(second,'declined')).status,200);
  assert.equal((await f.call(url+'/'+second+'/original-ready',{note:'Đã soạn đủ món gốc'},f.admin)).status,200);
  assert.equal((await f.call(f.path)).data.total,f.order.total);
});
