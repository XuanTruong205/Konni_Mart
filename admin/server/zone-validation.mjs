import {DomainError} from './stock-ledger.mjs';
export function normalizeZoneText(value){return String(value??'').toLowerCase().normalize('NFD').replace(/\p{M}/gu,'').replace(/đ/g,'d').replace(/[^a-z0-9]+/g,' ').trim();}
const strip=value=>normalizeZoneText(value).replace(/^(phuong|xa|thi tran|quan|huyen|thanh pho|tp|thi xa|p) /,'');
export function zoneHints(zone){
 const district=strip(zone.district_name);
 return [...new Set([String(zone.name??'').split(',')[0],...(zone.ward_keywords??[])].flatMap(raw=>{
  const full=normalizeZoneText(raw),short=strip(raw);
  if(!short||short===district||['cam ranh','khanh hoa','viet nam'].includes(short))return [];
  if(/^\d+$/.test(short))return /^(phuong|xa|thi tran) \d+$/.test(full)?[full]:[];
  return short.length>=3?[full,short]:[];
 }))];
}
export function addressMatchesZone(address,zone){const text=' '+normalizeZoneText(address)+' ';return zoneHints(zone).some(hint=>text.includes(' '+hint+' '));}
export async function assertZoneConfig(db,branchId,zone,excludeId=null){
 const keywords=zone.ward_keywords;
 if(!Array.isArray(keywords)||keywords.length>20||keywords.some(k=>typeof k!=='string'||k.length>80||!zoneHints({...zone,name:'',ward_keywords:[k]}).length))throw new DomainError('INVALID_ZONE_KEYWORDS','Dùng tên phường/xã hoặc khu vực cụ thể; không dùng tên quận/thành phố làm từ khóa giao hàng.',400);
 const hints=zoneHints(zone);
 if(!hints.length)throw new DomainError('INVALID_ZONE_KEYWORDS','Tên vùng cần xác định phường/xã cụ thể.',400);
 if(zone.active===false)return;
 const {rows}=await db.query('SELECT id,name,district_name,ward_keywords FROM public.delivery_zones WHERE branch_id=$1 AND active=true AND ($2::uuid IS NULL OR id<>$2)',[branchId,excludeId]);
 if(rows.some(other=>zoneHints(other).some(key=>hints.includes(key))))throw new DomainError('DELIVERY_ZONE_OVERLAP','Vùng giao trùng tên hoặc từ khóa với vùng đang hoạt động. Hãy phân định lại khu vực.',409);
}
