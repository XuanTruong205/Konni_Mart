import React, { useEffect, useState } from 'react';
import { OverviewRows } from './OverviewRows';
import './overview.css';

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

const number = new Intl.NumberFormat('vi-VN');
const percent = new Intl.NumberFormat('vi-VN', { style: 'percent', maximumFractionDigits: 1 });
const compact = new Intl.NumberFormat('vi-VN', { notation: 'compact', maximumFractionDigits: 1 });
const money = (value: number) => number.format(value) + ' ₫';
const searchKey = (text: string) => text.toLocaleLowerCase('vi').normalize('NFD').replace(/\p{M}/gu, '').replace(/đ/g, 'd');
const shortDate = (date: string) => date.slice(8, 10) + '/' + date.slice(5, 7);
const states: Record<string, string> = {
  pending: 'Chờ nhận', confirmed: 'Đã nhận', completed: 'Hoàn thành', cancelled: 'Đã hủy',
  cancel_requested: 'Yêu cầu hủy', picking: 'Đang soạn', packed: 'Đã đóng gói',
  out_for_delivery: 'Đang giao', awaiting_customer: 'Chờ khách xác nhận',
  delivery_failed: 'Giao thất bại', returned_to_branch: 'Đã trả về cửa hàng',
};
const payments: Record<string, string> = { cod: 'COD', vietqr_sepay: 'VietQR', zalopay: 'ZaloPay', momo: 'MoMo', counter_cash: 'Tiền mặt', counter_transfer: 'Chuyển khoản' };
const sources: Record<string, string> = { zalo_mini_app: 'Zalo Mini App', counter_pos: 'Tại quầy', web: 'Website' };

function OrdersTable({ orders, delivery = false }: { orders?: OrderRow[]; delivery?: boolean }) {
  if (!orders?.length) return <p className="empty-state">{orders ? (delivery ? 'Chưa có đơn đang xử lý hẹn giao hôm nay.' : 'Chi nhánh chưa có đơn hàng.') : 'Chưa có số liệu để hiển thị.'}</p>;
  return <div className="table-scroll"><table>
    <thead><tr><th scope="col">Mã đơn</th>{delivery && <th scope="col">Thanh toán</th>}<th scope="col">Trạng thái</th><th scope="col" className="numeric">Giá trị đặt</th></tr></thead>
    <tbody>{orders.map(order => {
      const status = order.order_status === 'confirmed' ? order.fulfillment_status || order.order_status : order.order_status;
      return <tr key={order.id}>
        <td className="order-id">{order.id}</td>
        {delivery && <td>{payments[order.payment_method ?? ''] ?? order.payment_method ?? '—'}</td>}
        <td><span className={'status-pill' + (status === 'pending' || status === 'cancel_requested' ? ' needs-action' : '')}>{states[status] ?? states[order.order_status] ?? status}</span></td>
        <td className="numeric">{money(order.agreed_payable_vnd)}</td>
      </tr>;
    })}</tbody>
  </table></div>;
}

function ReceiptsChart({ snapshot }: { snapshot: Snapshot }) {
  const [showValues, setShowValues] = useState(false);
  const [activeDate, setActiveDate] = useState<string>();
  const { daily, previous } = snapshot;
  if (!daily.length) return <p className="empty-state">Chưa có dữ liệu theo ngày.</p>;
  const peak = Math.max(0, ...daily.map(day => day.value), ...previous);
  const interval = peak ? Math.max(1, Math.ceil(peak / 4)) : 1;
  const x = (index: number) => 68 + index * 558 / Math.max(1, daily.length - 1);
  const y = (value: number) => 190 - value * 167 / (interval * 4);
  const line = (series: number[]) => series.map((value, index) => x(index) + ',' + y(value)).join(' ');
  const step = Math.ceil(daily.length / 7);
  const current = daily.map(day => day.value);
  const requestedDay = daily.findIndex(day => day.date === activeDate);
  const activeIndex = requestedDay < 0 ? daily.length - 1 : requestedDay;
  const selected = daily[activeIndex];
  const activeX = x(activeIndex);
  return <>
    <div className="chart-toolbar">
      <div className="legend"><span className="legend-current">Kỳ này</span><span className="legend-prior">Kỳ trước</span></div>
      <button className="button" aria-expanded={showValues} onClick={() => setShowValues(value => !value)}>{showValues ? 'Ẩn bảng số liệu' : 'Hiện số liệu'}</button>
    </div>
    <div className="chart-stage">
      <svg viewBox="0 0 650 226" aria-hidden="true">
        {[0, 1, 2, 3, 4].map(index => <g key={index}>
          <line className="chart-grid" x1="68" x2="626" y1={y(index * interval)} y2={y(index * interval)} />
          {(peak > 0 || index === 0) && <text x="57" y={y(index * interval) + 4} textAnchor="end">{compact.format(index * interval)}</text>}
        </g>)}
        {peak > 0 && <polygon className="chart-fill" points={x(0) + ',190 ' + line(current) + ' ' + x(daily.length - 1) + ',190'} />}
        <polyline className="chart-previous" points={line(previous)} />
        <polyline className="chart-current" points={line(current)} />
        {peak > 0 && <line className="chart-guide" x1={activeX} x2={activeX} y1="23" y2="190" />}
        {daily.map((day, index) => <g key={day.date}>
          {(daily.length <= 7 || (index % step === 0 && daily.length - index > 3) || index === daily.length - 1) &&
            <text x={x(index)} y="216" textAnchor="middle">{shortDate(day.date)}</text>}
          <circle className={index === activeIndex ? 'chart-active' : undefined} cx={x(index)} cy={y(day.value)} r={index === activeIndex ? 5 : daily.length > 10 ? 2 : 3.5} />
          <rect className="chart-hit-area" x={x(index) - 7} y="16" width="14" height="179"
            onPointerEnter={event => { if (event.pointerType === 'mouse') setActiveDate(day.date); }}
            onClick={() => setActiveDate(day.date)} />
        </g>)}
      </svg>
    </div>
    <div className="chart-readout">
      <label>Ngày <select value={selected.date} onChange={event => setActiveDate(event.target.value)}>
        {daily.map(day => <option value={day.date} key={day.date}>{shortDate(day.date)}</option>)}
      </select></label>
      <div><span>Kỳ này</span><strong>{money(selected.value)}</strong></div>
      <div><span>Kỳ trước</span><strong>{money(previous[activeIndex] ?? 0)}</strong></div>
    </div>
    {peak === 0 && <p className="chart-note">Chưa phát sinh giao dịch thu tiền trong hai kỳ.</p>}
    {showValues && <div className="table-scroll chart-values"><table>
      <thead><tr><th scope="col">Ngày</th><th scope="col" className="numeric">Kỳ này</th><th scope="col" className="numeric">Ngày tương ứng kỳ trước</th></tr></thead>
      <tbody>{daily.map((day, index) => <tr key={day.date}><td>{shortDate(day.date)}</td><td className="numeric">{money(day.value)}</td><td className="numeric">{money(previous[index] ?? 0)}</td></tr>)}</tbody>
    </table></div>}
  </>;
}

export function Overview({ token, branch, branchPicker, open, onExpired }: {
  token: string; branch: string; branchPicker: React.ReactNode; open: (name: string) => void; onExpired: () => void;
}) {
  const [days, setDays] = useState(7);
  const [query, setQuery] = useState('');
  const [snapshot, setSnapshot] = useState<Snapshot>();
  const [updatedAt, setUpdatedAt] = useState('');
  const [error, setError] = useState('');
  const [refresh, setRefresh] = useState(0);

  useEffect(() => {
    const controller = new AbortController();
    let timer: number;
    async function update() {
      try {
        const params = new URLSearchParams({ branch_id: branch, days: String(days) });
        const response = await fetch('/api/v1/admin/overview?' + params, {
          headers: { Authorization: 'Bearer ' + token }, signal: controller.signal,
        });
        if (controller.signal.aborted) return;
        if (response.status === 401) { onExpired(); return; }
        if (!response.ok) throw new Error(response.status === 403 ? 'Bạn chưa có quyền xem báo cáo chi nhánh.' : 'Chưa cập nhật được báo cáo.');
        const data: Snapshot = await response.json();
        if (controller.signal.aborted) return;
        setSnapshot(data);
        setUpdatedAt(new Intl.DateTimeFormat('vi-VN', { timeZone: 'Asia/Ho_Chi_Minh', hour: '2-digit', minute: '2-digit' }).format(new Date()));
        setError('');
      } catch (err) {
        if (!controller.signal.aborted) setError(err instanceof Error ? err.message : 'Chưa cập nhật được báo cáo.');
      } finally {
        if (!controller.signal.aborted) timer = window.setTimeout(update, 15_000);
      }
    }
    void update();
    return () => { controller.abort(); window.clearTimeout(timer); };
  }, [token, branch, days, refresh, onExpired]);

  const daily = snapshot?.daily ?? [];
  const total = daily.reduce((sum, day) => sum + day.value, 0);
  const prior = snapshot?.previous.reduce((sum, value) => sum + value, 0) ?? 0;
  const branchName = branch === 'konni-main' ? 'Konni Main' : branch;
  const reportRange = daily.length ? shortDate(daily[0].date) + ' – ' + shortDate(daily[daily.length - 1].date) : '';
  const term = searchKey(query.trim());
  const searchResults = term && snapshot ? [
    ...[...new Map([...snapshot.recent, ...(snapshot.deliveries ?? [])].map(order => [order.id, order])).values()]
      .map(order => ({ id: order.id, label: order.id, context: 'Đơn hàng', page: 'Đơn hàng' })),
    ...snapshot.top.map(product => ({
      id: product.product_id, label: product.name, context: 'Sản phẩm bán chạy', page: 'Sản phẩm & kho',
    })),
  ].filter(item => searchKey(item.label).includes(term)).slice(0, 6) : [];
  const tasks = [
    { label: 'Đơn chờ nhận', unit: 'đơn chờ tiếp nhận', empty: 'Đã tiếp nhận hết đơn mới', count: snapshot?.pending, page: 'Đơn hàng' },
    { label: 'Chờ khách xác nhận', unit: 'đơn đang chờ phản hồi', empty: 'Không có đơn chờ phản hồi', count: snapshot?.waiting, page: 'Đơn hàng' },
    { label: 'Đổi trả chờ duyệt', unit: 'yêu cầu chờ duyệt', empty: 'Không có yêu cầu chờ duyệt', count: snapshot?.approvals, page: 'Hỗ trợ & đổi trả' },
    { label: 'Sản phẩm sắp hết', unit: 'sản phẩm dưới ngưỡng tồn', empty: 'Tồn kho đang trên ngưỡng cảnh báo', count: snapshot?.low, page: 'Sản phẩm & kho' },
  ];
  const attention = [
    { label: 'COD quá 10 phút', count: snapshot?.overdue, page: 'Đơn hàng' },
    ...tasks.slice(1),
  ];
  const metrics = [
    { label: 'Thực thu trong kỳ', value: snapshot && money(total), note: prior ? new Intl.NumberFormat('vi-VN', { style: 'percent', signDisplay: 'exceptZero', maximumFractionDigits: 1 }).format((total - prior) / prior) + ' so với kỳ trước' : 'Theo giao dịch thu thành công', page: 'Giao dịch' },
    { label: 'Đơn hàng trong kỳ', value: snapshot?.orders, note: 'Theo ngày tạo đơn', page: 'Đơn hàng' },
    { label: 'Đơn đang giao', value: snapshot?.delivering, note: 'Đang trên đường giao', page: 'Giao vận' },
    { label: 'Đơn đang soạn', value: snapshot?.picking, note: 'Đang chuẩn bị hàng', page: 'Đơn hàng' },
    { label: 'Đơn chờ tiếp nhận', value: snapshot?.pending, note: 'Tại thời điểm cập nhật', page: 'Đơn hàng' },
    { label: 'Sản phẩm dưới mức tồn', value: snapshot?.low, note: 'Theo ngưỡng bổ sung hàng', page: 'Sản phẩm & kho' },
  ];

  function exportReport() {
    const csv = '\uFEFFNgày,Thực thu (VND),Kỳ trước (VND)\r\n' +
      daily.map((day, index) => [day.date, day.value, snapshot?.previous[index] ?? 0].join(',')).join('\r\n');
    const url = URL.createObjectURL(new Blob([csv], { type: 'text/csv;charset=utf-8' }));
    const link = document.createElement('a');
    link.href = url;
    link.download = 'thuc-thu-' + daily[0].date + '.csv';
    link.click();
    window.setTimeout(() => URL.revokeObjectURL(url), 1000);
  }

  return <div className="retail-overview">
    <header className="overview-heading">
      <div className="overview-title">
        <h1>Tổng quan vận hành</h1>
        <p>Theo dõi bán hàng, giao nhận và hàng tồn theo chi nhánh.</p>
      </div>
      <button className="button primary export-report" disabled={!daily.length || !!error} onClick={exportReport}>Xuất báo cáo thực thu</button>
    </header>

    <div className="overview-filters">
      <div className="overview-search" onBlur={event => {
        if (!event.currentTarget.contains(event.relatedTarget)) setQuery('');
      }}>
        <label className="sr-only" htmlFor="overview-search">Tìm đơn gần đây hoặc sản phẩm bán chạy</label>
        <input id="overview-search" type="search" value={query}
          placeholder="Tìm đơn gần đây hoặc sản phẩm bán chạy…"
          onChange={event => setQuery(event.target.value)}
          onKeyDown={event => { if (event.key === 'Escape') setQuery(''); }} />
        {term && <div className="overview-search-results">
          {searchResults.length ? <ul>{searchResults.map(result => <li key={result.context + result.id}>
            <button type="button" onClick={() => { setQuery(''); open(result.page); }}>
              <strong>{result.label}</strong><span>Mở {result.context.toLocaleLowerCase('vi')} ↗</span>
            </button>
          </li>)}</ul> : <p role="status">{snapshot ? 'Không tìm thấy trong dữ liệu tổng quan.' : 'Chưa tải được dữ liệu tìm kiếm.'}</p>}
        </div>}
      </div>
      <label className="overview-period">
        <span>Kỳ báo cáo {reportRange && <span className="period-range">· {reportRange}</span>}</span>
        <select value={days} onChange={event => {
          setSnapshot(undefined);
          setUpdatedAt('');
          setError('');
          setDays(Number(event.target.value));
        }}>
          <option value={7}>7 ngày gần nhất</option>
          <option value={30}>30 ngày gần nhất</option>
        </select>
      </label>
      {branchPicker}
    </div>
    {error && <div className="report-warning" role="alert">{error} {updatedAt && 'Số liệu đang hiển thị từ ' + updatedAt + '.'} <button className="text-button" onClick={() => setRefresh(value => value + 1)}>Thử lại</button></div>}

    <section className="operations-section" aria-labelledby="operations-title">
      <div className="section-heading">
        <div><h2 id="operations-title">Việc cần xử lý</h2><p>Theo dõi các việc đang chờ theo chi nhánh.</p></div>
        <div className="section-actions">
          {updatedAt && <small className={error ? undefined : 'last-update'}>Cập nhật lúc {updatedAt}</small>}
          <button className="button" onClick={() => open('Đơn hàng')}>Mở đơn hàng</button>
          <button className="button" onClick={() => open('Sản phẩm & kho')}>Mở kho</button>
        </div>
      </div>
      <div className="task-grid">{tasks.map(task => <button key={task.label} className="task-card" data-active={Boolean(task.count)} onClick={() => open(task.page)}>
        <span className="task-count" aria-hidden="true">{task.count ?? '—'}</span>
        <span className="task-body"><strong>{task.label}</strong><small>
          {task.count === undefined ? 'Chưa có số liệu' : task.count ? number.format(task.count) + ' ' + task.unit : task.empty}
        </small></span>
        <span className="arrow" aria-hidden="true">↗</span>
      </button>)}</div>
    </section>

    <div className="metric-grid" aria-label="Chỉ số vận hành">
      {metrics.map((metric, index) => <section className={index === 0 ? 'card metric-card metric-feature' : 'card metric-card'} key={metric.label}>
        <h2>{metric.label}</h2>
        <strong>{metric.value ?? '—'}</strong>
        <div className="metric-footer">
          <small>{metric.note}</small>
          <button className="text-button" aria-label={metric.label + ' · Xem ' + metric.page.toLocaleLowerCase('vi')} onClick={() => open(metric.page)}>
            Xem {metric.page.toLocaleLowerCase('vi')} <span aria-hidden="true">↗</span>
          </button>
        </div>
      </section>)}
    </div>
    <div className="overview-split">
      <div className="overview-stack">
        <section className="card receipts-panel">
          <div className="panel-heading"><div><h2>Thực thu theo ngày</h2><p>Đơn vị VND · Theo giao dịch thu thành công</p></div>{reportRange && <span className="chart-range">{reportRange}</span>}</div>
          {snapshot && <div className="chart-summary">
            <span>Tổng thực thu <strong>{money(total)}</strong></span>
            <small>Trung bình <strong>{money(Math.round(total / Math.max(daily.length, 1)))}/ngày</strong></small>
          </div>}
          {snapshot ? <ReceiptsChart key={days} snapshot={snapshot} /> : <p className="empty-state">{error ? 'Báo cáo tạm thời chưa có dữ liệu.' : 'Đang tải biểu đồ…'}</p>}
        </section>
        <section className="card">
          <div className="panel-heading"><h2>Đối chiếu chi nhánh</h2><span>{days} ngày gần nhất</span></div>
          <div className="table-scroll"><table><thead><tr><th scope="col">Chi nhánh</th><th scope="col" className="numeric">Đơn tạo trong kỳ</th><th scope="col" className="numeric">Thực thu</th></tr></thead>
            <tbody><tr><td>{branchName}</td><td className="numeric">{snapshot?.orders ?? '—'}</td><td className="numeric">{snapshot ? money(total) : '—'}</td></tr></tbody></table></div>
        </section>
      </div>
      <div className="overview-stack">
        <section className="card attention">
          <div className="panel-heading">
            <div><h2>Trung tâm tác vụ</h2><p>Theo chi nhánh đang xem</p></div>
            <button className="button" onClick={() => setRefresh(value => value + 1)}>Làm mới</button>
          </div>
          <div className="attention-grid">
            {attention.map(task => <button key={task.label} className="queue" onClick={() => open(task.page)}>
              <span>{task.label}</span><b>{task.count ?? '—'}</b>
            </button>)}
          </div>
          {snapshot && !error && attention.every(task => task.count === 0) && <p className="attention-clear">Hiện không có tác vụ cần xử lý trong nhóm này.</p>}
        </section>
        <section className="card">
          <div className="panel-heading"><div><h2>Cơ cấu thực thu</h2><p>Theo kênh tạo đơn trong kỳ</p></div></div>
          {snapshot?.channels?.length ? <ul className="channel-list">{snapshot.channels.map(channel => <li key={channel.source}>
            <div className="row"><span>{sources[channel.source] ?? channel.source}</span><strong>{money(channel.value)}</strong></div>
            <span className="channel-share">{percent.format(channel.value / Math.max(total, 1))} tổng thực thu</span>
            <progress value={channel.value} max={Math.max(total, 1)} aria-label={'Tỷ trọng ' + (sources[channel.source] ?? channel.source)} />
          </li>)}</ul> : <p className="empty-state">{snapshot?.channels ? 'Chưa phát sinh thực thu trong kỳ.' : 'Chưa có số liệu theo kênh.'}</p>}
        </section>
      </div>
    </div>

    <section className="card">
      <div className="panel-heading"><div><h2>Đơn cần giao hôm nay</h2><p>Đơn có khung giao hôm nay và còn đang xử lý</p></div><button className="text-button" onClick={() => open('Đơn hàng')}>Xem đơn hàng ↗</button></div>
      <OrdersTable orders={snapshot?.deliveries} delivery />
    </section>
    <div className="overview-pair">
      <OverviewRows title="Lô hàng và hạn sử dụng" path="batches" token={token} branch={branch} open={() => open('Lô và hạn sử dụng')} />
      <section className="card">
        <div className="panel-heading"><div><h2>Sản phẩm bán chạy</h2><p>Theo số lượng thực giao sau hoàn trả</p></div></div>
        {snapshot?.top.length ? <ol className="ranking">{snapshot.top.map(product => <li key={product.product_id}><span>{product.name}</span><strong>{number.format(product.qty)}</strong></li>)}</ol> :
          <p className="empty-state">{snapshot ? 'Chưa có sản phẩm từ đơn hoàn thành trong kỳ.' : 'Chưa có số liệu để hiển thị.'}</p>}
      </section>
    </div>
    <section className="card">
      <div className="panel-heading"><h2>Đơn hàng gần đây</h2><button className="text-button" onClick={() => open('Đơn hàng')}>Xem đơn hàng ↗</button></div>
      <OrdersTable orders={snapshot?.recent} />
    </section>
    <div className="overview-pair">
      <OverviewRows title="Chăm sóc khách hàng" path="tickets" token={token} branch={branch} open={() => open('Hỗ trợ & đổi trả')} />
      <OverviewRows title="Hoạt động gần đây" path="logs" token={token} branch={branch} open={() => open('Nhật ký hoạt động')} />
    </div>
  </div>;
}
