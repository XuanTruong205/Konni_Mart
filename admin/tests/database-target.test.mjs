import {test} from 'node:test';import assert from 'node:assert/strict';
import {isolatedTestDatabase} from './database-target.mjs';
test('Database writes require explicit opt-in and a distinct project across direct/pooler URLs',()=>{
 const production='postgresql://postgres:placeholder@db.projecta.supabase.co/postgres';
 const same='postgresql://postgres.projecta:placeholder@pooler.supabase.com/postgres';
 const separate='postgresql://postgres.projectb:placeholder@pooler.supabase.com/postgres';
 assert.equal(isolatedTestDatabase({DATABASE_URL:production,KONNI_CHECKOUT_TEST_DATABASE_URL:separate}),undefined);
 assert.throws(()=>isolatedTestDatabase({DATABASE_URL:production,KONNI_CHECKOUT_TEST_DATABASE_URL:same,KONNI_TEST_DATABASE_ISOLATED:'1'}));
 assert.throws(()=>isolatedTestDatabase({DATABASE_URL:production,KONNI_CHECKOUT_TEST_DATABASE_URL:'invalid',KONNI_TEST_DATABASE_ISOLATED:'1'}));
 assert.equal(isolatedTestDatabase({DATABASE_URL:production,KONNI_CHECKOUT_TEST_DATABASE_URL:separate,KONNI_TEST_DATABASE_ISOLATED:'1'}),separate);
});
