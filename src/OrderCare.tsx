import {requestKey} from './services/request-key';
import {useCallback,useEffect,useRef,useState} from 'react';
import {request,ApiError} from './services/api';
import {money} from './components';
import type {Order} from './types';

type Ticket={id:string;subject:string;description:string;status:string;resolution:string;updated_at:string;category:string;product_id:string};
type ReturnCase={id:string;completed_at:string|null;status:string;type:string;items:{name:string;quantity:number}[];refund_amount:number};
type Line={name:string;unit:string;quantity:number;price:number};
type Offer={id:string;source:Line;line:Line;state:string;expires:number;previousTotal:number;total:number};
type Care={stage:number;tickets:Ticket[];returns:ReturnCase[];offers:Offer[];receipts:string[]};
type Draft={category:string;productId:string;quantity:string;note:string};
type Intent={key:string;path:string;body:Record<string,unknown>};
const labels:Record<string,string>={open:'Đã tiếp nhận',in_progress:'Đang xử lý',resolved:'Đã xử lý',closed:'Đã đóng',pending:'Chờ duyệt',approved:'Đã duyệt',rejected:'Đã từ chối',accepted:'Đã đồng ý',declined:'Đã từ chối',expired:'Hết hạn',superseded:'Đã có đề nghị mới',original_ready:'Cửa hàng đã có món gốc'};
function read<T>(key:string,fallback:T):T{try{return JSON.parse(sessionStorage.getItem(key)||'null')??fallback;}catch{return fallback;}}
function save(key:string,value:unknown){try{if(value===null)sessionStorage.removeItem(key);else sessionStorage.setItem(key,JSON.stringify(value));return true;}catch{return false;}}

export default function OrderCare({order,refreshOrder}:{order:Order;refreshOrder:()=>void}){
  const path='/orders/'+encodeURIComponent(order.id);
  const prefix='km-order-care:'+order.id;
  const empty:Draft={category:'missing_item',quantity:'1',productId:order.items.length===1?order.items[0].productId:'',note:''};
  const [draft,setDraft]=useState(()=>read<Draft>(prefix,empty));
  const [pending,setPending]=useState(()=>read<Intent|null>(prefix+':send',null));
  const [data,setData]=useState<Care|null>(null);
  const [expanded,setExpanded]=useState(()=>!!read(prefix,null));
  const [error,setError]=useState('');
  const [busy,setBusy]=useState(false);
  const lock=useRef(false);
  const version=useRef(0);
  const pendingRef=useRef(pending);pendingRef.current=pending;
  const [message,setMessage]=useState('');
  function clearSent(){
    pendingRef.current=null;save(prefix+':send',null);setPending(null);
    save(prefix,null);setDraft(empty);setExpanded(false);setMessage('Cửa hàng đã nhận yêu cầu.');
  }
  const onReceipt=useRef(clearSent);onReceipt.current=clearSent;
  const load=useCallback(async()=>{
    const n=++version.current;
    try{
      const result=await request<Care>(path+'/support');
      if(n!==version.current)return;
      if(!Array.isArray(result.offers)||!Array.isArray(result.receipts)){setData(null);setError('');return;}
      setData(result);setError('');
      if(pendingRef.current && result.receipts?.includes(pendingRef.current.key))onReceipt.current();
    }catch(e){if(n===version.current)setError((e as Error).message);}
  },[path]);
  useEffect(()=>{
    void load();
    const update=()=>{if(!document.hidden&&navigator.onLine&&!lock.current)void load();};
    const timer=setInterval(update,20000);window.addEventListener('online',update);document.addEventListener('visibilitychange',update);
    return()=>{version.current++;clearInterval(timer);window.removeEventListener('online',update);document.removeEventListener('visibilitychange',update);};
  },[load]);
  const update=(fields:Partial<Draft>)=>{const next={...draft,...fields};setDraft(next);save(prefix,next);setError('');};
  async function send(intent:Intent){
    if(lock.current)return;
    if(!navigator.onLine){setError('Kết nối lại để gửi. Nội dung đang nhập vẫn được giữ.');return;}
    if(!save(prefix+':send',intent)){setError('Thiết bị cần cho phép lưu mã khôi phục trước khi gửi.');return;}
    lock.current=true;version.current++;pendingRef.current=intent;setPending(intent);setBusy(true);setError('');
    try{
      await request(path+intent.path,{method:'POST',headers:{'Idempotency-Key':intent.key},body:JSON.stringify(intent.body)});
      clearSent();await load();
    }catch(e){
      if(e instanceof ApiError && e.status>=400 && e.status<500 && ![408,429,401].includes(e.status)){
        save(prefix+':send',null);pendingRef.current=null;setPending(null);await load();setError(e.message);
      }else{await load();if(pendingRef.current)setError('Chưa rõ cửa hàng đã nhận. Kiểm tra kết quả hoặc gửi lại cùng mã.');}
    }finally{lock.current=false;setBusy(false);}
  }
  async function decide(id:string,decision:'accepted'|'declined'){
    if(lock.current)return;
    lock.current=true;setBusy(true);
    try{await request(path+'/substitutions/'+id,{method:'POST',body:JSON.stringify({decision})});await load();refreshOrder();}
    catch(e){await load();refreshOrder();setError((e as Error).message);}
    finally{lock.current=false;setBusy(false);}
  }
  const isReturn=['refund','exchange'].includes(draft.category);
  const reply=draft.category.startsWith('reply:');
  const lineIssue=isReturn||['missing_item','quality'].includes(draft.category);
  const item=order.items.find(i=>i.productId===draft.productId);
  const existing=data?.tickets.find(t=>['open','in_progress'].includes(t.status)&&t.category===draft.category&&(t.product_id||'')===(lineIssue?draft.productId:''));
  function submit(){
    const body:Record<string,unknown>={note:draft.note};
    if(!reply){if(isReturn)body.type=draft.category;else body.category=draft.category;}
    if(lineIssue){body.productId=draft.productId;body.quantity=Number(draft.quantity);}
    const url=reply?'/tickets/'+encodeURIComponent(draft.category.slice(6))+'/replies':isReturn?'/returns':'/tickets';
    void send({key:requestKey(),path:url,body});
  }
  if(!data&&!error)return null;
  if(data&&!data.stage&&!data.tickets.length&&!data.returns.length&&!data.offers.length&&!pending)return null;
  return <section className="order-care" aria-label="Hỗ trợ đơn hàng">
    <h3>Hỗ trợ đơn hàng</h3>
    {data?.offers.map(o=><article key={o.id}><strong>Đề nghị thay món · {labels[o.state]||o.state}</strong>
      <p>{o.source.quantity} × {o.source.name} ({o.source.unit}) → {o.line.quantity} × {o.line.name} ({o.line.unit})</p>
      <p>Tổng COD {money(o.previousTotal)} → <b>{money(o.total)}</b></p>
      {o.state==='pending'&&<><p>Phản hồi trước {new Date(o.expires).toLocaleString('vi-VN')}. Quá hạn, cửa hàng cần liên hệ lại.</p>
        <button disabled={busy} onClick={()=>void decide(o.id,'accepted')}>Đồng ý · {money(o.total)}</button>
        <button disabled={busy} onClick={()=>void decide(o.id,'declined')}>Từ chối</button></>}
    </article>)}
    {data?.tickets.map(t=><article key={t.id}><strong>{t.subject}</strong><small>{t.id} · {labels[t.status]||t.status} · {new Date(t.updated_at).toLocaleString('vi-VN')}</small>
      {t.description&&<p>{t.description}</p>}{t.resolution&&<p><b>Cửa hàng</b> · {t.resolution}</p>}
      {data.stage>=1&&['open','in_progress'].includes(t.status)&&<button disabled={busy||!!pending} onClick={()=>{update({category:'reply:'+t.id,note:''});setExpanded(true);}}>Bổ sung thông tin</button>}
    </article>)}
    {data?.returns.map(r=><article key={r.id}><strong>{r.type==='exchange'?'Đổi hoặc giao bù':'Yêu cầu hoàn tiền'} · {r.completed_at?(r.type==='exchange'?'Đã giao bù':'Đã hoàn tiền'):(labels[r.status]||r.status)}</strong>
      <small>{r.id}</small>{r.items.map((i,n)=><p key={n}>{i.quantity} × {i.name}</p>)}{r.refund_amount>0&&<p>Số tiền trên phiếu: {money(r.refund_amount)}</p>}
    </article>)}
    {message&&<p role="status">{message}</p>}
    {error&&<p role="alert">{error}</p>}
    {pending?<div><p>Đang xác minh lần gửi trước.</p><button disabled={busy} onClick={()=>void load()}>Kiểm tra kết quả</button>
      <button disabled={busy} onClick={()=>void send(pending)}>Gửi lại cùng mã</button></div>:
      data&&data.stage>=1&&(!expanded?<button onClick={()=>{setExpanded(true);setMessage('');}}>Báo vấn đề</button>:
      <form onSubmit={e=>{e.preventDefault();submit();}}>
        <label>Bạn cần hỗ trợ gì?<select value={draft.category} onChange={e=>update({category:e.target.value})}>
          <option value="missing_item">Thiếu món</option><option value="quality">Giao sai hoặc hàng hỏng</option>
          <option value="delivery">Vấn đề giao hàng</option><option value="payment">Vấn đề thanh toán</option>
          {order.status==='completed'&&data.stage>=2&&<><option value="exchange">Đổi hoặc giao bù theo món</option><option value="refund">Hoàn tiền theo món</option></>}
          {reply&&<option value={draft.category}>Bổ sung cho phiếu {draft.category.slice(6)}</option>}
        </select></label>
        {lineIssue&&<><label>Món trong đơn<select required value={draft.productId} onChange={e=>update({productId:e.target.value,quantity:'1'})}>
          <option value="">Chọn món</option>{order.items.map(i=><option key={i.productId} value={i.productId}>{i.name} · {i.unit}</option>)}</select></label>
          <label>Số lượng cần hỗ trợ<input required type="number" min={1} max={item?.quantity||1} value={draft.quantity} onChange={e=>update({quantity:e.target.value})}/></label></>}
        <label>{isReturn||reply?'Nội dung yêu cầu':'Mô tả thêm (tùy chọn)'}<textarea required={isReturn||reply} minLength={isReturn?3:undefined} maxLength={isReturn?300:500} value={draft.note} onChange={e=>update({note:e.target.value})}/></label>
        {existing&&<p>Phiếu {existing.id} đang được xử lý. Bạn có thể bổ sung thông tin ở phiếu trên.</p>}
        <button className="primary-button" disabled={busy||!!existing} type="submit">Gửi yêu cầu</button>
        <button type="button" onClick={()=>setExpanded(false)}>Để sau</button>
      </form>)}
    <button disabled={busy} onClick={()=>void load()}>Cập nhật hỗ trợ</button>
  </section>;
}
