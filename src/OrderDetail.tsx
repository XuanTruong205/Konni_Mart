import { useCallback, useEffect, useRef, useState, type FormEvent } from 'react';
import { api } from './services/api';
import { Image, money } from './components';
import type { Order, OrderSupportData } from './types';

export const statusLabels: Record<Order['status'], string> = {
  pending: 'Chờ xác nhận',
  confirmed: 'Đã xác nhận',
  shipping: 'Đang giao hàng',
  completed: 'Đã giao hàng',
  cancelled: 'Đã hủy',
};

const stageLabels: Record<string, string> = {
  waiting_confirm: 'Chờ cửa hàng xác nhận',
  picking: 'Đang soạn thực phẩm tại kho',
  packed: 'Đã đóng gói, chờ bàn giao shipper',
  out_for_delivery: 'Shipper đang trên đường giao',
  failed_attempt: 'Giao chưa thành công · Đang hẹn lại',
};

export default function OrderDetail({ id, onChange, onReorder, supportPhone }: { id: string; onChange: (o: Order) => void; onReorder: (o: Order) => void; supportPhone?: string }) {
  const [order, setOrder] = useState<Order | null>(null);
  const [support, setSupport] = useState<OrderSupportData>({ returns: [], tickets: [] });
  const [error, setError] = useState('');
  const [busy, setBusy] = useState(false);
  const [cancel, setCancel] = useState(false);
  const [reason, setReason] = useState('');

  const [openReturn, setOpenReturn] = useState(false);
  const [retType, setRetType] = useState<'exchange' | 'refund'>('exchange');
  const [retReason, setRetReason] = useState('');

  const [openTicket, setOpenTicket] = useState(false);
  const [tktCategory, setTktCategory] = useState<'quality' | 'delivery' | 'missing_item' | 'payment'>('quality');
  const [tktSubject, setTktSubject] = useState('');
  const [tktDesc, setTktDesc] = useState('');
  const [supportMsg, setSupportMsg] = useState('');

  const callback = useRef(onChange);
  callback.current = onChange;

  const load = useCallback(async () => {
    try {
      const [o, sup] = await Promise.all([
        api.detail(id),
        api.orderSupport(id).catch(() => ({ returns: [], tickets: [] })),
      ]);
      setOrder(o);
      setSupport(sup);
      setError('');
      callback.current(o);
    } catch (e) {
      setError((e as Error).message);
    }
  }, [id]);

  useEffect(() => {
    void load();
    const timer = setInterval(() => {
      if (document.visibilityState === 'visible' && navigator.onLine) void load();
    }, 20000);
    return () => clearInterval(timer);
  }, [load]);

  async function confirmCancel() {
    if (busy) return;
    setBusy(true);
    setError('');
    try {
      const o = await api.cancel(id, reason.trim());
      setOrder(o);
      callback.current(o);
      setCancel(false);
    } catch (e) {
      const message = (e as Error).message;
      await load();
      setError(message);
    } finally {
      setBusy(false);
    }
  }

  async function submitReturn(e: FormEvent) {
    e.preventDefault();
    if (busy) return;
    setBusy(true);
    setSupportMsg('');
    try {
      await api.requestReturn(id, { type: retType, reason: retReason.trim() });
      setRetReason('');
      setOpenReturn(false);
      setSupportMsg('Đã gửi yêu cầu đổi trả / hoàn tiền tới cửa hàng.');
      await load();
    } catch (err) {
      setError((err as Error).message);
    } finally {
      setBusy(false);
    }
  }

  async function submitTicket(e: FormEvent) {
    e.preventDefault();
    if (busy) return;
    setBusy(true);
    setSupportMsg('');
    try {
      await api.createSupportTicket(id, { category: tktCategory, subject: tktSubject.trim(), description: tktDesc.trim() });
      setTktSubject('');
      setTktDesc('');
      setOpenTicket(false);
      setSupportMsg('Đã gửi phiếu hỗ trợ CSKH. Cửa hàng sẽ phản hồi sớm.');
      await load();
    } catch (err) {
      setError((err as Error).message);
    } finally {
      setBusy(false);
    }
  }

  return <div className="order-detail">{error && <p role="alert" className="error">{error}</p>}{!order ? <button onClick={load}>Tải lại đơn hàng</button> : <>
    <div className="order-card-header"><strong>{order.id}</strong><span className={`status status-${order.status}`}>{statusLabels[order.status]}</span></div>

    {(order.fulfillmentStage || order.shipperName || order.deliverySlot || order.pointsAwarded) && (
      <div className="notice-box" style={{ marginTop: 12 }}>
        {order.fulfillmentStage && <p><strong>Tiến độ kho & giao nhận:</strong> {stageLabels[order.fulfillmentStage] || order.fulfillmentStage}</p>}
        {order.deliverySlot && <p><strong>Khung giờ giao:</strong> {order.deliverySlot}</p>}
        {order.shipperName && <p><strong>Người giao hàng:</strong> {order.shipperName}{order.shipperPhone ? ` · ${order.shipperPhone}` : ''}</p>}
        {(order.pointsAwarded || 0) > 0 && <p><strong>Điểm thành viên tích lũy:</strong> +{order.pointsAwarded} điểm</p>}
      </div>
    )}

    {order.notifications && order.notifications.length > 0 && (
      <div className="notice-box" style={{ background: '#f4f9f5', borderColor: '#cde5d2' }}>
        <strong>Thông báo từ cửa hàng</strong>
        {order.notifications.map((n, idx) => (
          <p key={idx}>{n.content} <small>({new Date(n.at).toLocaleTimeString('vi-VN', { timeZone: 'Asia/Ho_Chi_Minh' })})</small></p>
        ))}
      </div>
    )}

    <ol className="order-timeline">{(order.history || [{ status: 'pending' as const, at: order.createdAt }]).map((h, i) => <li key={i}><strong>{statusLabels[h.status]}</strong><small>{new Date(h.at).toLocaleString('vi-VN', { timeZone: 'Asia/Ho_Chi_Minh' })}{h.actor === 'customer' ? ' · Bạn' : h.actor === 'store' ? ' · Cửa hàng' : ''}</small>{h.reason && <p>{h.reason}</p>}</li>)}</ol>
    {order.items.map(i => <div className="order-line" key={i.productId}><Image src={i.image} alt={i.name}/><span>{i.name}<small>{i.quantity} × {money(i.price)} · {i.unit}</small></span><strong>{money(i.total)}</strong></div>)}
    <div className="recipient"><h3>Thông tin nhận hàng</h3><p>{order.customer.name} · {order.customer.phone}</p><p>{order.customer.address}</p>{order.deliveryArea && <p>{order.deliveryArea}</p>}{order.customer.note && <p>Ghi chú: {order.customer.note}</p>}</div>
    <div className="summary-row"><span>Giao hàng</span><span>{money(order.shipping)}</span></div>
    <div className="summary-row"><span>Ưu đãi {order.coupon}</span><span>−{money(order.discount)}</span></div>
    {(order.pointsDiscount || 0) > 0 && <div className="summary-row green"><span>Đổi {order.pointsRedeemed} điểm</span><span>−{money(order.pointsDiscount || 0)}</span></div>}
    <div className="summary-total"><span>Thanh toán COD</span><strong>{money(order.total)}</strong></div>

    <div className="action-row">
      <button className="primary-button" onClick={() => onReorder(order)}>Mua lại các món</button>
      <button className="text-button" onClick={load}>Cập nhật trạng thái</button>
      {order.status === 'pending' && <button className="danger-button" onClick={() => setCancel(true)}>Hủy đơn hàng</button>}
      {order.status !== 'cancelled' && !support.returns.some(r => r.status === 'pending') && (
        <button type="button" className="text-button" onClick={() => { setOpenReturn(v => !v); setOpenTicket(false); }}>Yêu cầu đổi trả</button>
      )}
      <button type="button" className="text-button" onClick={() => { setOpenTicket(v => !v); setOpenReturn(false); }}>Gửi hỗ trợ CSKH</button>
    </div>

    {supportMsg && <p role="status" style={{ color: '#15803d', fontWeight: 600, margin: '8px 0' }}>{supportMsg}</p>}

    {openReturn && (
      <form className="confirmation-box" onSubmit={submitReturn}>
        <h3>Gửi yêu cầu đổi trả / hoàn tiền</h3>
        <label>Hình thức xử lý
          <select value={retType} onChange={e => setRetType(e.target.value as 'exchange' | 'refund')} style={{ width: '100%', padding: 9, borderRadius: 6, border: '1px solid #e3d2c8', margin: '6px 0' }}>
            <option value="exchange">Đổi sản phẩm mới</option>
            <option value="refund">Trả hàng & Hoàn tiền ({money(order.total)})</option>
          </select>
        </label>
        <label>Lý do chi tiết
          <textarea required minLength={3} maxLength={300} value={retReason} onChange={e => setRetReason(e.target.value)} placeholder="Mô tả tình trạng sản phẩm cần đổi trả…" />
        </label>
        <div className="action-row">
          <button type="submit" className="primary-button" disabled={busy}>Gửi yêu cầu đổi trả</button>
          <button type="button" onClick={() => setOpenReturn(false)}>Đóng</button>
        </div>
      </form>
    )}

    {openTicket && (
      <form className="confirmation-box" onSubmit={submitTicket}>
        <h3>Gửi phiếu hỗ trợ / khiếu nại CSKH</h3>
        <label>Phân loại sự cố
          <select value={tktCategory} onChange={e => setTktCategory(e.target.value as typeof tktCategory)} style={{ width: '100%', padding: 9, borderRadius: 6, border: '1px solid #e3d2c8', margin: '6px 0' }}>
            <option value="quality">Chất lượng thực phẩm</option>
            <option value="delivery">Giao hàng / Trễ giờ</option>
            <option value="missing_item">Thiếu hoặc sai món</option>
            <option value="payment">Thanh toán COD</option>
          </select>
        </label>
        <label>Tiêu đề ngắn gọn
          <input required minLength={3} maxLength={140} value={tktSubject} onChange={e => setTktSubject(e.target.value)} placeholder="VD: Bơ bị dập 1 quả" style={{ width: '100%', padding: 9, borderRadius: 6, border: '1px solid #e3d2c8', margin: '6px 0' }} />
        </label>
        <label>Nội dung chi tiết
          <textarea required minLength={3} maxLength={500} value={tktDesc} onChange={e => setTktDesc(e.target.value)} placeholder="Mô tả để cửa hàng hỗ trợ nhanh nhất…" />
        </label>
        <div className="action-row">
          <button type="submit" className="primary-button" disabled={busy}>Gửi phiếu hỗ trợ</button>
          <button type="button" onClick={() => setOpenTicket(false)}>Đóng</button>
        </div>
      </form>
    )}

    {(support.returns.length > 0 || support.tickets.length > 0) && (
      <div style={{ marginTop: 14, display: 'flex', flexDirection: 'column', gap: 8 }}>
        {support.returns.map(r => (
          <div key={r.id} className="notice-box" style={{ margin: 0 }}>
            <strong>Phiếu đổi trả {r.id} · {r.status === 'approved' ? 'Đã duyệt' : r.status === 'rejected' ? 'Từ chối' : 'Đang chờ duyệt'}</strong>
            <p>{r.type === 'refund' ? `Hoàn tiền ${money(r.refund_amount)}` : 'Đổi sản phẩm'} — Lý do: {r.reason}</p>
          </div>
        ))}
        {support.tickets.map(t => (
          <div key={t.id} className="notice-box" style={{ margin: 0 }}>
            <strong>Hỗ trợ CSKH {t.id} · {t.status === 'resolved' || t.status === 'closed' ? 'Đã giải quyết' : t.status === 'in_progress' ? 'Đang xử lý' : 'Mới tiếp nhận'}</strong>
            <p>{t.subject}: {t.description}</p>
            {t.resolution && <p style={{ color: '#15803d', fontWeight: 600 }}>Phản hồi cửa hàng: {t.resolution}</p>}
          </div>
        ))}
      </div>
    )}

    {cancel && order.status === 'pending' && <div className="confirmation-box"><h3>Bạn muốn hủy đơn này?</h3><p>Các món sẽ được hoàn lại tồn kho sau khi hủy thành công.</p><label>Lý do (không bắt buộc)<textarea maxLength={300} value={reason} onChange={e => setReason(e.target.value)}/></label><div className="action-row"><button className="danger-button" disabled={busy} onClick={confirmCancel}>{busy ? 'Đang kiểm tra…' : 'Xác nhận hủy đơn'}</button><button disabled={busy} onClick={() => setCancel(false)}>Giữ đơn hàng</button></div></div>}
    {['confirmed', 'shipping'].includes(order.status) && <p className="delivery-disclaimer">Đơn đã được cửa hàng xử lý, không thể tự hủy.{supportPhone ? <> <a href={`tel:${supportPhone}`}>Liên hệ cửa hàng</a></> : ' Vui lòng liên hệ cửa hàng qua kênh bạn đang sử dụng.'}</p>}
  </>}</div>;
}
