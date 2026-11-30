import { useState } from 'react';
import { money } from '../components';

interface SeriesPoint {
  label: string;
  revenue: number;
  orders: number;
  prevRevenue: number;
}

export const DONUT_COLORS = ['#c8102e', '#f97316', '#eab308', '#16a34a', '#3b82f6', '#8b5cf6', '#94a3b8'];

function compactVnd(val: number) {
  if (val >= 1000000) return `${(val / 1000000).toFixed(val >= 10000000 ? 1 : 2)}M`;
  if (val >= 1000) return `${Math.round(val / 1000)}K`;
  return `${val}`;
}

export function MiniSparkline({ values, color }: { values: number[]; color: string }) {
  const pts = values.length >= 2 ? values : [0, 0, 1, 1];
  const max = Math.max(1, ...pts);
  const w = 78;
  const h = 28;
  const step = w / (pts.length - 1);
  const d = pts
    .map((v, i) => `${i === 0 ? 'M' : 'L'}${(i * step).toFixed(1)},${(h - 4 - (v / max) * (h - 8)).toFixed(1)}`)
    .join(' ');
  return (
    <svg width={w} height={h} viewBox={`0 0 ${w} ${h}`} aria-hidden="true" style={{ flex: 'none' }}>
      <path d={d} fill="none" stroke={color} strokeWidth="2.2" strokeLinecap="round" strokeLinejoin="round" />
    </svg>
  );
}

export function AdminRevenueChart({ series }: { series: SeriesPoint[] }) {
  const [hoverIdx, setHoverIdx] = useState<number | null>(null);
  const points = series.length ? series : [{ label: 'Hôm nay', revenue: 0, orders: 0, prevRevenue: 0 }];
  const maxRev = Math.max(100000, ...points.map(p => p.revenue));
  const maxOrders = Math.max(5, ...points.map(p => p.orders));

  const left = 52;
  const right = 710;
  const bottom = 205;
  const top = 22;
  const plotW = right - left;
  const plotH = bottom - top;
  const stepX = points.length > 1 ? plotW / (points.length - 1) : 0;
  const x = (i: number) => (points.length === 1 ? left + plotW / 2 : left + i * stepX);
  const yRev = (val: number) => bottom - Math.round((val / maxRev) * plotH);
  const yOrd = (val: number) => bottom - Math.round((val / maxOrders) * plotH);

  const linePath = points.map((p, i) => `${i === 0 ? 'M' : 'L'}${x(i)},${yRev(p.revenue)}`).join(' ');
  const barW = Math.min(24, Math.max(10, Math.floor(plotW / Math.max(points.length * 2.1, 4))));

  return (
    <div className="ap-chart" onMouseLeave={() => setHoverIdx(null)}>
      <svg viewBox="0 0 760 246" role="img" aria-label="Biểu đồ nhịp doanh thu và đơn hoàn tất">
        {[0, 0.25, 0.5, 0.75, 1].map((r, idx) => {
          const py = Math.round(bottom - r * plotH);
          const revLabel = compactVnd(Math.round(maxRev * r));
          const ordLabel = Math.round(maxOrders * r);
          return (
            <g key={idx}>
              <line x1={left} x2={right} y1={py} y2={py} stroke="#f1e6ea" strokeDasharray={idx === 0 ? undefined : '3 3'} />
              <text x={left - 8} y={py + 4} textAnchor="end" fill="#8b7a80" fontSize="11">{revLabel}</text>
              <text x={right + 8} y={py + 4} textAnchor="start" fill="#8b7a80" fontSize="11">{ordLabel}</text>
            </g>
          );
        })}

        {points.map((p, i) => {
          const barTop = yOrd(p.orders);
          const barH = Math.max(2, bottom - barTop);
          return (
            <rect
              key={`bar-${i}`}
              x={x(i) - barW / 2}
              y={barTop}
              width={barW}
              height={barH}
              rx={4}
              fill={hoverIdx === i ? '#eab0bc' : '#f8dce2'}
            />
          );
        })}

        {points.length > 1 && (
          <path d={linePath} fill="none" stroke="#c8102e" strokeWidth="2.6" strokeLinecap="round" strokeLinejoin="round" />
        )}

        {points.map((p, i) => (
          <g key={`pt-${i}`} onMouseEnter={() => setHoverIdx(i)} onClick={() => setHoverIdx(i)} style={{ cursor: 'pointer' }}>
            <circle cx={x(i)} cy={yRev(p.revenue)} r="14" fill="transparent" />
            <circle
              cx={x(i)}
              cy={yRev(p.revenue)}
              r={hoverIdx === i ? 5.5 : 3.8}
              fill={hoverIdx === i ? '#c8102e' : '#fff'}
              stroke="#c8102e"
              strokeWidth="2.4"
            />
          </g>
        ))}

        {points.map((p, i) => {
          if (points.length > 9 && i % 2 !== 0 && i !== points.length - 1) return null;
          return (
            <text
              key={`lbl-${i}`}
              x={x(i)}
              y="232"
              textAnchor={i === 0 ? 'start' : i === points.length - 1 ? 'end' : 'middle'}
              fill="#8b7a80"
              fontSize="11"
            >
              {p.label}
            </text>
          );
        })}

        {hoverIdx !== null && (
          <g transform={`translate(${Math.min(Math.max(left, x(hoverIdx) - 85), right - 175)},${Math.max(8, yRev(points[hoverIdx].revenue) - 66)})`}>
            <rect width="176" height="58" rx="9" fill="#2d2528" />
            <text x="12" y="18" fill="#f3d8de" fontSize="11">{points[hoverIdx].label}</text>
            <circle cx="16" cy="32" r="3.5" fill="#c8102e" />
            <text x="25" y="35" fill="#fff" fontSize="11">Doanh thu: {money(points[hoverIdx].revenue)}</text>
            <circle cx="16" cy="48" r="3.5" fill="#f6bcc7" />
            <text x="25" y="51" fill="#fff" fontSize="11">Đơn hoàn tất: {points[hoverIdx].orders} đơn</text>
          </g>
        )}
      </svg>
    </div>
  );
}

export function AdminCategoryDonut({ items }: { items: { id: string; name: string; revenue: number; qty: number }[] }) {
  const total = items.reduce((s, i) => s + i.revenue, 0);
  const r = 56;
  const c = 2 * Math.PI * r;
  let offset = 0;

  return (
    <div className="ap-donut-wrap">
      <svg width="160" height="160" viewBox="0 0 160 160" role="img" aria-label="Cơ cấu doanh thu theo danh mục">
        <circle cx="80" cy="80" r={r} fill="none" stroke="#f4eaed" strokeWidth="20" />
        {total > 0 && items.map((item, idx) => {
          if (item.revenue <= 0) return null;
          const len = (item.revenue / total) * c;
          const dash = `${Math.max(0, len - 2)} ${c}`;
          const curOffset = -offset;
          offset += len;
          return (
            <circle
              key={item.id}
              cx="80"
              cy="80"
              r={r}
              fill="none"
              stroke={DONUT_COLORS[idx % DONUT_COLORS.length]}
              strokeWidth="20"
              strokeDasharray={dash}
              strokeDashoffset={curOffset}
              transform="rotate(-90 80 80)"
            />
          );
        })}
        <text x="80" y="76" textAnchor="middle" fill="#2d2528" fontSize="15" fontWeight="700">
          {total > 0 ? `${compactVnd(total)} đ` : '0 đ'}
        </text>
        <text x="80" y="94" textAnchor="middle" fill="#76666c" fontSize="10">
          Tổng doanh thu
        </text>
      </svg>

      <div className="ap-donut-legend">
        {items.slice(0, 7).map((item, idx) => {
          const pct = total > 0 ? ((item.revenue / total) * 100).toFixed(1).replace('.', ',') : '0,0';
          return (
            <div className="ap-donut-row" key={item.id}>
              <span>
                <i style={{ background: DONUT_COLORS[idx % DONUT_COLORS.length] }} />
                {item.name}
              </span>
              <strong>{pct}%</strong>
            </div>
          );
        })}
      </div>
    </div>
  );
}
