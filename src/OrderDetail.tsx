import { useCallback, useEffect, useRef, useState } from 'react';
import { api } from './services/api';
import { Image, money } from './components';
import type { Order } from './types';
export const statusLabels: Record<Order['status'], string> = { pending:'Chờ xác nhận', confirmed:'Đã xác nhận', shipping:'Đang giao hàng', completed:'Đã giao hàng', cancelled:'Đã hủy' };
export default function OrderDetail({ id, onChange, onReorder, supportPhone }: { id:string; onChange:(o:Order)=>void; onReorder:(o:Order)=>void; supportPhone?:string }) {
  const [order,setOrder] = useState<Order|null>(null);
  const [error,setError] = useState(''); const [busy,setBusy] = useState(false);
  const [cancel,setCancel] = useState(false); const [reason,setReason] = useState('');
  const callback = useRef(onChange); callback.current=onChange;
  const load = useCallback(async () => { try { const o=await api.detail(id); setOrder(o); setError(''); callback.current(o); } catch(e) { setError((e as Error).message); } },[id]);
  useEffect(() => { void load(); const timer=setInterval(() => { if (document.visibilityState === 'visible' && navigator.onLine) void load(); },20000); return () => clearInterval(timer); },[load]);
  async function confirmCancel() {
    if(busy) return; setBusy(true); setError('');
    try { const o=await api.cancel(id,reason.trim()); setOrder(o); callback.current(o); setCancel(false); }
    catch(e) { const message=(e as Error).message; await load(); setError(message); }
    finally { setBusy(false); }
  }
  return <div className="order-detail">{error && <p role="alert" className="error">{error}</p>}{!order ? <button onClick={load}>Tải lại đơn hàng</button> : <>
    <div className="order-card-header"><strong>{order.id}</strong><span className={`status status-${order.status}`}>{statusLabels[order.status]}</span></div>
    <ol className="order-timeline">{(order.history || [{status:'pending' as const,at:order.createdAt}]).map((h,i) => <li key={i}><strong>{statusLabels[h.status]}</strong><small>{new Date(h.at).toLocaleString('vi-VN')}{h.actor === 'customer' ? ' · Bạn' : h.actor === 'store' ? ' · Cửa hàng' : ''}</small>{h.reason && <p>{h.reason}</p>}</li>)}</ol>
    {order.items.map(i => <div className="order-line" key={i.productId}><Image src={i.image} alt={i.name}/><span>{i.name}<small>{i.quantity} × {money(i.price)} · {i.unit}</small></span><strong>{money(i.total)}</strong></div>)}
    <div className="recipient"><h3>Thông tin nhận hàng</h3><p>{order.customer.name} · {order.customer.phone}</p><p>{order.customer.address}</p>{order.deliveryArea && <p>{order.deliveryArea}</p>}{order.customer.note && <p>Ghi chú: {order.customer.note}</p>}</div>
    <div className="summary-row"><span>Giao hàng</span><span>{money(order.shipping)}</span></div><div className="summary-row"><span>Ưu đãi {order.coupon}</span><span>−{money(order.discount)}</span></div><div className="summary-total"><span>Thanh toán COD</span><strong>{money(order.total)}</strong></div>
    <div className="action-row"><button className="primary-button" onClick={() => onReorder(order)}>Mua lại các món</button><button className="text-button" onClick={load}>Cập nhật trạng thái</button>{order.status === 'pending' && <button className="danger-button" onClick={() => setCancel(true)}>Hủy đơn hàng</button>}</div>
    {cancel && order.status === 'pending' && <div className="confirmation-box"><h3>Bạn muốn hủy đơn này?</h3><p>Các món sẽ được hoàn lại tồn kho sau khi hủy thành công.</p><label>Lý do (không bắt buộc)<textarea maxLength={300} value={reason} onChange={e=>setReason(e.target.value)}/></label><div className="action-row"><button className="danger-button" disabled={busy} onClick={confirmCancel}>{busy ? 'Đang kiểm tra…' : 'Xác nhận hủy đơn'}</button><button disabled={busy} onClick={()=>setCancel(false)}>Giữ đơn hàng</button></div></div>}
    {['confirmed','shipping'].includes(order.status) && <p className="delivery-disclaimer">Đơn đã được cửa hàng xử lý, không thể tự hủy.{supportPhone ? <> <a href={`tel:${supportPhone}`}>Liên hệ cửa hàng</a></> : ' Vui lòng liên hệ cửa hàng qua kênh bạn đang sử dụng.'}</p>}
  </>}</div>;
}
