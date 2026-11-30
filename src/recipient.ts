import type {Customer} from './types';
import {readLocal,saveLocal,clearLocal} from './services/api';
const key='vn-saved-recipient';
const maxAge=30*86400000;
export type SavedRecipient={customer:Customer;area:string;savedAt:number};
export const emptyRecipient=():Customer=>({name:'',phone:'',address:'',note:''});
export function cleanRecipient(customer:Customer):Customer{
  return {name:customer.name.trim().replace(/\s+/g,' '),phone:customer.phone.replace(/[\s().-]/g,'').replace(/^\+84/,'0'),address:customer.address.trim().replace(/\s+/g,' '),note:''};
}
export function validRecipient(customer:Customer){return customer.name.length>=2&&customer.name.length<=100&&/^0[35789]\d{8}$/.test(customer.phone)&&customer.address.length>=10&&customer.address.length<=300;}
export function sameRecipient(a:Customer,b:Customer){const x=cleanRecipient(a),y=cleanRecipient(b);return x.name===y.name&&x.phone===y.phone&&x.address===y.address;}
export function readSavedRecipient():SavedRecipient|null{
  const value=readLocal<unknown>(key,null);
  if(!value||typeof value!=='object')return null;
  if('savedAt' in value&&typeof value.savedAt==='number'&&value.savedAt<=Date.now()&&Date.now()-value.savedAt<maxAge&&'area' in value&&typeof value.area==='string'&&value.area.length<=100&&'customer' in value&&value.customer&&typeof value.customer==='object'){
    const c=value.customer;
    if('name' in c&&typeof c.name==='string'&&'phone' in c&&typeof c.phone==='string'&&'address' in c&&typeof c.address==='string'){
      const customer=cleanRecipient({name:c.name,phone:c.phone,address:c.address,note:''});
      if(validRecipient(customer))return {customer,area:value.area,savedAt:value.savedAt};
    }
  }
  clearLocal(key);return null;
}
export function saveRecipient(customer:Customer,area:string):SavedRecipient|null{
  const value={customer:cleanRecipient(customer),area,savedAt:Date.now()};
  return validRecipient(value.customer)&&saveLocal(key,value)?value:null;
}
export function forgetRecipient(){clearLocal(key);}
