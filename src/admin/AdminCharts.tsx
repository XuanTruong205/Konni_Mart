import { useState } from 'react';
import { money } from '../components';

interface SeriesPoint {
  label: string;
  revenue: number;
  orders: number;
  prevRevenue: number;
}

export function AdminRevenueChart({ series }: { series: SeriesPoint[] }) {
  const [hoverIdx, setHoverIdx] = useState<number | null>(null);
  const points = series.length ? series : [{ label: 'Hôm nay', revenue: 0, orders: 0, prevRevenue: 0 }];
  const maxVal = Math.max(100000, ...points.flatMap(p => [p.revenue, p.prevRevenue]));
  const stepX = points.length > 1 ? 660 / (points.length - 1) : 0;
  const x = (i: number) => 58 + i * stepX;
  const y = (val: number) => 206 - Math.round((val / maxVal) * 172);

  const curPath = points.map((p, i) => `${i === 0 ? 'M' : 'L'}${x(i)},${y(p.revenue)}`).join(' ');
  const prevPath = points.map((p, i) => `${i === 0 ? 'M' : 'L'}${x(i)},${y(p.prevRevenue)}`).join(' ');

  return (
    <div className="ap-chart" onMouseLeave={() => setHoverIdx(null)}>
      <svg viewBox="0 0 760 250" role="img" aria-label="Biểu đồ doanh thu đơn hoàn tất">
        <defs>
          <linearGradient id="ap-rev-grad" x1="0" y1="0" x2="0" y2="1">
            <stop offset="0%" stopColor="#c8102e" stopOpacity="0.18" />
            <stop offset="100%" stopColor="#c8102e" stopOpacity="0" />
          </linearGradient>
        </defs>
        {[0, 0.33, 0.66, 1].map((ratio, idx) => {
          const val = Math.round(maxVal * ratio);
          const py = y(val);
          const label = val >= 1000000 ? `${(val / 1000000).toFixed(1)}tr` : `${Math.round(val / 1000)}k`;
          return (
            <g key={idx}>
              <line x1="58" x2="728" y1={py} y2={py} stroke="#eee3e7" />
              <text x="4" y={py + 4} fill="#8a7a80" fontSize="11">{label}</text>
            </g>
          );
        })}
        {points.length > 1 && <path d={`${curPath} L${x(points.length - 1)},206 L58,206 Z`} fill="url(#ap-rev-grad)" />}
        {points.length > 1 && <path d={prevPath} fill="none" stroke="#cfc2c7" strokeWidth="2" strokeDasharray="5 5" />}
        {points.length > 1 && <path d={curPath} fill="none" stroke="#c8102e" strokeWidth="3" strokeLinecap="round" strokeLinejoin="round" />}
        {points.map((p, i) => (
          <g key={i} onMouseEnter={() => setHoverIdx(i)} onClick={() => setHoverIdx(i)}>
            <circle cx={x(i)} cy={y(p.revenue)} r="14" fill="transparent" />
            {(i === hoverIdx || i === points.length - 1) && (
              <circle cx={x(i)} cy={y(p.revenue)} r="5" fill="#c8102e" stroke="#fff" strokeWidth="2.5" />
            )}
          </g>
        ))}
        {points.map((p, i) => {
          if (points.length > 8 && i % 3 !== 0 && i !== points.length - 1) return null;
          return (
            <text key={`lbl-${i}`} x={x(i)} y="236" textAnchor={i === 0 ? 'start' : i === points.length - 1 ? 'end' : 'middle'} fill="#8a7a80" fontSize="11">
              {p.label}
            </text>
          );
        })}
        {hoverIdx !== null && (
          <g transform={`translate(${Math.min(Math.max(58, x(hoverIdx) - 70), 580)},${Math.max(8, y(points[hoverIdx].revenue) - 54)})`}>
            <rect width="150" height="44" rx="7" fill="#2d2528" />
            <text x="10" y="17" fill="#f8e8eb" fontSize="10">{points[hoverIdx].label} · {points[hoverIdx].orders} đơn</text>
            <text x="10" y="34" fill="#fff" fontSize="12" fontWeight="700">{money(points[hoverIdx].revenue)}</text>
          </g>
        )}
      </svg>
      <div className="ap-chart-legend">
        <span><i />Kỳ hiện tại (hoàn tất)</span>
        <span><i className="old" />Kỳ trước</span>
      </div>
    </div>
  );
}

export function AdminCategoryBars({ items }: { items: { id: string; name: string; revenue: number; qty: number }[] }) {
  const maxRev = Math.max(1, ...items.map(i => i.revenue));
  if (!items.length) return <p style={{ fontSize: 13, color: 'var(--text-secondary)' }}>Chưa có dữ liệu bán hàng.</p>;
  return (
    <div className="ap-bars">
      {items.map(item => (
        <div className="ap-bar-row" key={item.id}>
          <span>{item.name}</span>
          <div className="ap-bar-track"><b style={{ width: `${Math.round((item.revenue / maxRev) * 100)}%` }} /></div>
          <strong style={{ textAlign: 'right' }}>{money(item.revenue)}</strong>
        </div>
      ))}
    </div>
  );
}
