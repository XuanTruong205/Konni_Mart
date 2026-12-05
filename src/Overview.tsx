import React, { useEffect, useMemo, useRef, useState } from 'react';
import { OverviewRows } from './OverviewRows';
import {
  downloadExcelCsv,
  formatAdminCell,
  formatMoneyVnd,
  getStatusTone,
  vocabulary,
} from './admin-format';
import './overview.css';

export interface SidebarCounts {
  orders?: number;
  lowStock?: number;
  approvals?: number;
}

interface OrderRow {
  id: string;
  order_status: string;
  fulfillment_status?: string;
  payment_method?: string;
  agreed_payable_vnd: number;
}

interface Snapshot {
  daily: { date: string; value: number }[];
  previous: number[];
  recent: OrderRow[];
  deliveries?: OrderRow[];
  channels?: { source: string; value: number }[];
  top: { product_id: string; name: string; qty: number }[];
  orders: number;
  pending: number;
  picking: number;
  delivering: number;
  low: number;
  approvals: number;
  overdue: number;
  waiting: number;
}

type DatePreset = '7d' | 'today' | '30d' | 'month' | 'all' | 'custom';

const numberFmt = new Intl.NumberFormat('vi-VN');
const compactVnd = (val: number) => {
  if (val === 0) return '0 ₫';
  if (val >= 1_000_000) {
    const tr = val / 1_000_000;
    return (
      tr.toLocaleString('vi-VN', { maximumFractionDigits: 1 }) + ' tr'
    );
  }
  if (val >= 1_000) {
    return Math.round(val / 1_000).toLocaleString('vi-VN') + ' k';
  }
  return numberFmt.format(val) + ' ₫';
};

const searchKey = (text: string) =>
  text
    .toLocaleLowerCase('vi')
    .normalize('NFD')
    .replace(/\p{M}/gu, '')
    .replace(/đ/g, 'd');

const shortDate = (iso: string) => iso.slice(8, 10) + '/' + iso.slice(5, 7);
const fullVnDate = (iso: string) =>
  `${iso.slice(8, 10)}/${iso.slice(5, 7)}/${iso.slice(0, 4)}`;

function todayVnIso(): string {
  const parts = new Intl.DateTimeFormat('en-CA', {
    timeZone: 'Asia/Ho_Chi_Minh',
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
  }).formatToParts(new Date());
  const get = (t: string) => parts.find((p) => p.type === t)?.value ?? '01';
  return `${get('year')}-${get('month')}-${get('day')}`;
}

function shiftIsoDate(iso: string, deltaDays: number): string {
  const [y, m, d] = iso.split('-').map(Number);
  const dt = new Date(Date.UTC(y, m - 1, d + deltaDays));
  return dt.toISOString().slice(0, 10);
}

/* Crisp Monoline Icons Matching MLD */
function MldIcon({
  name,
  className = 'mld-svg',
}: {
  name:
    | 'search'
    | 'calendar'
    | 'chevron-down'
    | 'check'
    | 'arrow-up-right'
    | 'plus'
    | 'inbox-cal'
    | 'dollar-doc'
    | 'shield-return'
    | 'heart-stock'
    | 'wallet'
    | 'orders-cal'
    | 'truck'
    | 'box-open'
    | 'clock-order'
    | 'layers-low'
    | 'trend'
    | 'spline'
    | 'eye'
    | 'tray'
    | 'refresh'
    | 'check-circle';
  className?: string;
}) {
  switch (name) {
    case 'search':
      return (
        <svg className={className} viewBox="0 0 24 24" aria-hidden="true">
          <circle cx="11" cy="11" r="6.8" />
          <line x1="16.2" y1="16.2" x2="20.5" y2="20.5" />
        </svg>
      );
    case 'calendar':
      return (
        <svg className={className} viewBox="0 0 24 24" aria-hidden="true">
          <rect x="3.5" y="5" width="17" height="15.5" rx="2.4" />
          <line x1="3.5" y1="9.5" x2="20.5" y2="9.5" />
          <line x1="8" y1="3.2" x2="8" y2="6.5" />
          <line x1="16" y1="3.2" x2="16" y2="6.5" />
        </svg>
      );
    case 'chevron-down':
      return (
        <svg className={className} viewBox="0 0 24 24" aria-hidden="true">
          <polyline points="6 9 12 15 18 9" />
        </svg>
      );
    case 'check':
      return (
        <svg className={className} viewBox="0 0 24 24" aria-hidden="true">
          <polyline points="5 12.5 9.5 17 19 7.5" />
        </svg>
      );
    case 'arrow-up-right':
      return (
        <svg className={className} viewBox="0 0 24 24" aria-hidden="true">
          <line x1="7" y1="17" x2="17" y2="7" />
          <polyline points="8.5 7 17 7 17 15.5" />
        </svg>
      );
    case 'plus':
      return (
        <svg className={className} viewBox="0 0 24 24" aria-hidden="true">
          <line x1="12" y1="5" x2="12" y2="19" />
          <line x1="5" y1="12" x2="19" y2="12" />
        </svg>
      );
    case 'inbox-cal':
      return (
        <svg className={className} viewBox="0 0 24 24" aria-hidden="true">
          <rect x="3.5" y="4.5" width="17" height="16" rx="2.6" />
          <line x1="3.5" y1="9.5" x2="20.5" y2="9.5" />
          <line x1="8" y1="3" x2="8" y2="6" />
          <line x1="16" y1="3" x2="16" y2="6" />
        </svg>
      );
    case 'dollar-doc':
      return (
        <svg className={className} viewBox="0 0 24 24" aria-hidden="true">
          <rect x="4.5" y="3.5" width="15" height="17" rx="2.4" />
          <path d="M14.2 9.5c0-1.1-1-1.9-2.2-1.9s-2.2.8-2.2 1.8c0 2.1 4.4 1.4 4.4 3.6 0 1.1-1 1.9-2.2 1.9s-2.2-.8-2.2-1.9" />
          <line x1="12" y1="6.4" x2="12" y2="16.2" />
        </svg>
      );
    case 'shield-return':
      return (
        <svg className={className} viewBox="0 0 24 24" aria-hidden="true">
          <path d="M12 3.5 4.5 7v5.2c0 4.6 3.2 7.6 7.5 8.8 4.3-1.2 7.5-4.2 7.5-8.8V7L12 3.5Z" />
          <polyline points="9.2 12.2 11.2 14.2 15 10.2" />
        </svg>
      );
    case 'heart-stock':
      return (
        <svg className={className} viewBox="0 0 24 24" aria-hidden="true">
          <path d="M12 20s-7-4.4-7-9.7A4.2 4.2 0 0 1 9.2 6c1.3 0 2.2.6 2.8 1.5.6-.9 1.5-1.5 2.8-1.5A4.2 4.2 0 0 1 19 10.3C19 15.6 12 20 12 20Z" />
        </svg>
      );
    case 'wallet':
      return (
        <svg className={className} viewBox="0 0 24 24" aria-hidden="true">
          <rect x="3.5" y="5.5" width="17" height="13.5" rx="2.5" />
          <path d="M15 12.2h5.5" />
          <circle cx="15.2" cy="12.2" r="1" />
          <path d="M6.5 5.5V4.8A1.8 1.8 0 0 1 8.3 3h8.4" />
        </svg>
      );
    case 'orders-cal':
      return (
        <svg className={className} viewBox="0 0 24 24" aria-hidden="true">
          <rect x="4" y="4.5" width="16" height="15.5" rx="2.4" />
          <line x1="4" y1="9.2" x2="20" y2="9.2" />
          <line x1="8.2" y1="3" x2="8.2" y2="6" />
          <line x1="15.8" y1="3" x2="15.8" y2="6" />
          <circle cx="12" cy="14.5" r="1.4" />
        </svg>
      );
    case 'truck':
      return (
        <svg className={className} viewBox="0 0 24 24" aria-hidden="true">
          <rect x="2.8" y="6" width="11.5" height="10" rx="1.6" />
          <path d="M14.3 9h3.6l2.8 3.2V16h-6.4V9Z" />
          <circle cx="7" cy="17.5" r="1.8" />
          <circle cx="17.5" cy="17.5" r="1.8" />
        </svg>
      );
    case 'box-open':
      return (
        <svg className={className} viewBox="0 0 24 24" aria-hidden="true">
          <path d="M12 3.5 4 7.5v9l8 4 8-4v-9l-8-4Z" />
          <path d="m4 7.5 8 4 8-4" />
          <line x1="12" y1="11.5" x2="12" y2="20.5" />
        </svg>
      );
    case 'clock-order':
      return (
        <svg className={className} viewBox="0 0 24 24" aria-hidden="true">
          <path d="M4.5 5.5A2 2 0 0 1 6.5 3.5h11a2 2 0 0 1 2 2v13a2 2 0 0 1-2 2h-11a2 2 0 0 1-2-2v-13Z" />
          <line x1="8" y1="8.5" x2="16" y2="8.5" />
          <line x1="8" y1="12.5" x2="14" y2="12.5" />
          <line x1="8" y1="16.5" x2="11.5" y2="16.5" />
        </svg>
      );
    case 'layers-low':
      return (
        <svg className={className} viewBox="0 0 24 24" aria-hidden="true">
          <circle cx="12" cy="9.5" r="5" />
          <path d="M9.5 14 8 20.5l4-2.2 4 2.2-1.5-6.5" />
        </svg>
      );
    case 'trend':
      return (
        <svg className={className} viewBox="0 0 24 24" aria-hidden="true">
          <polyline points="4 16 9.5 10.5 13.5 14.5 20 8" />
          <polyline points="15 8 20 8 20 13" />
        </svg>
      );
    case 'spline':
      return (
        <svg className={className} viewBox="0 0 24 24" aria-hidden="true">
          <path d="M4 17c3.5 0 4.5-10 8-10s4.5 8 8 8" />
          <circle cx="4" cy="17" r="1.5" />
          <circle cx="12" cy="7" r="1.5" />
          <circle cx="20" cy="15" r="1.5" />
        </svg>
      );
    case 'eye':
      return (
        <svg className={className} viewBox="0 0 24 24" aria-hidden="true">
          <path d="M2.5 12S6 6.2 12 6.2 21.5 12 21.5 12 18 17.8 12 17.8 2.5 12 2.5 12Z" />
          <circle cx="12" cy="12" r="2.6" />
        </svg>
      );
    case 'tray':
      return (
        <svg className={className} viewBox="0 0 24 24" aria-hidden="true">
          <path d="M4 13.5 6.2 5.8A2 2 0 0 1 8.1 4.4h7.8a2 2 0 0 1 1.9 1.4L20 13.5" />
          <path d="M4 13.5h4.8a3.2 3.2 0 0 0 6.4 0H20v4.2a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2v-4.2Z" />
        </svg>
      );
    case 'refresh':
      return (
        <svg className={className} viewBox="0 0 24 24" aria-hidden="true">
          <path d="M20 11a8 8 0 1 0 2 5.3" />
          <polyline points="20 4 20 11 13 11" />
        </svg>
      );
    case 'check-circle':
      return (
        <svg className={className} viewBox="0 0 24 24" aria-hidden="true">
          <circle cx="12" cy="12" r="8.5" />
          <polyline points="8.5 12.3 11 14.8 15.8 9.8" />
        </svg>
      );
  }
}

function buildSmoothSvgPath(points: { x: number; y: number }[]): string {
  if (!points.length) return '';
  if (points.length === 1) return `M ${points[0].x} ${points[0].y}`;
  let d = `M ${points[0].x.toFixed(1)} ${points[0].y.toFixed(1)}`;
  for (let i = 0; i < points.length - 1; i++) {
    const p0 = points[i];
    const p1 = points[i + 1];
    const midX = ((p0.x + p1.x) / 2).toFixed(1);
    d += ` C ${midX} ${p0.y.toFixed(1)}, ${midX} ${p1.y.toFixed(1)}, ${p1.x.toFixed(1)} ${p1.y.toFixed(1)}`;
  }
  return d;
}

function OrdersTable({
  orders,
  delivery = false,
  onOpenOrders,
}: {
  orders?: OrderRow[];
  delivery?: boolean;
  onOpenOrders: () => void;
}) {
  if (!orders?.length) {
    return (
      <div className="empty-state">
        {orders
          ? delivery
            ? 'Chưa có đơn đang xử lý hẹn giao hôm nay.'
            : 'Chi nhánh chưa có đơn hàng trong phạm vi lọc.'
          : 'Đang tải danh sách đơn hàng…'}
      </div>
    );
  }

  return (
    <div className="table-scroll">
      <table>
        <thead>
          <tr>
            <th scope="col">Mã đơn</th>
            {delivery && <th scope="col">Thanh toán</th>}
            <th scope="col">Trạng thái</th>
            <th scope="col" className="numeric">
              Giá trị đặt
            </th>
          </tr>
        </thead>
        <tbody>
          {orders.map((order) => {
            const effectiveStatus =
              order.order_status === 'confirmed'
                ? order.fulfillment_status || order.order_status
                : order.order_status;
            const tone =
              getStatusTone('fulfillment_status', effectiveStatus) ??
              getStatusTone('order_status', order.order_status) ??
              'neutral';
            const statusText =
              vocabulary[effectiveStatus] ??
              vocabulary[order.order_status] ??
              effectiveStatus;

            return (
              <tr key={order.id} className="clickable-row" onClick={onOpenOrders}>
                <td>
                  <span className="code-cell">{order.id}</span>
                </td>
                {delivery && (
                  <td>{formatAdminCell('provider', order.payment_method ?? '')}</td>
                )}
                <td>
                  <span className={`status-pill ${tone}`}>{statusText}</span>
                </td>
                <td className="numeric">
                  <strong>
                    {formatMoneyVnd(Number(order.agreed_payable_vnd || 0))}
                  </strong>
                </td>
              </tr>
            );
          })}
        </tbody>
      </table>
    </div>
  );
}

function MldReceiptsChart({
  daily,
  previous,
  smooth,
  showNumbers,
}: {
  daily: { date: string; value: number }[];
  previous: number[];
  smooth: boolean;
  showNumbers: boolean;
}) {
  const [activeDate, setActiveDate] = useState<string>();

  if (!daily.length) {
    return <div className="empty-state">Chưa có dữ liệu theo ngày trong khoảng đã chọn.</div>;
  }

  const peak = Math.max(0, ...daily.map((d) => d.value), ...previous);
  const scaleTop = peak > 0 ? Math.ceil(peak / 4) * 4 : 5_000_000;
  const stepValue = scaleTop / 4;

  const leftPad = 62;
  const rightEdge = 716;
  const plotW = rightEdge - leftPad;
  const baseLineY = 196;
  const plotH = 158;

  const x = (idx: number) =>
    daily.length === 1
      ? leftPad + plotW / 2
      : leftPad + (idx * plotW) / (daily.length - 1);

  const y = (val: number) =>
    baseLineY - (Math.max(0, val) * plotH) / Math.max(1, scaleTop);

  const curPts = daily.map((d, idx) => ({ x: x(idx), y: y(d.value) }));
  const prevPts = daily.map((_, idx) => ({
    x: x(idx),
    y: y(previous[idx] ?? 0),
  }));

  const curPath = smooth
    ? buildSmoothSvgPath(curPts)
    : 'M ' + curPts.map((p) => `${p.x.toFixed(1)} ${p.y.toFixed(1)}`).join(' L ');

  const prevPath = smooth
    ? buildSmoothSvgPath(prevPts)
    : 'M ' + prevPts.map((p) => `${p.x.toFixed(1)} ${p.y.toFixed(1)}`).join(' L ');

  const areaPath =
    curPts.length > 1
      ? `${curPath} L ${curPts[curPts.length - 1].x.toFixed(1)} ${baseLineY} L ${curPts[0].x.toFixed(1)} ${baseLineY} Z`
      : '';

  const labelStep = Math.max(1, Math.ceil(daily.length / 7));
  const requestedIdx = daily.findIndex((d) => d.date === activeDate);
  const activeIndex = requestedIdx < 0 ? daily.length - 1 : requestedIdx;
  const selected = daily[activeIndex];
  const selectedPrior = previous[activeIndex] ?? 0;

  return (
    <>
      <div className="mld-chart-stage">
        <svg viewBox="0 0 740 228" aria-hidden="true">
          <defs>
            <linearGradient id="mldAreaGrad" x1="0" y1="0" x2="0" y2="1">
              <stop offset="0%" stopColor="var(--brand)" stopOpacity="0.16" />
              <stop offset="100%" stopColor="var(--brand)" stopOpacity="0.0" />
            </linearGradient>
          </defs>

          {[0, 1, 2, 3, 4].map((stepIdx) => {
            const val = stepIdx * stepValue;
            const gy = y(val);
            return (
              <g key={stepIdx}>
                <line
                  className={stepIdx === 0 ? 'mld-axis-line' : 'mld-grid-line'}
                  x1={leftPad}
                  x2={rightEdge}
                  y1={gy}
                  y2={gy}
                />
                <text x={leftPad - 12} y={gy + 4} textAnchor="end">
                  {compactVnd(val)}
                </text>
              </g>
            );
          })}

          {peak > 0 && areaPath && <path d={areaPath} fill="url(#mldAreaGrad)" />}
          {prevPts.length > 1 && <path className="mld-prev-path" d={prevPath} />}
          <path className="mld-cur-path" d={curPath} />

          <line
            className="mld-hover-guide"
            x1={x(activeIndex)}
            x2={x(activeIndex)}
            y1={28}
            y2={baseLineY}
          />

          {daily.map((d, idx) => {
            const cx = x(idx);
            const cy = y(d.value);
            const isSelected = idx === activeIndex;
            const showDate =
              daily.length <= 7 ||
              (idx % labelStep === 0 && daily.length - idx > 2) ||
              idx === daily.length - 1;

            return (
              <g key={d.date}>
                {showDate && (
                  <text
                    className={isSelected ? 'mld-date-active' : undefined}
                    x={cx}
                    y={218}
                    textAnchor="middle"
                  >
                    {shortDate(d.date)}
                  </text>
                )}
                <circle
                  className={isSelected ? 'mld-dot is-active' : 'mld-dot'}
                  cx={cx}
                  cy={cy}
                  r={isSelected ? 5 : daily.length > 12 ? 2.5 : 3.5}
                />
                {showNumbers && (d.value > 0 || isSelected) && (
                  <text
                    className="mld-value-tag"
                    x={cx}
                    y={Math.max(20, cy - 10)}
                    textAnchor="middle"
                  >
                    {compactVnd(d.value)}
                  </text>
                )}
                <rect
                  className="mld-hit-col"
                  x={cx - Math.max(14, plotW / Math.max(2, daily.length * 2))}
                  y={20}
                  width={Math.max(28, plotW / Math.max(1, daily.length))}
                  height={190}
                  onPointerEnter={(e) => {
                    if (e.pointerType === 'mouse') setActiveDate(d.date);
                  }}
                  onClick={() => setActiveDate(d.date)}
                />
              </g>
            );
          })}
        </svg>
      </div>

      <div className="mld-chart-footer">
        <span>
          Ngày đang chọn: <strong>{fullVnDate(selected.date)}</strong>
        </span>
        <span>
          Thực thu: <strong>{formatMoneyVnd(selected.value)}</strong>
        </span>
        <span>
          Cùng kỳ trước: <strong>{formatMoneyVnd(selectedPrior)}</strong>
        </span>
      </div>

      {showNumbers && (
        <div className="table-scroll mld-chart-table">
          <table>
            <thead>
              <tr>
                <th scope="col">Ngày</th>
                <th scope="col" className="numeric">
                  Thực thu kỳ này
                </th>
                <th scope="col" className="numeric">
                  Kỳ trước
                </th>
              </tr>
            </thead>
            <tbody>
              {daily.map((d, idx) => (
                <tr key={d.date}>
                  <td>{fullVnDate(d.date)}</td>
                  <td className="numeric">{formatMoneyVnd(d.value)}</td>
                  <td className="numeric">{formatMoneyVnd(previous[idx] ?? 0)}</td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}
    </>
  );
}

export function Overview({
  token,
  branch,
  branches = [branch],
  onBranchChange,
  open,
  onExpired,
  onCounts,
}: {
  token: string;
  branch: string;
  branches?: string[];
  onBranchChange?: (nextBranch: string) => void;
  open: (name: string) => void;
  onExpired: () => void;
  onCounts?: (counts: SidebarCounts) => void;
}) {
  const todayIso = useMemo(() => todayVnIso(), []);
  const sevenAgoIso = useMemo(() => shiftIsoDate(todayIso, -6), [todayIso]);
  const thirtyAgoIso = useMemo(() => shiftIsoDate(todayIso, -29), [todayIso]);
  const monthStartIso = useMemo(() => todayIso.slice(0, 8) + '01', [todayIso]);

  const [preset, setPreset] = useState<DatePreset>('7d');
  const [popoverOpen, setPopoverOpen] = useState(false);
  const [customFrom, setCustomFrom] = useState(sevenAgoIso);
  const [customTo, setCustomTo] = useState(todayIso);
  const [appliedRange, setAppliedRange] = useState<{ from: string; to: string }>({
    from: sevenAgoIso,
    to: todayIso,
  });

  const [query, setQuery] = useState('');
  const [smoothChart, setSmoothChart] = useState(true);
  const [showNumbers, setShowNumbers] = useState(false);

  const [snapshot, setSnapshot] = useState<Snapshot>();
  const [updatedAt, setUpdatedAt] = useState('');
  const [error, setError] = useState('');
  const [refresh, setRefresh] = useState(0);

  const dateBoxRef = useRef<HTMLDivElement>(null);
  const chartSectionRef = useRef<HTMLElement>(null);

  const apiDays: 7 | 30 = preset === '7d' ? 7 : 30;

  useEffect(() => {
    function handleOutside(event: MouseEvent) {
      if (
        popoverOpen &&
        dateBoxRef.current &&
        !dateBoxRef.current.contains(event.target as Node)
      ) {
        setPopoverOpen(false);
      }
    }
    function handleEsc(event: KeyboardEvent) {
      if (event.key === 'Escape') setPopoverOpen(false);
    }
    document.addEventListener('mousedown', handleOutside);
    window.addEventListener('keydown', handleEsc);
    return () => {
      document.removeEventListener('mousedown', handleOutside);
      window.removeEventListener('keydown', handleEsc);
    };
  }, [popoverOpen]);

  useEffect(() => {
    const controller = new AbortController();
    let timer: number;

    async function update() {
      try {
        const params = new URLSearchParams({
          branch_id: branch,
          days: String(apiDays),
        });
        const response = await fetch('/api/v1/admin/overview?' + params, {
          headers: { Authorization: 'Bearer ' + token },
          signal: controller.signal,
        });
        if (controller.signal.aborted) return;
        if (response.status === 401) {
          onExpired();
          return;
        }
        if (!response.ok) {
          throw new Error(
            response.status === 403
              ? 'Bạn chưa có quyền xem báo cáo chi nhánh.'
              : 'Chưa đồng bộ được số liệu tổng quan.'
          );
        }
        const data: Snapshot = await response.json();
        if (controller.signal.aborted) return;
        setSnapshot(data);
        onCounts?.({
          orders: Number(data.pending || 0) + Number(data.overdue || 0),
          lowStock: Number(data.low || 0),
          approvals: Number(data.approvals || 0),
        });
        setUpdatedAt(
          new Intl.DateTimeFormat('vi-VN', {
            timeZone: 'Asia/Ho_Chi_Minh',
            hour: '2-digit',
            minute: '2-digit',
          }).format(new Date())
        );
        setError('');
      } catch (err) {
        if (!controller.signal.aborted) {
          setError(
            err instanceof Error ? err.message : 'Chưa cập nhật được báo cáo.'
          );
        }
      } finally {
        if (!controller.signal.aborted) {
          timer = window.setTimeout(update, 15_000);
        }
      }
    }

    void update();
    return () => {
      controller.abort();
      window.clearTimeout(timer);
    };
  }, [token, branch, apiDays, refresh, onExpired, onCounts]);

  function choosePreset(next: Exclude<DatePreset, 'custom'>) {
    setPreset(next);
    if (next === '7d') setAppliedRange({ from: sevenAgoIso, to: todayIso });
    else if (next === 'today') setAppliedRange({ from: todayIso, to: todayIso });
    else if (next === '30d') setAppliedRange({ from: thirtyAgoIso, to: todayIso });
    else if (next === 'month') setAppliedRange({ from: monthStartIso, to: todayIso });
    else if (next === 'all') setAppliedRange({ from: thirtyAgoIso, to: todayIso });
    setPopoverOpen(false);
  }

  function applyCustomDates() {
    const start = customFrom <= customTo ? customFrom : customTo;
    const end = customFrom <= customTo ? customTo : customFrom;
    setCustomFrom(start);
    setCustomTo(end);
    setPreset('custom');
    setAppliedRange({ from: start, to: end });
    setPopoverOpen(false);
  }

  const { filteredDaily, filteredPrev } = useMemo(() => {
    const rawDaily = (snapshot?.daily ?? []).map((d) => ({
      date: d.date,
      value: Number(d.value || 0),
    }));
    const rawPrev = (snapshot?.previous ?? []).map((v) => Number(v || 0));
    if (!rawDaily.length) return { filteredDaily: [], filteredPrev: [] };

    if (preset === '7d' || preset === '30d' || preset === 'all') {
      return { filteredDaily: rawDaily, filteredPrev: rawPrev };
    }

    const dOut: { date: string; value: number }[] = [];
    const pOut: number[] = [];
    rawDaily.forEach((entry, idx) => {
      if (entry.date >= appliedRange.from && entry.date <= appliedRange.to) {
        dOut.push(entry);
        pOut.push(rawPrev[idx] ?? 0);
      }
    });

    if (!dOut.length) {
      return {
        filteredDaily: rawDaily.slice(-1),
        filteredPrev: rawPrev.slice(-1),
      };
    }
    return { filteredDaily: dOut, filteredPrev: pOut };
  }, [snapshot, preset, appliedRange]);

  const totalRevenue = filteredDaily.reduce((s, d) => s + d.value, 0);
  const avgDaily = Math.round(totalRevenue / Math.max(1, filteredDaily.length));

  const rangeStartDisplay = filteredDaily.length
    ? fullVnDate(filteredDaily[0].date)
    : fullVnDate(appliedRange.from);
  const rangeEndDisplay = filteredDaily.length
    ? fullVnDate(filteredDaily[filteredDaily.length - 1].date)
    : fullVnDate(appliedRange.to);

  const branchName = branch === 'konni-main' ? 'Konni Mart Cam Ranh' : branch;

  const term = searchKey(query.trim());
  const searchResults =
    term && snapshot
      ? [
          ...[
            ...new Map(
              [...snapshot.recent, ...(snapshot.deliveries ?? [])].map((o) => [
                o.id,
                o,
              ])
            ).values(),
          ].map((order) => ({
            id: order.id,
            label: order.id,
            context: 'Đơn hàng',
            page: 'Đơn hàng',
          })),
          ...snapshot.top.map((product) => ({
            id: product.product_id,
            label: product.name,
            context: 'Sản phẩm bán chạy',
            page: 'Sản phẩm & Ngành hàng',
          })),
        ]
          .filter((item) => searchKey(item.label).includes(term))
          .slice(0, 6)
      : [];

  const pending = Number(snapshot?.pending ?? 0);
  const waiting = Number(snapshot?.waiting ?? 0);
  const approvals = Number(snapshot?.approvals ?? 0);
  const low = Number(snapshot?.low ?? 0);
  const overdue = Number(snapshot?.overdue ?? 0);
  const picking = Number(snapshot?.picking ?? 0);
  const delivering = Number(snapshot?.delivering ?? 0);

  const actionStrip = [
    {
      title: 'Đơn chờ tiếp nhận',
      subtitle:
        snapshot === undefined
          ? 'Đang tải…'
          : pending > 0
            ? `${numberFmt.format(pending)} đơn cần xác nhận`
            : 'Không có đơn cần xử lý',
      tone: 'blue',
      icon: 'inbox-cal' as const,
      page: '/orders?oms_tab=pending',
    },
    {
      title: 'Chờ khách xác nhận',
      subtitle:
        snapshot === undefined
          ? 'Đang tải…'
          : waiting > 0
            ? `${numberFmt.format(waiting)} đơn chờ phản hồi`
            : 'Đã xác nhận đủ',
      tone: 'amber',
      icon: 'dollar-doc' as const,
      page: '/orders?oms_tab=awaiting_customer',
    },
    {
      title: 'Đổi trả chờ duyệt',
      subtitle:
        snapshot === undefined
          ? 'Đang tải…'
          : approvals > 0
            ? `${numberFmt.format(approvals)} yêu cầu chờ duyệt`
            : 'Không có yêu cầu chờ duyệt',
      tone: 'purple',
      icon: 'shield-return' as const,
      page: 'Khiếu nại & Đổi trả',
    },
    {
      title: 'Sản phẩm sắp hết',
      subtitle:
        snapshot === undefined
          ? 'Đang tải…'
          : low > 0
            ? `${numberFmt.format(low)} SKU chạm ngưỡng tồn`
            : 'Tồn kho trên ngưỡng cảnh báo',
      tone: 'emerald',
      icon: 'heart-stock' as const,
      page: 'Sản phẩm & Ngành hàng',
    },
  ];

  const metricCards = [
    {
      label: 'Thực thu trong kỳ',
      value: snapshot ? formatMoneyVnd(totalRevenue) : '—',
      note: `${filteredDaily.filter((d) => d.value > 0).length} ngày phát sinh thu`,
      cta: 'Xem giao dịch',
      icon: 'wallet' as const,
      page: '/finance/cod-reconciliation?tab=payments',
      highlight: true,
    },
    {
      label: 'Đơn hàng trong kỳ',
      value: snapshot ? numberFmt.format(snapshot.orders) : '—',
      note:
        snapshot && snapshot.orders > 0
          ? 'Theo ngày tạo đơn'
          : 'Chưa có đơn hàng mới',
      cta: 'Xem đơn hàng',
      icon: 'orders-cal' as const,
      page: 'Đơn hàng',
    },
    {
      label: 'Đơn đang giao',
      value: snapshot ? numberFmt.format(delivering) : '—',
      note: `${delivering} đang trên đường giao`,
      cta: 'Xem đơn đang giao',
      icon: 'truck' as const,
      page: '/orders?oms_tab=delivering',
    },
    {
      label: 'Đơn đang soạn',
      value: snapshot ? numberFmt.format(picking) : '—',
      note: `${picking} đang chuẩn bị hàng`,
      cta: 'Xem đơn đang soạn',
      icon: 'box-open' as const,
      page: '/orders?oms_tab=picking',
    },
    {
      label: 'Đơn chờ tiếp nhận',
      value: snapshot ? numberFmt.format(pending) : '—',
      note: `${overdue} đơn quá hạn SLA 10 phút`,
      cta: 'Xem đơn chờ nhận',
      icon: 'clock-order' as const,
      page: '/orders?oms_tab=pending',
    },
    {
      label: 'Sản phẩm dưới mức tồn',
      value: snapshot ? numberFmt.format(low) : '—',
      note: 'Theo ngưỡng đặt hàng bổ sung',
      cta: 'Xem sản phẩm',
      icon: 'layers-low' as const,
      page: 'Sản phẩm & Ngành hàng',
    },
  ];

  const approvalQueue = [
    { label: 'COD quá 10 phút', count: snapshot ? overdue : 0, page: '/orders?oms_ef=sla_overdue' },
    { label: 'Chờ khách xác nhận', count: snapshot ? waiting : 0, page: '/orders?oms_tab=awaiting_customer' },
    {
      label: 'Đổi trả chờ duyệt',
      count: snapshot ? approvals : 0,
      page: 'Khiếu nại & Đổi trả',
    },
    {
      label: 'Sản phẩm sắp hết',
      count: snapshot ? low : 0,
      page: 'Sản phẩm & Ngành hàng',
    },
  ];
  const approvalTotal = approvalQueue.reduce((sum, item) => sum + item.count, 0);

  const channelMap = new Map(
    (snapshot?.channels ?? []).map((c) => [c.source, Number(c.value || 0)])
  );
  const channelPills = [
    {
      key: 'zalo_mini_app',
      label: '1. Zalo Mini App',
      value: channelMap.get('zalo_mini_app') ?? 0,
      tone: 'blue',
    },
    {
      key: 'counter_pos',
      label: '2. Tại quầy POS',
      value: channelMap.get('counter_pos') ?? 0,
      tone: 'green',
    },
    {
      key: 'web',
      label: '3. Website',
      value: channelMap.get('web') ?? 0,
      tone: 'orange',
    },
  ];

  function exportReport() {
    if (!filteredDaily.length) return;
    downloadExcelCsv(
      `bao-cao-thuc-thu-${branch}-${filteredDaily[0].date}.csv`,
      ['STT', 'Ngày', 'Thực thu kỳ này (VND)', 'Thực thu kỳ trước (VND)', 'Chênh lệch (VND)'],
      filteredDaily.map((day, index) => {
        const prevVal = filteredPrev[index] ?? 0;
        return [index + 1, day.date, day.value, prevVal, day.value - prevVal];
      })
    );
  }

  const presetOptions: {
    id: Exclude<DatePreset, 'custom'>;
    title: string;
    subtitle: string;
  }[] = [
    {
      id: '7d',
      title: `7 ngày qua (${shortDate(sevenAgoIso)} - ${shortDate(todayIso)})`,
      subtitle: 'Mặc định tuần vận hành',
    },
    {
      id: 'today',
      title: `Hôm nay (${fullVnDate(todayIso)})`,
      subtitle: 'Thời gian thực trong ngày',
    },
    {
      id: '30d',
      title: `30 ngày qua (${shortDate(thirtyAgoIso)} - ${shortDate(todayIso)})`,
      subtitle: 'Thống kê 1 tháng gần nhất',
    },
    {
      id: 'month',
      title: `Tháng này (Tháng ${todayIso.slice(5, 7)}/${todayIso.slice(0, 4)})`,
      subtitle: 'Toàn bộ chu kỳ tháng',
    },
    {
      id: 'all',
      title: 'Toàn thời gian (Tất cả)',
      subtitle: 'Không giới hạn ngày',
    },
  ];

  return (
    <div className="mld-overview">
      {/* Row 1: Executive Title & Solid Pill Button */}
      <header className="mld-overview-header">
        <div>
          <h1>Tổng quan vận hành</h1>
          <p>Bức tranh vận hành chuỗi cửa hàng và Zalo Mini App</p>
        </div>
        <button
          type="button"
          className="mld-pill-cta"
          onClick={() => {
            if (filteredDaily.length) exportReport();
            else chartSectionRef.current?.scrollIntoView({ behavior: 'smooth' });
          }}
        >
          Xem báo cáo doanh thu
        </button>
      </header>

      {/* Row 2: Unified Rounded Filter Bar + Floating Date Range Popover */}
      <div className="mld-filter-bar">
        <div
          className="mld-search-box"
          onBlur={(e) => {
            if (!e.currentTarget.contains(e.relatedTarget)) setQuery('');
          }}
        >
          <MldIcon name="search" className="mld-search-icon" />
          <input
            type="search"
            aria-label="Tìm đơn hàng, sản phẩm, khách hàng"
            placeholder="Tìm đơn hàng, sản phẩm, khách hàng..."
            value={query}
            onChange={(e) => setQuery(e.target.value)}
            onKeyDown={(e) => {
              if (e.key === 'Escape') setQuery('');
            }}
          />
          {term && (
            <div className="mld-search-dropdown">
              {searchResults.length ? (
                <ul>
                  {searchResults.map((res) => (
                    <li key={res.context + res.id}>
                      <button
                        type="button"
                        onClick={() => {
                          setQuery('');
                          open(res.page);
                        }}
                      >
                        <strong>{res.label}</strong>
                        <span>
                          Mở {res.context.toLocaleLowerCase('vi')}
                          <MldIcon name="arrow-up-right" className="mld-inline-arrow" />
                        </span>
                      </button>
                    </li>
                  ))}
                </ul>
              ) : (
                <p role="status">Không tìm thấy kết quả khớp trong kỳ đang xem.</p>
              )}
            </div>
          )}
        </div>

        <div className="mld-date-anchor" ref={dateBoxRef}>
          <button
            type="button"
            className={
              popoverOpen ? 'mld-date-trigger is-open' : 'mld-date-trigger'
            }
            aria-expanded={popoverOpen}
            onClick={() => setPopoverOpen((openState) => !openState)}
          >
            <span className="mld-date-trigger-text">
              <span>{rangeStartDisplay} -</span>
              <span>{rangeEndDisplay}</span>
            </span>
            <MldIcon
              name="chevron-down"
              className={
                popoverOpen ? 'mld-trigger-chevron is-open' : 'mld-trigger-chevron'
              }
            />
          </button>

          {popoverOpen && (
            <div
              className="mld-date-popover"
              role="dialog"
              aria-label="Khoảng thời gian thống kê"
            >
              <div className="mld-popover-head">
                <MldIcon name="calendar" className="mld-popover-cal" />
                <strong>Khoảng thời gian thống kê</strong>
              </div>

              <div className="mld-preset-list">
                {presetOptions.map((opt) => {
                  const active = preset === opt.id;
                  return (
                    <button
                      type="button"
                      key={opt.id}
                      className={
                        active ? 'mld-preset-btn is-active' : 'mld-preset-btn'
                      }
                      onClick={() => choosePreset(opt.id)}
                    >
                      <span>
                        <strong>{opt.title}</strong>
                        <small>{opt.subtitle}</small>
                      </span>
                      {active && (
                        <MldIcon name="check" className="mld-preset-check" />
                      )}
                    </button>
                  );
                })}
              </div>

              <div className="mld-custom-date">
                <span className="mld-custom-title">Tùy chọn ngày:</span>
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
                  onClick={applyCustomDates}
                >
                  Áp dụng khoảng ngày
                </button>
              </div>
            </div>
          )}
        </div>

        <label className="mld-branch-select">
          <select
            aria-label="Chọn chi nhánh thống kê"
            value={branch}
            onChange={(e) => onBranchChange?.(e.target.value)}
          >
            {branches.map((id) => (
              <option key={id} value={id}>
                {id === 'konni-main' ? `Konni Mart Cam Ranh (${branches.length})` : id}
              </option>
            ))}
          </select>
        </label>
      </div>

      {error && (
        <div className="alert-banner" role="alert">
          <span>{error}</span>
          <button
            type="button"
            className="button sm"
            onClick={() => setRefresh((v) => v + 1)}
          >
            Thử lại
          </button>
        </div>
      )}

      {/* Row 3: "Việc cần xử lý" + 4 Pastel Action Cards */}
      <section className="mld-tasks-section" aria-labelledby="mld-tasks-heading">
        <div className="mld-section-head">
          <div>
            <h2 id="mld-tasks-heading">Việc cần xử lý</h2>
            <p>Các mục đang cần nhân viên kiểm tra hoặc hoàn tất</p>
          </div>
          <div className="mld-section-tools">
            {updatedAt && (
              <span className="mld-live-time">
                <span className="status-dot" aria-hidden="true" />
                Cập nhật {updatedAt}
              </span>
            )}
            <button
              type="button"
              className="mld-outline-pill"
              onClick={() => open('Khách hàng & Hội viên')}
            >
              Khách hàng
            </button>
            <button
              type="button"
              className="mld-solid-pill"
              onClick={() => open('Đơn hàng')}
            >
              <MldIcon name="plus" className="mld-btn-plus" />
              Mở đơn hàng
            </button>
          </div>
        </div>

        <div className="mld-action-cards">
          {actionStrip.map((card) => (
            <button
              type="button"
              key={card.title}
              className="mld-action-card"
              onClick={() => open(card.page)}
            >
              <span className={`mld-pastel-icon tone-${card.tone}`}>
                <MldIcon name={card.icon} />
              </span>
              <span className="mld-action-copy">
                <strong>{card.title}</strong>
                <small>{card.subtitle}</small>
              </span>
              <MldIcon name="arrow-up-right" className="mld-card-arrow" />
            </button>
          ))}
        </div>
      </section>

      {/* Row 4: 3x2 Grid of 6 Metric Cards with Top-Right Tinted Icon Boxes */}
      <section className="mld-metrics-grid" aria-label="Chỉ số vận hành chi nhánh">
        {metricCards.map((m) => (
          <article className="mld-metric-card" key={m.label}>
            <div className="mld-metric-top">
              <h2>{m.label}</h2>
              <span className="mld-metric-iconbox">
                <MldIcon name={m.icon} />
              </span>
            </div>
            <strong
              className={
                m.highlight ? 'mld-metric-val is-accent' : 'mld-metric-val'
              }
            >
              {m.value}
            </strong>
            <div className="mld-metric-foot">
              <small>{m.note}</small>
              <button type="button" onClick={() => open(m.page)}>
                {m.cta}
                <MldIcon name="arrow-up-right" className="mld-inline-arrow" />
              </button>
            </div>
          </article>
        ))}
      </section>

      {/* Row 5: 2:1 Split — "Thực thu theo ngày" & "Trung tâm Tác vụ Cần Duyệt" */}
      <div className="mld-main-split">
        <section className="mld-panel mld-chart-card" ref={chartSectionRef}>
          <div className="mld-chart-header">
            <div>
              <div className="mld-chart-title-line">
                <h2>Thực thu theo ngày</h2>
                <span className="mld-soft-badge">
                  <MldIcon name="trend" className="mld-badge-svg" />
                  Biểu đồ đường chi tiết
                </span>
              </div>
              <p className="mld-chart-sub">
                Đơn vị: VND • Đã thu thực tế theo ngày •{' '}
                <strong>{branchName}</strong>
              </p>
            </div>

            <div className="mld-chart-controls">
              <span className="mld-date-badge">
                <MldIcon name="calendar" className="mld-badge-svg" />
                {rangeStartDisplay} - {rangeEndDisplay}
              </span>
              <button
                type="button"
                className={
                  smoothChart ? 'mld-chip-toggle is-active' : 'mld-chip-toggle'
                }
                aria-pressed={smoothChart}
                onClick={() => setSmoothChart((v) => !v)}
              >
                <MldIcon name="spline" className="mld-badge-svg" />
                {smoothChart ? 'Đường mượt' : 'Đường thẳng'}
              </button>
              <button
                type="button"
                className={
                  showNumbers ? 'mld-chip-toggle is-active' : 'mld-chip-toggle'
                }
                aria-pressed={showNumbers}
                onClick={() => setShowNumbers((v) => !v)}
              >
                <MldIcon name="eye" className="mld-badge-svg" />
                {showNumbers ? 'Ẩn số' : 'Hiện số'}
              </button>
            </div>
          </div>

          <div className="mld-channel-strip">
            <div className="mld-channel-pills">
              <span className="mld-dot-pill tone-brand">
                <i aria-hidden="true" />
                Tổng thực thu: <strong>{formatMoneyVnd(totalRevenue)}</strong>
              </span>
              {channelPills.map((ch) => (
                <span
                  key={ch.key}
                  className={`mld-dot-pill tone-${ch.tone}`}
                >
                  <i aria-hidden="true" />
                  {ch.label}: <strong>{formatMoneyVnd(ch.value)}</strong>
                </span>
              ))}
            </div>
            <span className="mld-avg-note">
              Trung bình: <strong>{formatMoneyVnd(avgDaily)}/ngày</strong>
            </span>
          </div>

          {snapshot ? (
            <MldReceiptsChart
              daily={filteredDaily}
              previous={filteredPrev}
              smooth={smoothChart}
              showNumbers={showNumbers}
            />
          ) : (
            <div className="skeleton-stack">
              <div className="skeleton-line" style={{ height: 190 }} />
            </div>
          )}
        </section>

        <div className="mld-right-stack">
          <section className="mld-panel mld-approval-card">
            <div className="mld-approval-head">
              <div className="mld-approval-title">
                <span className="mld-metric-iconbox">
                  <MldIcon name="tray" />
                </span>
                <div>
                  <h2>Trung tâm Tác vụ Cần Duyệt</h2>
                  <p>Đồng bộ realtime theo quyền &amp; chi nhánh</p>
                </div>
              </div>

              <div className="mld-approval-actions">
                <span className="mld-count-pill">{approvalTotal} mục</span>
                <button
                  type="button"
                  className="mld-icon-btn"
                  aria-label="Làm mới trung tâm tác vụ"
                  onClick={() => setRefresh((v) => v + 1)}
                >
                  <MldIcon name="refresh" />
                </button>
              </div>
            </div>

            <div className="mld-approval-grid">
              {approvalQueue.map((item) => (
                <button
                  type="button"
                  key={item.label}
                  className="mld-queue-box"
                  onClick={() => open(item.page)}
                >
                  <span>{item.label}</span>
                  <b>{snapshot ? item.count : '—'}</b>
                </button>
              ))}
            </div>

            {snapshot && approvalTotal === 0 ? (
              <div className="mld-all-clear">
                <MldIcon name="check-circle" className="mld-clear-icon" />
                <span>Hệ thống hiện không còn tồn đọng cần xử lý gấp.</span>
              </div>
            ) : snapshot && approvalTotal > 0 ? (
              <div className="mld-pending-banner">
                <span>
                  Hiện có <strong>{approvalTotal} mục</strong> cần kiểm tra xử lý tại chi nhánh.
                </span>
              </div>
            ) : null}
          </section>

          <section className="mld-panel">
            <div className="panel-heading">
              <div>
                <h2>Sản phẩm bán chạy</h2>
                <p>Theo số lượng thực giao ròng sau hoàn trả</p>
              </div>
              <button
                type="button"
                className="text-button"
                onClick={() => open('Sản phẩm & Ngành hàng')}
              >
                Xem kho
              </button>
            </div>
            {snapshot?.top.length ? (
              <ol className="mld-top-list">
                {snapshot.top.map((p, idx) => (
                  <li key={p.product_id}>
                    <span className="mld-rank-num">{idx + 1}</span>
                    <span className="mld-rank-name">{p.name}</span>
                    <strong>{numberFmt.format(Number(p.qty || 0))} đv</strong>
                  </li>
                ))}
              </ol>
            ) : (
              <div className="empty-state">
                Chưa có sản phẩm từ đơn hoàn tất trong kỳ.
              </div>
            )}
          </section>
        </div>
      </div>

      {/* Row 6: Operational Tables */}
      <div className="mld-bottom-pair">
        <section className="mld-panel">
          <div className="panel-heading">
            <div>
              <h2>Đơn cần giao hôm nay</h2>
              <p>Đơn có khung giao hôm nay và đang trong luồng xử lý</p>
            </div>
            <button
              type="button"
              className="text-button"
              onClick={() => open('Đơn hàng')}
            >
              Xem tất cả
            </button>
          </div>
          <OrdersTable
            orders={snapshot?.deliveries}
            delivery
            onOpenOrders={() => open('Đơn hàng')}
          />
        </section>

        <section className="mld-panel">
          <div className="panel-heading">
            <div>
              <h2>Đơn hàng gần đây</h2>
              <p>Các đơn đặt mới nhất ghi nhận tại {branchName}</p>
            </div>
            <button
              type="button"
              className="text-button"
              onClick={() => open('Đơn hàng')}
            >
              Xem tất cả
            </button>
          </div>
          <OrdersTable
            orders={snapshot?.recent}
            onOpenOrders={() => open('Đơn hàng')}
          />
        </section>
      </div>

      <div className="mld-feeds-row">
        <OverviewRows
          title="Lô hàng và hạn sử dụng"
          subtitle="Theo dõi tồn lô FEFO"
          path="batches"
          token={token}
          branch={branch}
          open={() => open('Lô hạn dùng & Tồn kho')}
        />
        <OverviewRows
          title="Chăm sóc khách hàng"
          subtitle="Phiếu hỗ trợ & khiếu nại"
          path="tickets"
          token={token}
          branch={branch}
          open={() => open('/crm/returns?tab=tickets')}
        />
        <OverviewRows
          title="Hoạt động gần đây"
          subtitle="Nhật ký thao tác hệ thống"
          path="logs"
          token={token}
          branch={branch}
          open={() => open('/system/staff?tab=audit')}
        />
      </div>
    </div>
  );
}
