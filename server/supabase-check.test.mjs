import {test} from 'node:test';
import assert from 'node:assert/strict';
import {checkSupabaseOrders,safeMessage} from '../scripts/check-supabase-orders.mjs';

const env={SUPABASE_DB_URL:'postgres://test:example@db.example.test/postgres?sslmode=disable'};
test('read-only verifier binds order identifier and preserves TLS verification',async()=>{
  const statements=[];
  let closed=false;
  const result=await checkSupabaseOrders(env,'VN-1234ABCD',options=>{
    assert.equal(options.ssl.rejectUnauthorized,true);
    return {connect:async()=>{},end:async()=>{closed=true;},query:async(sql,args)=>{
      statements.push(sql);
      if(args)assert.deepEqual(args,['VN-1234ABCD']);
      return {rowCount:1};
    }};
  });
  assert.match(result,/một bản ghi/);
  assert.equal(statements[0],'BEGIN READ ONLY');
  assert.equal(statements.at(-1),'ROLLBACK');
  assert.ok(closed);
});
test('missing config and absent or duplicate receipts cannot pass',async()=>{
  await assert.rejects(checkSupabaseOrders({},undefined),/Chưa cấu hình/);
  for(const n of [0,2]){
    let closed=false;
    await assert.rejects(checkSupabaseOrders(env,'VN-1234ABCD',()=>({
      connect:async()=>{},query:async()=>({rowCount:n}),end:async()=>{closed=true;},
    })),n===0?/Chưa tìm thấy/:/nhiều hơn/);
    assert.ok(closed);
  }
  assert.ok(!safeMessage(new Error(env.SUPABASE_DB_URL)).includes('example'));
});
