// Read-only live integration probe. No Admin login, settings write or order creation.
import {createHash} from 'node:crypto';
function argument(name,fallback){const index=process.argv.indexOf(name);return index<0?fallback:process.argv[index+1];}
function catalogUrl(value){const url=new URL(value);if(!['http:','https:'].includes(url.protocol)||url.username||url.password)throw new Error('Dùng URL HTTP(S) không chứa tài khoản/mật khẩu.');return new URL('/api/catalog',url).href;}
function canonical(value){if(Array.isArray(value))return value.map(canonical);if(value&&typeof value==='object')return Object.fromEntries(Object.keys(value).sort().map(key=>[key,canonical(value[key])]));return value;}
const encode=value=>JSON.stringify(canonical(value));
async function read(url){const response=await fetch(url,{signal:AbortSignal.timeout(5000),cache:'no-store'});if(!response.ok)throw new Error(`API ${url} trả HTTP ${response.status}`);const data=await response.json();if(!Array.isArray(data.products)||!Array.isArray(data.categories))throw new Error(`API ${url} không có catalogue hợp lệ.`);return {url,data};}
try{
  const [storefront,admin]=await Promise.all([read(catalogUrl(argument('--storefront','http://127.0.0.1:5173'))),read(catalogUrl(argument('--admin','http://127.0.0.1:5174')))]);
  const keys=[...new Set([...Object.keys(storefront.data),...Object.keys(admin.data)])];
  const differences=keys.filter(key=>encode(storefront.data[key])!==encode(admin.data[key]));
  const summarize=({url,data})=>({url,products:data.products.length,categories:data.categories.length,hasCms:!!data.storefront,fingerprint:createHash('sha256').update(encode(data)).digest('hex')});
  console.log(JSON.stringify({sameCatalog:!differences.length,storefront:summarize(storefront),admin:summarize(admin),differences},null,2));
  if(differences.length)process.exitCode=1;
}catch(error){console.error(error.message);process.exitCode=2;}
