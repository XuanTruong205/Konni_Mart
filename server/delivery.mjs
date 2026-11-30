import {createHash,randomUUID} from 'node:crypto';
import {z} from 'zod';

const id=z.string().regex(/^[a-zA-Z0-9-]{1,80}$/);
const text=(min,max)=>z.string().trim().min(min).max(max);
const timestamp=z.iso.datetime({offset:true});
const money=z.number().int().min(0).max(10000000);
export const deliverySelectionSchema=z.object({areaId:id,slotId:id,verificationId:id,expiresAt:timestamp}).strict();
const addressSchema=z.object({id,label:text(10,300),aliases:z.array(text(10,300)).max(20).default([]),active:z.boolean()}).strict();
const slotSchema=z.object({id,startsAt:timestamp,endsAt:timestamp,cutoffAt:timestamp,capacity:z.number().int().min(0).max(10000),surcharge:money.default(0),active:z.boolean()}).strict()
  .refine(s=>Date.parse(s.cutoffAt)<=Date.parse(s.startsAt)&&Date.parse(s.endsAt)>Date.parse(s.startsAt),'Thời gian khung giao không hợp lệ.');
const areaSchema=z.object({id,name:text(1,100),active:z.boolean(),fee:money,freeAbove:money.nullable().default(null),addresses:z.array(addressSchema).max(1000),slots:z.array(slotSchema).max(1000)}).strict();
export const deliverySettingsSchema=z.object({enabled:z.boolean(),areas:z.array(areaSchema).max(100)}).strict().superRefine((value,ctx)=>{
  const unique=(values,path)=>{if(new Set(values).size!==values.length)ctx.addIssue({code:'custom',path,message:'Mã không được trùng.'});};
  unique(value.areas.map(a=>a.id),['areas']);
  for(const [i,a] of value.areas.entries()){unique(a.addresses.map(x=>x.id),['areas',i,'addresses']);unique(a.slots.map(x=>x.id),['areas',i,'slots']);}
  if(value.enabled&&!value.areas.some(a=>a.active&&a.addresses.some(v=>v.active)&&a.slots.some(s=>s.active&&s.capacity>0)))ctx.addIssue({code:'custom',path:['enabled'],message:'Cần ít nhất một vùng, địa chỉ và khung giờ đang phục vụ.'});
});
export const normalizeAddress=value=>value.normalize('NFC').trim().replace(/\s+/gu,' ').toLocaleLowerCase('vi-VN');
const hash=value=>createHash('sha256').update(value).digest('hex');
const fail=(code,message,status=409,extra={})=>{throw Object.assign(new Error(message),{code,status,...extra});};
const dateInVN=value=>{const parts=new Intl.DateTimeFormat('en-CA',{timeZone:'Asia/Ho_Chi_Minh',year:'numeric',month:'2-digit',day:'2-digit'}).formatToParts(new Date(value));return ['year','month','day'].map(type=>parts.find(p=>p.type===type)?.value).join('-');};

// Additive migration: existing products, sessions, orders and Admin tables are untouched.
export function createDelivery(db,{enabled=false,now=Date.now,freeShipping=()=>false}={}){
  db.exec(`CREATE TABLE IF NOT EXISTS delivery_settings (id INTEGER PRIMARY KEY CHECK(id=1),revision TEXT NOT NULL,data TEXT NOT NULL);
    CREATE TABLE IF NOT EXISTS delivery_verifications (id TEXT PRIMARY KEY,session_hash TEXT NOT NULL REFERENCES sessions(token_hash),area_id TEXT NOT NULL,address_id TEXT NOT NULL,input_hash TEXT NOT NULL,address TEXT NOT NULL,expires_at INTEGER NOT NULL);
    CREATE INDEX IF NOT EXISTS delivery_verification_expiry ON delivery_verifications(expires_at);
    CREATE TABLE IF NOT EXISTS delivery_quotes (session_hash TEXT NOT NULL REFERENCES sessions(token_hash),fingerprint TEXT NOT NULL,expires_at INTEGER NOT NULL,PRIMARY KEY(session_hash,fingerprint));
    CREATE INDEX IF NOT EXISTS delivery_quote_expiry ON delivery_quotes(expires_at);
    CREATE TABLE IF NOT EXISTS delivery_reservations (order_id TEXT PRIMARY KEY REFERENCES orders(id),area_id TEXT NOT NULL,slot_id TEXT NOT NULL,released INTEGER NOT NULL DEFAULT 0 CHECK(released IN(0,1)));
    CREATE INDEX IF NOT EXISTS delivery_reservation_slot ON delivery_reservations(area_id,slot_id,released);`);
  db.prepare('INSERT OR IGNORE INTO delivery_settings VALUES (1,?,?)').run(randomUUID(),JSON.stringify({enabled:false,areas:[]}));
  const settings=()=>{const row=db.prepare('SELECT revision,data FROM delivery_settings WHERE id=1').get();return {revision:row.revision,settings:JSON.parse(row.data),available:enabled};};
  const active=()=>enabled&&settings().settings.enabled;
  const requireActive=()=>{const config=settings();if(!enabled||!config.settings.enabled)fail('DELIVERY_UNAVAILABLE','Dịch vụ giao theo khung giờ chưa được mở.');return config;};
  const areaFrom=(config,areaId)=>{const area=config.settings.areas.find(a=>a.id===areaId&&a.active);if(!area)fail('AREA_UNAVAILABLE','Khu vực không còn được phục vụ.');return area;};
  const count=(areaId,slotId)=>db.prepare('SELECT COUNT(*) AS total FROM delivery_reservations WHERE area_id=? AND slot_id=? AND released=0').get(areaId,slotId).total;
  const cleanup=()=>{db.prepare('DELETE FROM delivery_verifications WHERE expires_at<=?').run(now());db.prepare('DELETE FROM delivery_quotes WHERE expires_at<=?').run(now());};
  function saveSettings(value,actor,audit){
    const {expectedRevision,settings:input}=z.object({expectedRevision:text(1,100),settings:deliverySettingsSchema}).strict().parse(value);
    db.exec('BEGIN IMMEDIATE');
    try{
      const previous=settings();if(previous.revision!==expectedRevision)fail('DELIVERY_SETTINGS_CHANGED','Cấu hình vừa được người khác cập nhật. Tải lại trước khi lưu.');
      for(const area of input.areas)for(const slot of area.slots){
        const booked=db.prepare('SELECT o.data FROM delivery_reservations r JOIN orders o ON o.id=r.order_id WHERE r.area_id=? AND r.slot_id=? LIMIT 1').get(area.id,slot.id);
        const old=booked?JSON.parse(booked.data).delivery:null;
        if(old&&(Date.parse(old.startsAt)!==Date.parse(slot.startsAt)||Date.parse(old.endsAt)!==Date.parse(slot.endsAt)))fail('SLOT_ALREADY_BOOKED','Không đổi thời gian của mã khung giờ đã có đơn. Tạo mã mới.');
      }
      const revision=randomUUID();db.prepare('UPDATE delivery_settings SET revision=?,data=? WHERE id=1').run(revision,JSON.stringify(input));
      audit(actor,'delivery.settings','delivery',{revision,enabled:input.enabled,areaCount:input.areas.length});
      db.exec('COMMIT');return settings();
    }catch(e){db.exec('ROLLBACK');throw e;}
  }
  function verify(value,sessionHash){
    const body=z.object({areaId:id,address:text(10,300),candidateId:id.optional()}).strict().parse(value);
    const config=requireActive();const area=areaFrom(config,body.areaId);
    const matches=area.addresses.filter(a=>a.active&&[a.label,...a.aliases].some(label=>normalizeAddress(label)===normalizeAddress(body.address)));
    if(!matches.length)return {status:'unsupported',message:'Địa chỉ chưa có trong danh sách được cửa hàng xác nhận. Vui lòng kiểm tra lại hoặc liên hệ cửa hàng.'};
    if(!body.candidateId&&matches.length>1)return {status:'ambiguous',candidates:matches.map(a=>({id:a.id,label:a.label}))};
    const address=body.candidateId?matches.find(a=>a.id===body.candidateId):matches[0];
    if(!address)fail('ADDRESS_AMBIGUOUS','Địa chỉ đã chọn không khớp yêu cầu kiểm tra.',400);
    cleanup();const verificationId=randomUUID();const expires=now()+15*60000;
    db.prepare('INSERT INTO delivery_verifications VALUES (?,?,?,?,?,?,?)').run(verificationId,sessionHash,area.id,address.id,hash(normalizeAddress(body.address)),address.label,expires);
    // Bound temporary storage per session without recording addresses in access/audit logs.
    db.prepare('DELETE FROM delivery_verifications WHERE session_hash=? AND rowid NOT IN (SELECT rowid FROM delivery_verifications WHERE session_hash=? ORDER BY rowid DESC LIMIT 100)').run(sessionHash,sessionHash);
    return {status:'verified',verificationId,areaId:area.id,address:address.label,expiresAt:new Date(expires).toISOString()};
  }
  function slots(query){
    const {areaId,date}=z.object({areaId:id,date:z.iso.date()}).strict().parse(query);
    const config=requireActive();const area=areaFrom(config,areaId);cleanup();
    if(date<dateInVN(now())||date>dateInVN(now()+90*86400000))fail('SLOT_DATE_INVALID','Chọn ngày từ hôm nay đến tối đa 90 ngày tới.',400);
    return {revision:config.revision,slots:area.slots.filter(s=>dateInVN(s.startsAt)===date).map(s=>({id:s.id,startsAt:s.startsAt,endsAt:s.endsAt,cutoffAt:s.cutoffAt,available:s.active&&Date.parse(s.cutoffAt)>now()&&Date.parse(s.startsAt)>now()&&count(area.id,s.id)<s.capacity}))};
  }
  function context(selection,sessionHash,address){
    const config=requireActive();const area=areaFrom(config,selection.areaId);
    const verification=db.prepare('SELECT * FROM delivery_verifications WHERE id=? AND session_hash=?').get(selection.verificationId,sessionHash);
    if(!verification||verification.expires_at<=now())fail('ADDRESS_VERIFICATION_EXPIRED','Xác minh địa chỉ đã hết hạn. Vui lòng kiểm tra lại.');
    const entry=area.addresses.find(a=>a.id===verification.address_id&&a.active&&a.label===verification.address&&[a.label,...a.aliases].some(v=>hash(normalizeAddress(v))===verification.input_hash));
    if(verification.area_id!==area.id||!entry)fail('ADDRESS_UNSUPPORTED','Địa chỉ không còn được phục vụ trong khu vực này.');
    if(address!==undefined&&hash(normalizeAddress(address))!==verification.input_hash)fail('ADDRESS_CHANGED','Địa chỉ đã thay đổi sau khi xác minh. Vui lòng kiểm tra lại.');
    const slot=area.slots.find(s=>s.id===selection.slotId&&s.active);
    if(!slot||slot.capacity<=count(area.id,slot.id))fail('SLOT_UNAVAILABLE','Khung giờ đã hết chỗ hoặc không còn được phục vụ.');
    if(dateInVN(slot.startsAt)>dateInVN(now()+90*86400000))fail('SLOT_DATE_INVALID','Chỉ nhận đơn tối đa 90 ngày tới.',400);
    if(Date.parse(slot.cutoffAt)<=now()||Date.parse(slot.startsAt)<=now())fail('SLOT_CUTOFF','Khung giờ đã qua thời hạn nhận đơn.');
    return {config,area,slot,verification};
  }
  function makeQuote(base,selection,sessionHash,address){
    const ctx=context(selection,sessionHash,address);const {config,area,slot,verification}=ctx;
    const shipping=freeShipping(base.coupon)?0:(area.freeAbove!==null&&base.subtotal>=area.freeAbove?0:area.fee)+slot.surcharge;
    const delivery={areaId:area.id,slotId:slot.id,verificationId:verification.id,expiresAt:new Date(verification.expires_at).toISOString()};
    const result={...base,shipping,total:base.subtotal-base.discount+shipping,delivery};delete result.fingerprint;
    const snapshot={...delivery,areaName:area.name,address:verification.address,startsAt:slot.startsAt,endsAt:slot.endsAt,cutoffAt:slot.cutoffAt,settingsRevision:config.revision,verificationMethod:'store-address-list'};
    const fingerprint=hash(JSON.stringify({result,snapshot,inputHash:verification.input_hash}));
    const expiresAt=new Date(Math.min(now()+5*60000,verification.expires_at,Date.parse(slot.cutoffAt))).toISOString();
    return {quote:{...result,fingerprint,expiresAt},snapshot};
  }
  function issueQuote(base,selection,sessionHash){
    const result=makeQuote(base,selection,sessionHash);cleanup();
    db.prepare('INSERT INTO delivery_quotes VALUES (?,?,?) ON CONFLICT(session_hash,fingerprint) DO UPDATE SET expires_at=excluded.expires_at').run(sessionHash,result.quote.fingerprint,Date.parse(result.quote.expiresAt));
    db.prepare('DELETE FROM delivery_quotes WHERE session_hash=? AND rowid NOT IN (SELECT rowid FROM delivery_quotes WHERE session_hash=? ORDER BY rowid DESC LIMIT 100)').run(sessionHash,sessionHash);
    return result.quote;
  }
  function prepareOrder(base,body,sessionHash){
    if(!body.delivery)fail('DELIVERY_REQUIRED','Vui lòng xác minh địa chỉ và chọn khung giờ giao hàng.',400);
    const result=makeQuote(base,body.delivery,sessionHash,body.customer.address);
    const issued=db.prepare('SELECT expires_at FROM delivery_quotes WHERE session_hash=? AND fingerprint=?').get(sessionHash,body.expectedFingerprint||'');
    if(!issued||issued.expires_at<=now()||body.expectedFingerprint!==result.quote.fingerprint){
      fail('QUOTE_CHANGED','Báo giá đã thay đổi hoặc hết hạn. Vui lòng kiểm tra và xác nhận lại.',409,{latestQuote:result.quote});
    }
    return {totals:result.quote,snapshot:result.snapshot};
  }
  return {active,settings,saveSettings,verify,slots,issueQuote,prepareOrder,
    areas:()=>{const config=requireActive();cleanup();return {revision:config.revision,areas:config.settings.areas.map(({id,name,active})=>({id,name,active}))};},
    reserve:(order)=>db.prepare('INSERT INTO delivery_reservations (order_id,area_id,slot_id) VALUES (?,?,?)').run(order.id,order.delivery.areaId,order.delivery.slotId),
    release:(orderId)=>db.prepare('UPDATE delivery_reservations SET released=1 WHERE order_id=? AND released=0').run(orderId),
  };
}
