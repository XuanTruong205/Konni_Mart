// Local acceptance stack. It deliberately ignores Production database URLs.
import express from 'express';
import {randomBytes} from 'node:crypto';
import {readFile,writeFile,access} from 'node:fs/promises';
import {networkInterfaces} from 'node:os';
import {resolve} from 'node:path';
import {pathToFileURL} from 'node:url';
const pilot=resolve('data/pg-acceptance');
const host=process.env.EXPO_PREVIEW_HOST || '127.0.0.1';
if(!Object.values(networkInterfaces()).flat().some(n=>n?.family==='IPv4'&&n.address===host))
  throw Error('Chọn IPv4 LAN của máy chạy cửa hàng thử.');
await access(resolve('dist/index.html'));
const fromPilot=path=>import(pathToFileURL(resolve(pilot,path)).href);
const {default:EmbeddedPostgres}=await fromPilot('node_modules/embedded-postgres/dist/index.js');
const {openDatabase}=await fromPilot('upstream/server/db.mjs');
const {createApp}=await fromPilot('upstream/server/app.mjs');
const {setAdmin}=await fromPilot('upstream/server/admin-auth.mjs');
const secretFile=resolve(pilot,'postgres-password');
try{await writeFile(secretFile,randomBytes(32).toString('hex'),{flag:'wx',mode:0o600});}
catch(e){if(e.code!=='EEXIST')throw e;}
const password=await readFile(secretFile,'utf8');
const pg=new EmbeddedPostgres({databaseDir:resolve(pilot,'cluster-utf8'),port:55432,user:'postgres',password,
  persistent:true,initdbFlags:['--encoding=UTF8','--locale=C'],authMethod:'scram-sha-256',postgresFlags:['-h','127.0.0.1']});
try{await access(resolve(pilot,'cluster-utf8/PG_VERSION'));}catch(e){if(e.code!=='ENOENT')throw e;await pg.initialise();}
await pg.start();
let db;
const listeners=[];
try{
  db=await openDatabase('postgresql://postgres:'+password+'@127.0.0.1:55432/postgres');
  const admin=await db.get('SELECT COUNT(*) AS n FROM admin_users');
  if(!Number(admin.n)){
    if(!process.env.PILOT_ADMIN_PASSWORD)throw Error('Thiếu mật khẩu quản trị thử.');
    await setAdmin(db,'admin@gmail.com',process.env.PILOT_ADMIN_PASSWORD);
  }
  const api=createApp({db,origins:['http://'+host+':5185','http://127.0.0.1:3015']});
  for(const [addr,port,internal] of [[host,5185,false],['127.0.0.1',3015,true]]){
    const web=express();
    if(!internal)web.use('/api/admin',(_req,res)=>res.sendStatus(404));
    web.use(api,express.static(resolve('dist')));
    await new Promise((ok,fail)=>{const listener=web.listen(port,addr,ok);listeners.push(listener);listener.once('error',fail);});
  }
  console.log('PostgreSQL pilot ready.');
  await new Promise(done=>{process.once('SIGTERM',done);process.once('SIGINT',done);});
}finally{
  await Promise.all(listeners.map(l=>new Promise(done=>l.close(done))));
  if(db)await db.close();
  await pg.stop();
}
