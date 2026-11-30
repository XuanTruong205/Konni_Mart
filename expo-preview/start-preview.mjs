// Development-only launcher. No secret is passed to the Expo bundle.
import { spawn } from 'node:child_process';
import { networkInterfaces } from 'node:os';
import { mkdir } from 'node:fs/promises';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import QRCode from 'qrcode';
const here=dirname(fileURLToPath(import.meta.url));const root=resolve(here,'..');
const candidates=Object.entries(networkInterfaces()).flatMap(([name,entries])=>(entries||[]).filter(i=>i.family==='IPv4'&&!i.internal&&!/virtual|vethernet|docker|wsl|vpn/i.test(name)).map(i=>({name,address:i.address})));
const host=process.env.EXPO_PREVIEW_HOST||candidates.find(i=>/wi-fi|wifi|wireless/i.test(i.name))?.address||candidates[0]?.address;
if(!host||!/^(\d{1,3}\.){3}\d{1,3}$/.test(host))throw new Error('Không tìm thấy IPv4 mạng LAN. Kết nối Wi-Fi hoặc đặt EXPO_PREVIEW_HOST.');
const storefront=`http://${host}:5173`;const expoUrl=`exp://${host}:8081`;
const children=[];let stopping=false;
function launch(args,cwd,env={}){
  const child=spawn(process.execPath,args,{cwd,env:{...process.env,...env},stdio:'inherit',windowsHide:true});children.push(child);
  child.on('error',error=>{console.error(error.message);shutdown(1);});
  child.on('exit',code=>{if(!stopping){console.error(`Tiến trình xem thử đã dừng (${code}).`);shutdown(code||0);}});return child;
}
async function available(url){try{return (await fetch(url,{signal:AbortSignal.timeout(1000)})).ok;}catch{return false;}}
async function ready(url){for(let i=0;i<45;i++){if(await available(url))return;await new Promise(r=>setTimeout(r,500));}throw new Error(`Chưa kết nối được ${url}`);}
function shutdown(code=0){if(stopping)return;stopping=true;for(const c of children)c.kill();process.exitCode=code;}
for(const signal of ['SIGINT','SIGTERM'])process.on(signal,()=>shutdown());
try{
  if(!await available('http://127.0.0.1:3001/api/health')){
    launch([`--env-file-if-exists=${resolve(root,'.env')}`,resolve(root,'server/index.mjs')],root,{PORT:'3001'});
    await ready('http://127.0.0.1:3001/api/health');
  }
  if(!await available(`${storefront}/api/health`)){
    if(await available('http://127.0.0.1:5173/'))throw new Error('Cổng 5173 đang chạy nhưng chưa mở cho mạng LAN. Dừng npm run dev trước rồi chạy lại launcher.');
    launch([resolve(root,'node_modules/vite/bin/vite.js'),'--host','0.0.0.0','--port','5173','--strictPort'],root,{API_PROXY_TARGET:'http://127.0.0.1:3001',VITE_API_URL:''});
    await ready(`${storefront}/api/health`);
  }
  if(await available('http://127.0.0.1:8081/status'))throw new Error('Cổng 8081 đang có một phiên Expo. Dừng phiên đó trước khi chạy launcher.');
  await mkdir(resolve(here,'.expo'),{recursive:true});
  await QRCode.toFile(resolve(here,'.expo/preview-qr.png'),expoUrl,{width:440,margin:3,color:{dark:'#650F24',light:'#FFFFFF'}});
  console.log(`\nKONNI MART · Expo Go\nStorefront: ${storefront}\nExpo Go: ${expoUrl}\nQR: ${resolve(here,'.expo/preview-qr.png')}\nMáy tính và iPhone cần cùng Wi-Fi. Không cần mở Safari.\n`);
  launch([resolve(here,'node_modules/expo/bin/cli'),'start','--lan','--port','8081'],here,{EXPO_PUBLIC_STOREFRONT_URL:storefront,REACT_NATIVE_PACKAGER_HOSTNAME:host});
}catch(error){console.error(error.message);shutdown(1);}
