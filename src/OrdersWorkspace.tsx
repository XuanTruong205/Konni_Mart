import React, { useCallback, useEffect, useRef, useState } from 'react';
import { downloadExcelCsv, formatAdminCell, formatMoneyVnd, getStatusTone } from './admin-format';
import { OrderDetailDrawer, type StaffOption } from './OrderDetailDrawer';
import './orders.css';

type TabKey =
  | 'all'
  | 'pending'
  | 'picking'
  | 'awaiting_customer'
  | 'ready_to_ship'
  | 'out_for_delivery'
  | 'cancel_requested'
  | 'delivery_failed'
  | 'completed'
  | 'cancelled';

type DatePreset = 'all' | 'today' | 'yesterday' | '7d' | '30d' | 'month' | 'custom';

interface OmsRow {
  id: string;
  branch_id: string;
  source_channel: string;
  fulfillment_method: string;
  recipient_name: string;
  recipient_phone_masked: string;
  delivery_address: string;
  delivery_note: string;
  zone_name: string | null;
  order_status: string;
  fulfillment_status: string;
  payment_method: string;
  payment_status: string;
  cod_reconciliation_status: string;
  aftersales_status: string;
  default_oos_action: string;
  promo_code: string | null;
  agreed_payable_vnd: number;
  final_payable_vnd: number;
  paid_total_vnd: number;
  refunded_total_vnd: number;
  collect_more_due_vnd: number;
  refund_due_vnd: number;
  confirm_due_at: string;
  pack_due_at: string;
  customer_agreed_start_at: string | null;
  customer_agreed_end_at: string | null;
  actual_delivered_at: string | null;
  issue_flags: string[];
  cancel_reason: string | null;
  version: number;
  created_at: string;
  picker_name: string | null;
  shipper_name: string | null;
  item_count: number;
  total_units: number;
  weighed_count: number;
  first_item_name: string;
}

interface OmsListResponse {
  tabCounts: Record<TabKey, number>;
  kpis: {
    urgentCount: number;
    slaOverdueCount: number;
    activeOpsCount: number;
    pickingCount: number;
    readyCount: number;
    shippingCount: number;
    agreedTotalVnd: number;
    finalTotalVnd: number;
    netPaidTotalVnd: number;
    collectMoreDueVnd: number;
    codOpenCount: number;
  };
  staffOptions: StaffOption[];
  items: OmsRow[];
  totalFiltered: number;
  nextOffset: number | null;
}

const FIXED_TABS: { key: TabKey; label: string; urgent?: boolean }[] = [
  { key: 'all', label: 'Tất cả' },
  { key: 'pending', label: 'Chờ xác nhận', urgent: true },
  { key: 'picking', label: 'Đang soạn' },
  { key: 'awaiting_customer', label: 'Chờ khách duyệt', urgent: true },
  { key: 'ready_to_ship', label: 'Chờ giao' },
  { key: 'out_for_delivery', label: 'Đang giao' },
  { key: 'cancel_requested', label: 'Yêu cầu hủy', urgent: true },
  { key: 'delivery_failed', label: 'Giao thất bại', urgent: true },
  { key: 'completed', label: 'Hoàn tất' },
  { key: 'cancelled', label: 'Đã hủy' },
];

const numFmt = new Intl.NumberFormat('vi-VN');
const shortTimeFmt = new Intl.DateTimeFormat('vi-VN', {
  timeZone: 'Asia/Ho_Chi_Minh',
  day: '2-digit',
  month: '2-digit',
  hour: '2-digit',
  minute: '2-digit',
});
const hmFmt = new Intl.DateTimeFormat('vi-VN', {
  timeZone: 'Asia/Ho_Chi_Minh',
  hour: '2-digit',
  minute: '2-digit',
});

function toIsoDateVN(d: Date): string {
  const parts = new Intl.DateTimeFormat('en-CA', {
    timeZone: 'Asia/Ho_Chi_Minh',
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
  }).formatToParts(d);
  const y = parts.find((p) => p.type === 'year')?.value || '2026';
  const m = parts.find((p) => p.type === 'month')?.value || '01';
  const day = parts.find((p) => p.type === 'day')?.value || '01';
  return `${y}-${m}-${day}`;
}

function computePresetRange(preset: DatePreset): { from: string; to: string; label: string } {
  const now = new Date();
  const today = toIsoDateVN(now);
  if (preset === 'today') return { from: today, to: today, label: 'Hôm nay' };
  if (preset === 'yesterday') {
    const y = new Date(now.getTime() - 86400000);
    const yd = toIsoDateVN(y);
    return { from: yd, to: yd, label: 'Hôm qua' };
  }
  if (preset === '7d') {
    const s = toIsoDateVN(new Date(now.getTime() - 6 * 86400000));
    return { from: s, to: today, label: '7 ngày qua' };
  }
  if (preset === '30d') {
    const s = toIsoDateVN(new Date(now.getTime() - 29 * 86400000));
    return { from: s, to: today, label: '30 ngày qua' };
  }
  if (preset === 'month') {
    const first = `${today.slice(0, 8)}01`;
    return { from: first, to: today, label: 'Tháng này' };
  }
  return { from: '', to: '', label: 'Toàn thời gian' };
}

function getSlaBadge(row: OmsRow): { text: string; tone: 'warn' | 'danger' | 'neutral' } | null {
  if (['completed', 'cancelled'].includes(row.order_status)) return null;
  const now = Date.now();
  if (row.order_status === 'pending') {
    const diffMin = Math.round((new Date(row.confirm_due_at).getTime() - now) / 60000);
    if (diffMin < 0) return { text: `Trễ nhận ${Math.abs(diffMin)}p`, tone: 'danger' };
    return { text: `Hạn nhận ${diffMin}p`, tone: diffMin <= 4 ? 'warn' : 'neutral' };
  }
  if (row.order_status === 'confirmed' && ['unassigned', 'picking', 'awaiting_customer'].includes(row.fulfillment_status)) {
    const diffMin = Math.round((new Date(row.pack_due_at).getTime() - now) / 60000);
    if (diffMin < 0) return { text: `Trễ đóng gói ${Math.abs(diffMin)}p`, tone: 'danger' };
    if (diffMin <= 20) return { text: `Còn ${diffMin}p đóng gói`, tone: 'warn' };
  }
  return null;
}

function getPrimaryRowAction(row: OmsRow): { label: string; endpoint: string } | null {
  if (row.order_status === 'pending' && row.fulfillment_status === 'unassigned') {
    return { label: 'Nhận đơn', endpoint: `/api/v1/admin/orders/${encodeURIComponent(row.id)}/claim` };
  }
  if (row.order_status === 'confirmed' && row.fulfillment_status === 'unassigned') {
    return { label: 'Bắt đầu soạn', endpoint: `/api/v1/admin/orders/${encodeURIComponent(row.id)}/start-picking` };
  }
  if (row.order_status === 'confirmed' && row.fulfillment_status === 'picking') {
    return { label: 'Đóng gói', endpoint: `/api/v1/admin/orders/${encodeURIComponent(row.id)}/pack` };
  }
  if (row.order_status === 'confirmed' && row.fulfillment_status === 'packed') {
    return { label: 'Xuất giao', endpoint: `/api/v1/admin/orders/${encodeURIComponent(row.id)}/dispatch` };
  }
  if (row.order_status === 'confirmed' && ['out_for_delivery', 'delivery_failed'].includes(row.fulfillment_status)) {
    return { label: 'Hoàn tất & Thu', endpoint: `/api/v1/admin/orders/${encodeURIComponent(row.id)}/complete` };
  }
  return null;
}

export function OrdersWorkspace({
  branch,
  token,
  routeOrderId = null,
  onSelectOrder,
  onExpired,
  onOpenModule,
}: {
  branch: string;
  token: string;
  routeOrderId?: string | null;
  onSelectOrder?: (orderId: string | null) => void;
  onExpired: () => void;
  onOpenModule: (page: string) => void;
}) {
  const initParams = new URLSearchParams(window.location.search);
  const [tab, setTab] = useState<TabKey>((initParams.get('oms_tab') as TabKey) || 'all');
  const [searchInput, setSearchInput] = useState(initParams.get('oms_q') || '');
  const [debouncedQ, setDebouncedQ] = useState(initParams.get('oms_q') || '');

  const [datePreset, setDatePreset] = useState<DatePreset>(
    (initParams.get('oms_preset') as DatePreset) || 'all'
  );
  const [dateField, setDateField] = useState<'created_at' | 'promised_at'>('created_at');
  const [customFrom, setCustomFrom] = useState(initParams.get('oms_from') || '');
  const [customTo, setCustomTo] = useState(initParams.get('oms_to') || '');
  const [dateOpen, setDateOpen] = useState(false);

  const [fulfillmentMethod, setFulfillmentMethod] = useState(initParams.get('oms_fm') || 'all');
  const [paymentMethod, setPaymentMethod] = useState(initParams.get('oms_pm') || 'all');
  const [paymentStatus, setPaymentStatus] = useState(initParams.get('oms_ps') || 'all');
  const [extraFilter, setExtraFilter] = useState(initParams.get('oms_ef') || 'all');
  const [sort, setSort] = useState(initParams.get('oms_sort') || 'newest');
  const [filtersOpen, setFiltersOpen] = useState(() =>
    Boolean(
      (initParams.get('oms_fm') && initParams.get('oms_fm') !== 'all') ||
        (initParams.get('oms_pm') && initParams.get('oms_pm') !== 'all') ||
        (initParams.get('oms_ps') && initParams.get('oms_ps') !== 'all') ||
        (initParams.get('oms_ef') && initParams.get('oms_ef') !== 'all') ||
        (initParams.get('oms_sort') && initParams.get('oms_sort') !== 'newest')
    )
  );
  const [offset, setOffset] = useState(0);

  const [data, setData] = useState<OmsListResponse | null>(null);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState('');
  const [toast, setToast] = useState('');
  const [actingId, setActingId] = useState<string | null>(null);
  const [copiedId, setCopiedId] = useState<string | null>(null);
  const [lastSyncText, setLastSyncText] = useState('');
  const [newOrderDelta, setNewOrderDelta] = useState(0);

  // Bulk & Drawer state (synced with URL /orders/:orderId when provided)
  const [selectedIds, setSelectedIds] = useState<Set<string>>(new Set());
  const [bulkShipper, setBulkShipper] = useState('');
  const [localOrderId, setLocalOrderId] = useState<string | null>(routeOrderId);
  const drawerOrderId = onSelectOrder ? routeOrderId : localOrderId;
  const setDrawerOrderId = useCallback(
    (nextId: string | null) => {
      if (onSelectOrder) onSelectOrder(nextId);
      else setLocalOrderId(nextId);
    },
    [onSelectOrder]
  );

  const datePopRef = useRef<HTMLDivElement>(null);
  const knownAllCountRef = useRef<number | null>(null);

  // Debounce search query
  useEffect(() => {
    const t = window.setTimeout(() => {
      setDebouncedQ(searchInput.trim());
      setOffset(0);
    }, 280);
    return () => window.clearTimeout(t);
  }, [searchInput]);

  // Close date popover on outside click
  useEffect(() => {
    function onDocDown(e: MouseEvent) {
      if (datePopRef.current && !datePopRef.current.contains(e.target as Node)) {
        setDateOpen(false);
      }
    }
    document.addEventListener('mousedown', onDocDown);
    return () => document.removeEventListener('mousedown', onDocDown);
  }, []);

  // Resolve effective date range
  const resolvedRange =
    datePreset === 'custom'
      ? { from: customFrom, to: customTo, label: customFrom || customTo ? `${customFrom || '...'} → ${customTo || '...'}` : 'Tùy chọn ngày' }
      : computePresetRange(datePreset);

  // Sync filters to URL query string
  useEffect(() => {
    const params = new URLSearchParams();
    if (tab !== 'all') params.set('oms_tab', tab);
    if (debouncedQ) params.set('oms_q', debouncedQ);
    if (datePreset !== 'all') params.set('oms_preset', datePreset);
    if (datePreset === 'custom' && customFrom) params.set('oms_from', customFrom);
    if (datePreset === 'custom' && customTo) params.set('oms_to', customTo);
    if (fulfillmentMethod !== 'all') params.set('oms_fm', fulfillmentMethod);
    if (paymentMethod !== 'all') params.set('oms_pm', paymentMethod);
    if (paymentStatus !== 'all') params.set('oms_ps', paymentStatus);
    if (extraFilter !== 'all') params.set('oms_ef', extraFilter);
    if (sort !== 'newest') params.set('oms_sort', sort);
    const qs = params.toString();
    const basePath = window.location.pathname;
    window.history.replaceState(null, '', qs ? `${basePath}?${qs}` : basePath);
  }, [tab, debouncedQ, datePreset, customFrom, customTo, fulfillmentMethod, paymentMethod, paymentStatus, extraFilter, sort]);

  const buildQueryParams = useCallback(
    (overrideLimit?: number, overrideOffset?: number) => {
      const p = new URLSearchParams();
      p.set('branch_id', branch);
      p.set('tab', tab);
      p.set('date_field', dateField);
      if (resolvedRange.from) p.set('from', resolvedRange.from);
      if (resolvedRange.to) p.set('to', resolvedRange.to);
      if (debouncedQ) p.set('q', debouncedQ);
      if (fulfillmentMethod !== 'all') p.set('fulfillment_method', fulfillmentMethod);
      if (paymentMethod !== 'all') p.set('payment_method', paymentMethod);
      if (paymentStatus !== 'all') p.set('payment_status', paymentStatus);

      if (['zalo_mini_app', 'web'].includes(extraFilter)) {
        p.set('source_channel', extraFilter);
      } else if (extraFilter !== 'all') {
        p.set('issue_filter', extraFilter);
      }

      p.set('sort', sort);
      p.set('limit', String(overrideLimit ?? 30));
      p.set('offset', String(overrideOffset ?? offset));
      return p;
    },
    [branch, tab, dateField, resolvedRange.from, resolvedRange.to, debouncedQ, fulfillmentMethod, paymentMethod, paymentStatus, extraFilter, sort, offset]
  );

  const fetchOrders = useCallback(
    async (silent = false) => {
      if (!silent) setLoading(true);
      setError('');
      try {
        const res = await fetch(`/api/v1/admin/oms/orders?${buildQueryParams().toString()}`, {
          headers: { Authorization: 'Bearer ' + token },
        });
        if (res.status === 401) {
          onExpired();
          return;
        }
        const body = await res.json().catch(() => ({}));
        if (!res.ok) {
          if (!silent) setError(body?.error?.message || 'Không tải được danh sách đơn hàng.');
          return;
        }
        const parsed = body as OmsListResponse;
        if (silent && knownAllCountRef.current != null && parsed.tabCounts.all > knownAllCountRef.current) {
          setNewOrderDelta(parsed.tabCounts.all - knownAllCountRef.current);
        } else if (!silent) {
          setNewOrderDelta(0);
        }
        knownAllCountRef.current = parsed.tabCounts.all;
        setData(parsed);
        setLastSyncText(hmFmt.format(new Date()));
      } catch {
        if (!silent) setError('Chưa kết nối được máy chủ quản trị đơn hàng.');
      } finally {
        if (!silent) setLoading(false);
      }
    },
    [buildQueryParams, token, onExpired]
  );

  useEffect(() => {
    setSelectedIds(new Set());
    void fetchOrders(false);
  }, [fetchOrders]);

  // 15s Live Silent Background Sync
  useEffect(() => {
    const id = window.setInterval(() => {
      void fetchOrders(true);
    }, 15000);
    return () => window.clearInterval(id);
  }, [fetchOrders]);

  function resetAllFilters() {
    setTab('all');
    setSearchInput('');
    setDebouncedQ('');
    setDatePreset('all');
    setCustomFrom('');
    setCustomTo('');
    setFulfillmentMethod('all');
    setPaymentMethod('all');
    setPaymentStatus('all');
    setExtraFilter('all');
    setSort('newest');
    setOffset(0);
  }

  const hasActiveFilter =
    tab !== 'all' ||
    Boolean(debouncedQ) ||
    datePreset !== 'all' ||
    fulfillmentMethod !== 'all' ||
    paymentMethod !== 'all' ||
    paymentStatus !== 'all' ||
    extraFilter !== 'all' ||
    sort !== 'newest';

  async function handleQuickRowAction(row: OmsRow) {
    const step = getPrimaryRowAction(row);
    if (!step) {
      setDrawerOrderId(row.id);
      return;
    }
    const effBranch = branch === 'all' ? row.branch_id : branch;
    setActingId(row.id);
    setError('');
    setToast('');
    try {
      const res = await fetch(`${step.endpoint}?branch_id=${encodeURIComponent(effBranch)}`, {
        method: 'POST',
        headers: { Authorization: 'Bearer ' + token, 'Content-Type': 'application/json' },
        body: JSON.stringify({ expectedVersion: row.version }),
      });
      if (res.status === 401) {
        onExpired();
        return;
      }
      const body = await res.json().catch(() => ({}));
      if (!res.ok) {
        setError(body?.error?.message || 'Thao tác chưa thành công. Đã làm mới danh sách.');
        void fetchOrders(false);
        return;
      }
      setToast(`Đã thực hiện "${step.label}" cho đơn ${row.id}.`);
      await fetchOrders(true);
    } finally {
      setActingId(null);
    }
  }

  async function handleBulkAction(action: 'claim' | 'start_picking' | 'dispatch') {
    if (selectedIds.size === 0) return;
    if (branch === 'all') {
      setError('Vui lòng chọn một chi nhánh cụ thể ở góc trên trước khi thực hiện thao tác hàng loạt.');
      return;
    }
    setActingId('BULK');
    setError('');
    setToast('');
    try {
      const res = await fetch(`/api/v1/admin/oms/orders/bulk-action?branch_id=${encodeURIComponent(branch)}`, {
        method: 'POST',
        headers: { Authorization: 'Bearer ' + token, 'Content-Type': 'application/json' },
        body: JSON.stringify({
          action,
          orderIds: [...selectedIds],
          shipperName: bulkShipper || undefined,
        }),
      });
      const body = await res.json().catch(() => ({}));
      if (!res.ok) {
        setError(body?.error?.message || 'Không thể chạy thao tác hàng loạt.');
        return;
      }
      const okCount = Array.isArray(body.succeeded) ? body.succeeded.length : 0;
      const skipCount = Array.isArray(body.skipped) ? body.skipped.length : 0;
      setToast(
        `Đã xử lý thành công ${okCount} đơn${skipCount > 0 ? ` (${skipCount} đơn bỏ qua do khác trạng thái)` : ''}.`
      );
      setSelectedIds(new Set());
      await fetchOrders(false);
    } finally {
      setActingId(null);
    }
  }

  async function handleExportCsv() {
    try {
      const res = await fetch(`/api/v1/admin/oms/orders?${buildQueryParams(200, 0).toString()}`, {
        headers: { Authorization: 'Bearer ' + token },
      });
      if (!res.ok) return;
      const body: OmsListResponse = await res.json();
      const csvDateFmt = new Intl.DateTimeFormat('vi-VN', {
        timeZone: 'Asia/Ho_Chi_Minh',
        day: '2-digit',
        month: '2-digit',
        year: 'numeric',
        hour: '2-digit',
        minute: '2-digit',
      });
      const headers = [
        'STT',
        'Mã đơn',
        'Thời gian đặt',
        'Chi nhánh',
        'Kênh đặt',
        'Hình thức nhận',
        'Người nhận',
        'Số điện thoại',
        'Khu vực',
        'Địa chỉ nhận hàng',
        'Số món',
        'Tổng đơn vị',
        'Trạng thái đơn',
        'Tiến độ giao nhận',
        'Phương thức thanh toán',
        'Trạng thái thanh toán',
        'Giá trị đặt (VND)',
        'Giá trị thực giao (VND)',
        'Đã thu ròng (VND)',
        'Còn phải thu (VND)',
        'Ghi chú khách hàng',
      ];
      const rows = body.items.map((r, idx) => [
        idx + 1,
        r.id,
        csvDateFmt.format(new Date(r.created_at)),
        r.branch_id === 'konni-main' ? 'Konni Main' : r.branch_id,
        r.source_channel === 'zalo_mini_app' ? 'Zalo Mini App' : 'Web App',
        r.fulfillment_method === 'counter_pickup' ? 'Nhận tại quầy' : 'Giao tận nơi',
        r.recipient_name,
        r.recipient_phone_masked,
        r.zone_name || (r.fulfillment_method === 'counter_pickup' ? 'Tại cửa hàng' : ''),
        r.delivery_address,
        r.item_count,
        r.total_units,
        formatAdminCell('order_status', r.order_status),
        formatAdminCell('fulfillment_status', r.fulfillment_status),
        formatAdminCell('payment_method', r.payment_method),
        formatAdminCell('payment_status', r.payment_status),
        r.agreed_payable_vnd,
        r.final_payable_vnd,
        r.paid_total_vnd - r.refunded_total_vnd,
        r.collect_more_due_vnd,
        r.delivery_note || '',
      ]);
      downloadExcelCsv(`don-hang-konni-${toIsoDateVN(new Date())}.csv`, headers, rows);
      setToast(`Đã xuất ${body.items.length} đơn hàng ra file CSV chia cột chuẩn Excel.`);
    } catch {
      setError('Không thể xuất file CSV lúc này.');
    }
  }

  function printWaveSummary() {
    const rows = (data?.items || []).filter((r) => selectedIds.has(r.id));
    if (!rows.length) return;
    const win = window.open('', '_blank', 'width=820,height=800');
    if (!win) return;
    const trs = rows
      .map(
        (r, i) => `<tr>
          <td>${i + 1}</td>
          <td><strong>${r.id}</strong></td>
          <td>${r.recipient_name}<br/><small>${r.delivery_address}</small></td>
          <td>${r.item_count} dòng (${r.total_units} đv)${r.weighed_count ? ` · ${r.weighed_count} cân ký` : ''}</td>
          <td style="text-align:right"><strong>${formatMoneyVnd(r.final_payable_vnd)}</strong></td>
        </tr>`
      )
      .join('');
    win.document.write(`<!doctype html><html lang="vi"><head><meta charset="utf-8"/><title>Danh sách Soạn/Giao Gộp (${rows.length} đơn)</title>
      <style>body{font-family:system-ui,sans-serif;padding:20px;font-size:13px}table{width:100%;border-collapse:collapse;margin-top:12px}th,td{border:1px solid #d6d3d1;padding:8px;text-align:left}th{background:#f5f5f4}</style>
      </head><body><h2>KONNI MART — BẢNG KÊ SOẠN & GIAO GỘP (${rows.length} ĐƠN)</h2>
      <table><thead><tr><th>#</th><th>Mã đơn</th><th>Người nhận & Địa chỉ</th><th>Quy mô giỏ</th><th>Phải thu cuối</th></tr></thead><tbody>${trs}</tbody></table>
      <script>window.onload=()=>window.print();</script></body></html>`);
    win.document.close();
  }

  const items = data?.items ?? [];
  const kpis = data?.kpis;
  const tabCounts = data?.tabCounts;
  const allVisibleSelected = items.length > 0 && items.every((r) => selectedIds.has(r.id));
  const shippers = (data?.staffOptions || []).filter((s) =>
    ['shipper', 'warehouse', 'branch_manager'].includes(s.role)
  );

  const advancedFilterCount =
    (fulfillmentMethod !== 'all' ? 1 : 0) +
    (paymentMethod !== 'all' ? 1 : 0) +
    (paymentStatus !== 'all' ? 1 : 0) +
    (extraFilter !== 'all' ? 1 : 0) +
    (sort !== 'newest' ? 1 : 0);

  return (
    <div className="oms-workspace">
      {/* 1. Header & Clean Controls */}
      <header className="oms-header">
        <div className="oms-header-copy">
          <h1>Đơn hàng</h1>
          <p>
            Điều phối đơn hàng đa kênh · Đối chiếu Đặt / Thực giao / Thực thu
            {lastSyncText ? ` · Tự động cập nhật ${lastSyncText}` : ''}
          </p>
        </div>

        <div className="oms-header-actions">
          <button type="button" className="oms-btn" onClick={() => void handleExportCsv()}>
            <svg viewBox="0 0 24 24" aria-hidden="true">
              <path d="M12 3v12m0 0-4-4m4 4 4-4" />
              <path d="M4 17v2a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2v-2" />
            </svg>
            Xuất CSV
          </button>

          <button type="button" className="oms-btn" onClick={() => void fetchOrders(false)}>
            <svg viewBox="0 0 24 24" aria-hidden="true">
              <path d="M20 11a8.1 8.1 0 0 0-15.5-2m-.5-4v4h4" />
              <path d="M4 13a8.1 8.1 0 0 0 15.5 2m.5 4v-4h-4" />
            </svg>
            Làm mới
          </button>

          <button
            type="button"
            className="oms-btn primary"
            onClick={() => onOpenModule('Giao vận')}
          >
            Điều phối Giao vận
          </button>
        </div>
      </header>

      {/* Soft Realtime New Orders Banner */}
      {newOrderDelta > 0 && (
        <div className="oms-new-banner" role="status">
          <span>Có {newOrderDelta} đơn hàng mới vừa được khách đặt trên ứng dụng!</span>
          <button
            type="button"
            className="oms-btn sm primary"
            onClick={() => {
              setNewOrderDelta(0);
              setTab('pending');
              setOffset(0);
              void fetchOrders(false);
            }}
          >
            Xem đơn mới ngay
          </button>
        </div>
      )}

      {/* 2. 4 MLD Operational KPI Cards */}
      <section className="oms-kpi-grid" aria-label="Chỉ số điều phối đơn hàng">
        <button
          type="button"
          className="oms-kpi-card is-clickable"
          onClick={() => {
            setTab('pending');
            setOffset(0);
          }}
        >
          <div className="oms-kpi-top">
            <span>Đơn cần xử lý ngay</span>
            <span className="oms-kpi-icon tone-brand" aria-hidden="true">
              <svg viewBox="0 0 24 24">
                <circle cx="12" cy="12" r="8.5" />
                <polyline points="12 7.5 12 12 15 14" />
              </svg>
            </span>
          </div>
          <div className={`oms-kpi-val ${(kpis?.urgentCount ?? 0) > 0 ? 'tone-brand' : ''}`}>
            {numFmt.format(kpis?.urgentCount ?? 0)}
          </div>
          <div className="oms-kpi-foot">
            <span>
              {numFmt.format(tabCounts?.pending ?? 0)} chờ nhận ·{' '}
              {numFmt.format(tabCounts?.cancel_requested ?? 0)} xin hủy
            </span>
            {(kpis?.slaOverdueCount ?? 0) > 0 ? (
              <span className="oms-kpi-badge danger">{kpis?.slaOverdueCount} trễ SLA</span>
            ) : (
              <span className="oms-kpi-badge emerald">Đúng SLA</span>
            )}
          </div>
        </button>

        <button
          type="button"
          className="oms-kpi-card is-clickable"
          onClick={() => {
            setTab('picking');
            setOffset(0);
          }}
        >
          <div className="oms-kpi-top">
            <span>Đang soạn &amp; Giao vận</span>
            <span className="oms-kpi-icon tone-blue" aria-hidden="true">
              <svg viewBox="0 0 24 24">
                <path d="M3.5 9.5 5.2 4.8A1.8 1.8 0 0 1 6.9 3.6h10.2a1.8 1.8 0 0 1 1.7 1.2l1.7 4.7" />
                <path d="M3.5 9.5h17v9.2a1.8 1.8 0 0 1-1.8 1.8H5.3a1.8 1.8 0 0 1-1.8-1.8V9.5Z" />
              </svg>
            </span>
          </div>
          <div className="oms-kpi-val">{numFmt.format(kpis?.activeOpsCount ?? 0)}</div>
          <div className="oms-kpi-foot">
            <span>
              {kpis?.pickingCount ?? 0} soạn · {kpis?.readyCount ?? 0} đóng gói · {kpis?.shippingCount ?? 0} đang giao
            </span>
          </div>
        </button>

        <div className="oms-kpi-card">
          <div className="oms-kpi-top">
            <span>Tổng giá trị thực giao</span>
            <span className="oms-kpi-icon tone-amber" aria-hidden="true">
              <svg viewBox="0 0 24 24">
                <rect x="4" y="3.5" width="16" height="17" rx="2.2" />
                <line x1="8" y1="8.5" x2="16" y2="8.5" />
                <line x1="8" y1="12.5" x2="16" y2="12.5" />
                <line x1="8" y1="16.5" x2="13" y2="16.5" />
              </svg>
            </span>
          </div>
          <div className="oms-kpi-val">{formatMoneyVnd(kpis?.finalTotalVnd ?? 0)}</div>
          <div className="oms-kpi-foot">
            <span>Khách đặt ban đầu: {formatMoneyVnd(kpis?.agreedTotalVnd ?? 0)}</span>
          </div>
        </div>

        <button
          type="button"
          className="oms-kpi-card is-clickable"
          onClick={() => {
            setPaymentStatus(paymentStatus === 'collect_more' ? 'all' : 'collect_more');
            setOffset(0);
          }}
        >
          <div className="oms-kpi-top">
            <span>Thực thu &amp; Phải thu COD</span>
            <span className="oms-kpi-icon tone-emerald" aria-hidden="true">
              <svg viewBox="0 0 24 24">
                <rect x="3.5" y="5" width="17" height="14" rx="2.4" />
                <path d="M15.5 12h5" />
                <circle cx="15.5" cy="12" r="1" />
              </svg>
            </span>
          </div>
          <div className="oms-kpi-val tone-emerald">{formatMoneyVnd(kpis?.netPaidTotalVnd ?? 0)}</div>
          <div className="oms-kpi-foot">
            <span>Còn phải thu: {formatMoneyVnd(kpis?.collectMoreDueVnd ?? 0)}</span>
            {(kpis?.codOpenCount ?? 0) > 0 && (
              <span className="oms-kpi-badge amber">{kpis?.codOpenCount} ca COD mở</span>
            )}
          </div>
        </button>
      </section>

      {/* 3. Main Card: Underline Tabs + Compact Filter Bar + Seamless Table */}
      <section className="oms-main-card">
        {/* Sleek Single-Row Underline Tabs */}
        <div className="oms-tabs-bar" role="tablist" aria-label="Trạng thái điều phối đơn hàng">
          {FIXED_TABS.map((t) => {
            const count = tabCounts?.[t.key] ?? 0;
            const active = tab === t.key;
            return (
              <button
                key={t.key}
                type="button"
                role="tab"
                aria-selected={active}
                className={`oms-tab${active ? ' is-active' : ''}${t.urgent ? ' is-urgent' : ''}${count === 0 && !active ? ' is-zero' : ''}`}
                onClick={() => {
                  setTab(t.key);
                  setOffset(0);
                }}
              >
                <span>{t.label}</span>
                <span className={`oms-tab-count${count > 0 ? ' has-items' : ''}`}>
                  {numFmt.format(count)}
                </span>
              </button>
            );
          })}
        </div>

        {/* Compact Single-Row Filter Bar + Collapsible Drawer */}
        <div className="oms-controls-pad">
          <div className="oms-filter-primary">
            <div className="oms-search-wrap">
              <svg viewBox="0 0 24 24" aria-hidden="true">
                <circle cx="11" cy="11" r="6.8" />
                <line x1="16.2" y1="16.2" x2="20.5" y2="20.5" />
              </svg>
              <input
                type="search"
                aria-label="Tìm theo mã đơn KM, tên người nhận, 4 số cuối SĐT hoặc địa chỉ"
                placeholder="Tìm mã đơn KM…, tên khách nhận, 4 số cuối SĐT, địa chỉ giao..."
                value={searchInput}
                onChange={(e) => setSearchInput(e.target.value)}
              />
              {searchInput && (
                <button
                  type="button"
                  className="oms-search-clear"
                  aria-label="Xóa từ khóa"
                  onClick={() => setSearchInput('')}
                >
                  ×
                </button>
              )}
            </div>

            {/* Single-Line MLD Date Trigger */}
            <div className="mld-date-anchor" ref={datePopRef}>
              <button
                type="button"
                className={`oms-toolbar-pill${dateOpen || datePreset !== 'all' ? ' is-active' : ''}`}
                aria-expanded={dateOpen}
                onClick={() => setDateOpen((v) => !v)}
              >
                <svg viewBox="0 0 24 24" aria-hidden="true">
                  <rect x="3.5" y="4.5" width="17" height="16" rx="2.2" />
                  <line x1="8" y1="2.8" x2="8" y2="6.2" />
                  <line x1="16" y1="2.8" x2="16" y2="6.2" />
                  <line x1="3.5" y1="9.5" x2="20.5" y2="9.5" />
                </svg>
                <span>{resolvedRange.label}</span>
                <svg
                  className={dateOpen ? 'mld-trigger-chevron is-open' : 'mld-trigger-chevron'}
                  viewBox="0 0 24 24"
                  aria-hidden="true"
                >
                  <polyline points="6 9 12 15 18 9" />
                </svg>
              </button>

              {dateOpen && (
                <div className="mld-date-popover" role="dialog" aria-label="Bộ lọc khoảng thời gian đơn hàng">
                  <div style={{ display: 'flex', gap: 6 }}>
                    <button
                      type="button"
                      className={`oms-btn sm ${dateField === 'created_at' ? 'primary' : ''}`}
                      style={{ flex: 1 }}
                      onClick={() => setDateField('created_at')}
                    >
                      Theo ngày đặt
                    </button>
                    <button
                      type="button"
                      className={`oms-btn sm ${dateField === 'promised_at' ? 'primary' : ''}`}
                      style={{ flex: 1 }}
                      onClick={() => setDateField('promised_at')}
                    >
                      Theo giờ hẹn giao
                    </button>
                  </div>

                  <div className="mld-preset-list">
                    {(
                      [
                        ['all', 'Toàn thời gian', 'Mọi đơn hàng lưu trữ'],
                        ['today', 'Hôm nay', 'Đơn phát sinh trong ngày'],
                        ['yesterday', 'Hôm qua', 'Đối chiếu ca ngày hôm qua'],
                        ['7d', '7 ngày qua', 'Tuần vận hành gần nhất'],
                        ['30d', '30 ngày qua', 'Chu kỳ 30 ngày gần nhất'],
                        ['month', 'Tháng này', 'Từ đầu tháng đến hiện tại'],
                      ] as [DatePreset, string, string][]
                    ).map(([key, title, desc]) => (
                      <button
                        key={key}
                        type="button"
                        className={datePreset === key ? 'mld-preset-btn is-active' : 'mld-preset-btn'}
                        onClick={() => {
                          setDatePreset(key);
                          setOffset(0);
                          setDateOpen(false);
                        }}
                      >
                        <span>
                          <strong>{title}</strong>
                          <small>{desc}</small>
                        </span>
                      </button>
                    ))}
                  </div>

                  <div className="mld-custom-date">
                    <span className="mld-custom-title">Tùy chọn từ ngày – đến ngày:</span>
                    <div className="mld-custom-inputs">
                      <label>
                        <span>Từ ngày</span>
                        <input
                          type="date"
                          value={customFrom}
                          onChange={(e) => setCustomFrom(e.target.value)}
                        />
                      </label>
                      <label>
                        <span>Đến ngày</span>
                        <input
                          type="date"
                          value={customTo}
                          onChange={(e) => setCustomTo(e.target.value)}
                        />
                      </label>
                    </div>
                    <button
                      type="button"
                      className="mld-apply-dates"
                      onClick={() => {
                        setDatePreset('custom');
                        setOffset(0);
                        setDateOpen(false);
                      }}
                    >
                      Áp dụng khoảng ngày
                    </button>
                  </div>
                </div>
              )}
            </div>

            {/* Toggle Collapsible Advanced Filters */}
            <button
              type="button"
              className={`oms-toolbar-pill${filtersOpen || advancedFilterCount > 0 ? ' is-active' : ''}`}
              aria-expanded={filtersOpen}
              onClick={() => setFiltersOpen((v) => !v)}
            >
              <svg viewBox="0 0 24 24" aria-hidden="true">
                <line x1="4" y1="6" x2="20" y2="6" />
                <line x1="7" y1="12" x2="17" y2="12" />
                <line x1="10" y1="18" x2="14" y2="18" />
              </svg>
              <span>Bộ lọc</span>
              {advancedFilterCount > 0 && (
                <span className="oms-filter-badge">{advancedFilterCount}</span>
              )}
            </button>

            {hasActiveFilter && (
              <button type="button" className="oms-reset-link" onClick={resetAllFilters}>
                Đặt lại
              </button>
            )}
          </div>

          {/* Collapsible 5 Multi-Axis Filter Selects (Custom Chevron, Clean Title Case) */}
          {filtersOpen && (
            <div className="oms-filter-drawer">
              <label className="oms-select-group">
                <span>Hình thức nhận</span>
                <div className="oms-custom-select">
                  <select
                    className={fulfillmentMethod !== 'all' ? 'is-filtered' : undefined}
                    value={fulfillmentMethod}
                    onChange={(e) => {
                      setFulfillmentMethod(e.target.value);
                      setOffset(0);
                    }}
                  >
                    <option value="all">Tất cả hình thức</option>
                    <option value="delivery">Giao tận nơi</option>
                    <option value="counter_pickup">Nhận tại cửa hàng</option>
                  </select>
                  <svg viewBox="0 0 24 24" aria-hidden="true"><polyline points="6 9 12 15 18 9" /></svg>
                </div>
              </label>

              <label className="oms-select-group">
                <span>Phương thức thanh toán</span>
                <div className="oms-custom-select">
                  <select
                    className={paymentMethod !== 'all' ? 'is-filtered' : undefined}
                    value={paymentMethod}
                    onChange={(e) => {
                      setPaymentMethod(e.target.value);
                      setOffset(0);
                    }}
                  >
                    <option value="all">Mọi phương thức</option>
                    <option value="cod">Tiền mặt (COD)</option>
                    <option value="vietqr_sepay">VietQR SePay</option>
                    <option value="zalopay">ZaloPay</option>
                    <option value="momo">MoMo</option>
                  </select>
                  <svg viewBox="0 0 24 24" aria-hidden="true"><polyline points="6 9 12 15 18 9" /></svg>
                </div>
              </label>

              <label className="oms-select-group">
                <span>Trạng thái thu tiền</span>
                <div className="oms-custom-select">
                  <select
                    className={paymentStatus !== 'all' ? 'is-filtered' : undefined}
                    value={paymentStatus}
                    onChange={(e) => {
                      setPaymentStatus(e.target.value);
                      setOffset(0);
                    }}
                  >
                    <option value="all">Mọi trạng thái thu</option>
                    <option value="unpaid">Chưa thu tiền</option>
                    <option value="collect_more">Còn phải thu (COD/Bù)</option>
                    <option value="paid">Đã thanh toán đủ</option>
                    <option value="refund_pending">Chờ hoàn tiền</option>
                    <option value="refunded">Đã hoàn tiền</option>
                  </select>
                  <svg viewBox="0 0 24 24" aria-hidden="true"><polyline points="6 9 12 15 18 9" /></svg>
                </div>
              </label>

              <label className="oms-select-group">
                <span>Cảnh báo &amp; Kênh đặt</span>
                <div className="oms-custom-select">
                  <select
                    className={extraFilter !== 'all' ? 'is-filtered' : undefined}
                    value={extraFilter}
                    onChange={(e) => {
                      setExtraFilter(e.target.value);
                      setOffset(0);
                    }}
                  >
                    <option value="all">Tất cả đơn &amp; kênh</option>
                    <option value="sla_overdue">Đang quá hạn SLA</option>
                    <option value="weight_variance">Có điều chỉnh cân ký / món</option>
                    <option value="cod_unreconciled">COD chưa đối soát ca</option>
                    <option value="aftersales_open">Đang có khiếu nại / đổi trả</option>
                    <option value="zalo_mini_app">Kênh Zalo Mini App</option>
                    <option value="web">Kênh Web / App</option>
                  </select>
                  <svg viewBox="0 0 24 24" aria-hidden="true"><polyline points="6 9 12 15 18 9" /></svg>
                </div>
              </label>

              <label className="oms-select-group">
                <span>Sắp xếp theo</span>
                <div className="oms-custom-select">
                  <select
                    className={sort !== 'newest' ? 'is-filtered' : undefined}
                    value={sort}
                    onChange={(e) => {
                      setSort(e.target.value);
                      setOffset(0);
                    }}
                  >
                    <option value="newest">Đơn mới đặt lên đầu</option>
                    <option value="sla_urgent">Khẩn cấp theo hạn SLA</option>
                    <option value="highest_value">Giá trị đơn cao nhất</option>
                  </select>
                  <svg viewBox="0 0 24 24" aria-hidden="true"><polyline points="6 9 12 15 18 9" /></svg>
                </div>
              </label>
            </div>
          )}

          {/* Toast / Error / Bulk Banners */}
          {toast && (
            <div className="oms-inline-toast" role="status">
              <span>{toast}</span>
              <button type="button" className="oms-btn sm" onClick={() => setToast('')}>
                Ẩn
              </button>
            </div>
          )}

          {error && (
            <div className="alert-banner" role="alert">
              <span>{error}</span>
              <button type="button" className="oms-btn sm" onClick={() => setError('')}>
                Đóng
              </button>
            </div>
          )}

          {selectedIds.size > 0 && (
            <div className="oms-bulk-bar" role="region" aria-label="Thao tác hàng loạt trên các đơn đã chọn">
              <div className="oms-bulk-left">
                <span className="oms-bulk-count">{selectedIds.size} đơn</span>
                <span>Thao tác gộp theo ca:</span>
              </div>

              <div className="oms-bulk-actions">
                <button
                  type="button"
                  className="oms-bulk-btn accent"
                  disabled={actingId !== null}
                  onClick={() => void handleBulkAction('claim')}
                >
                  Nhận đơn gộp
                </button>
                <button
                  type="button"
                  className="oms-bulk-btn"
                  disabled={actingId !== null}
                  onClick={() => void handleBulkAction('start_picking')}
                >
                  Soạn hàng gộp
                </button>
                {shippers.length > 0 && (
                  <select
                    aria-label="Chọn Shipper giao tuyến gộp"
                    value={bulkShipper}
                    onChange={(e) => setBulkShipper(e.target.value)}
                  >
                    <option value="">-- Chọn Shipper --</option>
                    {shippers.map((s) => (
                      <option key={s.id} value={s.full_name}>
                        {s.full_name}
                      </option>
                    ))}
                  </select>
                )}
                <button
                  type="button"
                  className="oms-bulk-btn"
                  disabled={actingId !== null}
                  onClick={() => void handleBulkAction('dispatch')}
                >
                  Xuất giao gộp
                </button>
                <button type="button" className="oms-bulk-btn" onClick={printWaveSummary}>
                  In bảng kê
                </button>
                <button
                  type="button"
                  className="oms-bulk-btn"
                  onClick={() => setSelectedIds(new Set())}
                >
                  Bỏ chọn
                </button>
              </div>
            </div>
          )}
        </div>

        {/* Clean Edge-to-Edge Typographic Table */}
        {loading && !data ? (
          <div className="skeleton-stack" style={{ padding: '0 20px 20px' }}>
            <div className="skeleton-line" />
            <div className="skeleton-line" />
            <div className="skeleton-line" />
            <div className="skeleton-line" />
          </div>
        ) : items.length === 0 ? (
          <div className="empty-state" style={{ margin: '0 20px 20px' }}>
            <strong>Không có đơn hàng nào khớp bộ lọc đang chọn.</strong>
            <div style={{ marginTop: 8 }}>
              {hasActiveFilter ? (
                <button type="button" className="oms-btn sm" onClick={resetAllFilters}>
                  Xóa bộ lọc để xem toàn bộ đơn
                </button>
              ) : (
                'Đơn khách đặt từ Zalo Mini App / Web App sẽ tự động xuất hiện tại đây sau mỗi 15 giây.'
              )}
            </div>
          </div>
        ) : (
          <div className="oms-table-wrap">
            <table className="oms-table">
              <thead>
                <tr>
                  <th style={{ width: 38, paddingLeft: 20 }}>
                    <input
                      type="checkbox"
                      aria-label="Chọn tất cả đơn trên trang"
                      checked={allVisibleSelected}
                      onChange={(e) => {
                        if (e.target.checked) {
                          setSelectedIds(new Set(items.map((r) => r.id)));
                        } else {
                          setSelectedIds(new Set());
                        }
                      }}
                    />
                  </th>
                  <th>Mã đơn</th>
                  <th>Khách hàng &amp; Địa chỉ</th>
                  <th>Giỏ hàng</th>
                  <th>Hẹn giao</th>
                  <th>Trạng thái</th>
                  <th className="right">Tổng tiền</th>
                  <th className="right" style={{ paddingRight: 20 }}>Thao tác</th>
                </tr>
              </thead>
              <tbody>
                {items.map((row) => {
                  const isChecked = selectedIds.has(row.id);
                  const sla = getSlaBadge(row);
                  const primaryStep = getPrimaryRowAction(row);
                  const hasVariance = row.final_payable_vnd !== row.agreed_payable_vnd;

                  const payDotTone =
                    row.payment_status === 'paid'
                      ? 'emerald'
                      : row.payment_status === 'refund_pending'
                        ? 'danger'
                        : 'amber';
                  const shortPayMethod =
                    row.payment_method === 'cod'
                      ? 'COD'
                      : formatAdminCell('payment_method', row.payment_method);

                  return (
                    <tr
                      key={row.id}
                      className={drawerOrderId === row.id || isChecked ? 'is-selected' : undefined}
                      onClick={() => setDrawerOrderId(row.id)}
                    >
                      <td style={{ paddingLeft: 20 }} onClick={(e) => e.stopPropagation()}>
                        <input
                          type="checkbox"
                          aria-label={`Chọn đơn ${row.id}`}
                          checked={isChecked}
                          onChange={(e) => {
                            setSelectedIds((prev) => {
                              const next = new Set(prev);
                              if (e.target.checked) next.add(row.id);
                              else next.delete(row.id);
                              return next;
                            });
                          }}
                        />
                      </td>

                      {/* 1. Mã đơn & Kênh (Clean typography, no box clutter) */}
                      <td>
                        <div className="oms-cell-stack">
                          <div className="oms-id-row">
                            <span className="oms-order-code">{row.id}</span>
                            <button
                              type="button"
                              className="oms-copy-icon"
                              title="Sao chép mã đơn"
                              aria-label={`Sao chép mã ${row.id}`}
                              onClick={(e) => {
                                e.stopPropagation();
                                navigator.clipboard?.writeText(row.id);
                                setCopiedId(row.id);
                                window.setTimeout(() => setCopiedId(null), 1200);
                              }}
                            >
                              {copiedId === row.id ? (
                                <span style={{ color: 'var(--emerald)', fontSize: 10.5 }}>✓</span>
                              ) : (
                                <svg viewBox="0 0 24 24" aria-hidden="true">
                                  <rect x="9" y="9" width="11" height="11" rx="2" />
                                  <path d="M5 15H4a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2h9a2 2 0 0 1 2 2v1" />
                                </svg>
                              )}
                            </button>
                          </div>
                          <span className="oms-meta-line">
                            {row.source_channel === 'zalo_mini_app' ? 'Zalo Mini App' : 'Web App'} ·{' '}
                            {shortTimeFmt.format(new Date(row.created_at))}
                          </span>
                          {Boolean(row.delivery_note) && (
                            <span className="oms-mini-tag warn" title={row.delivery_note}>
                              Có ghi chú khách
                            </span>
                          )}
                        </div>
                      </td>

                      {/* 2. Khách hàng & Địa chỉ */}
                      <td>
                        <div className="oms-cell-stack">
                          <div className="oms-recipient-line">
                            <span className="oms-recipient-name">{row.recipient_name}</span>
                            <span className="oms-phone-muted">{row.recipient_phone_masked}</span>
                          </div>
                          <span className="oms-subtext" title={row.delivery_address}>
                            {row.fulfillment_method === 'counter_pickup'
                              ? 'Nhận tại cửa hàng'
                              : row.zone_name || row.delivery_address || 'Giao tận nơi'}
                          </span>
                        </div>
                      </td>

                      {/* 3. Giỏ hàng */}
                      <td>
                        <div className="oms-cell-stack">
                          <span className="oms-basket-main">
                            {row.first_item_name || `${row.item_count} sản phẩm`}
                            {row.item_count > 1 ? ` (+${row.item_count - 1} món)` : ''}
                          </span>
                          <span className="oms-meta-line">
                            {row.total_units} đơn vị
                            {row.weighed_count > 0 ? ` · ${row.weighed_count} món cân ký` : ''}
                            {row.shipper_name
                              ? ` · Giao: ${row.shipper_name}`
                              : row.picker_name
                                ? ` · Soạn: ${row.picker_name}`
                                : ''}
                          </span>
                        </div>
                      </td>

                      {/* 4. Hẹn giao & SLA */}
                      <td>
                        <div className="oms-cell-stack">
                          <span className="oms-basket-main">
                            {row.fulfillment_method === 'counter_pickup'
                              ? 'Nhận tại quầy'
                              : row.customer_agreed_start_at
                                ? shortTimeFmt.format(new Date(row.customer_agreed_start_at))
                                : 'Giao tiêu chuẩn'}
                          </span>
                          {sla ? (
                            <span
                              className={`oms-sla-text ${sla.tone === 'danger' ? 'danger' : sla.tone === 'warn' ? 'warn' : ''}`}
                            >
                              {sla.text}
                            </span>
                          ) : (
                            <span className="oms-meta-line">
                              {row.order_status === 'completed' ? 'Đã hoàn thành đúng hẹn' : 'Đã kết thúc'}
                            </span>
                          )}
                        </div>
                      </td>

                      {/* 5. Trạng thái (Single crisp status pill + quiet subtitle) */}
                      <td>
                        <div className="oms-cell-stack">
                          <span
                            className={`status-pill ${getStatusTone('order_status', row.order_status) || 'neutral'}`}
                          >
                            {formatAdminCell('order_status', row.order_status)}
                          </span>
                          {row.order_status !== 'cancelled' && (
                            <span className="oms-meta-line">
                              {formatAdminCell('fulfillment_status', row.fulfillment_status)}
                            </span>
                          )}
                          {row.aftersales_status !== 'none' && (
                            <span className="oms-sla-text danger">
                              {formatAdminCell('aftersales_status', row.aftersales_status)}
                            </span>
                          )}
                        </div>
                      </td>

                      {/* 6. Tổng tiền & Thanh toán (Zero box clutter, crisp dot indicator) */}
                      <td className="right">
                        <div className="oms-cell-stack right">
                          <span className="oms-money-main">{formatMoneyVnd(row.final_payable_vnd)}</span>
                          {hasVariance && (
                            <span className="oms-money-agreed">
                              Đặt: {formatMoneyVnd(row.agreed_payable_vnd)}
                            </span>
                          )}
                          <span className={`oms-pay-line ${payDotTone}`}>
                            <i aria-hidden="true" />
                            {formatAdminCell('payment_status', row.payment_status)} · {shortPayMethod}
                          </span>
                        </div>
                      </td>

                      {/* 7. Thao tác */}
                      <td className="right" style={{ paddingRight: 20 }} onClick={(e) => e.stopPropagation()}>
                        <div className="oms-row-actions">
                          {row.order_status === 'cancel_requested' ? (
                            <button
                              type="button"
                              className="oms-btn sm danger-soft"
                              onClick={() => setDrawerOrderId(row.id)}
                            >
                              Xử lý hủy
                            </button>
                          ) : primaryStep ? (
                            <button
                              type="button"
                              className="oms-btn sm primary"
                              disabled={actingId !== null}
                              onClick={() => void handleQuickRowAction(row)}
                            >
                              {actingId === row.id ? 'Đang lưu…' : primaryStep.label}
                            </button>
                          ) : null}

                          <button
                            type="button"
                            className="oms-ghost-action"
                            onClick={() => setDrawerOrderId(row.id)}
                          >
                            Chi tiết
                          </button>
                        </div>
                      </td>
                    </tr>
                  );
                })}
              </tbody>
            </table>
          </div>
        )}

        {/* Pagination Footer */}
        {data && data.totalFiltered > 0 && (
          <div className="oms-table-footer">
            <span>
              Hiển thị <strong>{offset + 1}</strong>–<strong>{offset + items.length}</strong> /{' '}
              <strong>{numFmt.format(data.totalFiltered)}</strong> đơn hàng
            </span>
            <div className="pagination-actions">
              {offset > 0 && (
                <button
                  type="button"
                  className="oms-btn sm"
                  onClick={() => setOffset(Math.max(0, offset - 30))}
                >
                  Trang trước
                </button>
              )}
              {data.nextOffset != null && (
                <button
                  type="button"
                  className="oms-btn sm"
                  onClick={() => setOffset(data.nextOffset!)}
                >
                  Trang tiếp theo
                </button>
              )}
            </div>
          </div>
        )}
      </section>

      {/* 360° Slide-Over Order Dossier Drawer */}
      {drawerOrderId && (
        <OrderDetailDrawer
          orderId={drawerOrderId}
          branch={branch}
          token={token}
          staffOptions={data?.staffOptions ?? []}
          onClose={() => setDrawerOrderId(null)}
          onMutated={() => void fetchOrders(true)}
          onExpired={onExpired}
          onOpenModule={onOpenModule}
        />
      )}
    </div>
  );
}
