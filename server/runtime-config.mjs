import {existsSync,readFileSync} from 'node:fs';
import {resolve,isAbsolute} from 'node:path';
export function runtimeConfig(){
  const path=resolve('data/runtime.json');if(!existsSync(path))return {};
  const value=JSON.parse(readFileSync(path,'utf8').replace(/^\uFEFF/,''));
  if(!value||!isAbsolute(value.databasePath)||!existsSync(value.databasePath))throw new Error('data/runtime.json không trỏ tới database hợp nhất hợp lệ.');
  if(value.compatPort!==undefined&&(!Number.isInteger(value.compatPort)||value.compatPort<1024||value.compatPort>65535))throw new Error('Cổng API tương thích không hợp lệ.');
  return {databasePath:value.databasePath,compatPort:value.compatPort};
}
