import { Clock } from '@phosphor-icons/react';
import { Empty, Image, SectionTitle, money } from './components';
import { statusLabels } from './OrderDetail';
import type useShop from './useShop';
export default function OrdersPage({shop:s}:{shop:ReturnType<typeof useShop>}){
  return <section className="section"><SectionTitle label="THEO DÕI GIỎ TƯƠI CỦA BẠN" title="Đơn hàng của tôi"/><button className="text-button" disabled={s.ordersLoading||!s.online} onClick={s.loadOrders}>{s.ordersLoading?'Đang cập nhật…':'Cập nhật đơn hàng'}</button>
    {s.ordersError&&<p className="error" role="alert">{s.ordersError} <button onClick={s.loadOrders}>Thử lại</button></p>}
    {!s.orders.length?s.ordersLoading?<div className="loading">Đang tải đơn hàng…</div>:!s.ordersError&&<Empty title="Chưa có đơn hàng nào" description="Các đơn hàng đặt trên phiên mua sắm này sẽ xuất hiện tại đây." action="Đi chợ ngay" onAction={()=>s.browse()}/>:<div className="orders-list">{s.orders.map(o=><article className="order-card" key={o.id}><div className="order-card-header"><div><button className="text-button" onClick={()=>s.setOrderId(o.id)}><strong>{o.id}</strong></button><small>{new Date(o.createdAt).toLocaleString('vi-VN', { timeZone: 'Asia/Ho_Chi_Minh' })}</small></div><span className={`status status-${o.status}`}><Clock size={14}/>{statusLabels[o.status]}</span></div>{o.items.map(i=><div className="order-line" key={i.productId}><Image src={i.image} alt={i.name}/><span>{i.name}<small>{i.quantity} × {money(i.price)} · {i.unit}</small></span><strong>{money(i.total)}</strong></div>)}<div className="order-card-footer"><span>Giao đến: {o.customer.address}</span><strong>Tổng: {money(o.total)}</strong></div><div className="action-row"><button className="primary-button" onClick={()=>s.setOrderId(o.id)}>Chi tiết đơn hàng</button><button className="text-button" disabled={!!s.flow.pending} onClick={()=>s.reorder(o)}>Mua lại</button></div></article>)}</div>}
  </section>;
}
