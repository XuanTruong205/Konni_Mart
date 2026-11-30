// Dedicated pilot database and two listeners: LAN shoppers and a loopback-only Admin API.
import express from 'express';
import {existsSync} from 'node:fs';
import {resolve} from 'node:path';
import {networkInterfaces} from 'node:os';
import {createApp} from '../server/app.mjs';
import {openDatabase} from '../server/db.mjs';
import {setAdmin} from '../server/admin-auth.mjs';

const host=process.env.EXPO_PREVIEW_HOST;
if(!Object.values(networkInterfaces()).flat().some(i=>i?.address===host&&!i.internal&&i.family==='IPv4'))
  throw new Error('EXPO_PREVIEW_HOST phải là IPv4 LAN của máy này.');
const stage=Number(process.env.ORDER_CARE_STAGE||1);
if(![1,2,3].includes(stage))throw new Error('Chọn mức thử từ 1 đến 3.');
if(!existsSync('dist/index.html'))throw new Error('Cần đóng gói giao diện browser trước.');
const db=openDatabase(resolve('data/order-care-pilot.sqlite'));
if(!db.prepare('SELECT 1 FROM admin_users LIMIT 1').get()){
  if(!process.env.PILOT_ADMIN_PASSWORD)throw new Error('Cần PILOT_ADMIN_PASSWORD cho lần tạo cửa hàng thử.');
  await setAdmin(db,'admin@gmail.com',process.env.PILOT_ADMIN_PASSWORD);
}
const api=createApp({db,careStage:stage,origins:['http://'+host+':5182','http://127.0.0.1:5183']});
const shop=express();
shop.use('/api/admin',(_req,res)=>res.sendStatus(404));
shop.use(api,express.static(resolve('dist')));
const storefront=shop.listen(5182,host);
const internal=api.listen(3004,'127.0.0.1');
for(const signal of ['SIGTERM','SIGINT'])process.once(signal,()=>{
  storefront.close(()=>internal.close(()=>db.close()));
});
