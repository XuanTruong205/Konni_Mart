import { useCallback, useEffect, useRef, useState } from 'react';
import { api, ApiError } from './services/api';
import OrderCare from './OrderCare';
import './order-care.css';
import { Image, money } from './components';
import type { Order } from './types';
import {readDeliverySnapshot} from './services/delivery';
export const statusLabels: Record<Order['status'], string> = { pending:'Chờ xác nhận', confirmed:'Đã xác nhận', shipping:'Đang giao hàng', completed:'Đã giao hàng', cancelled:'Đã hủy' };
export default function OrderDetail({ id, onChange, onReorder, supportPhone }: { id:string; onChange:(o:Order)=>void; onReorder:(o:Order)=>void; supportPhone?:string }) {
  const [order,setOrder] = useState<Order|null>(null);
  const delivery=order?readDeliverySnapshot(order):null;
  const [error,setError] = useState(''); const [busy,setBusy] = useState(false);
  const [cancel,setCancel] = useState(false); const [reason,setReason] = useState('');
  const [loading,setLoading]=useState(false);const [updated,setUpdated]=useState<number|null>(null);const [missing,setMissing]=useState(false);
  const [uncertain,setUncertain]=useState(()=>{try{return JSON.parse(sessionStorage.getItem('vn-cancel-pending')||'null')===id;}catch{return false;}});
  const request=useRef(0);const cancelling=useRef(false);
  const markCancel=(value:boolean)=>{setUncertain(value);try{if(value)sessionStorage.setItem('vn-cancel-pending',JSON.stringify(id));else if(JSON.parse(sessionStorage.getItem('vn-cancel-pending')||'null')===id)sessionStorage.removeItem('vn-cancel-pending');}catch{}};
  const accept=(o:Order)=>{setOrder(o);setUpdated(Date.now());setMissing(false);callback.current(o);if(o.status!=='pending'){markCancel(false);setCancel(false);}return o;};
  const acceptRef=useRef(accept);acceptRef.current=accept;
  const callback = useRef(onChange); callback.current=onChange;
  const load = useCallback(async () => {const current=++request.current;setLoading(true);try {const o=await api.detail(id);if(current===request.current){acceptRef.current(o);setError('');}return o;}catch(e){if(current===request.current){setMissing(e instanceof ApiError&&[401,404].includes(e.status));setError((e as Error).message);}return null;}finally{if(current===request.current)setLoading(false);}},[id]);
  useEffect(() => {void load();const refresh=()=>{if(document.visibilityState==='visible'&&navigator.onLine&&!cancelling.current)void load();};const timer=setInterval(refresh,20000);window.addEventListener('online',refresh);document.addEventListener('visibilitychange',refresh);return()=>{request.current++;clearInterval(timer);window.removeEventListener('online',refresh);document.removeEventListener('visibilitychange',refresh);};},[load]);
  async function confirmCancel() {
    if(cancelling.current||!navigator.onLine) return;cancelling.current=true;request.current++;setBusy(true);setError('');markCancel(true);
    try { const o=await api.cancel(id,reason.trim());accept(o);markCancel(false);setCancel(false); }
    catch(e) {const definitive=e instanceof ApiError&&e.status>=400&&e.status<500&&![408,429].includes(e.status);if(definitive)markCancel(false);const latest=await load();if(!latest||latest.status==='pending')setError(definitive?(e as Error).message:'Chưa xác định được kết quả hủy. Kiểm tra lại trạng thái hoặc gửi lại yêu cầu hủy an toàn.');else if(latest.status!=='cancelled')setError('Đơn đã được cửa hàng xử lý; không thể tự hủy.');}
    finally { cancelling.current=false;setBusy(false);setLoading(false); }
  }
  return <div className="order-detail">{error && <p role="alert" className="error">{error}</p>}{loading&&<p role="status">Đang cập nhật trạng thái…</p>}{!order||missing ? <button disabled={loading} onClick={load}>Tải lại đơn hàng</button> : <>
    {updated&&<p className="storefront-order-updated">Cập nhật: {new Date(updated).toLocaleTimeString('vi-VN')}</p>}
    <p className="delivery-disclaimer">{order.status==='pending'?'Cửa hàng đã nhận đơn, đang chờ xác nhận.':order.status==='confirmed'?'Cửa hàng đã xác nhận và đang chuẩn bị đơn.':order.status==='shipping'?'Đơn đang giao. Ứng dụng chưa có theo dõi vị trí trực tiếp hoặc giờ đến dự kiến.':order.status==='completed'?'Đơn được ghi nhận đã giao. Đây không phải xác nhận riêng rằng tiền COD đã được đối soát.':'Đơn đã hủy. Đơn này không tiếp tục giao.'}</p>
    {uncertain&&<div className="notice-box" role="alert"><strong>Đang kiểm tra yêu cầu hủy</strong><p>Chưa kết luận hủy thất bại. Bạn có thể đóng rồi mở lại đơn để kiểm tra; ứng dụng giữ mã đơn cần xác minh.</p><button disabled={busy||loading} onClick={load}>Kiểm tra kết quả hủy</button>{order.status==='pending'&&<button className="danger-button" disabled={busy} onClick={()=>setCancel(true)}>Gửi lại yêu cầu hủy</button>}</div>}
    <div className="order-card-header"><strong>{order.id}</strong><span className={`status status-${order.status}`}>{statusLabels[order.status]}</span></div>
    <ol className="order-timeline">{(order.history || [{status:'pending' as const,at:order.createdAt}]).map((h,i) => <li key={i}><strong>{statusLabels[h.status]}</strong><small>{new Date(h.at).toLocaleString('vi-VN')}{h.actor === 'customer' ? ' · Bạn' : h.actor === 'store' ? ' · Cửa hàng' : ''}</small>{h.reason && <p>{h.reason}</p>}</li>)}</ol>
    {order.items.map(i => <div className="order-line" key={i.productId}><Image src={i.image} alt={i.name}/><span>{i.name}<small>{i.quantity} × {money(i.price)} · {i.unit}</small></span><strong>{money(i.total)}</strong></div>)}
    <div className="recipient"><h3>Thông tin nhận hàng</h3><p>{order.customer.name} · {order.customer.phone}</p><p>{order.customer.address}</p>{order.deliveryArea && <p>{order.deliveryArea}</p>}{order.customer.note && <p>Ghi chú: {order.customer.note}</p>}</div>
    {delivery&&<div className="recipient"><h3>Khung giờ đã chọn</h3><p>{new Date(delivery.startsAt).toLocaleString('vi-VN',{timeZone:'Asia/Ho_Chi_Minh'})} – {new Date(delivery.endsAt).toLocaleTimeString('vi-VN',{timeZone:'Asia/Ho_Chi_Minh',hour:'2-digit',minute:'2-digit'})}</p><p>Địa chỉ được đối chiếu với danh sách cửa hàng xác nhận; không phải định vị GPS.</p></div>}
    <div className="summary-row"><span>Giao hàng</span><span>{money(order.shipping)}</span></div><div className="summary-row"><span>Ưu đãi {order.coupon}</span><span>−{money(order.discount)}</span></div><div className="summary-total"><span>Thanh toán COD</span><strong>{money(order.total)}</strong></div>
    <div className="action-row"><button className="primary-button" disabled={busy||uncertain} onClick={() => onReorder(order)}>Mua lại các món</button><button className="text-button" disabled={loading||busy} onClick={load}>Cập nhật trạng thái</button>{order.status === 'pending' && !uncertain && <button className="danger-button" disabled={busy} onClick={() => setCancel(true)}>Hủy đơn hàng</button>}</div>
    <OrderCare key={order.id} order={order} refreshOrder={()=>void load()}/>
    {cancel && order.status === 'pending' && <div className="confirmation-box"><h3>Bạn muốn hủy đơn này?</h3><p>Các món sẽ được hoàn lại tồn kho sau khi hủy thành công.</p><label>Lý do (không bắt buộc)<textarea maxLength={300} value={reason} onChange={e=>setReason(e.target.value)}/></label><div className="action-row"><button className="danger-button" disabled={busy} onClick={confirmCancel}>{busy ? 'Đang kiểm tra…' : 'Xác nhận hủy đơn'}</button><button disabled={busy} onClick={()=>setCancel(false)}>Giữ đơn hàng</button></div></div>}
    {['confirmed','shipping'].includes(order.status) && <p className="delivery-disclaimer">Đơn đã được cửa hàng xử lý, không thể tự hủy.{supportPhone ? <> <a href={`tel:${supportPhone}`}>Liên hệ cửa hàng</a></> : ' Vui lòng liên hệ cửa hàng qua kênh bạn đang sử dụng.'}</p>}
  </>}</div>;
}
