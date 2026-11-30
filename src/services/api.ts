import catalog from "../catalog.json";
import type { CartItem, Order, OrderIntent, Quote } from "../types";
export function readLocal<T>(key: string, fallback: T): T {
  try { return JSON.parse(localStorage.getItem(key) || 'null') ?? fallback; } catch { return fallback; }
}
export function saveLocal(key: string, value: unknown) { try { localStorage.setItem(key, JSON.stringify(value)); return true; } catch { return false; } }
export function clearLocal(key: string) { try { localStorage.removeItem(key); } catch { /* Restricted webview. */ } }
export class ApiError extends Error {
  constructor(message: string, public status = 0, public code = '', public latestQuote?: Quote, public details: { field: string; message: string }[] = []) { super(message); }
}

const storageKey = 'konni-device-orders';
const entries = () => readLocal<Record<string, Order>>(storageKey, {});
function persist(value: Record<string, Order>) {
  if (!saveLocal(storageKey, value)) throw new ApiError('Thiết bị chưa cho phép lưu đơn.', 400);
}
async function quote(cart: CartItem[], coupon: string): Promise<Quote> {
  const items = cart.map(({productId,quantity}) => {
    const p = catalog.products.find(item => item.id === productId);
    if (!p || !Number.isInteger(quantity) || quantity < 1 || quantity > p.stock) throw new ApiError('Kiểm tra lại số lượng trong giỏ.',400);
    return {productId, quantity, name:p.name, price:p.price, unit:p.unit, image:p.image, total:p.price*quantity};
  });
  const subtotal = items.reduce((sum,item)=>sum+item.total,0);
  const promo = catalog.promotions.find(p=>p.code===coupon);
  if (coupon && (!promo || subtotal < promo.minimum)) throw new ApiError('Giỏ chưa đủ điều kiện dùng mã.',400);
  const discount = promo ? Math.min(promo.maximum,Math.floor(subtotal*promo.percent/100)) : 0;
  const shipping = subtotal >= 300000 ? 0 : 25000;
  return {items,subtotal,discount,shipping,total:subtotal-discount+shipping,coupon,fingerprint:JSON.stringify([cart,coupon,subtotal,discount,shipping])};
}
async function detail(id:string) {
  const order=Object.values(entries()).find(o=>o.id===id);
  if(!order) throw new ApiError('Không tìm thấy đơn trên thiết bị.',404);
  return order;
}
export async function request<T>(_path:string,_options?:RequestInit):Promise<T> {
  throw new ApiError('Tính năng giao hàng trực tuyến chưa khả dụng.',400);
}
export const api={
  prepareSession:async()=>{},newSession:async()=>{},
  catalog:async()=>({...catalog,delivery:{areas:[] as string[],supportPhone:''}}),
  quote, detail, orders:async()=>Object.values(entries()).reverse(),
  recover:async(key:string)=>({order:entries()[key]??null}),
  order:async(intent:OrderIntent)=>{
    const totals=await quote(intent.items,intent.coupon);
    const all=entries();
    if(all[intent.key]) return all[intent.key];
    const order:Order={...totals,id:'LOCAL-'+intent.key,customer:intent.customer,paymentMethod:'cod',status:'pending',createdAt:new Date().toISOString()};
    persist({...all,[intent.key]:order});return order;
  },
  cancel:async(id:string,_reason:string)=>{
    const all=entries();const entry=Object.entries(all).find(([,o])=>o.id===id);
    if(!entry)throw new ApiError('Không tìm thấy đơn.',404);
    const order:Order={...entry[1],status:'cancelled'};
    persist({...all,[entry[0]]:order});return order;
  },
};
