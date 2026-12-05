import { test } from 'node:test';
import assert from 'node:assert/strict';
import { shippingQuote } from '../server/shipping-quote.mjs';

const zone = { id:'cam-linh',base_fee_vnd:17000,free_ship_threshold_vnd:350000,min_order_vnd:50000 };
test('delivery requires an explicit configured zone, never assumes 25,000 or the first zone',()=>{
  assert.throws(()=>shippingQuote(null,{subtotal:200000}),{code:'DELIVERY_ZONE_UNAVAILABLE'});
});
test('shipping follows Admin fee, free threshold, minimum and slot surcharge',()=>{
  assert.equal(shippingQuote(zone,{subtotal:349999}).shipping,17000);
  assert.equal(shippingQuote(zone,{subtotal:350000}).shipping,0);
  assert.equal(shippingQuote(zone,{subtotal:350000,surcharge:4000}).shipping,4000);
  assert.equal(shippingQuote({...zone,base_fee_vnd:23000},{subtotal:50000}).shipping,23000);
  assert.throws(()=>shippingQuote(zone,{subtotal:49999}),{code:'MIN_ORDER_NOT_MET'});
});
test('zero fee and threshold are real configuration values, absent or invalid fees are rejected',()=>{
  assert.equal(shippingQuote({...zone,base_fee_vnd:0},{subtotal:50000}).shipping,0);
  assert.equal(shippingQuote({...zone,free_ship_threshold_vnd:0},{subtotal:50000}).shipping,0);
  for(const value of [undefined,null,-1,1.5,'20000']){
    assert.throws(()=>shippingQuote({...zone,base_fee_vnd:value},{subtotal:50000}),{code:'DELIVERY_CONFIG_UNAVAILABLE'});
  }
  assert.throws(()=>shippingQuote(zone,{subtotal:50000,surcharge:-1}),{code:'DELIVERY_CONFIG_UNAVAILABLE'});
});
test('a valid freeship promotion preserves the separately configured slot surcharge',()=>{
  assert.deepEqual(shippingQuote(zone,{subtotal:100000,freeShipping:true,surcharge:3000}),{zoneId:'cam-linh',freeshipQualified:true,shipping:3000});
});
