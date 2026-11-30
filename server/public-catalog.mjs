import {z} from 'zod';
const text=z.string().max(4000);
const image=z.url().refine(value=>value.startsWith('https://'));
const cmsSchema=z.object({heroEyebrow:text.optional(),heroTitle:text.optional(),heroSubtitle:text.optional(),banners:z.array(z.object({id:z.string().max(80),title:text,image,target:z.string().max(200),active:z.boolean()})).max(30).optional(),blocks:z.array(z.object({id:z.string().max(80),label:text.optional(),visible:z.boolean(),order:z.number().int()})).max(30).optional(),featuredProductIds:z.array(z.string().max(80)).max(100).optional(),deliveryPolicyNote:text.optional(),privacyPolicyNote:text.optional()});
export function validatePublicSetting(key,value){
  if(key==='cms')return cmsSchema.passthrough().parse(value);
  if(key==='store')return z.object({storeName:z.string().trim().min(1).max(100).optional(),announcement:z.string().max(300).optional(),supportPhone:z.string().max(40).optional(),shippingFee:z.number().int().min(0).max(10000000).optional(),freeShipThreshold:z.number().int().min(0).max(1000000000).optional(),deliveryAreas:z.array(z.string().trim().min(1).max(100)).max(100).optional()}).passthrough().parse(value);
  return value;
}
export function publicCms(cms,store){
  const parsed=cmsSchema.safeParse(cms);
  return {...(parsed.success?parsed.data:{}),storeName:typeof store.storeName==='string'?store.storeName.slice(0,100):'KONNI MART',announcement:typeof store.announcement==='string'?store.announcement.slice(0,300):''};
}
export function publicPromotions(promotions){return promotions.filter(p=>(!p.startsAt||Date.parse(p.startsAt)<=Date.now())&&(!p.expiresAt||Date.parse(p.expiresAt)>Date.now())).map(({code,title,type,percent,fixedAmount,minimum,maximum})=>({code,title,type,percent,fixedAmount,minimum,maximum}));}
