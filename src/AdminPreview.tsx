import { useEffect, useState } from 'react';
import { SquaresFour, ClipboardText, Storefront, Package, Truck, ChartLine, Wallet, ArrowUpRight, List, X, CaretRight, Clock } from '@phosphor-icons/react';
import logo from './assets/konni-mart-logo.jpg';
import { api } from './services/api';
import type { Product } from './types';
import './admin-preview.css';

const branches = ['Cầu Giấy', 'Đống Đa'];
const states = ['Chờ nhận', 'Đang soạn', 'Đang giao', 'Đã giao'];
const cash = (n: number) => n.toLocaleString('vi-VN') + ' ₫';
const menu = [
  { group: 'Không gian quản trị', items: [{ name: 'Tổng quan', icon: SquaresFour }] },
  { group: 'Vận hành cửa hàng', items: [{ name: 'Đơn hàng', icon: ClipboardText }, { name: 'Giao nhận', icon: Truck }, { name: 'Sản phẩm', icon: Package }] },
  { group: 'Phân tích', items: [{ name: 'Báo cáo thu tiền', icon: ChartLine }, { name: 'Chi nhánh', icon: Storefront }] },
];

export default function AdminPreview() {
  const [products, setProducts] = useState<Product[]>([]);
  const [page, setPage] = useState('Tổng quan');
  const [branch, setBranch] = useState('Tất cả chi nhánh');
  const [days, setDays] = useState(7);
  const [status, setStatus] = useState('');
  const [query, setQuery] = useState('');
  const [mobile, setMobile] = useState(false);
  const [point, setPoint] = useState<number | null>(null);
  const [selectedDay, setSelectedDay] = useState<number | null>(null);

  useEffect(() => {
    let active = true;
    api
      .catalog()
      .then((c) => {
        if (active) setProducts(c.products);
      })
      .catch(() => {});
    return () => {
      active = false;
    };
  }, []);

  const orders = products.length
    ? Array.from({ length: 84 }, (_, i) => {
        const product = products[i % products.length];
        return {
          id: 'KM-' + (26001 + i),
          branch: branches[Math.floor(i / 3) % 2],
          day: 1 + Math.floor(i / 12),
          status: states[(i + Math.floor(i / 12)) % 4],
          product,
          amount: product.price * (1 + (i % 3)),
        };
      })
    : [];

  const open = (name: string, filter = '') => {
    setSelectedDay(null);
    setPage(name);
    setStatus(filter);
    setQuery('');
    setMobile(false);
  };
  const rows = orders.filter((o) => (branch === 'Tất cả chi nhánh' || o.branch === branch) && o.day > 7 - days);
  const paid = rows.filter((o) => o.status === 'Đã giao');
  const sum = (arr: typeof rows) => arr.reduce((n, o) => n + o.amount, 0);
  const totals = Array.from({ length: days }, (_, i) => sum(paid.filter((o) => o.day === 8 - days + i)));
  const top = Math.max(1, ...totals);
  const x = (i: number) => 55 + (i * 510) / (days - 1);
  const y = (v: number) => 150 - (120 * v) / top;
  const cards = [
    { label: 'Thực thu', value: cash(sum(paid)), icon: Wallet, target: 'Báo cáo thu tiền', filter: '' },
    { label: 'Đơn chờ tiếp nhận', value: rows.filter((o) => o.status === states[0]).length, icon: ClipboardText, target: 'Đơn hàng', filter: states[0] },
    { label: 'Đơn đang giao', value: rows.filter((o) => o.status === states[2]).length, icon: Truck, target: 'Giao nhận', filter: states[2] },
  ];
  const breakdown = branches.map((b) => sum(paid.filter((o) => o.branch === b)));
  const table = (heads: string[], body: (string | number)[][]) => (
    <div className="km-table">
      <table>
        <thead>
          <tr>
            {heads.map((h) => (
              <th key={h}>{h}</th>
            ))}
          </tr>
        </thead>
        <tbody>
          {body.map((r) => (
            <tr key={r[0]}>
              {r.map((v, i) => (
                <td key={i}>{v}</td>
              ))}
            </tr>
          ))}
        </tbody>
      </table>
      {!body.length && <p>Chưa có kết quả phù hợp.</p>}
    </div>
  );
  const comparison = () =>
    table(
      ['Chi nhánh', 'Đơn hàng', 'Đã giao', 'Thực thu'],
      branches
        .filter((b) => branch === b || branch === 'Tất cả chi nhánh')
        .map((b) => [b, rows.filter((o) => o.branch === b).length, paid.filter((o) => o.branch === b).length, cash(sum(paid.filter((o) => o.branch === b)))])
    );
  const openDay = (i: number) => {
    open('Báo cáo thu tiền');
    setSelectedDay(8 - days + i);
  };
  const displayed = rows
    .filter(
      (o) =>
        (selectedDay === null || o.day === selectedDay) &&
        (!status || o.status === status) &&
        (page !== 'Báo cáo thu tiền' || o.status === 'Đã giao') &&
        (page !== 'Giao nhận' || ['Đang giao', 'Đã giao'].includes(o.status)) &&
        (o.id + ' ' + o.product.name).toLowerCase().includes(query.toLowerCase())
    )
    .reverse();

  return (
    <div className="km-admin">
      {mobile && <button className="km-shade" aria-label="Đóng menu" onClick={() => setMobile(false)} />}
      <aside className={mobile ? 'km-open' : ''}>
        <div className="km-brand">
          <img src={logo} alt="" />
          <b>KONNI MART</b>
        </div>
        {menu.map((g) => (
          <section key={g.group}>
            <small>{g.group}</small>
            {g.items.map(({ name, icon: I }) => (
              <button key={name} className={page === name ? 'active' : ''} onClick={() => open(name)}>
                <I size={19} />
                {name}
              </button>
            ))}
          </section>
        ))}
        <a href="#/home">
          Về cửa hàng <ArrowUpRight />
        </a>
      </aside>
      <div className="km-work">
        <header>
          <button className="km-toggle" aria-label="Mở menu" onClick={() => setMobile(true)}>
            <List />
          </button>
          <span>
            Quản trị <CaretRight /> <strong>{page}</strong>
          </span>
          <select
            aria-label="Chi nhánh"
            value={branch}
            onChange={(e) => {
              setBranch(e.target.value);
              setPoint(null);
            }}
          >
            {['Tất cả chi nhánh', ...branches].map((b) => (
              <option key={b}>{b}</option>
            ))}
          </select>
          <b className="km-avatar">KM</b>
        </header>
        <main>
          <div className="km-title">
            <div>
              <small>Dữ liệu Supabase · Tháng 12/2026</small>
              <h1>{page === 'Tổng quan' ? 'Tổng quan vận hành' : page}</h1>
            </div>
            <select
              aria-label="Khoảng ngày"
              value={days}
              onChange={(e) => {
                setSelectedDay(null);
                setDays(+e.target.value);
                setPoint(null);
              }}
            >
              <option value={7}>01/12 – 07/12</option>
              <option value={3}>05/12 – 07/12</option>
            </select>
          </div>
          {page === 'Tổng quan' ? (
            <>
              <div className="km-cards">
                {cards.map(({ label, value, icon: I, target, filter }) => (
                  <button key={label} onClick={() => open(target, filter)}>
                    <span>
                      {label}
                      <I />
                    </span>
                    <strong>{value}</strong>
                    <footer>
                      Xem chi tiết <ArrowUpRight />
                    </footer>
                  </button>
                ))}
              </div>
              <div className="km-grid">
                <article>
                  <h2>Thực thu theo ngày</h2>
                  <small>Đơn vị VND · {branch}</small>
                  <p className="km-legend">● Thực thu</p>
                  <svg viewBox="0 0 600 185" role="img" aria-label="Biểu đồ đường thực thu theo ngày">
                    {[0, 1, 2, 3].map((i) => (
                      <g key={i}>
                        <line x1="55" x2="565" y1={y((top * i) / 3)} y2={y((top * i) / 3)} stroke="#e6ded7" strokeDasharray="3 4" />
                        <text x="46" y={y((top * i) / 3) + 4} textAnchor="end">
                          {Math.round((top * i) / 3000)}k
                        </text>
                      </g>
                    ))}
                    <polyline points={totals.map((v, i) => x(i) + ',' + y(v)).join(' ')} fill="none" stroke="#bb1732" strokeWidth="3" />
                    {totals.map((v, i) => (
                      <g key={i}>
                        <circle cx={x(i)} cy={y(v)} r={point === i ? 6 : 4} fill="#bb1732" />
                        <circle
                          tabIndex={0}
                          aria-label={8 - days + i + '/12 ' + cash(v)}
                          onFocus={() => setPoint(i)}
                          onMouseEnter={() => setPoint(i)}
                          role="button"
                          onKeyDown={(e) => {
                            if (e.key === 'Enter' || e.key === ' ') {
                              e.preventDefault();
                              openDay(i);
                            }
                          }}
                          onClick={() => openDay(i)}
                          cx={x(i)}
                          cy={y(v)}
                          r="13"
                          fill="transparent"
                        />
                        <text x={x(i)} y="175" textAnchor="middle">
                          {8 - days + i}/12
                        </text>
                      </g>
                    ))}
                  </svg>
                  <footer>
                    {point === null ? 'Tổng kỳ' : 8 - days + point + '/12'} <b>{cash(point === null ? sum(paid) : totals[point])}</b>
                  </footer>
                </article>
                <div className="km-right">
                  <article>
                    <h2>
                      <Clock /> Việc cần xử lý
                    </h2>
                    {states.slice(0, 3).map((s) => (
                      <button className="km-task" onClick={() => open('Đơn hàng', s)} key={s}>
                        {s}
                        <b>{rows.filter((o) => o.status === s).length} ›</b>
                      </button>
                    ))}
                  </article>
                  <article>
                    <h2>Cơ cấu thực thu</h2>
                    <div className="km-share">
                      <i style={{ background: 'conic-gradient(#bd1935 0 ' + (100 * breakdown[0]) / (sum(paid) || 1) + '%, #c49c61 0)' }} />
                      <div>
                        {branches.map((b, i) => (
                          <p key={b}>
                            {b} <b>{cash(breakdown[i])}</b>
                          </p>
                        ))}
                      </div>
                    </div>
                  </article>
                </div>
                <article className="km-compare">
                  <h2>Đối chiếu chi nhánh</h2>
                  {comparison()}
                </article>
              </div>
            </>
          ) : (
            <article>
              <h2>{page === 'Chi nhánh' ? 'Đối chiếu chi nhánh' : page === 'Sản phẩm' ? 'Danh mục sản phẩm' : 'Danh sách giao dịch'}</h2>
              {page === 'Chi nhánh' ? (
                comparison()
              ) : (
                <>
                  <div className="km-tools">
                    {selectedDay !== null && (
                      <button onClick={() => setSelectedDay(null)}>
                        {selectedDay}/12 <X />
                      </button>
                    )}
                    <input
                      aria-label="Tìm kiếm"
                      placeholder={page === 'Sản phẩm' ? 'Tìm tên sản phẩm…' : 'Tìm mã đơn, tên sản phẩm…'}
                      value={query}
                      onChange={(e) => setQuery(e.target.value)}
                    />
                    {status && (
                      <button onClick={() => setStatus('')}>
                        {status} <X />
                      </button>
                    )}
                  </div>
                  {page === 'Sản phẩm'
                    ? table(
                        ['SKU', 'Sản phẩm', 'Quy cách', 'Giá bán'],
                        products.filter((p: Product) => p.name.toLowerCase().includes(query.toLowerCase())).map((p: Product) => [p.id, p.name, p.unit, cash(p.price)])
                      )
                    : table(
                        ['Mã đơn', 'Chi nhánh', 'Ngày', 'Trạng thái', 'Giá trị'],
                        displayed.map((o) => [o.id, o.branch, o.day + '/12', o.status, cash(o.amount)])
                      )}
                </>
              )}
            </article>
          )}
        </main>
      </div>
    </div>
  );
}
