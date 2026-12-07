import {test} from 'node:test';import assert from 'node:assert/strict';
import {isolatedTestDatabase, branchAcceptanceDatabase} from './database-target.mjs';
test('Database writes require explicit opt-in and a distinct project across direct/pooler URLs',()=>{
 const production='postgresql://postgres:placeholder@db.projecta.supabase.co/postgres';
 const same='postgresql://postgres.projecta:placeholder@pooler.supabase.com/postgres';
 const separate='postgresql://postgres.projectb:placeholder@pooler.supabase.com/postgres';
 assert.equal(isolatedTestDatabase({DATABASE_URL:production,KONNI_CHECKOUT_TEST_DATABASE_URL:separate}),undefined);
 assert.throws(()=>isolatedTestDatabase({DATABASE_URL:production,KONNI_CHECKOUT_TEST_DATABASE_URL:same,KONNI_TEST_DATABASE_ISOLATED:'1'}));
 assert.throws(()=>isolatedTestDatabase({DATABASE_URL:production,KONNI_CHECKOUT_TEST_DATABASE_URL:'invalid',KONNI_TEST_DATABASE_ISOLATED:'1'}));
 assert.equal(isolatedTestDatabase({DATABASE_URL:production,KONNI_CHECKOUT_TEST_DATABASE_URL:separate,KONNI_TEST_DATABASE_ISOLATED:'1'}),separate);
});

test('Shared KONNI acceptance is opt-in for the scoped branch suite only',()=>{
 const database='postgresql://postgres.projecta:placeholder@pooler.supabase.com/postgres';
 assert.equal(branchAcceptanceDatabase({DATABASE_URL:database}),undefined);
 assert.equal(branchAcceptanceDatabase({DATABASE_URL:database,KONNI_PHASE1_SHARED_BRANCH_TEST:'1'}),database);
 assert.throws(()=>branchAcceptanceDatabase({DATABASE_URL:'invalid',KONNI_PHASE1_SHARED_BRANCH_TEST:'1'}));
 assert.throws(()=>branchAcceptanceDatabase({KONNI_PHASE1_SHARED_BRANCH_TEST:'1'}));
 assert.equal(isolatedTestDatabase({DATABASE_URL:database,KONNI_PHASE1_SHARED_BRANCH_TEST:'1'}),undefined);
});