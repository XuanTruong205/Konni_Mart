import { useCallback, useEffect, useState } from 'react';
import { Download, MagnifyingGlass, Printer, Truck } from '@phosphor-icons/react';
import { Modal, money } from '../components';
import { statusLabels } from '../OrderDetail';
import { adminApi, can, downloadAdminFile } from './adminApi';
import type { AdminOrder, AdminRole, ReturnItem } from './types';

const nextStatus: Record<AdminOrder['status'], AdminOrder['status'][]> = {
  pending: ['confirmed', 'cancelled'],
  confirmed: ['shipping', 'cancelled'],
  shipping: ['completed'],
  completed: [],
  cancelled: [],
};

const stageLabels: Record<string, string> = {
  waiting_confirm: 'Chờ xác nhận',
  picking: 'Đang soạn hàng',
  packed: 'Đã đóng gói',
  out_for_delivery: 'Đang giao',
  failed_attempt: 'Giao thất bại',
};

const statusBadgeTone = (s: string) =>
  s === 'completed' ? 'green' : s === 'cancelled' ? 'red' : s === 'shipping' ? 'blue' : 'amber';

interface Props {
  token: string;
  role: AdminRole;
  mode: 'orders' | 'returns';
  initialStatus?: string;
  areas: string[];
  slots: { id: string; label: string }[];
  zaloTemplates: { key: string; name: string }[];
  onNotify: (msg: string, isErr?: boolean) => void;
  onRefreshOverview: () => void;
}

export function OrdersSection({ token, role, mode, initialStatus = 'all', areas, slots, zaloTemplates, onNotify, onRefreshOverview }: Props) {
  const [status, setStatus] = useState(initialStatus);
  const [stage, setStage] = useState('all');
  const [area, setArea] = useState('all');
  const [q, setQ] = useState('');
  const [couponOnly, setCouponOnly] = useState(false);
  const [from, setFrom] = useState('');
  const [to, setTo] = useState('');
  const [page, setPage] = useState(1);
  const [loading, setLoading] = useState(false);
  const [orders, setOrders] = useState<AdminOrder[]>([]);
  const [total, setTotal] = useState(0);
  const [counts, setCounts] = useState<Record<string, number>>({});
  const [selectedIds, setSelectedIds] = useState<string[]>([]);

  const [detail, setDetail] = useState<AdminOrder | null>(null);
  const [transition, setTransition] = useState<{ order: AdminOrder; status: AdminOrder['status'] } | null>(null);
  const [reason, setReason] = useState('');
  const [fulfillForm, setFulfillForm] = useState({ fulfillmentStage: 'picking', shipperName: '', shipperPhone: '', deliverySlot: '', failedReason: '', internalNote: '' });
  const [tplKey, setTplKey] = useState(zaloTemplates[0]?.key || 'order.confirmed');

  // Returns state
  const [returnsList, setReturnsList] = useState<ReturnItem[]>([]);
  const [returnModalOrder, setReturnModalOrder] = useState<AdminOrder | null>(null);
  const [returnType, setReturnType] = useState<'refund' | 'exchange' | 'partial_refund'>('partial_refund');
  const [returnAmount, setReturnAmount] = useState(0);
  const [returnRestock, setReturnRestock] = useState(false);
  const [returnReason, setReturnReason] = useState('');
  const [printOrder, setPrintOrder] = useState<AdminOrder | null>(null);

  useEffect(() => {
    setStatus(initialStatus);
    setPage(1);
  }, [initialStatus]);

  const loadOrders = useCallback(async () => {
    setLoading(true);
    try {
      const res = await adminApi.queryOrders(token, {
        page, limit: 15, status, stage, area, q, coupon: couponOnly ? '1' : '0', from, to,
      });
      setOrders(res.items);
      setTotal(res.total);
      setCounts(res.statusCounts);
      setSelectedIds([]);
    } catch (e) {
      onNotify((e as Error).message, true);
    } finally {
      setLoading(false);
    }
  }, [token, page, status, stage, area, q, couponOnly, from, to, onNotify]);

  const loadReturns = useCallback(async () => {
    setLoading(true);
    try {
      setReturnsList(await adminApi.returns(token));
    } catch (e) {
      onNotify((e as Error).message, true);
    } finally {
      setLoading(false);
    }
  }, [token, onNotify]);

  useEffect(() => {
    if (mode === 'orders') loadOrders();
    else loadReturns();
  }, [mode, loadOrders, loadReturns]);

  async function openDetail(id: string) {
    try {
      const d = await adminApi.orderDetail(token, id);
      setDetail(d);
      setFulfillForm({
        fulfillmentStage: d.fulfillmentStage || 'waiting_confirm',
        shipperName: d.shipperName || '',
        shipperPhone: d.shipperPhone || '',
        deliverySlot: d.deliverySlot || slots[0]?.label || '',
        failedReason: d.failedReason || '',
        internalNote: '',
      });
    } catch (e) {
      onNotify((e as Error).message, true);
    }
  }

  async function submitTransition() {
    if (!transition) return;
    try {
      await adminApi.orderStatus(token, transition.order.id, transition.status, reason);
      onNotify(`Đã chuyển đơn ${transition.order.id} sang ${statusLabels[transition.status]}.`);
      setTransition(null);
      setReason('');
      await loadOrders();
      if (detail?.id === transition.order.id) await openDetail(transition.order.id);
      onRefreshOverview();
    } catch (e) {
      onNotify((e as Error).message, true);
    }
  }

  async function saveFulfillment() {
    if (!detail) return;
    try {
      await adminApi.orderFulfillment(token, detail.id, fulfillForm);
      onNotify(`Đã cập nhật điều phối đơn ${detail.id}.`);
      await openDetail(detail.id);
      await loadOrders();
      onRefreshOverview();
    } catch (e) {
      onNotify((e as Error).message, true);
    }
  }

  async function runBulk(next: 'confirmed' | 'shipping') {
    if (!selectedIds.length) return;
    try {
      const res = await adminApi.bulkOrderStatus(token, selectedIds, next, 'Xử lý hàng loạt');
      onNotify(`Cập nhật thành công ${res.updated.length} đơn${res.failed.length ? `, bỏ qua ${res.failed.length} đơn không hợp lệ trạng thái` : ''}.`);
      await loadOrders();
      onRefreshOverview();
    } catch (e) {
      onNotify((e as Error).message, true);
    }
  }

  async function sendZaloNotice() {
    if (!detail) return;
    try {
      const res = await adminApi.sendZaloTest(token, detail.id, tplKey);
      onNotify(`Đã xếp hàng gửi tin mẫu Zalo: "${res.content}"`);
      await openDetail(detail.id);
    } catch (e) {
      onNotify((e as Error).message, true);
    }
  }

  async function submitReturn() {
    if (!returnModalOrder) return;
    try {
      const res = await adminApi.createReturn(token, {
        orderId: returnModalOrder.id,
        type: returnType,
        items: returnModalOrder.items.map(i => ({ productId: i.productId, name: i.name, quantity: i.quantity })),
        refundAmount: returnAmount,
        restock: returnRestock,
        reason: returnReason,
      });
      onNotify(res.needsApproval ? `Đã tạo phiếu đổi trả ${res.id} (chờ quản lý phê duyệt).` : `Đã ghi nhận phiếu đổi trả ${res.id}.`);
      setReturnModalOrder(null);
      setReturnReason('');
      if (detail) await openDetail(detail.id);
      onRefreshOverview();
    } catch (e) {
      onNotify((e as Error).message, true);
    }
  }

  function triggerPrint(o: AdminOrder) {
    setPrintOrder(o);
    setTimeout(() => window.print(), 100);
  }

  if (mode === 'returns') {
    return (
      <div className="ap-panel">
        <div className="ap-panel-head">
          <div>
            <h2>Quản lý Đổi trả & Hoàn tiền một phần</h2>
            <p>Ghi nhận khiếu nại tươi sống, hoàn tiền hoặc bù hàng mà không sửa snapshot đơn gốc.</p>
          </div>
          <button className="ap-btn sm" onClick={loadReturns}>Làm mới</button>
        </div>
        <div className="ap-table-wrap">
          <table className="ap-table">
            <thead>
              <tr><th>Mã phiếu</th><th>Đơn gốc</th><th>Loại</th><th>Hoàn tiền</th><th>Hoàn kho</th><th>Lý do</th><th>Trạng thái</th><th>Người lập</th></tr>
            </thead>
            <tbody>
              {!returnsList.length ? (
                <tr><td colSpan={8}>Chưa có phiếu đổi trả nào. Bạn có thể tạo từ chi tiết đơn hàng đã giao.</td></tr>
              ) : returnsList.map(r => (
                <tr key={r.id}>
                  <td><strong>{r.id}</strong></td>
                  <td>{r.order_id}</td>
                  <td>{r.type === 'exchange' ? 'Đổi/bù hàng' : r.type === 'partial_refund' ? 'Hoàn một phần' : 'Hoàn toàn bộ'}</td>
                  <td><strong>{money(r.refund_amount)}</strong></td>
                  <td>{r.restock ? 'Có hoàn kho' : 'Hàng hỏng/không hoàn'}</td>
                  <td>{r.reason}</td>
                  <td><span className={`ap-badge ${r.status === 'approved' ? 'green' : r.status === 'rejected' ? 'red' : 'amber'}`}>{r.status === 'approved' ? 'Đã duyệt' : r.status === 'rejected' ? 'Từ chối' : 'Chờ duyệt'}</span></td>
                  <td><small>{r.created_by}</small></td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      </div>
    );
  }

  const totalPages = Math.max(1, Math.ceil(total / 15));

  return (
    <>
      <div className="ap-panel">
        <div className="ap-panel-head">
          <div>
            <h2>Quản lý Đơn hàng & Điều phối</h2>
            <p>Phân trang server-side, lọc đa chiều, gán shipper, in phiếu và xử lý đổi trả.</p>
          </div>
          <div className="ap-toolbar">
            {can(role, 'reports.read') && (
              <button className="ap-btn sm" onClick={() => downloadAdminFile(token, '/export/orders', 'konni-mart-orders.csv')}>
                <Download size={15} /> Xuất CSV
              </button>
            )}
            <button className="ap-btn sm" onClick={loadOrders} disabled={loading}>Làm mới</button>
          </div>
        </div>

        <div className="ap-tabs">
          {(['all', 'pending', 'confirmed', 'shipping', 'completed', 'cancelled'] as const).map(s => (
            <button key={s} className={`ap-tab ${status === s ? 'active' : ''}`} onClick={() => { setStatus(s); setPage(1); }}>
              {s === 'all' ? 'Tất cả' : statusLabels[s]}
              <small>({counts[s] ?? 0})</small>
            </button>
          ))}
        </div>

        <div className="ap-toolbar">
          <div className="ap-search-wrap">
            <MagnifyingGlass size={16} />
            <input className="ap-input" placeholder="Tìm mã đơn, tên khách, SĐT, shipper…" value={q} onChange={e => { setQ(e.target.value); setPage(1); }} />
          </div>
          <select className="ap-select" aria-label="Lọc bước soạn giao" value={stage} onChange={e => { setStage(e.target.value); setPage(1); }}>
            <option value="all">Mọi bước fulfillment</option>
            {Object.entries(stageLabels).map(([k, v]) => <option key={k} value={k}>{v}</option>)}
          </select>
          {areas.length > 0 && (
            <select className="ap-select" aria-label="Lọc khu vực" value={area} onChange={e => { setArea(e.target.value); setPage(1); }}>
              <option value="all">Mọi khu vực</option>
              {areas.map(a => <option key={a} value={a}>{a}</option>)}
            </select>
          )}
          <input className="ap-input" type="date" aria-label="Từ ngày" value={from} onChange={e => { setFrom(e.target.value); setPage(1); }} />
          <input className="ap-input" type="date" aria-label="Đến ngày" value={to} onChange={e => { setTo(e.target.value); setPage(1); }} />
          <label style={{ display: 'inline-flex', alignItems: 'center', gap: 6, fontSize: 12 }}>
            <input type="checkbox" checked={couponOnly} onChange={e => { setCouponOnly(e.target.checked); setPage(1); }} />
            Có mã ưu đãi
          </label>
        </div>

        {selectedIds.length > 0 && can(role, 'orders.write') && (
          <div className="ap-banner ok">
            <span>Đã chọn <strong>{selectedIds.length}</strong> đơn hàng</span>
            <div className="ap-toolbar">
              <button className="ap-btn sm primary" onClick={() => runBulk('confirmed')}>Xác nhận hàng loạt</button>
              <button className="ap-btn sm" onClick={() => runBulk('shipping')}>Chuyển giao hàng loạt</button>
            </div>
          </div>
        )}

        <div className="ap-table-wrap">
          <table className="ap-table">
            <thead>
              <tr>
                <th><input type="checkbox" aria-label="Chọn tất cả" checked={orders.length > 0 && selectedIds.length === orders.length} onChange={e => setSelectedIds(e.target.checked ? orders.map(o => o.id) : [])} /></th>
                <th>Mã đơn</th>
                <th>Khách hàng</th>
                <th>Tổng COD</th>
                <th>Trạng thái</th>
                <th>Fulfillment & Shipper</th>
                <th>COD</th>
                <th>Thời gian</th>
                <th>Thao tác</th>
              </tr>
            </thead>
            <tbody>
              {!orders.length ? (
                <tr><td colSpan={9}>{loading ? 'Đang tải đơn hàng…' : 'Không có đơn hàng phù hợp bộ lọc.'}</td></tr>
              ) : orders.map(o => (
                <tr key={o.id} className="order-card">
                  <td><input type="checkbox" aria-label={`Chọn đơn ${o.id}`} checked={selectedIds.includes(o.id)} onChange={e => setSelectedIds(prev => e.target.checked ? [...prev, o.id] : prev.filter(x => x !== o.id))} /></td>
                  <td>
                    <button className="ap-btn sm" onClick={() => openDetail(o.id)}><strong>{o.id}</strong></button>
                    {o.coupon && <div><small className="ap-badge blue" style={{ marginTop: 4 }}>{o.coupon}</small></div>}
                  </td>
                  <td>
                    <strong>{o.customer.name}</strong>
                    <div><small style={{ color: 'var(--text-secondary)' }}>{o.customer.phone}{o.deliveryArea ? ` · ${o.deliveryArea}` : ''}</small></div>
                  </td>
                  <td><strong>{money(o.total)}</strong><div><small style={{ color: 'var(--text-secondary)' }}>{o.items.length} dòng</small></div></td>
                  <td><span className={`ap-badge status ${statusBadgeTone(o.status)}`}>{statusLabels[o.status]}</span></td>
                  <td>
                    <span className={`ap-badge ${o.fulfillmentStage === 'failed_attempt' ? 'red' : 'neutral'}`}>
                      {stageLabels[o.fulfillmentStage || 'waiting_confirm'] || 'Chờ xác nhận'}
                    </span>
                    {o.shipperName && <div><small><Truck size={12} /> {o.shipperName}</small></div>}
                  </td>
                  <td>{o.status === 'completed' ? <span className={`ap-badge ${o.codReconciled ? 'green' : 'amber'}`}>{o.codReconciled ? 'Đã đối soát' : 'Chưa đối soát'}</span> : '—'}</td>
                  <td><small>{new Date(o.createdAt).toLocaleString('vi-VN')}</small></td>
                  <td>
                    <div className="ap-toolbar">
                      <button className="ap-btn sm" onClick={() => openDetail(o.id)}>Chi tiết</button>
                      {can(role, 'orders.write') && nextStatus[o.status].slice(0, 1).map(ns => (
                        <button key={ns} className="ap-btn sm primary" onClick={() => { setTransition({ order: o, status: ns }); setReason(''); }}>
                          {ns === 'confirmed' ? 'Xác nhận đơn' : ns === 'shipping' ? 'Bắt đầu giao' : 'Xác nhận đã giao'}
                        </button>
                      ))}
                    </div>
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>

        <div className="ap-pagination">
          <span>Hiển thị {orders.length} / {total} đơn (Trang {page}/{totalPages})</span>
          <div className="ap-toolbar">
            <button className="ap-btn sm" disabled={page <= 1} onClick={() => setPage(p => p - 1)}>Trang trước</button>
            <button className="ap-btn sm" disabled={page >= totalPages} onClick={() => setPage(p => p + 1)}>Trang sau</button>
          </div>
        </div>
      </div>

      {detail && (
        <Modal title={`Chi tiết đơn ${detail.id}`} wide onClose={() => setDetail(null)}>
          <div style={{ display: 'flex', flexDirection: 'column', gap: 14 }}>
            <div className="ap-toolbar" style={{ justifyContent: 'space-between' }}>
              <div>
                <span className={`ap-badge ${statusBadgeTone(detail.status)}`}>{statusLabels[detail.status]}</span>{' '}
                <span className="ap-badge neutral">{stageLabels[detail.fulfillmentStage || 'waiting_confirm']}</span>
              </div>
              <div className="ap-toolbar">
                <button className="ap-btn sm" onClick={() => triggerPrint(detail)}><Printer size={15} /> In phiếu</button>
                {can(role, 'returns.write') && detail.status === 'completed' && (
                  <button className="ap-btn sm" onClick={() => { setReturnModalOrder(detail); setReturnAmount(Math.min(detail.total, 30000)); }}>Tạo đổi trả/hoàn tiền</button>
                )}
              </div>
            </div>

            <div className="ap-grid-equal">
              <div className="ap-panel" style={{ padding: 12 }}>
                <strong>Khách nhận hàng</strong>
                <div>{detail.customer.name} · {detail.customer.phone}</div>
                <small>{detail.customer.address}</small>
                {detail.deliveryArea && <small>Khu vực: {detail.deliveryArea}</small>}
                {detail.customer.note && <small>Ghi chú: “{detail.customer.note}”</small>}
              </div>
              <div className="ap-panel" style={{ padding: 12 }}>
                <strong>Thanh toán COD</strong>
                <div>Tạm tính: {money(detail.subtotal)}</div>
                <div>Giảm giá {detail.coupon ? `(${detail.coupon})` : ''}: −{money(detail.discount)}</div>
                <div>Phí giao hàng: {money(detail.shipping)}</div>
                <strong>Tổng thu COD: {money(detail.total)}</strong>
              </div>
            </div>

            <div className="ap-table-wrap">
              <table className="ap-table">
                <thead><tr><th>Mặt hàng</th><th>ĐVT</th><th>SL</th><th>Đơn giá</th><th>Thành tiền</th></tr></thead>
                <tbody>
                  {detail.items.map(i => (
                    <tr key={i.productId}><td>{i.name}</td><td>{i.unit}</td><td>{i.quantity}</td><td>{money(i.price)}</td><td><strong>{money(i.total)}</strong></td></tr>
                  ))}
                </tbody>
              </table>
            </div>

            {can(role, 'orders.fulfill') && (
              <div className="ap-panel" style={{ padding: 12 }}>
                <strong>Điều phối & Fulfillment</strong>
                <div className="ap-form-grid">
                  <label className="ap-field">Bước xử lý
                    <select className="ap-select" value={fulfillForm.fulfillmentStage} onChange={e => setFulfillForm({ ...fulfillForm, fulfillmentStage: e.target.value })}>
                      {Object.entries(stageLabels).map(([k, v]) => <option key={k} value={k}>{v}</option>)}
                    </select>
                  </label>
                  <label className="ap-field">Khung giờ giao
                    <select className="ap-select" value={fulfillForm.deliverySlot} onChange={e => setFulfillForm({ ...fulfillForm, deliverySlot: e.target.value })}>
                      <option value="">Chưa chọn khung giờ</option>
                      {slots.map(s => <option key={s.id} value={s.label}>{s.label}</option>)}
                    </select>
                  </label>
                  <label className="ap-field">Tên shipper
                    <input className="ap-input" value={fulfillForm.shipperName} onChange={e => setFulfillForm({ ...fulfillForm, shipperName: e.target.value })} />
                  </label>
                  <label className="ap-field">SĐT shipper
                    <input className="ap-input" value={fulfillForm.shipperPhone} onChange={e => setFulfillForm({ ...fulfillForm, shipperPhone: e.target.value })} />
                  </label>
                  <label className="ap-field wide">Lý do giao thất bại / ghi chú nội bộ
                    <input className="ap-input" placeholder="Ví dụ: Khách hẹn giao lại 17h" value={fulfillForm.internalNote || fulfillForm.failedReason} onChange={e => setFulfillForm({ ...fulfillForm, internalNote: e.target.value, failedReason: fulfillForm.fulfillmentStage === 'failed_attempt' ? e.target.value : fulfillForm.failedReason })} />
                  </label>
                </div>
                <div className="ap-toolbar">
                  <button className="ap-btn sm primary" onClick={saveFulfillment}>Lưu thông tin điều phối</button>
                  {can(role, 'orders.write') && nextStatus[detail.status].map(ns => (
                    <button key={ns} className={`ap-btn sm ${ns === 'cancelled' ? 'danger' : ''}`} onClick={() => { setTransition({ order: detail, status: ns }); setReason(''); }}>
                      {ns === 'confirmed' ? 'Xác nhận đơn' : ns === 'shipping' ? 'Bắt đầu giao' : ns === 'completed' ? 'Hoàn tất đơn' : 'Hủy đơn'}
                    </button>
                  ))}
                </div>
              </div>
            )}

            {can(role, 'zalo.write') && zaloTemplates.length > 0 && (
              <div className="ap-toolbar">
                <select className="ap-select" value={tplKey} onChange={e => setTplKey(e.target.value)}>
                  {zaloTemplates.map(t => <option key={t.key} value={t.key}>{t.name}</option>)}
                </select>
                <button className="ap-btn sm" onClick={sendZaloNotice}>Gửi mẫu tin Zalo (Log)</button>
              </div>
            )}

            <div>
              <strong>Lịch sử trạng thái</strong>
              <ul style={{ margin: '6px 0 0', paddingLeft: 18, fontSize: 12 }}>
                {(detail.history || []).map((h, idx) => (
                  <li key={idx}>{statusLabels[h.status]} · {new Date(h.at).toLocaleString('vi-VN')}{h.reason ? ` (${h.reason})` : ''}</li>
                ))}
              </ul>
            </div>
          </div>
        </Modal>
      )}

      {transition && (
        <Modal title="Xác nhận thay đổi đơn hàng" onClose={() => setTransition(null)}>
          <p>Đơn <strong>{transition.order.id}</strong> → <strong>{statusLabels[transition.status]}</strong></p>
          <label className="ap-field">Ghi chú / lý do
            <textarea className="ap-textarea" rows={3} maxLength={300} value={reason} onChange={e => setReason(e.target.value)} />
          </label>
          <div className="ap-toolbar" style={{ marginTop: 12 }}>
            <button className="ap-btn primary" onClick={submitTransition}>Xác nhận thay đổi</button>
            <button className="ap-btn" onClick={() => setTransition(null)}>Quay lại</button>
          </div>
        </Modal>
      )}

      {returnModalOrder && (
        <Modal title={`Đổi trả / Hoàn tiền đơn ${returnModalOrder.id}`} onClose={() => setReturnModalOrder(null)}>
          <div style={{ display: 'flex', flexDirection: 'column', gap: 10 }}>
            <label className="ap-field">Loại xử lý
              <select className="ap-select" value={returnType} onChange={e => setReturnType(e.target.value as 'refund' | 'exchange' | 'partial_refund')}>
                <option value="partial_refund">Hoàn tiền một phần</option>
                <option value="refund">Hoàn toàn bộ</option>
                <option value="exchange">Bù / đổi sản phẩm tươi</option>
              </select>
            </label>
            <label className="ap-field">Số tiền hoàn (đ)
              <input className="ap-input" type="number" min={0} max={returnModalOrder.total} value={returnAmount} onChange={e => setReturnAmount(Number(e.target.value))} />
            </label>
            <label style={{ display: 'flex', gap: 8, alignItems: 'center', fontSize: 13 }}>
              <input type="checkbox" checked={returnRestock} onChange={e => setReturnRestock(e.target.checked)} />
              Hoàn lại tồn kho (bỏ chọn nếu hàng tươi bị hỏng/hủy)
            </label>
            <label className="ap-field">Lý do chi tiết
              <textarea className="ap-textarea" rows={3} value={returnReason} onChange={e => setReturnReason(e.target.value)} placeholder="Ví dụ: Khách phản hồi thiếu 1 bó rau / dập khi giao" />
            </label>
            <button className="ap-btn primary" disabled={returnReason.trim().length < 3} onClick={submitReturn}>Lưu phiếu đổi trả</button>
          </div>
        </Modal>
      )}

      {printOrder && (
        <div className="ap-print-slip">
          <h2>PHIẾU SOẠN & GIAO HÀNG — KONNI MART</h2>
          <p><strong>Mã đơn:</strong> {printOrder.id} · <strong>Ngày:</strong> {new Date(printOrder.createdAt).toLocaleString('vi-VN')}</p>
          <p><strong>Khách nhận:</strong> {printOrder.customer.name} — {printOrder.customer.phone}</p>
          <p><strong>Địa chỉ:</strong> {printOrder.customer.address}</p>
          {printOrder.deliverySlot && <p><strong>Khung giờ:</strong> {printOrder.deliverySlot}</p>}
          <hr />
          <table style={{ width: '100%', borderCollapse: 'collapse' }}>
            <thead><tr><th align="left">Sản phẩm</th><th>SL</th><th align="right">Thành tiền</th></tr></thead>
            <tbody>
              {printOrder.items.map(i => <tr key={i.productId}><td>{i.name} ({i.unit})</td><td align="center">{i.quantity}</td><td align="right">{money(i.total)}</td></tr>)}
            </tbody>
          </table>
          <hr />
          <p><strong>Thu hộ COD: {money(printOrder.total)}</strong></p>
        </div>
      )}
    </>
  );
}
