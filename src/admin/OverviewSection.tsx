import { useState } from 'react';
import {
  ArrowClockwise,
  ArrowRight,
  CalendarBlank,
  CaretRight,
  CheckCircle,
  ClipboardText,
  Clock,
  Download,
  Megaphone,
  Package,
  PlusCircle,
  ShoppingBagOpen,
  ShoppingCart,
  Storefront,
  Truck,
  Wallet,
  WarningCircle,
} from '@phosphor-icons/react';
import { Image, money } from '../components';
import { statusLabels } from '../OrderDetail';
import { AdminCategoryDonut, AdminRevenueChart, DONUT_COLORS, MiniSparkline } from './AdminCharts';
import { downloadAdminFile } from './adminApi';
import type { AdminScreenId, OverviewData } from './types';

interface Props {
  token: string;
  data: OverviewData | null;
  days: number;
  granularity: 'day' | 'week' | 'month';
  onDaysChange: (d: number) => void;
  onGranularityChange: (g: 'day' | 'week' | 'month') => void;
  onNavigate: (screen: AdminScreenId, filterHint?: string) => void;
  mode: 'overview' | 'tasks';
}

function pctDelta(cur: number, prev: number) {
  if (!prev) return cur > 0 ? '+100%' : '0%';
  const pct = ((cur - prev) / prev) * 100;
  const rounded = Math.abs(pct) >= 10 ? Math.round(pct) : Math.round(pct * 10) / 10;
  return `${pct >= 0 ? '+' : '−'}${Math.abs(rounded).toString().replace('.', ',')}%`;
}

const taskCatMeta = [
  { id: 'all', label: 'Tất cả' },
  { id: 'orders', label: 'Đơn hàng' },
  { id: 'delivery', label: 'Giao hàng' },
  { id: 'inventory', label: 'Tồn kho' },
  { id: 'cod', label: 'Đối soát COD' },
  { id: 'other', label: 'Khác' },
];

export function OverviewSection({
  token,
  data,
  days,
  granularity,
  onDaysChange,
  onGranularityChange,
  onNavigate,
  mode,
}: Props) {
  const [topTab, setTopTab] = useState<'revenue' | 'qty' | 'growth'>('revenue');
  const [compareMode, setCompareMode] = useState<'prev' | 'target'>('prev');
  const [doneTasks, setDoneTasks] = useState<string[]>([]);
  const [taskCat, setTaskCat] = useState('all');
  const [taskPriority, setTaskPriority] = useState('all');

  if (!data) {
    return <div className="ap-panel"><p>Đang tổng hợp số liệu vận hành…</p></div>;
  }

  const f = data.financials;
  const parseTarget = (target: string) => {
    const [screen, hint] = target.split(':');
    onNavigate(screen as AdminScreenId, hint);
  };

  const dailyChecklist = [
    { id: 'pending-check', label: `Xác nhận ${data.statusCounts.pending || 0} đơn hàng mới`, screen: 'orders' as AdminScreenId },
    { id: 'stock-check', label: `Kiểm tra ${data.inventorySummary.lowStockCount + data.inventorySummary.outOfStockCount} SKU tồn thấp / hết hàng`, screen: 'products' as AdminScreenId },
    { id: 'cod-check', label: `Đối soát ${money(f.unreconciledCod)} COD chưa chốt`, screen: 'cod' as AdminScreenId },
  ];
  const completedChecklist = dailyChecklist.filter(t => doneTasks.includes(t.id)).length;
  const checklistPct = Math.round((completedChecklist / dailyChecklist.length) * 100);

  if (mode === 'tasks') {
    const allTasks = data.taskItems || [];
    const filteredTasks = allTasks.filter(t =>
      (taskCat === 'all' || t.category === taskCat) &&
      (taskPriority === 'all' || t.priority === taskPriority),
    );
    const taskCounts: Record<string, number> = { all: allTasks.length };
    for (const t of allTasks) taskCounts[t.category] = (taskCounts[t.category] || 0) + 1;

    const taskBreakdown = taskCatMeta
      .filter(c => c.id !== 'all')
      .map(c => ({ id: c.id, name: c.label, revenue: taskCounts[c.id] || 0, qty: taskCounts[c.id] || 0 }))
      .filter(x => x.qty > 0);

    return (
      <div className="ap-overview-wrap">
        <div className="ap-welcome-row">
          <div>
            <h2 className="ap-welcome-title">
              <ClipboardText size={22} weight="duotone" style={{ color: '#c8102e', verticalAlign: 'middle', marginRight: 6 }} />
              Cần xử lý
            </h2>
            <p className="ap-welcome-sub">Quản lý các công việc cần ưu tiên: xác nhận đơn, xử lý giao, tồn kho, đối soát COD…</p>
          </div>
          <div className="ap-toolbar">
            <label className="ap-pill-control">
              <CalendarBlank size={15} />
              <select aria-label="Khoảng thời gian" value={days} onChange={e => onDaysChange(Number(e.target.value))}>
                <option value={7}>7 ngày gần nhất</option>
                <option value={30}>30 ngày gần nhất</option>
                <option value={90}>90 ngày gần nhất</option>
              </select>
            </label>
            <button type="button" className="ap-btn sm" onClick={() => onNavigate('overview')} aria-label="Về tổng quan">
              <ArrowClockwise size={15} />
            </button>
          </div>
        </div>

        <div className="ap-bento-shell">
          <div className="ap-bento-main">
            {/* Hero SLA Banner */}
            <div className="ap-sla-banner">
              <div className="ap-sla-left">
                <span className="ap-sla-mark"><WarningCircle size={24} weight="duotone" /></span>
                <div>
                  <h3>Trung tâm Việc cần xử lý (SLA &amp; Cảnh báo)</h3>
                  <p>Theo dõi và xử lý kịp thời các công việc quan trọng để đảm bảo vận hành trơn tru.</p>
                  <span className={`ap-sla-status ${allTasks.length ? 'warn' : 'ok'}`}>
                    <CheckCircle size={15} weight="fill" />
                    {allTasks.length
                      ? `Hiện có ${allTasks.length} đầu việc cần theo dõi và xử lý.`
                      : 'Tất cả chỉ số SLA, tồn kho và đối soát đang ở trạng thái ổn định.'}
                  </span>
                </div>
              </div>
              <span className="ap-sla-illus" aria-hidden="true"><ClipboardText size={54} weight="duotone" /></span>
            </div>

            {/* 4 Pastel KPI Cards */}
            <div className="ap-kpi-pastel-grid">
              <button type="button" className="ap-kpi-pastel rose" onClick={() => setTaskCat('orders')}>
                <div className="ap-kpi-pastel-top">
                  <span className="ap-kpi-icon rose"><ClipboardText size={18} weight="duotone" /></span>
                  <div><span>Đơn chờ xác nhận</span><strong>{data.statusCounts.pending || 0}</strong></div>
                </div>
                <div className="ap-kpi-pastel-foot">
                  <span className="ap-delta neutral">Cần duyệt trong SLA</span>
                </div>
              </button>
              <button type="button" className="ap-kpi-pastel mint" onClick={() => setTaskCat('delivery')}>
                <div className="ap-kpi-pastel-top">
                  <span className="ap-kpi-icon mint"><Truck size={18} weight="duotone" /></span>
                  <div><span>Đang giao hàng</span><strong>{data.statusCounts.shipping || 0}</strong></div>
                </div>
                <div className="ap-kpi-pastel-foot">
                  <span className="ap-delta up">Đơn trên tuyến giao</span>
                </div>
              </button>
              <button type="button" className="ap-kpi-pastel amber" onClick={() => setTaskCat('inventory')}>
                <div className="ap-kpi-pastel-top">
                  <span className="ap-kpi-icon amber"><Package size={18} weight="duotone" /></span>
                  <div><span>SKU sắp hết / hết</span><strong>{data.inventorySummary.lowStockCount + data.inventorySummary.outOfStockCount}</strong></div>
                </div>
                <div className="ap-kpi-pastel-foot">
                  <span className="ap-delta neutral">{data.inventorySummary.outOfStockCount} mặt hàng về 0</span>
                </div>
              </button>
              <button type="button" className="ap-kpi-pastel violet" onClick={() => onNavigate('batches', 'expiring')}>
                <div className="ap-kpi-pastel-top">
                  <span className="ap-kpi-icon violet"><Clock size={18} weight="duotone" /></span>
                  <div><span>Lô cận hạn ≤ 5 ngày</span><strong>{data.inventorySummary.expiringBatchesCount}</strong></div>
                </div>
                <div className="ap-kpi-pastel-foot">
                  <span className="ap-delta neutral">Cần xả hàng / kiểm tra</span>
                </div>
              </button>
            </div>

            {/* Filter & Actionable Task Table */}
            <div className="ap-panel">
              <div className="ap-toolbar" style={{ justifyContent: 'space-between' }}>
                <div className="ap-tabs">
                  {taskCatMeta.map(c => (
                    <button key={c.id} type="button" className={`ap-tab ${taskCat === c.id ? 'active' : ''}`} onClick={() => setTaskCat(c.id)}>
                      {c.label} <small>({taskCounts[c.id] || 0})</small>
                    </button>
                  ))}
                </div>
                <select className="ap-select" aria-label="Lọc mức ưu tiên" value={taskPriority} onChange={e => setTaskPriority(e.target.value)}>
                  <option value="all">Ưu tiên: Tất cả</option>
                  <option value="high">Cao</option>
                  <option value="medium">Trung bình</option>
                  <option value="low">Thấp</option>
                </select>
              </div>

              <div className="ap-table-wrap">
                <table className="ap-table">
                  <thead>
                    <tr>
                      <th>Công việc</th>
                      <th>Mã liên quan</th>
                      <th>Chi tiết</th>
                      <th>Ưu tiên</th>
                      <th>Thời hạn (SLA)</th>
                      <th>Trạng thái</th>
                      <th>Thao tác</th>
                    </tr>
                  </thead>
                  <tbody>
                    {!filteredTasks.length ? (
                      <tr><td colSpan={7}>Không có công việc cần xử lý trong nhóm này.</td></tr>
                    ) : filteredTasks.map(task => (
                      <tr key={task.id}>
                        <td><strong>{task.title}</strong></td>
                        <td><button type="button" className="ap-link-btn" onClick={() => parseTarget(task.target)}><strong>#{task.refId}</strong></button></td>
                        <td>{task.detail}</td>
                        <td>
                          <span className={`ap-badge ${task.priority === 'high' ? 'red' : task.priority === 'medium' ? 'amber' : 'green'}`}>
                            {task.priority === 'high' ? 'Cao' : task.priority === 'medium' ? 'Trung bình' : 'Thấp'}
                          </span>
                        </td>
                        <td><span style={{ fontSize: 12, color: task.priority === 'high' ? '#c8102e' : 'var(--text-secondary)' }}>{task.slaText}</span></td>
                        <td><span className="ap-badge blue">{task.statusText}</span></td>
                        <td>
                          <button type="button" className="ap-btn sm primary" onClick={() => parseTarget(task.target)}>
                            Xử lý
                          </button>
                        </td>
                      </tr>
                    ))}
                  </tbody>
                </table>
              </div>
            </div>

            {/* Bottom Charts Row */}
            <div className="ap-bento-row-charts">
              <div className="ap-panel">
                <div className="ap-panel-head">
                  <div>
                    <h3>Xu hướng việc cần xử lý &amp; đơn hàng</h3>
                    <div className="ap-legend-inline">
                      <span><i className="dot-red" /> Doanh thu</span>
                      <span><i className="bar-pink" /> Số đơn</span>
                    </div>
                  </div>
                </div>
                <AdminRevenueChart series={data.series} />
              </div>

              <div className="ap-panel">
                <div className="ap-panel-head"><div><h3>Phân loại việc cần xử lý</h3></div></div>
                {!taskBreakdown.length ? (
                  <p style={{ fontSize: 13, color: 'var(--text-secondary)' }}>Chưa có đầu việc tồn đọng.</p>
                ) : (
                  <AdminCategoryDonut items={taskBreakdown} />
                )}
              </div>
            </div>
          </div>

          {/* Right Rail */}
          <aside className="ap-bento-rail">
            <div className="ap-panel">
              <div className="ap-panel-head">
                <div><h3>Cảnh báo &amp; việc ưu tiên</h3></div>
                <span className="ap-badge red">{data.actionQueue.length}</span>
              </div>
              {!data.actionQueue.length ? (
                <p style={{ fontSize: 12, color: 'var(--text-secondary)', margin: 0 }}>Không có cảnh báo nào.</p>
              ) : (
                <div className="ap-rail-list">
                  {data.actionQueue.slice(0, 4).map(item => (
                    <button key={item.id} type="button" className="ap-rail-item" onClick={() => parseTarget(item.target)}>
                      <span className={`ap-rail-icon ${item.severity}`}><WarningCircle size={15} weight="fill" /></span>
                      <span className="ap-rail-text">{item.title}</span>
                      <CaretRight size={14} />
                    </button>
                  ))}
                </div>
              )}
            </div>

            <div className="ap-panel">
              <div className="ap-panel-head"><div><h3>Công việc hôm nay</h3></div></div>
              <div className="ap-progress-wrap">
                <div className="ap-progress-head">
                  <small>Đã hoàn thành: {completedChecklist}/{dailyChecklist.length}</small>
                  <strong>{checklistPct}%</strong>
                </div>
                <div className="ap-progress-track"><b style={{ width: `${checklistPct}%` }} /></div>
              </div>
              <div className="ap-checklist">
                {dailyChecklist.map(task => {
                  const checked = doneTasks.includes(task.id);
                  return (
                    <label key={task.id} className={checked ? 'done' : ''}>
                      <input type="checkbox" checked={checked} onChange={() => setDoneTasks(prev => checked ? prev.filter(x => x !== task.id) : [...prev, task.id])} />
                      <span>{task.label}</span>
                    </label>
                  );
                })}
              </div>
            </div>

            <div className="ap-panel">
              <div className="ap-panel-head"><div><h3>Thao tác nhanh</h3></div></div>
              <div className="ap-quick-2x2">
                <button type="button" className="ap-quick-tile" onClick={() => onNavigate('orders', 'pending')}>
                  <span className="rose"><ShoppingBagOpen size={18} /></span>
                  <small>Xác nhận đơn</small>
                </button>
                <button type="button" className="ap-quick-tile" onClick={() => onNavigate('orders', 'confirmed')}>
                  <span className="mint"><Truck size={18} /></span>
                  <small>Tạo giao hàng</small>
                </button>
                <button type="button" className="ap-quick-tile" onClick={() => onNavigate('purchasing')}>
                  <span className="blue"><Package size={18} /></span>
                  <small>Nhập hàng (PO)</small>
                </button>
                <button type="button" className="ap-quick-tile" onClick={() => onNavigate('stocktakes')}>
                  <span className="violet"><ClipboardText size={18} /></span>
                  <small>Kiểm kê kho</small>
                </button>
              </div>
            </div>
          </aside>
        </div>
      </div>
    );
  }

  const processingOrders = (data.statusCounts.pending || 0) + (data.statusCounts.confirmed || 0) + (data.statusCounts.shipping || 0);
  const revSpark = data.series.map(s => s.revenue);
  const ordSpark = data.series.map(s => s.orders);

  const sortedTopProducts = [...data.topProducts].sort((a, b) => {
    if (topTab === 'qty') return b.qty - a.qty;
    if (topTab === 'growth') {
      const ga = a.prevRevenue ? (a.revenue - a.prevRevenue) / a.prevRevenue : a.revenue;
      const gb = b.prevRevenue ? (b.revenue - b.prevRevenue) / b.prevRevenue : b.revenue;
      return gb - ga;
    }
    return b.revenue - a.revenue;
  }).slice(0, 5);

  const totalCatRev = data.categoryBreakdown.reduce((s, c) => s + c.revenue, 0);

  return (
    <div className="ap-overview-wrap">
      <div className="ap-welcome-row">
        <div>
          <h2 className="ap-welcome-title">
            Xin chào, <span>Konni Mart!</span>
          </h2>
          <p className="ap-welcome-sub">Chào mừng bạn trở lại! Dưới đây là tình hình kinh doanh hôm nay.</p>
        </div>

        <div className="ap-toolbar">
          <label className="ap-pill-control">
            <CalendarBlank size={15} />
            <select aria-label="Khoảng thời gian thống kê" value={days} onChange={e => onDaysChange(Number(e.target.value))}>
              <option value={7}>7 ngày gần nhất</option>
              <option value={30}>30 ngày gần nhất</option>
              <option value={90}>90 ngày gần nhất</option>
            </select>
          </label>
          <label className="ap-pill-control">
            <span>So sánh:</span>
            <select aria-label="Chế độ so sánh" value={compareMode} onChange={e => setCompareMode(e.target.value as 'prev' | 'target')}>
              <option value="prev">Kỳ trước</option>
              <option value="target">Kỳ vọng</option>
            </select>
          </label>
          <button type="button" className="ap-btn" onClick={() => downloadAdminFile(token, '/export/orders', 'konni-mart-orders.csv')}>
            <Download size={15} /> Xuất báo cáo
          </button>
        </div>
      </div>

      <div className="ap-kpi-pastel-grid">
        <button type="button" className="ap-kpi-pastel rose" onClick={() => onNavigate('orders')}>
          <div className="ap-kpi-pastel-top">
            <span className="ap-kpi-icon rose"><Wallet size={19} weight="duotone" /></span>
            <div>
              <span>GMV (Tổng giá trị hàng hóa)</span>
              <strong>{money(f.gmv)}</strong>
            </div>
          </div>
          <div className="ap-kpi-pastel-foot">
            <span className="ap-delta up">↑ {pctDelta(f.gmv, f.prevGmv || 0)} <small>so với kỳ trước</small></span>
            <MiniSparkline values={revSpark} color="#d94662" />
          </div>
        </button>

        <button type="button" className="ap-kpi-pastel mint" onClick={() => onNavigate('orders', 'completed')}>
          <div className="ap-kpi-pastel-top">
            <span className="ap-kpi-icon mint"><ShoppingCart size={19} weight="duotone" /></span>
            <div>
              <span>Doanh thu hoàn tất</span>
              <strong>{money(f.completedRevenue)}</strong>
            </div>
          </div>
          <div className="ap-kpi-pastel-foot">
            <span className="ap-delta up">↑ {pctDelta(f.completedRevenue, f.prevCompletedRevenue)}</span>
            <MiniSparkline values={revSpark} color="#279b5b" />
          </div>
        </button>

        <button type="button" className="ap-kpi-pastel amber" onClick={() => onNavigate('cod')}>
          <div className="ap-kpi-pastel-top">
            <span className="ap-kpi-icon amber"><Package size={19} weight="duotone" /></span>
            <div>
              <span>COD đã đối soát</span>
              <strong>{money(f.reconciledCodTotal)}</strong>
            </div>
          </div>
          <div className="ap-kpi-pastel-foot">
            <span className="ap-delta up">Chưa chốt: {money(f.unreconciledCod)}</span>
            <MiniSparkline values={ordSpark} color="#e08b26" />
          </div>
        </button>

        <button type="button" className="ap-kpi-pastel violet" onClick={() => onNavigate('orders', 'pending')}>
          <div className="ap-kpi-pastel-top">
            <span className="ap-kpi-icon violet"><ClipboardText size={19} weight="duotone" /></span>
            <div>
              <span>Đơn đang xử lý</span>
              <strong>{processingOrders} đơn</strong>
            </div>
          </div>
          <div className="ap-kpi-pastel-foot">
            <span className="ap-delta neutral">{data.statusCounts.pending || 0} chờ duyệt · {data.statusCounts.shipping || 0} đang giao</span>
            <MiniSparkline values={ordSpark} color="#7c5ce0" />
          </div>
        </button>
      </div>

      <div className="ap-bento-shell">
        <div className="ap-bento-main">
          <div className="ap-bento-row-charts">
            <div className="ap-panel">
              <div className="ap-panel-head">
                <div>
                  <h3>Nhịp doanh thu &amp; đơn hoàn tất</h3>
                  <div className="ap-legend-inline">
                    <span><i className="dot-red" /> Doanh thu (đ)</span>
                    <span><i className="bar-pink" /> Đơn hoàn tất</span>
                  </div>
                </div>
                <div className="ap-seg">
                  {([['day', 'Ngày'], ['week', 'Tuần'], ['month', 'Tháng']] as const).map(([g, label]) => (
                    <button key={g} type="button" className={granularity === g ? 'active' : ''} onClick={() => onGranularityChange(g)}>
                      {label}
                    </button>
                  ))}
                </div>
              </div>
              <AdminRevenueChart series={data.series} />
            </div>

            <div className="ap-panel">
              <div className="ap-panel-head">
                <div><h3>Cơ cấu doanh thu theo danh mục</h3></div>
              </div>
              <AdminCategoryDonut items={data.categoryBreakdown} />
            </div>
          </div>

          <div className="ap-bento-row-equal">
            <div className="ap-panel">
              <div className="ap-panel-head">
                <div><h3>Doanh thu theo danh mục</h3></div>
              </div>
              <div className="ap-table-wrap">
                <table className="ap-table">
                  <thead>
                    <tr><th>Danh mục</th><th>Doanh thu</th><th>Tỷ trọng</th><th>So với kỳ trước</th></tr>
                  </thead>
                  <tbody>
                    {data.categoryBreakdown.slice(0, 6).map((cat, idx) => {
                      const share = totalCatRev > 0 ? ((cat.revenue / totalCatRev) * 100).toFixed(1).replace('.', ',') : '0,0';
                      const delta = pctDelta(cat.revenue, cat.prevRevenue || 0);
                      const isUp = !delta.startsWith('−');
                      return (
                        <tr key={cat.id}>
                          <td>
                            <span className="ap-cat-cell">
                              <i style={{ background: DONUT_COLORS[idx % DONUT_COLORS.length] }} />
                              <strong>{cat.name}</strong>
                            </span>
                          </td>
                          <td><strong>{money(cat.revenue)}</strong></td>
                          <td>{share}%</td>
                          <td><span className={`ap-delta-text ${isUp ? 'up' : 'down'}`}>{isUp ? '↑' : '↓'} {delta}</span></td>
                        </tr>
                      );
                    })}
                  </tbody>
                </table>
              </div>
            </div>

            <div className="ap-panel">
              <div className="ap-panel-head">
                <div><h3>Sản phẩm bán chạy</h3></div>
                <div className="ap-seg">
                  <button type="button" className={topTab === 'revenue' ? 'active' : ''} onClick={() => setTopTab('revenue')}>Top doanh thu</button>
                  <button type="button" className={topTab === 'qty' ? 'active' : ''} onClick={() => setTopTab('qty')}>Top số lượng</button>
                  <button type="button" className={topTab === 'growth' ? 'active' : ''} onClick={() => setTopTab('growth')}>Top tăng trưởng</button>
                </div>
              </div>
              {!sortedTopProducts.length ? (
                <p style={{ fontSize: 13, color: 'var(--text-secondary)' }}>Chưa có dữ liệu đơn hàng để xếp hạng sản phẩm.</p>
              ) : (
                <div className="ap-top-list">
                  {sortedTopProducts.map((tp, idx) => (
                    <div className="ap-top-row" key={tp.id}>
                      <span className={`ap-rank rank-${idx + 1}`}>{idx + 1}</span>
                      {tp.image ? <Image src={tp.image} alt={tp.name} className="ap-thumb-sm" /> : <span className="ap-thumb-sm" />}
                      <strong className="ap-top-name">{tp.name}</strong>
                      <span className="ap-top-val">{topTab === 'qty' ? `${tp.qty} phần` : money(tp.revenue)}</span>
                      <span className="ap-badge green">{tp.qty} bán</span>
                    </div>
                  ))}
                </div>
              )}
            </div>
          </div>

          <div className="ap-bento-row-equal">
            <div className="ap-panel">
              <div className="ap-panel-head">
                <div><h3>Tình hình kho hàng</h3></div>
                <button type="button" className="ap-link-btn" onClick={() => onNavigate('products')}>
                  Xem tất cả <ArrowRight size={14} />
                </button>
              </div>
              <div className="ap-inv-tiles">
                <button type="button" className="ap-inv-tile mint" onClick={() => onNavigate('products')}>
                  <span>Tổng sản phẩm</span>
                  <strong>{data.inventorySummary.totalSkus}</strong>
                </button>
                <button type="button" className="ap-inv-tile amber" onClick={() => onNavigate('products', 'low')}>
                  <span>Sắp hết hàng</span>
                  <strong>{data.inventorySummary.lowStockCount}</strong>
                </button>
                <button type="button" className="ap-inv-tile rose" onClick={() => onNavigate('products', 'low')}>
                  <span>Hết hàng</span>
                  <strong>{data.inventorySummary.outOfStockCount}</strong>
                </button>
                <button type="button" className="ap-inv-tile violet" onClick={() => onNavigate('batches', 'expiring')}>
                  <span>Sắp hết hạn</span>
                  <strong>{data.inventorySummary.expiringBatchesCount}</strong>
                </button>
              </div>
              <div className="ap-subhead">
                <strong>Sản phẩm cần chú ý</strong>
                <button type="button" className="ap-link-btn" onClick={() => onNavigate('batches')}>
                  Xem tất cả <ArrowRight size={13} />
                </button>
              </div>
              <div className="ap-table-wrap">
                <table className="ap-table">
                  <thead><tr><th>Sản phẩm</th><th>Tồn kho</th><th>Trạng thái</th><th>Hạn sử dụng</th></tr></thead>
                  <tbody>
                    {!(data.attentionProducts || []).length ? (
                      <tr><td colSpan={4}>Kho hàng tươi sống đang ở ngưỡng an toàn.</td></tr>
                    ) : (data.attentionProducts || []).map(ap => (
                      <tr key={ap.id}>
                        <td><strong>{ap.name}</strong></td>
                        <td><strong>{ap.stock}</strong></td>
                        <td><span className={`ap-badge ${ap.tone === 'red' ? 'red' : ap.tone === 'purple' ? 'blue' : 'amber'}`}>{ap.status}</span></td>
                        <td>
                          {ap.expiresAt
                            ? <span style={{ color: '#c8102e', fontSize: 12 }}>{ap.expiresAt} ({ap.daysLeft} ngày)</span>
                            : '—'}
                        </td>
                      </tr>
                    ))}
                  </tbody>
                </table>
              </div>
            </div>

            <div className="ap-panel">
              <div className="ap-panel-head">
                <div><h3>Đơn hàng gần đây</h3></div>
                <button type="button" className="ap-link-btn" onClick={() => onNavigate('orders')}>
                  Xem tất cả <ArrowRight size={14} />
                </button>
              </div>
              <div className="ap-table-wrap">
                <table className="ap-table">
                  <thead><tr><th>Mã đơn</th><th>Khách hàng</th><th>Giá trị</th><th>Trạng thái</th></tr></thead>
                  <tbody>
                    {!(data.recentOrders || []).length ? (
                      <tr><td colSpan={4}>Chưa có đơn hàng gần đây.</td></tr>
                    ) : (data.recentOrders || []).map(ro => (
                      <tr key={ro.id}>
                        <td>
                          <button type="button" className="ap-link-btn" onClick={() => onNavigate('orders')}>
                            <strong>#{ro.id}</strong>
                          </button>
                        </td>
                        <td>{ro.customerName}</td>
                        <td><strong>{money(ro.total)}</strong></td>
                        <td>
                          <span className={`ap-badge ${ro.status === 'completed' ? 'green' : ro.status === 'cancelled' ? 'red' : ro.status === 'shipping' ? 'blue' : 'amber'}`}>
                            {statusLabels[ro.status]}
                          </span>
                        </td>
                      </tr>
                    ))}
                  </tbody>
                </table>
              </div>
            </div>
          </div>
        </div>

        <aside className="ap-bento-rail">
          <div className="ap-panel">
            <div className="ap-panel-head">
              <div><h3>Cảnh báo &amp; việc cần làm</h3></div>
              <span className="ap-badge red">{data.actionQueue.length} mục</span>
            </div>
            {!data.actionQueue.length ? (
              <p style={{ fontSize: 12, color: 'var(--text-secondary)', margin: 0 }}>Chưa có cảnh báo khẩn cấp.</p>
            ) : (
              <div className="ap-rail-list">
                {data.actionQueue.slice(0, 4).map(item => (
                  <button key={item.id} type="button" className="ap-rail-item" onClick={() => parseTarget(item.target)}>
                    <span className={`ap-rail-icon ${item.severity}`}>
                      <WarningCircle size={15} weight="fill" />
                    </span>
                    <span className="ap-rail-text">{item.title}</span>
                    <CaretRight size={14} />
                  </button>
                ))}
              </div>
            )}
          </div>

          <div className="ap-panel">
            <div className="ap-panel-head">
              <div><h3>Công việc hôm nay</h3></div>
              <button type="button" className="ap-link-btn" onClick={() => onNavigate('tasks')}>
                Xem tất cả <ArrowRight size={13} />
              </button>
            </div>
            <div className="ap-checklist">
              {dailyChecklist.map(task => {
                const checked = doneTasks.includes(task.id);
                return (
                  <label key={task.id} className={checked ? 'done' : ''}>
                    <input
                      type="checkbox"
                      checked={checked}
                      onChange={() => setDoneTasks(prev => checked ? prev.filter(x => x !== task.id) : [...prev, task.id])}
                    />
                    <span>{task.label}</span>
                  </label>
                );
              })}
            </div>
            <div className="ap-progress-wrap">
              <div className="ap-progress-head">
                <small>Đã hoàn thành: {completedChecklist}/{dailyChecklist.length}</small>
                <strong>{checklistPct}%</strong>
              </div>
              <div className="ap-progress-track"><b style={{ width: `${checklistPct}%` }} /></div>
            </div>
          </div>

          <div className="ap-panel">
            <div className="ap-panel-head"><div><h3>Truy cập nhanh</h3></div></div>
            <div className="ap-quick-grid">
              <button type="button" className="ap-quick-tile" onClick={() => onNavigate('orders')}>
                <span className="rose"><ShoppingBagOpen size={18} /></span>
                <small>Xử lý đơn hàng</small>
              </button>
              <button type="button" className="ap-quick-tile" onClick={() => onNavigate('products')}>
                <span className="mint"><PlusCircle size={18} /></span>
                <small>Thêm sản phẩm</small>
              </button>
              <button type="button" className="ap-quick-tile" onClick={() => onNavigate('purchasing')}>
                <span className="blue"><Package size={18} /></span>
                <small>Nhập hàng (PO)</small>
              </button>
              <button type="button" className="ap-quick-tile" onClick={() => onNavigate('stocktakes')}>
                <span className="violet"><ClipboardText size={18} /></span>
                <small>Kiểm kê kho</small>
              </button>
              <button type="button" className="ap-quick-tile" onClick={() => onNavigate('promotions')}>
                <span className="amber"><Megaphone size={18} /></span>
                <small>Tạo khuyến mãi</small>
              </button>
              <button type="button" className="ap-quick-tile" onClick={() => onNavigate('reports')}>
                <span className="neutral"><Download size={18} /></span>
                <small>Xuất báo cáo</small>
              </button>
            </div>
          </div>

          <div className="ap-panel">
            <div className="ap-panel-head"><div><h3>Thông tin cửa hàng</h3></div></div>
            <div className="ap-store-box">
              <div className="ap-store-head">
                <span className="ap-store-mark"><Storefront size={18} /></span>
                <div>
                  <strong>KONNI MART</strong>
                  <small className="ap-live-dot">● Đang hoạt động</small>
                </div>
              </div>
              <div className="ap-store-meta">
                <div><span>Chi nhánh</span><strong>{data.storeSummary?.branchCount ?? 1} cửa hàng</strong></div>
                <div><span>Nhân viên</span><strong>{data.storeSummary?.staffCount ?? 1} tài khoản</strong></div>
                <div><span>Hệ thống</span><strong style={{ color: '#c8102e' }}>Enterprise SQLite</strong></div>
              </div>
              <button type="button" className="ap-btn" style={{ width: '100%' }} onClick={() => onNavigate('settings')}>
                Quản lý cửa hàng <ArrowRight size={14} />
              </button>
            </div>
          </div>
        </aside>
      </div>
    </div>
  );
}
