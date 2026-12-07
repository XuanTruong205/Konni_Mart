import { isolatedTestDatabase } from './database-target.mjs';
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import { createPool } from '../server/db.mjs';
import { applyCamRanhProfile,brandContent,sampleSkus } from '../server/store-profile.mjs';

test('Cam Ranh CMS contains no invented products or sample featured links',()=>{
  const content=brandContent('https://store.example.invalid/photo.png');
  assert.equal(content.storeName,'KONNI MART');
  assert.deepEqual(content.featuredProductIds,[]);
  assert.equal(content.banners[0].target,'all');
  assert.throws(()=>brandContent('http://insecure.example.invalid/photo.png'));
});

test('PostgreSQL: archive 19 sample SKUs, publish branch CMS, preserve inventory/zones/orders, rerun is inert and ROLLBACK restores data',
  {skip:!isolatedTestDatabase() || process.env.KONNI_PROFILE_DB_TEST!=='1'},async()=>{
  const pool=createPool(isolatedTestDatabase());
  const db=await pool.connect();
  try{
    await db.query('BEGIN');
    await db.query("SET LOCAL statement_timeout='30s'");
    const branchId='profile-test-'+randomUUID();
    const ids=sampleSkus.map(([id])=>id);
    await db.query("INSERT INTO public.branches(id,code,name,address,support_phone) VALUES($1,$1,'Cam Ranh — rollback test','Địa chỉ kiểm thử Cam Ranh','0900000000')",[branchId]);
    await db.query('UPDATE public.products SET active=true WHERE id=ANY($1::text[])',[ids]);
    await db.query(`INSERT INTO public.branch_products(branch_id,product_id,on_hand_qty,is_selling)
      SELECT $1,id,2,true FROM public.products WHERE id=ANY($2::text[])`,[branchId,ids]);
    await db.query(`INSERT INTO public.delivery_zones(code,name,branch_id,district_name,ward_keywords,base_fee_vnd,free_ship_threshold_vnd,min_order_vnd,active)
      SELECT $1||code,name,$1,district_name,ward_keywords,base_fee_vnd,free_ship_threshold_vnd,min_order_vnd,active
      FROM public.delivery_zones WHERE branch_id='konni-main'`,[branchId]);
    const stockSql="SELECT branch_id,product_id,on_hand_qty,reserved_qty,quarantined_qty,online_buffer_qty FROM public.branch_products WHERE branch_id=$1 ORDER BY product_id";
    const zonesSql="SELECT id,name,base_fee_vnd,free_ship_threshold_vnd,min_order_vnd,active FROM public.delivery_zones WHERE branch_id=$1 ORDER BY id";
    const beforeStock=(await db.query(stockSql,[branchId])).rows;
    const beforeZones=(await db.query(zonesSql,[branchId])).rows;
    const beforeOrders=(await db.query('SELECT count(*)::int AS count FROM public.orders')).rows;
    const beforeCms=(await db.query("SELECT id,status FROM public.cms_revisions WHERE branch_id='konni-main' ORDER BY id")).rows;
    const result=await applyCamRanhProfile(db,{branchId,image:'https://store.example.invalid/photo.png'});
    assert.equal(result.status,'applied');
    assert.equal(result.archivedSampleCount,19);
    assert.deepEqual((await db.query(stockSql,[branchId])).rows,beforeStock);
    assert.deepEqual((await db.query(zonesSql,[branchId])).rows,beforeZones);
    assert.deepEqual((await db.query('SELECT count(*)::int AS count FROM public.orders')).rows,beforeOrders);
    const active=(await db.query('SELECT product_id FROM public.branch_products WHERE branch_id=$1 AND product_id=ANY($2::text[]) AND is_selling',[branchId,ids])).rows;
    assert.deepEqual(active,[]);
    const cms=(await db.query('SELECT content_json FROM public.cms_revisions WHERE id=$1',[result.cmsRevision])).rows[0].content_json;
    assert.equal(cms.heroTitle,'Hàng Nhật cho mẹ, bé và gia đình');
    assert.equal(cms.storeName,'KONNI MART');
    assert.equal((await applyCamRanhProfile(db,{branchId,image:'https://store.example.invalid/other.png'})).status,'already_applied');
    await db.query('ROLLBACK');
    assert.deepEqual((await db.query("SELECT id,status FROM public.cms_revisions WHERE branch_id='konni-main' ORDER BY id")).rows,beforeCms);
  }finally{
    await db.query('ROLLBACK').catch(()=>{});
    db.release();await pool.end();
  }
});
