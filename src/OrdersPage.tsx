import { Clock } from '@phosphor-icons/react';
import { Empty, Image, SectionTitle, money } from './components';
import { statusLabels } from './OrderDetail';
import type useShop from './useShop';
import {useMemo,useState} from 'react';
export default function OrdersPage({shop:s}:{shop:ReturnType<typeof useShop>}){
  const [filter,setFilter]=useState('all');const [search,setSearch]=useState('');
  const visible=useMemo(()=>s.orders.filter(o=>(filter==='all'||filter==='active'&&!['completed','cancelled'].includes(o.status)||filter===o.status)&&`${o.id} ${o.items.map(i=>i.name).join(' ')}`.toLocaleLowerCase('vi').includes(search.trim().toLocaleLowerCase('vi'))),[s.orders,filter,search]);
  return <section className="section"><SectionTitle label="THEO DÕI GIỎ TƯƠI CỦA BẠN" title="Đơn hàng của tôi"/><button className="text-button" disabled={s.ordersLoading||!s.online} onClick={s.loadOrders}>{s.ordersLoading?'Đang cập nhật…':'Cập nhật đơn hàng'}</button>
    <p className="storefront-order-explainer">Đơn hàng của phiên mua sắm trên thiết bị này. Trạng thái được cập nhật từ cửa hàng; không phải theo dõi vị trí giao hàng trực tiếp.</p>
    {s.ordersUpdatedAt&&<p className="storefront-order-updated" role="status">Cập nhật lần cuối: {new Date(s.ordersUpdatedAt).toLocaleTimeString('vi-VN')}{!s.online?' · Ngoại tuyến, dữ liệu có thể đã cũ.':''}</p>}
    <div className="storefront-order-filters"><label>Tìm đơn hàng<input value={search} onChange={e=>setSearch(e.target.value)} placeholder="Mã đơn hoặc tên sản phẩm"/></label><label>Lọc trạng thái<select value={filter} onChange={e=>setFilter(e.target.value)}><option value="all">Tất cả</option><option value="active">Đang xử lý</option><option value="completed">Đã giao hàng</option><option value="cancelled">Đã hủy</option></select></label></div>
    {s.orders.length>0&&!visible.length&&<Empty title="Không có đơn phù hợp" description="Thử mã đơn khác hoặc bỏ điều kiện lọc." action="Bỏ lọc" onAction={()=>{setFilter('all');setSearch('');}}/>}
    {s.ordersError&&<p className="error" role="alert">{s.ordersError} <button onClick={s.loadOrders}>Thử lại</button></p>}
    {!s.orders.length?s.ordersLoading?<div className="loading">Đang tải đơn hàng…</div>:!s.ordersError&&<Empty title="Chưa có đơn hàng nào" description="Các đơn hàng đặt trên phiên mua sắm này sẽ xuất hiện tại đây." action="Đi chợ ngay" onAction={()=>s.browse()}/>:<div className="orders-list">{visible.map(o=><article className="order-card" key={o.id}><div className="order-card-header"><div><button className="text-button" onClick={()=>s.setOrderId(o.id)}><strong>{o.id}</strong></button><small>{new Date(o.createdAt).toLocaleString('vi-VN')}</small></div><span className={`status status-${o.status}`}><Clock size={14}/>{statusLabels[o.status]}</span></div>{o.items.map(i=><div className="order-line" key={i.productId}><Image src={i.image} alt={i.name}/><span>{i.name}<small>{i.quantity} × {money(i.price)} · {i.unit}</small></span><strong>{money(i.total)}</strong></div>)}<div className="order-card-footer"><span>Giao đến: {o.customer.address}</span><strong>Tổng: {money(o.total)}</strong></div><div className="action-row"><button className="primary-button" onClick={()=>s.setOrderId(o.id)}>Chi tiết đơn hàng</button><button className="text-button" disabled={!!s.flow.pending} onClick={()=>s.reorder(o)}>Mua lại</button></div></article>)}</div>}
  </section>;
}
