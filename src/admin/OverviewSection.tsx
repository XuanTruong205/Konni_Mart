import { ArrowRight, CheckCircle, Clock, Package, Truck, Wallet, WarningCircle } from '@phosphor-icons/react';
import { money } from '../components';
import { AdminCategoryBars, AdminRevenueChart } from './AdminCharts';
import type { AdminScreenId, OverviewData } from './types';

interface Props {
  data: OverviewData | null;
  days: number;
  onDaysChange: (d: number) => void;
  onNavigate: (screen: AdminScreenId, filterHint?: string) => void;
  mode: 'overview' | 'tasks';
}

export function OverviewSection({ data, days, onDaysChange, onNavigate, mode }: Props) {
  if (!data) {
    return <div className="ap-panel"><p>Đang tổng hợp số liệu vận hành…</p></div>;
  }

  const f = data.financials;
  const parseTarget = (target: string) => {
    const [screen, hint] = target.split(':');
    onNavigate(screen as AdminScreenId, hint);
  };

  if (mode === 'tasks') {
    return (
      <>
        <div className="ap-panel">
          <div className="ap-panel-head">
            <div>
              <h2>Trung tâm Việc cần xử lý (SLA & Cảnh báo)</h2>
              <p>Các đầu việc ưu tiên ảnh hưởng trực tiếp tới giao hàng, tồn kho tươi sống và dòng tiền COD.</p>
            </div>
            <span className="ap-badge red">{data.actionQueue.length} đầu việc</span>
          </div>
          {!data.actionQueue.length ? (
            <div style={{ display: 'flex', alignItems: 'center', gap: 10, padding: '12px 0', color: '#1f6b38' }}>
              <CheckCircle size={24} weight="fill" />
              <span>Tất cả chỉ số SLA, tồn kho và đối soát đang ở trạng thái ổn định.</span>
            </div>
          ) : (
            <div className="ap-queue-list">
              {data.actionQueue.map(item => (
                <button className="ap-queue-item" key={item.id} onClick={() => parseTarget(item.target)}>
                  <div>
                    <strong>
                      <span className={`ap-badge ${item.severity === 'high' ? 'red' : 'amber'}`} style={{ marginRight: 8 }}>
                        {item.severity === 'high' ? 'Ưu tiên cao' : 'Cần xử lý'}
                      </span>
                      {item.title}
                    </strong>
                    <small>{item.detail}</small>
                  </div>
                  <ArrowRight size={18} />
                </button>
              ))}
            </div>
          )}
        </div>

        <div className="ap-kpi-grid">
          <div className="ap-kpi">
            <div className="ap-kpi-head"><span>Đơn chờ xác nhận</span><Clock size={18} /></div>
            <strong>{data.statusCounts.pending || 0}</strong>
            <small>Cần xác nhận và chuyển sang soạn hàng</small>
          </div>
          <div className="ap-kpi">
            <div className="ap-kpi-head"><span>Đang giao hàng</span><Truck size={18} /></div>
            <strong>{data.statusCounts.shipping || 0}</strong>
            <small>Đơn đang trên tuyến giao</small>
          </div>
          <div className="ap-kpi">
            <div className="ap-kpi-head"><span>SKU sắp hết / hết</span><WarningCircle size={18} /></div>
            <strong>{data.inventorySummary.lowStockCount}</strong>
            <small>{data.inventorySummary.outOfStockCount} mặt hàng đã về 0</small>
          </div>
          <div className="ap-kpi">
            <div className="ap-kpi-head"><span>Lô cận hạn ≤ 5 ngày</span><Package size={18} /></div>
            <strong>{data.inventorySummary.expiringBatchesCount}</strong>
            <small>Nên kiểm tra xả hàng hoặc hủy bỏ</small>
          </div>
        </div>
      </>
    );
  }

  return (
    <>
      <div className="ap-toolbar" style={{ justifyContent: 'space-between' }}>
        <div style={{ fontSize: 13, color: 'var(--text-secondary)' }}>
          Số liệu tách bạch giữa <strong>GMV đặt hàng</strong>, <strong>đơn hoàn tất</strong> và <strong>COD đã đối soát</strong>.
        </div>
        <select className="ap-select" aria-label="Khoảng thời gian thống kê" value={days} onChange={e => onDaysChange(Number(e.target.value))}>
          <option value={7}>7 ngày gần nhất</option>
          <option value={30}>30 ngày gần nhất</option>
          <option value={90}>90 ngày gần nhất</option>
        </select>
      </div>

      <div className="ap-kpi-grid">
        <button className="ap-kpi clickable" onClick={() => onNavigate('orders')}>
          <div className="ap-kpi-head"><span>GMV ({days} ngày)</span><Package size={18} /></div>
          <strong>{money(f.gmv)}</strong>
          <small>Tổng đơn không hủy · Ưu đãi: {money(f.discountTotal)}</small>
        </button>
        <button className="ap-kpi clickable" onClick={() => onNavigate('orders', 'completed')}>
          <div className="ap-kpi-head"><span>Doanh thu hoàn tất</span><CheckCircle size={18} /></div>
          <strong>{money(f.completedRevenue)}</strong>
          <small>Kỳ trước: {money(f.prevCompletedRevenue)}</small>
        </button>
        <button className="ap-kpi clickable" onClick={() => onNavigate('cod')}>
          <div className="ap-kpi-head"><span>COD đã đối soát</span><Wallet size={18} /></div>
          <strong>{money(f.reconciledCodTotal)}</strong>
          <small>Chưa đối soát: {money(f.unreconciledCod)}</small>
        </button>
        <button className="ap-kpi clickable" onClick={() => onNavigate('orders', 'pending')}>
          <div className="ap-kpi-head"><span>Chờ xử lý & Tồn kho</span><WarningCircle size={18} /></div>
          <strong>{data.statusCounts.pending || 0} đơn chờ</strong>
          <small>{data.inventorySummary.lowStockCount} SKU sắp hết · Hoàn/hủy: {money(f.refundTotal + f.wasteLoss)}</small>
        </button>
      </div>

      <div className="ap-grid-2">
        <div className="ap-panel">
          <div className="ap-panel-head">
            <div>
              <h2>Nhịp doanh thu đơn hoàn tất</h2>
              <p>So sánh kỳ hiện tại ({days} ngày) với kỳ liền trước</p>
            </div>
            <button className="ap-btn sm" onClick={() => onNavigate('reports')}>Báo cáo lãi gộp</button>
          </div>
          <AdminRevenueChart series={data.series} />
        </div>

        <div className="ap-panel">
          <div className="ap-panel-head">
            <div>
              <h2>Cần xử lý ngay</h2>
              <p>Cảnh báo SLA, tồn kho & đối soát</p>
            </div>
            <button className="ap-btn sm" onClick={() => onNavigate('tasks')}>Xem toàn bộ</button>
          </div>
          {!data.actionQueue.length ? (
            <p style={{ fontSize: 13, color: 'var(--text-secondary)' }}>Không có cảnh báo tồn đọng.</p>
          ) : (
            <div className="ap-queue-list">
              {data.actionQueue.slice(0, 5).map(item => (
                <button className="ap-queue-item" key={item.id} onClick={() => parseTarget(item.target)}>
                  <div>
                    <strong>{item.title}</strong>
                    <small>{item.detail}</small>
                  </div>
                  <ArrowRight size={16} />
                </button>
              ))}
            </div>
          )}
        </div>
      </div>

      <div className="ap-grid-equal">
        <div className="ap-panel">
          <div className="ap-panel-head">
            <div>
              <h3>Doanh thu theo danh mục</h3>
              <p>Tính trên toàn bộ đơn không hủy</p>
            </div>
          </div>
          <AdminCategoryBars items={data.categoryBreakdown} />
        </div>

        <div className="ap-panel">
          <div className="ap-panel-head">
            <div>
              <h3>Sản phẩm bán chạy</h3>
              <p>Xếp hạng theo doanh số thực tế</p>
            </div>
          </div>
          {!data.topProducts.length ? (
            <p style={{ fontSize: 13, color: 'var(--text-secondary)' }}>Chưa có đơn hàng phát sinh.</p>
          ) : (
            <div className="ap-table-wrap">
              <table className="ap-table">
                <thead>
                  <tr><th>Sản phẩm</th><th>Số lượng</th><th>Doanh thu</th></tr>
                </thead>
                <tbody>
                  {data.topProducts.map(tp => (
                    <tr key={tp.id}>
                      <td><strong>{tp.name}</strong></td>
                      <td>{tp.qty}</td>
                      <td><strong>{money(tp.revenue)}</strong></td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          )}
        </div>
      </div>
    </>
  );
}
