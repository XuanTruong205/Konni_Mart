import { createHash, randomUUID } from 'node:crypto';
import { z } from 'zod';
import { hasPermission } from './admin-auth.mjs';
import { listCategories, listProducts, recordStockMovement } from './db.mjs';

function fail(status, message) { throw Object.assign(new Error(message), {status}); }
function transaction(db, work) {
  db.exec('BEGIN IMMEDIATE');
  try { const result = work(); db.exec('COMMIT'); return result; }
  catch (error) { db.exec('ROLLBACK'); throw error; }
}
const lineId = z.string().min(1).max(80);
const units = z.number().int().min(1).max(99);
const ticketInput = z.object({
  category:z.enum(['missing_item','quality','delivery','payment']),
  productId:lineId.optional(), quantity:units.optional(), note:z.string().trim().max(500).default('')
}).strict();
const returnInput = z.object({
  productId:lineId, quantity:units, type:z.enum(['refund','exchange']), note:z.string().trim().min(3).max(300)
}).strict();
const labels = {missing_item:'Thiếu món',quality:'Chất lượng hoặc sai món',delivery:'Giao hàng',payment:'Thanh toán'};

// Integer apportionment keeps the sum of partial refunds equal to the paid line value.
function share(amount,part,whole){
  if(!whole)return 0;
  return Number((2n*BigInt(amount)*BigInt(part)+BigInt(whole))/(2n*BigInt(whole)));
}
export function allocatePaidLines(items,discount,eligible=items){
  const ids=new Set(eligible.map(i=>i.productId));
  const base=eligible.reduce((n,i)=>n+i.total,0);
  let prior=0;
  return Object.fromEntries(items.map(i=>{
    if(!ids.has(i.productId))return [i.productId,i.total];
    const next=prior+i.total;
    const paid=i.total-share(discount,next,base)+share(discount,prior,base);
    prior=next;
    return [i.productId,paid];
  }));
}
export function checkReturnCapacity(db,order,items,refund){
  const prior=db.prepare("SELECT items,refund_amount FROM order_returns WHERE order_id=? AND status!='rejected'").all(order.id);
  const used=new Map();
  for(const i of prior.flatMap(r=>JSON.parse(r.items)))used.set(i.productId,(used.get(i.productId)||0)+i.quantity);
  for(const i of items){
    const line=order.items.find(l=>l.productId===i.productId);
    const quantity=(used.get(i.productId)||0)+i.quantity;
    if(!line||quantity>line.quantity)fail(409,'Số lượng vượt phần còn được đổi trả.');
    used.set(i.productId,quantity);
  }
  if(refund+prior.reduce((n,r)=>n+r.refund_amount,0)>order.total)fail(409,'Vượt hạn mức hoàn của đơn.');
}
export function requirePickingResolution(db,orderId){
  const unresolved=db.prepare("SELECT id FROM picking_offers WHERE order_id=? AND state IN ('pending','declined') LIMIT 1").get(orderId);
  if(unresolved)fail(409,'Cần giải quyết món thiếu trước khi đóng gói hoặc giao.');
}
export function mountOrderCare(app,{db,session,admin,audit,stage}) {
  db.exec(`CREATE TABLE IF NOT EXISTS care_requests (
    order_id TEXT NOT NULL, request_key TEXT NOT NULL, kind TEXT NOT NULL, payload TEXT NOT NULL,
    target TEXT NOT NULL, product_id TEXT NOT NULL, PRIMARY KEY(order_id,request_key));
    CREATE TABLE IF NOT EXISTS care_settlements (
    return_id TEXT PRIMARY KEY, reference TEXT NOT NULL,completed_at TEXT NOT NULL);
    CREATE TABLE IF NOT EXISTS picking_offers (
    id TEXT PRIMARY KEY,order_id TEXT NOT NULL,data TEXT NOT NULL,state TEXT NOT NULL,expires INTEGER NOT NULL);
    CREATE INDEX IF NOT EXISTS picking_order ON picking_offers(order_id)`);
  function orderFor(req,staff=false){
    const row=staff?db.prepare('SELECT data FROM orders WHERE id=?').get(req.params.id):
      db.prepare('SELECT data FROM orders WHERE id=? AND session_hash=?').get(req.params.id,req.sessionHash);
    if(!row) fail(404,'Không tìm thấy đơn hàng.');
    return JSON.parse(row.data);
  }
  function create(req,res,kind,schema,level,work){
    const key=z.uuid().parse(req.get('Idempotency-Key'));
    const body=schema.parse(req.body);
    const payload=JSON.stringify(body);
    const result=transaction(db,()=>{
      const order=orderFor(req);
      const prior=db.prepare('SELECT * FROM care_requests WHERE order_id=? AND request_key=?').get(order.id,key);
      if(prior){
        if(prior.kind!==kind || prior.payload!==payload) fail(409,'Mã gửi đã dùng cho nội dung khác.');
        return {id:prior.target,replayed:true};
      }
      if(stage<level) fail(403,'Cửa hàng đang tạm dừng nhận yêu cầu mới.');
      const id=work(order,body);
      db.prepare('INSERT INTO care_requests VALUES(?,?,?,?,?,?)').run(order.id,key,kind,payload,id,body.productId||'');
      audit('customer',kind,order.id,{id});
      return {id,replayed:false};
    });
    res.status(result.replayed?200:201).json(result);
  }
  app.get('/api/orders/:id/support',session,(req,res)=>{
    const order=orderFor(req);
    const tickets=db.prepare(`SELECT t.id,t.category,t.subject,t.description,t.status,t.resolution,t.updated_at,
      c.product_id,c.request_key FROM support_tickets t LEFT JOIN care_requests c ON c.target=t.id AND c.kind='ticket'
      WHERE t.order_id=? ORDER BY t.updated_at DESC`).all(order.id);
    const returns=db.prepare(`SELECT r.id,r.type,r.items,r.status,r.refund_amount,r.reason,c.request_key,s.completed_at FROM order_returns r LEFT JOIN care_settlements s ON s.return_id=r.id
      LEFT JOIN care_requests c ON c.target=r.id WHERE r.order_id=? ORDER BY r.created_at DESC`).all(order.id)
      .map(r=>({...r,items:JSON.parse(r.items)}));
    const offers=db.prepare('SELECT * FROM picking_offers WHERE order_id=? ORDER BY rowid DESC').all(order.id)
      .map(o=>({id:o.id,...JSON.parse(o.data),state:offerState(o,order),expires:o.expires}));
    const receipts=db.prepare('SELECT request_key FROM care_requests WHERE order_id=?').all(order.id).map(r=>r.request_key);
    res.json({stage,tickets,returns,offers,receipts});
  });
  app.post('/api/orders/:id/tickets',session,(req,res)=>create(req,res,'ticket',ticketInput,1,(order,b)=>{
    const item=order.items.find(i=>i.productId===b.productId);
    if(['quality','missing_item'].includes(b.category) && (!item||!b.quantity||b.quantity>item.quantity))
      fail(400,'Chọn món và số lượng trong đơn.');
    if(!['quality','missing_item'].includes(b.category) && (b.productId||b.quantity)) fail(400,'Vấn đề này áp dụng cho cả đơn.');
    const open=db.prepare(`SELECT t.id FROM support_tickets t JOIN care_requests c ON c.target=t.id
      WHERE t.order_id=? AND c.product_id=? AND t.category=? AND t.status IN ('open','in_progress')`).get(order.id,b.productId||'',b.category);
    if(open)fail(409,'Đã có phiếu đang xử lý: '+open.id);
    const id='TKT-'+randomUUID(), now=new Date().toISOString();
    const subject=item?labels[b.category]+' · '+b.quantity+' × '+item.name:labels[b.category];
    db.prepare(`INSERT INTO support_tickets(id,order_id,customer_phone,customer_name,category,subject,description,created_at,updated_at)
      VALUES(?,?,?,?,?,?,?,?,?)`).run(id,order.id,order.customer.phone,order.customer.name,b.category,subject,b.note,now,now);
    return id;
  }));
  app.post('/api/orders/:id/tickets/:ticket/replies',session,(req,res)=>create(req,res,'reply:'+req.params.ticket,
    z.object({note:z.string().trim().min(1).max(500)}).strict(),1,(order,b)=>{
    const ticket=db.prepare('SELECT * FROM support_tickets WHERE order_id=? AND id=?').get(order.id,req.params.ticket);
    if(!ticket||!['open','in_progress'].includes(ticket.status))fail(409,'Phiếu không còn nhận bổ sung.');
    if(ticket.description.length+b.note.length>4000)fail(400,'Phiếu đã đạt giới hạn nội dung.');
    db.prepare('UPDATE support_tickets SET description=?,updated_at=? WHERE id=?')
      .run(ticket.description+'\nKhách bổ sung: '+b.note,new Date().toISOString(),ticket.id);
    return ticket.id;
  }));
  app.post('/api/orders/:id/returns',session,(req,res)=>create(req,res,'return',returnInput,2,(order,b)=>{
    if(order.status!=='completed')fail(409,'Đổi trả áp dụng cho đơn đã giao.');
    const item=order.items.find(i=>i.productId===b.productId);
    if(!item)fail(400,'Món không thuộc đơn.');
    const prior=db.prepare("SELECT items,refund_amount FROM order_returns WHERE order_id=? AND status!='rejected'").all(order.id);
    const used=prior.flatMap(r=>JSON.parse(r.items)).filter(i=>i.productId===item.productId).reduce((n,i)=>n+i.quantity,0);
    if(used+b.quantity>item.quantity)fail(409,'Số lượng vượt phần còn được đổi trả.');
    // Allocate the historical merchandise discount by cumulative line value.
    const paid=(order.paidLines||allocatePaidLines(order.items,order.discount))[item.productId];
    const netAt=q=>share(paid,q,item.quantity);
    const start=used;
    const amount=b.type==='refund'?netAt(start+b.quantity)-netAt(start):0;
    if(amount+prior.reduce((n,r)=>n+r.refund_amount,0)>order.total)fail(409,'Vượt hạn mức hoàn của đơn.');
    const id='RET-'+randomUUID();
    db.prepare(`INSERT INTO order_returns(id,order_id,type,items,refund_amount,reason,created_by,created_at)
      VALUES(?,?,?,?,?,?,?,?)`).run(id,order.id,b.type,JSON.stringify([{productId:item.productId,name:item.name,quantity:b.quantity}]),amount,b.note,'Khách hàng',new Date().toISOString());
    return id;
  }));

  app.post('/api/admin/returns/:returnId/complete',admin,(req,res)=>{
    if(!hasPermission(req.adminRole,'approvals.review'))fail(403,'Thiếu quyền xác nhận hoàn tất.');
    const {reference}=z.object({reference:z.string().trim().min(3).max(120)}).strict().parse(req.body);
    res.json(transaction(db,()=>{
      const r=db.prepare('SELECT * FROM order_returns WHERE id=?').get(req.params.returnId);
      if(!r)fail(404,'Không tìm thấy phiếu đổi trả.');
      if(r.status!=='approved')fail(409,'Cần duyệt phiếu trước khi ghi nhận hoàn tất.');
      const existing=db.prepare('SELECT * FROM care_settlements WHERE return_id=?').get(r.id);
      if(existing&&existing.reference!==reference)fail(409,'Phiếu đã ghi nhận một lần thực hiện khác.');
      if(!existing){
        db.prepare('INSERT INTO care_settlements VALUES(?,?,?)').run(r.id,reference,new Date().toISOString());
        audit(req.adminEmail,'return.completed',r.order_id,{returnId:r.id,reference});
      }
      return {id:r.id,completed:true};
    }));
  });

  function offerState(row,order){
    if(row.state!=='pending')return row.state;
    return row.expires<=Date.now()?'expired':order.status!=='confirmed'?'closed':'pending';
  }
  function orderVersion(order){return createHash('sha256').update(JSON.stringify(order)).digest('hex');}
  function candidate(order,sourceId,targetId){
    const source=order.items.find(i=>i.productId===sourceId);
    const p=listProducts(db).find(i=>i.id===targetId);
    if(order.status!=='confirmed'||!['picking','waiting_confirm'].includes(order.fulfillmentStage||'picking')||!source||!p||p.active===false||p.stock<source.quantity||
       order.items.some(i=>i.productId===targetId)||!listCategories(db,false).some(c=>c.id===p.categoryId))
      fail(409,'Món hoặc trạng thái đơn vừa thay đổi.');
    const line={productId:p.id,name:p.name,image:p.image,price:p.price,unit:p.unit,quantity:source.quantity,total:p.price*source.quantity};
    const subtotal=order.subtotal-source.total+line.total;
    const discount=Math.min(order.discount,subtotal);
    return {source,line,subtotal,discount,total:subtotal-discount+order.shipping};
  }
  app.get('/api/admin/orders/:id/substitutions',admin,(req,res)=>{
    if(!hasPermission(req.adminRole,'orders.fulfill'))fail(403,'Thiếu quyền soạn hàng.');
    const order=orderFor(req,true);
    res.json(db.prepare('SELECT * FROM picking_offers WHERE order_id=? ORDER BY rowid DESC').all(order.id)
      .map(o=>({id:o.id,...JSON.parse(o.data),state:offerState(o,order),expires:o.expires})));
  });
  app.post('/api/admin/orders/:id/substitutions',admin,(req,res)=>{
    if(!hasPermission(req.adminRole,'orders.fulfill'))fail(403,'Thiếu quyền soạn hàng.');
    if(stage<3)fail(403,'Chưa mở đề nghị đổi món.');
    const b=z.object({sourceId:lineId,targetId:lineId,minutes:z.number().int().min(1).max(120).default(15)}).strict().parse(req.body);
    const result=transaction(db,()=>{
      const order=orderFor(req,true);
      const data=candidate(order,b.sourceId,b.targetId);
      const prior=db.prepare("SELECT * FROM picking_offers WHERE order_id=? AND state='pending' AND expires>?").get(order.id,Date.now());
      if(prior)fail(409,'Đơn đang có đề nghị chờ phản hồi.');
      db.prepare("UPDATE picking_offers SET state='superseded' WHERE order_id=? AND state IN ('pending','declined') AND json_extract(data,'$.source.productId')=?").run(order.id,b.sourceId);
      const id=randomUUID(),expires=Date.now()+b.minutes*60000;
      db.prepare('INSERT INTO picking_offers VALUES(?,?,?,?,?)').run(id,order.id,JSON.stringify({...data,previousTotal:order.total,orderVersion:orderVersion(order)}),'pending',expires);
      audit(req.adminEmail,'substitution.offered',order.id,{id});
      return {id,expires};
    });res.status(201).json(result);
  });
  app.post('/api/admin/orders/:id/substitutions/:offer/original-ready',admin,(req,res)=>{
    if(!hasPermission(req.adminRole,'orders.fulfill'))fail(403,'Thiếu quyền soạn hàng.');
    const {note}=z.object({note:z.string().trim().min(3).max(300)}).strict().parse(req.body);
    res.json(transaction(db,()=>{
      const order=orderFor(req,true);
      const row=db.prepare('SELECT * FROM picking_offers WHERE id=? AND order_id=?').get(req.params.offer,order.id);
      if(!row)fail(404,'Không tìm thấy đề nghị.');
      if(row.state==='original_ready')return {state:row.state};
      if(order.status!=='confirmed'||!['pending','declined'].includes(row.state))fail(409,'Đề nghị đã đóng.');
      db.prepare("UPDATE picking_offers SET state='original_ready' WHERE id=?").run(row.id);
      audit(req.adminEmail,'substitution.original_ready',order.id,{id:row.id,note});
      return {state:'original_ready'};
    }));
  });
  app.post('/api/orders/:id/substitutions/:offer',session,(req,res)=>{
    const {decision}=z.object({decision:z.enum(['accepted','declined'])}).strict().parse(req.body);
    res.json(transaction(db,()=>{
      const order=orderFor(req);
      const row=db.prepare('SELECT * FROM picking_offers WHERE id=? AND order_id=?').get(req.params.offer,order.id);
      if(!row)fail(404,'Không tìm thấy đề nghị.');
      if(row.state===decision)return {state:decision};
      if(offerState(row,order)!=='pending')fail(409,'Đề nghị đã đóng hoặc hết hạn.');
      const offer=JSON.parse(row.data);
      if(decision==='accepted'){
        const next=candidate(order,offer.source.productId,offer.line.productId);
        if(offer.orderVersion!==orderVersion(order)||JSON.stringify(next.line)!==JSON.stringify(offer.line)||next.total!==offer.total||order.total!==offer.previousTotal)
          fail(409,'Giá hoặc quy cách đã đổi. Cần đề nghị mới từ cửa hàng.');
        const rowProduct=db.prepare('SELECT * FROM products WHERE id=?').get(next.line.productId);
        const stock=rowProduct.stock-next.line.quantity;
        db.prepare('UPDATE products SET stock=?,data=? WHERE id=?').run(stock,JSON.stringify({...JSON.parse(rowProduct.data),stock}),next.line.productId);
        recordStockMovement(db,{productId:next.line.productId,type:'sale',delta:-next.line.quantity,beforeStock:rowProduct.stock,afterStock:stock,referenceType:'order',referenceId:order.id,reason:'Khách duyệt món thay khi soạn',actor:'customer'});
        // Original units were reported missing while picking. Do not restore them to sellable stock.
        order.items=order.items.map(i=>i.productId===offer.source.productId?next.line:i);
        order.paidLines=allocatePaidLines(order.items,next.discount);
        Object.assign(order,{total:next.total,subtotal:next.subtotal,discount:next.discount,updatedAt:new Date().toISOString()});
        db.prepare('UPDATE orders SET data=? WHERE id=?').run(JSON.stringify(order),order.id);
      }
      db.prepare('UPDATE picking_offers SET state=? WHERE id=?').run(decision,row.id);
      audit('customer','substitution.'+decision,order.id,{id:row.id});
      return {state:decision};
    }));
  });
}
