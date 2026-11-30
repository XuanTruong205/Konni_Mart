import {DatabaseSync,backup} from 'node:sqlite';
import {existsSync,mkdirSync} from 'node:fs';
import {resolve,dirname} from 'node:path';
import {fileURLToPath} from 'node:url';
import {openDatabase} from '../server/db.mjs';

// Copy into a NEW database. Both source databases stay read-only and untouched.
export async function unifyStore({primary,secondary,output}){
  primary=resolve(primary);secondary=resolve(secondary);output=resolve(output);
  if(primary===secondary||output===primary||output===secondary||existsSync(output))throw new Error('Chọn hai nguồn khác nhau và file đích mới, chưa tồn tại.');
  const a=new DatabaseSync(primary,{readOnly:true}),b=new DatabaseSync(secondary,{readOnly:true});
  let target;
  try{
    const secondaryOrders=b.prepare('SELECT COUNT(*) AS n FROM orders').get().n;
    if(secondaryOrders)throw new Error('Nguồn phụ có đơn hàng: cần đối soát tồn và xung đột đơn trước khi hợp nhất tự động. Chưa ghi file đích.');
    mkdirSync(dirname(output),{recursive:true});await backup(a,output);
    target=openDatabase(output);target.exec('BEGIN IMMEDIATE');
    const sessions=b.prepare('SELECT token_hash,created_at FROM sessions').all();let importedSessions=0;
    for(const row of sessions)importedSessions+=target.prepare('INSERT OR IGNORE INTO sessions (token_hash,created_at) VALUES (?,?)').run(row.token_hash,row.created_at).changes;
    // Primary Admin accounts/settings/prices/stock are authoritative. Guest sessions
    // from the legacy app are preserved, so its browser tokens continue to work.
    if(target.prepare('PRAGMA integrity_check').get().integrity_check!=='ok'||target.prepare('PRAGMA foreign_key_check').all().length)throw new Error('Database hợp nhất chưa đạt kiểm tra toàn vẹn.');
    target.exec('COMMIT');
    return {output,importedSessions,orders:target.prepare('SELECT COUNT(*) AS n FROM orders').get().n,sessions:target.prepare('SELECT COUNT(*) AS n FROM sessions').get().n};
  }catch(error){if(target?.isTransaction)target.exec('ROLLBACK');throw error;}finally{target?.close();a.close();b.close();}
}
if(process.argv[1]&&resolve(process.argv[1])===fileURLToPath(import.meta.url)){
  const arg=name=>process.argv[process.argv.indexOf(name)+1];
  try{for(const name of ['--primary','--secondary','--output'])if(!process.argv.includes(name))throw new Error(`Thiếu ${name}`);console.log(JSON.stringify(await unifyStore({primary:arg('--primary'),secondary:arg('--secondary'),output:arg('--output')})));}catch(e){console.error(e.message);process.exitCode=1;}
}
