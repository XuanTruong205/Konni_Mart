import {z} from 'zod';
import type {Catalog} from './types';
import {money} from './components';
const text=z.string();
const banner=z.object({id:text,title:text,image:z.url().refine(v=>v.startsWith('https://')),target:text,active:z.boolean()});
const cms=z.object({storeName:text.optional(),announcement:text.optional(),heroEyebrow:text.optional(),heroTitle:text.optional(),heroSubtitle:text.optional(),banners:z.array(banner).optional(),blocks:z.array(z.object({id:text,visible:z.boolean(),order:z.number()})).optional(),featuredProductIds:z.array(text).optional(),deliveryPolicyNote:text.optional(),privacyPolicyNote:text.optional()});
const promo=z.object({code:text,title:text,type:z.enum(['percent','fixed','freeship']).optional(),percent:z.number(),fixedAmount:z.number().optional(),minimum:z.number(),maximum:z.number()});
export type PublicPromotion=z.infer<typeof promo>;
const defaults={storeName:'KONNI MART',announcement:'Tươi từ vườn · Lành đến nhà',heroEyebrow:'CHỌN TƯƠI. SỐNG LÀNH.',heroTitle:'Mang cả khu vườn về căn bếp nhỏ.',heroSubtitle:'Rau củ đúng mùa, thực phẩm chọn lọc. Một giỏ tươi ngon cho cả nhà.',banners:[{id:'hero-main',title:'Rau củ tươi mỗi ngày',image:'https://images.unsplash.com/photo-1542838132-92c53300491e?auto=format&fit=crop&w=1400&q=85',target:'vegetables',active:true},{id:'side-fruit',title:'Trái cây tươi theo mùa',image:'https://images.unsplash.com/photo-1619566636858-adf3ef46400b?auto=format&fit=crop&w=600&q=85',target:'fruits',active:true}],blocks:['hero','benefits','categories','sale','featured'].map((id,order)=>({id,visible:true,order})),featuredProductIds:['salmon','milk','bread','juice'],deliveryPolicyNote:'',privacyPolicyNote:''};
export function readContent(catalog:Catalog|null){
  const raw=z.object({storefront:cms.optional(),delivery:z.object({shippingFee:z.number().nonnegative().optional(),freeShipThreshold:z.number().nonnegative().optional()}).passthrough().optional()}).safeParse(catalog);
  const settings=raw.success?raw.data:null;
  const content={...defaults,...settings?.storefront};
  // Default CMS policy contains the original fee; derive that default from current settings.
  if(content.deliveryPolicyNote==='25.000đ cho đơn dưới 300.000đ. Miễn phí giao hàng từ 300.000đ.')content.deliveryPolicyNote='';
  const promotions=(catalog?.promotions||[]).flatMap(p=>{const parsed=promo.safeParse(p);return parsed.success?[parsed.data]:[];});
  return {...content,shippingFee:settings?.delivery?.shippingFee??25000,freeShipThreshold:settings?.delivery?.freeShipThreshold??300000,promotions};
}
export function promoLabel(p:PublicPromotion){return p.type==='freeship'?'Miễn phí giao':p.type==='fixed'?money(p.fixedAmount||0):`${p.percent}%`;}
export function promoTerms(p:PublicPromotion){return `${p.code}: ${p.type==='freeship'?'miễn phí giao hàng':p.type==='fixed'?`giảm ${money(p.fixedAmount||0)}`:`giảm ${p.percent}%`}${p.maximum>0&&p.type!=='freeship'?`, tối đa ${money(p.maximum)}`:''}${p.minimum>0?`, đơn từ ${money(p.minimum)}`:''}.`;}
