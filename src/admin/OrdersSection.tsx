import { useCallback, useEffect, useRef, useState, type FormEvent } from 'react';
import {
  ArrowsLeftRight,
  CaretLeft,
  CaretRight,
  CheckCircle,
  Clock,
  Cube,
  CurrencyCircleDollar,
  Download,
  Eye,
  MagnifyingGlass,
  Plus,
  Printer,
  ShoppingCart,
  Truck,
  XCircle,
} from '@phosphor-icons/react';
import { Modal, money } from '../components';
import { statusLabels } from '../OrderDetail';
import { ApiError } from '../services/api';
import { useVisibleRefresh } from '../useVisibleRefresh';
import { adminApi, can, downloadAdminFile } from './adminApi';
import type { AdminOrder, AdminProduct, AdminRole, ReturnItem } from './types';

const formatVnDateTime = (iso: string | number) => new Date(iso).toLocaleString('vi-VN', { timeZone: 'Asia/Ho_Chi_Minh' });
const formatVnTime = (ts: number) => new Date(ts).toLocaleTimeString('vi-VN', { timeZone: 'Asia/Ho_Chi_Minh', hour12: false });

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
  const [products, setProducts] = useState<AdminProduct[]>([]);
  const [lastSyncedAt, setLastSyncedAt] = useState<number | null>(null);
  const [syncError, setSyncError] = useState('');
  const [newOrdersNotice, setNewOrdersNotice] = useState<{ count: number; kind: 'pending' | 'filtered' | 'top' } | null>(null);
  const seenCountsRef = useRef({ total: 0, pending: 0, initialized: false });

  const [detail, setDetail] = useState<AdminOrder | null>(null);
  const [transition, setTransition] = useState<{ order: AdminOrder; status: AdminOrder['status'] } | null>(null);
  const [reason, setReason] = useState('');
  const [fulfillForm, setFulfillForm] = useState({ fulfillmentStage: 'picking', shipperName: '', shipperPhone: '', deliverySlot: '', failedReason: '', internalNote: '' });
  const [tplKey, setTplKey] = useState(zaloTemplates[0]?.key || 'order.confirmed');

  // Quick create order modal (POS / phone order)
  const [createOrderOpen, setCreateOrderOpen] = useState(false);
  const [newOrderForm, setNewOrderForm] = useState({
    productId: '',
    quantity: 1,
    name: '',
    phone: '',
    address: '',
    area: '',
    coupon: '',
    note: '',
  });

  // Returns state
  const [returnsList, setReturnsList] = useState<ReturnItem[]>([]);
  const [retTab, setRetTab] = useState<'all' | 'exchange' | 'return_goods' | 'refund' | 'compensate'>('all');
  const [retStatusFilter, setRetStatusFilter] = useState<'all' | 'pending' | 'approved' | 'rejected'>('all');
  const [retTypeFilter, setRetTypeFilter] = useState('all');
  const [retFrom, setRetFrom] = useState('');
  const [retTo, setRetTo] = useState('');
  const [retQuery, setRetQuery] = useState('');
  const [retSelectedIds, setRetSelectedIds] = useState<string[]>([]);
  const [retPage, setRetPage] = useState(1);
  const [retModalOpen, setRetModalOpen] = useState(false);
  const [returnModalOrder, setReturnModalOrder] = useState<AdminOrder | null>(null);
  const [pickedReturnOrderId, setPickedReturnOrderId] = useState('');
  const [returnType, setReturnType] = useState<'refund' | 'exchange' | 'partial_refund' | 'return_goods' | 'compensate'>('exchange');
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
      const [res, cat] = await Promise.all([
        adminApi.queryOrders(token, { page, limit: 15, status, stage, area, q, coupon: couponOnly ? '1' : '0', from, to }),
        adminApi.catalog(),
      ]);
      setOrders(res.items);
      setTotal(res.total);
      setCounts(res.statusCounts);
      setSelectedIds([]);
      setProducts(cat.products as AdminProduct[]);
      setLastSyncedAt(Date.now());
      setSyncError('');
      setNewOrdersNotice(null);
      seenCountsRef.current = {
        total: res.total,
        pending: res.statusCounts.pending ?? 0,
        initialized: true,
      };
    } catch (e) {
      const msg = (e as Error).message;
      setSyncError(msg);
      onNotify(msg, true);
    } finally {
      setLoading(false);
    }
  }, [token, page, status, stage, area, q, couponOnly, from, to, onNotify]);

  const refreshOrders = useCallback(async (signal: AbortSignal) => {
    try {
      const res = await adminApi.queryOrders(
        token,
        { page, limit: 15, status, stage, area, q, coupon: couponOnly ? '1' : '0', from, to },
        { signal },
      );
      if (signal.aborted) return;
      setOrders(res.items);
      setTotal(res.total);
      setCounts(res.statusCounts);
      setSelectedIds(ids => ids.filter(id => res.items.some(o => o.id === id)));
      setLastSyncedAt(Date.now());
      setSyncError('');
      if (seenCountsRef.current.initialized) {
        const nextPending = res.statusCounts.pending ?? 0;
        const deltaPending = nextPending - seenCountsRef.current.pending;
        const deltaFiltered = res.total - seenCountsRef.current.total;
        const hasExtraFilters = Boolean(stage !== 'all' || area !== 'all' || q.trim() || couponOnly || from || to);
        if (status !== 'all' && status !== 'pending' && deltaPending > 0) {
          setNewOrdersNotice(prev => ({ kind: 'pending', count: (prev?.kind === 'pending' ? prev.count : 0) + deltaPending }));
        } else if (deltaFiltered > 0 && page > 1) {
          setNewOrdersNotice(prev => ({ kind: 'filtered', count: (prev?.kind === 'filtered' ? prev.count : 0) + deltaFiltered }));
        } else if (deltaFiltered > 0 && typeof window !== 'undefined' && window.scrollY > 180) {
          setNewOrdersNotice(prev => ({ kind: 'top', count: (prev?.kind === 'top' ? prev.count : 0) + deltaFiltered }));
        } else if (hasExtraFilters && deltaPending > 0 && deltaFiltered === 0) {
          setNewOrdersNotice(prev => ({ kind: 'pending', count: (prev?.kind === 'pending' ? prev.count : 0) + deltaPending }));
        }
      }
      seenCountsRef.current = {
        total: res.total,
        pending: res.statusCounts.pending ?? 0,
        initialized: true,
      };
    } catch (e) {
      if (signal.aborted) return;
      if (e instanceof ApiError && e.status === 401) return;
      setSyncError((e as Error).message || 'Không thể làm mới danh sách.');
    }
  }, [token, page, status, stage, area, q, couponOnly, from, to]);

  useVisibleRefresh(mode === 'orders' && !loading, refreshOrders);

  const loadReturns = useCallback(async () => {
    setLoading(true);
    try {
      const [rets, ords] = await Promise.all([
        adminApi.returns(token),
        adminApi.queryOrders(token, { page: 1, limit: 50, status: 'completed' }),
      ]);
      setReturnsList(rets);
      setOrders(ords.items);
      if (ords.items.length && !pickedReturnOrderId) setPickedReturnOrderId(ords.items[0].id);
    } catch (e) {
      onNotify((e as Error).message, true);
    } finally {
      setLoading(false);
    }
  }, [token, onNotify, pickedReturnOrderId]);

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
    const ordId = transition.order.id;
    try {
      await adminApi.orderStatus(token, ordId, transition.status, reason);
      onNotify(`Đã chuyển đơn ${ordId} sang ${statusLabels[transition.status]}.`);
      setTransition(null);
      setReason('');
      await loadOrders();
      if (detail?.id === ordId) await openDetail(ordId);
      onRefreshOverview();
    } catch (e) {
      if (e instanceof ApiError && e.status === 409) {
        setTransition(null);
        setReason('');
        await loadOrders();
        if (detail?.id === ordId) await openDetail(ordId);
        onRefreshOverview();
      }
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
      const failText = res.failed.length ? ` · Lỗi: ${res.failed.map(f => `${f.id} (${f.error})`).join('; ')}` : '';
      onNotify(`Cập nhật thành công ${res.updated.length} đơn${failText}`, res.updated.length === 0 && res.failed.length > 0);
      await loadOrders();
      if (detail && res.updated.includes(detail.id)) await openDetail(detail.id);
      onRefreshOverview();
    } catch (e) {
      onNotify((e as Error).message, true);
    }
  }

  async function submitQuickOrder(e: FormEvent) {
    e.preventDefault();
    try {
      const base = (import.meta.env.VITE_API_URL || '').replace(/\/$/, '');
      const sesRes = await fetch(`${base}/api/sessions`, { method: 'POST' });
      const sesData = await sesRes.json().catch(() => null);
      if (!sesRes.ok || !sesData?.token) throw new Error(sesData?.error || 'Không thể khởi tạo phiên tạo đơn.');
      const guestTok = sesData.token;
      const idem = `admin-pos-${Date.now()}-${Math.random().toString(36).slice(2, 10)}`;
      const ordRes = await fetch(`${base}/api/orders`, {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          Authorization: `Bearer ${guestTok}`,
          'Idempotency-Key': idem,
        },
        body: JSON.stringify({
          items: [{ productId: newOrderForm.productId, quantity: newOrderForm.quantity }],
          customer: { name: newOrderForm.name, phone: newOrderForm.phone, address: newOrderForm.address, note: newOrderForm.note },
          coupon: newOrderForm.coupon,
          deliveryArea: newOrderForm.area || undefined,
          paymentMethod: 'cod',
        }),
      });
      const data = await ordRes.json();
      if (!ordRes.ok) throw new Error(data?.error || 'Không thể tạo đơn hàng.');
      onNotify(`Đã tạo đơn ${data.id} (${money(data.total)}).`);
      setCreateOrderOpen(false);
      await loadOrders();
      onRefreshOverview();
    } catch (err) {
      onNotify((err as Error).message, true);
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

  async function submitReturn(e?: FormEvent) {
    e?.preventDefault();
    const targetOrder = returnModalOrder || orders.find(o => o.id === pickedReturnOrderId);
    if (!targetOrder) return onNotify('Vui lòng chọn đơn hàng đã hoàn tất.', true);
    try {
      const res = await adminApi.createReturn(token, {
        orderId: targetOrder.id,
        type: returnType,
        items: targetOrder.items.map(i => ({ productId: i.productId, name: i.name, quantity: i.quantity })),
        refundAmount: returnAmount,
        restock: returnRestock,
        reason: returnReason,
      });
      onNotify(res.needsApproval ? `Đã tạo phiếu đổi trả ${res.id} (chờ quản lý phê duyệt).` : `Đã ghi nhận phiếu đổi trả ${res.id}.`);
      setReturnModalOrder(null);
      setRetModalOpen(false);
      setReturnReason('');
      if (detail) await openDetail(detail.id);
      if (mode === 'returns') await loadReturns();
      onRefreshOverview();
    } catch (err) {
      onNotify((err as Error).message, true);
    }
  }

  function exportReturnsCsv() {
    const lines = [
      ['Mã phiếu', 'Đơn gốc', 'Khách hàng', 'Loại', 'Giá trị', 'Lý do', 'Trạng thái', 'Ngày tạo'].join(','),
      ...returnsList.map(r => [r.id, r.order_id, r.customer_name || '', r.type, r.refund_amount, `"${r.reason.replace(/"/g, '""')}"`, r.status, r.created_at].join(',')),
    ];
    const blob = new Blob([`\uFEFF${lines.join('\r\n')}`], { type: 'text/csv;charset=utf-8;' });
    const url = URL.createObjectURL(blob);
    const a = document.createElement('a');
    a.href = url;
    a.download = 'konni-mart-returns.csv';
    a.click();
    URL.revokeObjectURL(url);
  }

  function triggerPrint(o: AdminOrder) {
    setPrintOrder(o);
    setTimeout(() => window.print(), 100);
  }

  if (mode === 'returns') {
    const pendingRet = returnsList.filter(r => r.status === 'pending').length;
    const approvedRet = returnsList.filter(r => r.status === 'approved').length;
    const rejectedRet = returnsList.filter(r => r.status === 'rejected').length;
    const typeCounts: Record<string, number> = { all: returnsList.length, exchange: 0, return_goods: 0, refund: 0, compensate: 0 };
    for (const r of returnsList) {
      const key = r.type === 'partial_refund' ? 'return_goods' : r.type;
      typeCounts[key] = (typeCounts[key] || 0) + 1;
    }

    const filteredReturns = returnsList.filter(r => {
      const normalizedType = r.type === 'partial_refund' ? 'return_goods' : r.type;
      if (retTab !== 'all' && normalizedType !== retTab) return false;
      if (retStatusFilter !== 'all' && r.status !== retStatusFilter) return false;
      if (retTypeFilter !== 'all' && normalizedType !== retTypeFilter) return false;
      if (retFrom && (r.created_at || '') < retFrom) return false;
      if (retTo && (r.created_at || '') > `${retTo}T23:59:59.999Z`) return false;
      if (retQuery && !`${r.id} ${r.order_id} ${r.customer_name || ''} ${r.reason} ${r.created_by}`.toLowerCase().includes(retQuery.toLowerCase())) return false;
      return true;
    });

    const retTotalPages = Math.max(1, Math.ceil(filteredReturns.length / 8));
    const pagedReturns = filteredReturns.slice((retPage - 1) * 8, retPage * 8);

    const typeLabel = (t: ReturnItem['type']) =>
      t === 'exchange' ? 'Đổi hàng' : t === 'compensate' ? 'Bù hàng' : (t === 'return_goods' || t === 'partial_refund') ? 'Trả hàng' : 'Hoàn tiền';

    async function reviewSelected(ids: string[], decision: 'approved' | 'rejected') {
      if (!ids.length) return;
      try {
        const res = await adminApi.reviewReturnsBulk(token, ids, decision);
        onNotify(`Đã ${decision === 'approved' ? 'duyệt' : 'từ chối'} ${res.updated.length} phiếu đổi trả.`);
        setRetSelectedIds([]);
        await loadReturns();
        onRefreshOverview();
      } catch (err) {
        onNotify((err as Error).message, true);
      }
    }

    return (
      <>
        <div className="ap-page-head">
          <div>
            <h2>Đổi trả &amp; Hoàn tiền</h2>
            <p>Quản lý các yêu cầu đổi trả, hoàn tiền và khiếu nại của khách hàng.</p>
          </div>
          <div className="ap-toolbar">
            <button type="button" className="ap-btn" onClick={exportReturnsCsv}>
              <Download size={15} /> Xuất CSV
            </button>
            {can(role, 'returns.write') && (
              <button type="button" className="ap-btn primary" onClick={() => {
                setReturnModalOrder(null);
                setReturnAmount(orders[0]?.total ? Math.min(orders[0].total, 30000) : 0);
                setRetModalOpen(true);
              }}>
                <Plus size={15} /> Tạo phiếu đổi trả
              </button>
            )}
          </div>
        </div>

        <div className="ap-stat5-grid">
          <div className="ap-stat5">
            <span className="ap-stat5-icon rose"><ArrowsLeftRight size={18} /></span>
            <div><small>Tổng phiếu đổi trả</small><strong>{returnsList.length}</strong><span>200 gần nhất</span></div>
          </div>
          <div className="ap-stat5">
            <span className="ap-stat5-icon neutral"><Clock size={18} /></span>
            <div><small>Chờ duyệt</small><strong>{pendingRet}</strong></div>
          </div>
          <div className="ap-stat5">
            <span className="ap-stat5-icon blue"><XCircle size={18} /></span>
            <div><small>Đã từ chối</small><strong>{rejectedRet}</strong></div>
          </div>
          <div className="ap-stat5">
            <span className="ap-stat5-icon mint"><CheckCircle size={18} /></span>
            <div><small>Đã hoàn tất</small><strong>{approvedRet}</strong></div>
          </div>
          <div className="ap-stat5">
            <span className="ap-stat5-icon rose"><CurrencyCircleDollar size={18} /></span>
            <div><small>Tổng tiền hoàn</small><strong>{money(returnsList.filter(r => r.status === 'approved').reduce((s, r) => s + r.refund_amount, 0))}</strong></div>
          </div>
        </div>

        <div className="ap-panel">
          <div className="ap-underline-tabs">
            {([
              ['all', `Tất cả (${typeCounts.all})`],
              ['exchange', `Đổi hàng (${typeCounts.exchange})`],
              ['return_goods', `Trả hàng (${typeCounts.return_goods})`],
              ['refund', `Hoàn tiền (${typeCounts.refund})`],
              ['compensate', `Bù hàng (${typeCounts.compensate})`],
            ] as const).map(([id, label]) => (
              <button key={id} type="button" className={retTab === id ? 'active' : ''} onClick={() => { setRetTab(id); setRetPage(1); }}>{label}</button>
            ))}
          </div>

          <div className="ap-toolbar">
            <div className="ap-search-wrap">
              <MagnifyingGlass size={16} />
              <input className="ap-input" placeholder="Tìm mã phiếu, mã đơn gốc, khách hàng…" value={retQuery} onChange={e => { setRetQuery(e.target.value); setRetPage(1); }} />
            </div>
            <select className="ap-select" aria-label="Loại xử lý" value={retTypeFilter} onChange={e => { setRetTypeFilter(e.target.value); setRetPage(1); }}>
              <option value="all">Loại xử lý: Tất cả</option>
              <option value="exchange">Đổi hàng</option>
              <option value="return_goods">Trả hàng</option>
              <option value="refund">Hoàn tiền</option>
              <option value="compensate">Bù hàng</option>
            </select>
            <select className="ap-select" aria-label="Trạng thái" value={retStatusFilter} onChange={e => { setRetStatusFilter(e.target.value as 'all' | 'pending' | 'approved' | 'rejected'); setRetPage(1); }}>
              <option value="all">Trạng thái: Tất cả</option>
              <option value="pending">Chờ duyệt</option>
              <option value="approved">Đã hoàn tất</option>
              <option value="rejected">Đã từ chối</option>
            </select>
            <input className="ap-input" type="date" aria-label="Từ ngày" value={retFrom} onChange={e => { setRetFrom(e.target.value); setRetPage(1); }} />
            <input className="ap-input" type="date" aria-label="Đến ngày" value={retTo} onChange={e => { setRetTo(e.target.value); setRetPage(1); }} />
          </div>

          {!pagedReturns.length ? (
            <div className="ap-empty-box">
              <Cube size={40} weight="duotone" />
              <strong>Chưa có phiếu đổi trả nào</strong>
              <p>Bạn có thể tạo phiếu đổi trả hoặc hoàn tiền cho các đơn hàng đã giao.</p>
            </div>
          ) : (
            <div className="ap-table-wrap">
              <table className="ap-table">
                <thead>
                  <tr>
                    <th><input type="checkbox" aria-label="Chọn tất cả phiếu" checked={pagedReturns.length > 0 && retSelectedIds.length === pagedReturns.length} onChange={e => setRetSelectedIds(e.target.checked ? pagedReturns.map(r => r.id) : [])} /></th>
                    <th>Mã phiếu</th>
                    <th>Mã đơn</th>
                    <th>Khách hàng</th>
                    <th>Loại xử lý</th>
                    <th>Số tiền hoàn</th>
                    <th>Hoàn kho</th>
                    <th>Lý do</th>
                    <th>Người lập</th>
                    <th>Trạng thái</th>
                    <th>Thao tác</th>
                  </tr>
                </thead>
                <tbody>
                  {pagedReturns.map(r => (
                    <tr key={r.id}>
                      <td><input type="checkbox" aria-label={`Chọn phiếu ${r.id}`} checked={retSelectedIds.includes(r.id)} onChange={e => setRetSelectedIds(prev => e.target.checked ? [...prev, r.id] : prev.filter(x => x !== r.id))} /></td>
                      <td><strong>{r.id}</strong></td>
                      <td><button type="button" className="ap-link-btn" onClick={() => openDetail(r.order_id)}><strong>{r.order_id}</strong></button></td>
                      <td>{r.customer_name || 'Khách hàng'}</td>
                      <td>
                        <span style={{ display: 'inline-flex', alignItems: 'center', gap: 6 }}>
                          {r.type === 'refund' ? <CurrencyCircleDollar size={14} /> : <ArrowsLeftRight size={14} />}
                          {typeLabel(r.type)}
                        </span>
                      </td>
                      <td><strong>{money(r.refund_amount)}</strong></td>
                      <td>{r.restock ? 'Có' : 'Không'}</td>
                      <td>{r.reason}</td>
                      <td><small>{r.created_by}</small></td>
                      <td>
                        <span className={`ap-badge ${r.status === 'approved' ? 'green' : r.status === 'rejected' ? 'neutral' : 'red'}`}>
                          {r.status === 'approved' ? 'Đã hoàn tất' : r.status === 'rejected' ? 'Đã từ chối' : 'Chờ duyệt'}
                        </span>
                      </td>
                      <td>
                        <div className="ap-toolbar">
                          <button type="button" className="ap-btn sm" aria-label={`Xem đơn ${r.order_id}`} onClick={() => openDetail(r.order_id)}><Eye size={14} /></button>
                          {r.status === 'pending' && can(role, 'approvals.review') && (
                            <button type="button" className="ap-btn sm primary" onClick={() => reviewSelected([r.id], 'approved')}>Duyệt</button>
                          )}
                        </div>
                      </td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          )}

          <div className="ap-pagination">
            <div className="ap-toolbar">
              <span style={{ fontSize: 12 }}>Chọn {retSelectedIds.length} phiếu</span>
              {can(role, 'approvals.review') && (
                <>
                  <button type="button" className="ap-btn sm" disabled={!retSelectedIds.length} onClick={() => reviewSelected(retSelectedIds, 'approved')}>✓ Duyệt</button>
                  <button type="button" className="ap-btn sm danger" disabled={!retSelectedIds.length} onClick={() => reviewSelected(retSelectedIds, 'rejected')}>✕ Từ chối</button>
                </>
              )}
            </div>
            <div className="ap-toolbar">
              <span>Hiển thị {pagedReturns.length} trên {filteredReturns.length} phiếu</span>
              <div className="ap-page-nums">
                <button type="button" disabled={retPage <= 1} aria-label="Trang trước" onClick={() => setRetPage(p => p - 1)}><CaretLeft size={14} /></button>
                <button type="button" className="active">{retPage}</button>
                <button type="button" disabled={retPage >= retTotalPages} aria-label="Trang sau" onClick={() => setRetPage(p => p + 1)}><CaretRight size={14} /></button>
              </div>
            </div>
          </div>
        </div>

        {retModalOpen && (
          <Modal title="Tạo phiếu đổi trả / hoàn tiền" onClose={() => setRetModalOpen(false)}>
            <form onSubmit={submitReturn} style={{ display: 'flex', flexDirection: 'column', gap: 10 }}>
              <label className="ap-field">Chọn đơn hàng đã giao
                <select className="ap-select" required value={pickedReturnOrderId} onChange={e => {
                  setPickedReturnOrderId(e.target.value);
                  const ord = orders.find(o => o.id === e.target.value);
                  if (ord) setReturnAmount(Math.min(ord.total, 30000));
                }}>
                  {!orders.length ? <option value="">Chưa có đơn hoàn tất</option> : orders.map(o => <option key={o.id} value={o.id}>{o.id} · {o.customer.name} ({money(o.total)})</option>)}
                </select>
              </label>
              <label className="ap-field">Loại xử lý
                <select className="ap-select" value={returnType} onChange={e => setReturnType(e.target.value as 'refund' | 'exchange' | 'partial_refund' | 'return_goods' | 'compensate')}>
                  <option value="exchange">Đổi hàng</option>
                  <option value="return_goods">Trả hàng</option>
                  <option value="refund">Hoàn tiền</option>
                  <option value="compensate">Bù hàng</option>
                </select>
              </label>
              <label className="ap-field">Số tiền hoàn (đ)<input className="ap-input" type="number" min={0} value={returnAmount} onChange={e => setReturnAmount(Number(e.target.value))} /></label>
              <label style={{ display: 'flex', gap: 8, alignItems: 'center', fontSize: 13 }}>
                <input type="checkbox" checked={returnRestock} onChange={e => setReturnRestock(e.target.checked)} /> Hoàn kho lại sản phẩm
              </label>
              <label className="ap-field">Lý do<textarea className="ap-textarea" rows={3} required minLength={3} value={returnReason} onChange={e => setReturnReason(e.target.value)} /></label>
              <button className="ap-btn primary" disabled={!orders.length || returnReason.trim().length < 3}>Tạo phiếu đổi trả</button>
            </form>
          </Modal>
        )}
      </>
    );
  }

  const totalPages = Math.max(1, Math.ceil(total / 15));

  return (
    <>
      <div className="ap-page-head">
        <div>
          <h2>Đơn hàng</h2>
          <p>Quản lý toàn bộ đơn hàng, theo dõi trạng thái xử lý và giao hàng.</p>
        </div>
        <div className="ap-toolbar">
          {can(role, 'reports.read') && (
            <button type="button" className="ap-btn" onClick={() => downloadAdminFile(token, '/export/orders', 'konni-mart-orders.csv')}>
              <Download size={15} /> Xuất CSV
            </button>
          )}
          <button type="button" className="ap-btn primary" onClick={() => {
            setNewOrderForm({ productId: products[0]?.id || '', quantity: 1, name: '', phone: '', address: '', area: areas[0] || '', coupon: '', note: '' });
            setCreateOrderOpen(true);
          }}>
            <Plus size={15} /> Tạo đơn hàng
          </button>
        </div>
      </div>

      {/* 5 Summary Stat Cards */}
      <div className="ap-stat5-grid">
        <div className="ap-stat5">
          <span className="ap-stat5-icon neutral"><ShoppingCart size={18} /></span>
          <div><small>Tổng đơn</small><strong>{counts.all ?? 0}</strong><span>Tất cả đơn</span></div>
        </div>
        <div className="ap-stat5">
          <span className="ap-stat5-icon amber"><Clock size={18} /></span>
          <div><small>Chờ xác nhận</small><strong>{counts.pending ?? 0}</strong></div>
        </div>
        <div className="ap-stat5">
          <span className="ap-stat5-icon blue"><Truck size={18} /></span>
          <div><small>Đang giao hàng</small><strong>{counts.shipping ?? 0}</strong></div>
        </div>
        <div className="ap-stat5">
          <span className="ap-stat5-icon mint"><CheckCircle size={18} /></span>
          <div><small>Đã giao hàng</small><strong>{counts.completed ?? 0}</strong></div>
        </div>
        <div className="ap-stat5">
          <span className="ap-stat5-icon rose"><XCircle size={18} /></span>
          <div><small>Đã hủy</small><strong>{counts.cancelled ?? 0}</strong></div>
        </div>
      </div>

      <div className="ap-panel">
        <div className="ap-underline-tabs">
          {(['all', 'pending', 'confirmed', 'shipping', 'completed', 'cancelled'] as const).map(s => (
            <button key={s} type="button" className={status === s ? 'active' : ''} onClick={() => { setStatus(s); setPage(1); }}>
              {s === 'all' ? 'Tất cả' : statusLabels[s]} ({counts[s] ?? 0})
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
          <span style={{ marginLeft: 'auto', fontSize: 12, color: syncError ? '#b91c1c' : 'var(--text-secondary)', display: 'inline-flex', alignItems: 'center', gap: 6 }}>
            {syncError
              ? <>Lỗi đồng bộ: {syncError}{lastSyncedAt ? ` (lần cuối ${formatVnTime(lastSyncedAt)})` : ''}</>
              : lastSyncedAt
                ? <>Tự làm mới 5s · Cập nhật {formatVnTime(lastSyncedAt)}</>
                : null}
            <button type="button" className="ap-btn sm" disabled={loading} onClick={() => void loadOrders()}>Làm mới</button>
          </span>
        </div>

        {newOrdersNotice && (
          <div className="ap-banner ok" role="status">
            <span>
              {newOrdersNotice.kind === 'pending'
                ? <>Có <strong>{newOrdersNotice.count}</strong> đơn mới đang chờ xác nhận.</>
                : <>Có <strong>{newOrdersNotice.count}</strong> đơn mới phù hợp với bộ lọc hiện tại.</>}
            </span>
            <div className="ap-toolbar">
              <button
                type="button"
                className="ap-btn sm primary"
                onClick={() => {
                  if (newOrdersNotice.kind === 'pending') {
                    setStatus('pending');
                    setStage('all');
                    setArea('all');
                    setQ('');
                    setCouponOnly(false);
                    setFrom('');
                    setTo('');
                    setPage(1);
                  } else if (newOrdersNotice.kind === 'filtered') {
                    setPage(1);
                  } else {
                    window.scrollTo({ top: 0, behavior: 'smooth' });
                  }
                  setNewOrdersNotice(null);
                }}
              >
                {newOrdersNotice.kind === 'pending' ? 'Mở đơn chờ xác nhận' : newOrdersNotice.kind === 'filtered' ? 'Về trang 1' : 'Xem ngay'}
              </button>
              <button type="button" className="ap-btn sm" onClick={() => setNewOrdersNotice(null)}>Đóng</button>
            </div>
          </div>
        )}

        {selectedIds.length > 0 && can(role, 'orders.write') && (
          <div className="ap-banner ok">
            <span>Đã chọn <strong>{selectedIds.length}</strong> đơn hàng</span>
            <div className="ap-toolbar">
              <button className="ap-btn sm primary" onClick={() => runBulk('confirmed')}>Xác nhận hàng loạt</button>
              <button className="ap-btn sm" onClick={() => runBulk('shipping')}>Chuyển giao hàng loạt</button>
            </div>
          </div>
        )}

        {!orders.length && !loading ? (
          <div className="ap-empty-box">
            <Cube size={42} weight="duotone" />
            <strong>Chưa có đơn hàng</strong>
            <p>Hiện chưa có đơn hàng nào phù hợp với bộ lọc.</p>
            <button type="button" className="ap-btn" onClick={() => {
              setNewOrderForm({ productId: products[0]?.id || '', quantity: 1, name: '', phone: '', address: '', area: areas[0] || '', coupon: '', note: '' });
              setCreateOrderOpen(true);
            }}>
              <Plus size={14} /> Tạo đơn hàng
            </button>
          </div>
        ) : (
          <div className="ap-table-wrap">
            <table className="ap-table">
              <thead>
                <tr>
                  <th><input type="checkbox" aria-label="Chọn tất cả" checked={orders.length > 0 && selectedIds.length === orders.length} onChange={e => setSelectedIds(e.target.checked ? orders.map(o => o.id) : [])} /></th>
                  <th>Mã đơn</th>
                  <th>Khách hàng</th>
                  <th>Tổng COD</th>
                  <th>Trạng thái</th>
                  <th>Fulfillment &amp; Shipper</th>
                  <th>COD</th>
                  <th>Thời gian</th>
                  <th>Thao tác</th>
                </tr>
              </thead>
              <tbody>
                {loading && !orders.length ? (
                  <tr><td colSpan={9}>Đang tải đơn hàng…</td></tr>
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
                      {o.riskFlag === 'high_cod_risk' && <div><span className="ap-badge red" style={{ marginTop: 4 }}>Rủi ro COD cao</span></div>}
                    </td>
                    <td><strong>{money(o.total)}</strong><div><small style={{ color: 'var(--text-secondary)' }}>{o.items.length} dòng</small></div></td>
                    <td><span className={`ap-badge status ${statusBadgeTone(o.status)}`}>{statusLabels[o.status]}</span></td>
                    <td>
                      <span className={`ap-badge ${o.fulfillmentStage === 'failed_attempt' ? 'red' : 'neutral'}`}>
                        {stageLabels[o.fulfillmentStage || 'waiting_confirm'] || 'Chờ xác nhận'}
                      </span>
                      {o.deliverySlot && <div><small>{o.deliverySlot}</small></div>}
                      {o.shipperName && <div><small><Truck size={12} /> {o.shipperName}</small></div>}
                    </td>
                    <td>{o.status === 'completed' ? <span className={`ap-badge ${o.codReconciled ? 'green' : 'amber'}`}>{o.codReconciled ? 'Đã đối soát' : 'Chưa đối soát'}</span> : '—'}</td>
                    <td><small>{formatVnDateTime(o.createdAt)}</small></td>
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
        )}

        <div className="ap-pagination">
          <span>Hiển thị {orders.length} / {total} đơn</span>
          <div className="ap-page-nums">
            <button type="button" disabled={page <= 1} aria-label="Trang trước" onClick={() => setPage(p => p - 1)}><CaretLeft size={14} /></button>
            <button type="button" className="active">{page}</button>
            <button type="button" disabled={page >= totalPages} aria-label="Trang sau" onClick={() => setPage(p => p + 1)}><CaretRight size={14} /></button>
          </div>
        </div>
      </div>

      {createOrderOpen && (
        <Modal title="Tạo đơn hàng mới (Điện thoại / Quầy)" onClose={() => setCreateOrderOpen(false)}>
          <form onSubmit={submitQuickOrder} className="ap-form-grid">
            <label className="ap-field wide">Sản phẩm
              <select className="ap-select" required value={newOrderForm.productId} onChange={e => setNewOrderForm({ ...newOrderForm, productId: e.target.value })}>
                {products.filter(p => p.active !== false && p.stock > 0).map(p => <option key={p.id} value={p.id}>{p.name} — {money(p.price)} (còn {p.stock})</option>)}
              </select>
            </label>
            <label className="ap-field">Số lượng<input className="ap-input" type="number" min={1} max={99} required value={newOrderForm.quantity} onChange={e => setNewOrderForm({ ...newOrderForm, quantity: Number(e.target.value) })} /></label>
            <label className="ap-field">Mã ưu đãi<input className="ap-input" value={newOrderForm.coupon} onChange={e => setNewOrderForm({ ...newOrderForm, coupon: e.target.value.toUpperCase() })} placeholder="VUON10" /></label>
            <label className="ap-field">Tên khách hàng<input className="ap-input" required minLength={2} value={newOrderForm.name} onChange={e => setNewOrderForm({ ...newOrderForm, name: e.target.value })} /></label>
            <label className="ap-field">Số điện thoại (10 số)<input className="ap-input" required pattern="0[35789][0-9]{8}" value={newOrderForm.phone} onChange={e => setNewOrderForm({ ...newOrderForm, phone: e.target.value })} placeholder="0912345678" /></label>
            <label className="ap-field wide">Địa chỉ giao hàng (tối thiểu 10 ký tự)<input className="ap-input" required minLength={10} value={newOrderForm.address} onChange={e => setNewOrderForm({ ...newOrderForm, address: e.target.value })} /></label>
            {areas.length > 0 && (
              <label className="ap-field wide">Khu vực giao
                <select className="ap-select" value={newOrderForm.area} onChange={e => setNewOrderForm({ ...newOrderForm, area: e.target.value })}>
                  {areas.map(a => <option key={a} value={a}>{a}</option>)}
                </select>
              </label>
            )}
            <label className="ap-field wide">Ghi chú<input className="ap-input" value={newOrderForm.note} onChange={e => setNewOrderForm({ ...newOrderForm, note: e.target.value })} /></label>
            <button className="ap-btn primary ap-field wide">Tạo đơn COD</button>
          </form>
        </Modal>
      )}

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
                <strong>Điều phối &amp; Fulfillment</strong>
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
                      {ns === 'confirmed' ? 'Xác nhận đơn' : ns === 'shipping' ? 'Bắt đầu giao' : ns === 'completed' ? 'Xác nhận đã giao' : 'Hủy đơn'}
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
                  <li key={idx}>
                    {statusLabels[h.status]} · {formatVnDateTime(h.at)}
                    {h.by ? ` · ${h.by}` : h.actor === 'customer' ? ' · Khách hàng' : ''}
                    {h.reason ? ` (${h.reason})` : ''}
                  </li>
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
            <button className="ap-btn primary" disabled={returnReason.trim().length < 3} onClick={() => submitReturn()}>Lưu phiếu đổi trả</button>
          </div>
        </Modal>
      )}

      {printOrder && (
        <div className="ap-print-slip">
          <h2>PHIẾU SOẠN &amp; GIAO HÀNG — KONNI MART</h2>
          <p><strong>Mã đơn:</strong> {printOrder.id} · <strong>Ngày:</strong> {formatVnDateTime(printOrder.createdAt)}</p>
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
