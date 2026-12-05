import { createPool } from '../server/db.mjs';
import { applyCamRanhProfile } from '../server/store-profile.mjs';

const pool = createPool();
let db;
try {
  db = await pool.connect();
  await db.query('BEGIN');
  await db.query("SET LOCAL statement_timeout='30s'");
  const result = await applyCamRanhProfile(db,{image:'https://konni-mart-admin.vercel.app/store/cam-ranh.png'});
  const apply = process.argv.includes('--apply');
  await db.query(apply ? 'COMMIT' : 'ROLLBACK');
  console.log(JSON.stringify({...result, committed:apply}));
} catch (error) {
  if (db) await db.query('ROLLBACK').catch(()=>{});
  console.error('BRAND_ALIGNMENT_FAILED',error.code || error.name);
  process.exitCode=1;
} finally {
  db?.release();
  await pool.end();
}
