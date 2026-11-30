import { useCallback, useEffect, useMemo, useState, type FormEvent } from 'react';
import {
  ArrowClockwise,
  CaretLeft,
  CaretRight,
  ChartLineUp,
  CheckCircle,
  ClipboardText,
  Clock,
  Coins,
  CurrencyCircleDollar,
  Download,
  Key,
  Lock,
  MagnifyingGlass,
  Package,
  Plus,
  Receipt,
  ShieldCheck,
  ShieldWarning,
  Users,
  WarningCircle,
  XCircle,
} from '@phosphor-icons/react';
import { Modal, money } from '../components';
import { adminApi, can, downloadAdminFile } from './adminApi';
import type {
  AdminOrder,
  AdminRole,
  AdminSessionItem,
  AdminUserItem,
  ApprovalItem,
  AuditEntry,
  CodReconciliation,
  ReportsData,
} from './types';

const roleLabels: Record<AdminRole, string> = {
  owner: 'Chủ cửa hàng (Toàn quyền)',
  manager: 'Quản lý vận hành',
  staff_orders: 'Nhân viên xử lý đơn',
  staff_warehouse: 'Nhân viên kho hàng',
};

interface Props {
  token: string;
  email: string;
  role: AdminRole;
  mode: 'cod' | 'reports' | 'approvals' | 'users' | 'audit' | 'incidents';
  onNotify: (msg: string, isErr?: boolean) => void;
  onRefreshOverview: () => void;
}

const PAGE_SIZE = 10;

function PaginationBar({
  page,
  total,
  pageSize = PAGE_SIZE,
  label,
  onChange,
}: {
  page: number;
  total: number;
  pageSize?: number;
  label: string;
  onChange: (next: number) => void;
}) {
  const totalPages = Math.max(1, Math.ceil(total / pageSize));
  const safePage = Math.min(page, totalPages);
  const start = total === 0 ? 0 : (safePage - 1) * pageSize + 1;
  const end = Math.min(total, safePage * pageSize);
  const pages = Array.from({ length: totalPages }, (_, i) => i + 1).slice(Math.max(0, safePage - 3), Math.max(5, safePage + 2));

  return (
    <div className="ap-pagination">
      <span>Hiển thị {start} – {end} trên {total} {label}</span>
      <div className="ap-page-nums">
        <button type="button" disabled={safePage <= 1} aria-label="Trang trước" onClick={() => onChange(safePage - 1)}>
          <CaretLeft size={14} />
        </button>
        {pages.map(p => (
          <button key={p} type="button" className={p === safePage ? 'active' : ''} onClick={() => onChange(p)}>
            {p}
          </button>
        ))}
        <button type="button" disabled={safePage >= totalPages} aria-label="Trang sau" onClick={() => onChange(safePage + 1)}>
          <CaretRight size={14} />
        </button>
      </div>
    </div>
  );
}

export function FinanceSystemSection({ token, email, role, mode, onNotify, onRefreshOverview }: Props) {
  // COD
  const [unreconciled, setUnreconciled] = useState<AdminOrder[]>([]);
  const [reconciliations, setReconciliations] = useState<CodReconciliation[]>([]);
  const [codSelected, setCodSelected] = useState<string[]>([]);
  const [codShipper, setCodShipper] = useState('');
  const [codActual, setCodActual] = useState(0);
  const [codNote, setCodNote] = useState('');
  const [codSearch, setCodSearch] = useState('');
  const [codPage, setCodPage] = useState(1);

  // Reports & Incidents
  const [reports, setReports] = useState<ReportsData | null>(null);
  const [incidentsData, setIncidentsData] = useState<{ incidents: ReportsData['incidents']; health: ReportsData['health'] } | null>(null);
  const [incTab, setIncTab] = useState<'all' | 'high' | 'medium' | 'low'>('all');
  const [incSearch, setIncSearch] = useState('');

  // Approvals
  const [approvals, setApprovals] = useState<ApprovalItem[]>([]);
  const [appTab, setAppTab] = useState<'all' | 'pending' | 'approved' | 'rejected'>('all');
  const [appSearch, setAppSearch] = useState('');
  const [appPage, setAppPage] = useState(1);

  // Users & Sessions
  const [users, setUsers] = useState<AdminUserItem[]>([]);
  const [sessions, setSessions] = useState<AdminSessionItem[]>([]);
  const [userSearch, setUserSearch] = useState('');
  const [userRoleFilter, setUserRoleFilter] = useState<'all' | AdminRole>('all');
  const [userModal, setUserModal] = useState(false);
  const [userForm, setUserForm] = useState({ email: '', name: '', role: 'staff_orders' as AdminRole, password: '', active: true });
  const [pwForm, setPwForm] = useState({ currentPassword: '', newPassword: '' });

  // Audit
  const [auditItems, setAuditItems] = useState<AuditEntry[]>([]);
  const [auditTotal, setAuditTotal] = useState(0);
  const [auditPage, setAuditPage] = useState(1);
  const [auditQ, setAuditQ] = useState('');
  const [auditPrefix, setAuditPrefix] = useState('');

  const load = useCallback(async () => {
    try {
      if (mode === 'cod') {
        const res = await adminApi.cod(token);
        setUnreconciled(res.unreconciledOrders);
        setReconciliations(res.reconciliations);
        setCodSelected([]);
        setCodActual(0);
      } else if (mode === 'reports') {
        setReports(await adminApi.reports(token));
      } else if (mode === 'approvals') {
        setApprovals(await adminApi.approvals(token));
      } else if (mode === 'users') {
        const [u, s] = await Promise.all([adminApi.users(token), adminApi.sessions(token)]);
        setUsers(u);
        setSessions(s);
      } else if (mode === 'audit') {
        const res = await adminApi.auditQuery(token, { page: auditPage, limit: 25, q: auditQ, prefix: auditPrefix });
        setAuditItems(res.items);
        setAuditTotal(res.total);
      } else if (mode === 'incidents') {
        setIncidentsData(await adminApi.incidents(token));
      }
    } catch (e) {
      onNotify((e as Error).message, true);
    }
  }, [token, mode, auditPage, auditQ, auditPrefix, onNotify]);

  useEffect(() => {
    load();
  }, [load]);

  const expectedCod = unreconciled.filter(o => codSelected.includes(o.id)).reduce((s, o) => s + o.total, 0);

  useEffect(() => {
    setCodActual(expectedCod);
  }, [expectedCod]);

  async function submitCodReconcile(e: FormEvent) {
    e.preventDefault();
    if (!codSelected.length) return;
    try {
      await adminApi.reconcileCod(token, {
        orderIds: codSelected,
        shipperName: codShipper,
        actualAmount: codActual,
        note: codNote,
      });
      onNotify(`Đã chốt phiếu đối soát ${codSelected.length} đơn.`);
      setCodShipper('');
      setCodNote('');
      await load();
      onRefreshOverview();
    } catch (err) {
      onNotify((err as Error).message, true);
    }
  }

  const filteredUnreconciled = useMemo(() => {
    const term = codSearch.trim().toLowerCase();
    if (!term) return unreconciled;
    return unreconciled.filter(o => `${o.id} ${o.customer.name} ${o.shipperName || ''}`.toLowerCase().includes(term));
  }, [unreconciled, codSearch]);

  const filteredApprovals = useMemo(() => {
    const term = appSearch.trim().toLowerCase();
    return approvals.filter(a => {
      if (appTab !== 'all' && a.status !== appTab) return false;
      if (term) {
        const hay = `${a.id} ${a.action_type} ${a.title} ${a.requested_by}`.toLowerCase();
        if (!hay.includes(term)) return false;
      }
      return true;
    });
  }, [approvals, appTab, appSearch]);

  const filteredUsers = useMemo(() => {
    const term = userSearch.trim().toLowerCase();
    return users.filter(u => {
      if (userRoleFilter !== 'all' && u.role !== userRoleFilter) return false;
      if (term) {
        const hay = `${u.email} ${u.name} ${roleLabels[u.role]}`.toLowerCase();
        if (!hay.includes(term)) return false;
      }
      return true;
    });
  }, [users, userRoleFilter, userSearch]);

  const filteredIncidents = useMemo(() => {
    const list = incidentsData?.incidents || [];
    const term = incSearch.trim().toLowerCase();
    return list.filter(inc => {
      if (incTab !== 'all' && inc.severity !== incTab) return false;
      if (term && !`${inc.id} ${inc.area} ${inc.title} ${inc.target}`.toLowerCase().includes(term)) return false;
      return true;
    });
  }, [incidentsData, incTab, incSearch]);

  if (mode === 'cod') {
    const pendingTotal = unreconciled.reduce((s, o) => s + o.total, 0);
    const totalVariance = reconciliations.reduce((s, r) => s + r.variance, 0);
    const recRows = reconciliations.slice((codPage - 1) * PAGE_SIZE, codPage * PAGE_SIZE);

    return (
      <>
        <div className="ap-page-head">
          <div>
            <h2>Đối soát COD</h2>
            <p>Đối chiếu tiền thu hộ từ shipper cho các đơn hoàn tất và lưu biên bản quyết toán.</p>
          </div>
          <div className="ap-toolbar">
            {can(role, 'reports.read') && (
              <button type="button" className="ap-btn sm" onClick={() => downloadAdminFile(token, '/export/cod', 'konni-mart-cod.csv')}>
                <Download size={15} /> Xuất CSV
              </button>
            )}
          </div>
        </div>

        <div className="ap-kpi-grid">
          <div className="ap-stat5">
            <span className="ap-stat5-icon amber"><Clock size={18} weight="duotone" /></span>
            <div>
              <small>Đơn chờ đối soát</small>
              <strong>{unreconciled.length}</strong>
              <span>Đang chọn {codSelected.length} đơn</span>
            </div>
          </div>
          <div className="ap-stat5">
            <span className="ap-stat5-icon blue"><CurrencyCircleDollar size={18} weight="duotone" /></span>
            <div>
              <small>Tiền chờ thu hộ</small>
              <strong>{money(pendingTotal)}</strong>
              <span>Đã chọn: {money(expectedCod)}</span>
            </div>
          </div>
          <div className="ap-stat5">
            <span className="ap-stat5-icon mint"><CheckCircle size={18} weight="duotone" /></span>
            <div>
              <small>Biên bản đã chốt</small>
              <strong>{reconciliations.length}</strong>
              <span>Lịch sử quyết toán COD</span>
            </div>
          </div>
          <div className="ap-stat5">
            <span className={`ap-stat5-icon ${totalVariance === 0 ? 'mint' : 'rose'}`}><WarningCircle size={18} weight="duotone" /></span>
            <div>
              <small>Tổng chênh lệch lũy kế</small>
              <strong>{money(totalVariance)}</strong>
              <span>{totalVariance === 0 ? 'Khớp số 100%' : 'Có chênh lệch cần kiểm'}</span>
            </div>
          </div>
        </div>

        <div className="ap-grid-equal">
          <div className="ap-panel">
            <div className="ap-panel-head">
              <div>
                <h3>Đơn hoàn tất chờ đối soát COD</h3>
                <p>Chọn các đơn shipper đã giao để lập biên bản thu tiền.</p>
              </div>
            </div>

            <div className="ap-toolbar">
              <div className="ap-search-wrap" style={{ flex: 1 }}>
                <MagnifyingGlass size={16} />
                <input className="ap-input" placeholder="Tìm mã đơn, tên khách, shipper…" value={codSearch} onChange={e => setCodSearch(e.target.value)} />
              </div>
              {filteredUnreconciled.length > 0 && (
                <button
                  type="button"
                  className="ap-btn sm"
                  onClick={() =>
                    setCodSelected(prev =>
                      prev.length === filteredUnreconciled.length ? [] : filteredUnreconciled.map(o => o.id),
                    )
                  }
                >
                  {codSelected.length === filteredUnreconciled.length ? 'Bỏ chọn tất cả' : 'Chọn tất cả'}
                </button>
              )}
            </div>

            <div className="ap-table-wrap">
              {!filteredUnreconciled.length ? (
                <div className="ap-empty-box">
                  <Receipt size={38} weight="duotone" />
                  <strong>Không còn đơn chờ đối soát</strong>
                  <p>Tất cả đơn hàng hoàn tất đã được đối soát thu hộ đầy đủ.</p>
                </div>
              ) : (
                <table className="ap-table">
                  <thead>
                    <tr>
                      <th style={{ width: 34 }} />
                      <th>Mã đơn</th>
                      <th>Shipper</th>
                      <th>Phải thu</th>
                    </tr>
                  </thead>
                  <tbody>
                    {filteredUnreconciled.map(o => (
                      <tr key={o.id}>
                        <td>
                          <input
                            type="checkbox"
                            checked={codSelected.includes(o.id)}
                            onChange={e => setCodSelected(prev => (e.target.checked ? [...prev, o.id] : prev.filter(x => x !== o.id)))}
                          />
                        </td>
                        <td>
                          <strong>{o.id}</strong>
                          <div><small>{o.customer.name}</small></div>
                        </td>
                        <td>{o.shipperName || 'Chưa gán'}</td>
                        <td><strong>{money(o.total)}</strong></td>
                      </tr>
                    ))}
                  </tbody>
                </table>
              )}
            </div>

            {can(role, 'cod.write') && codSelected.length > 0 && (
              <form onSubmit={submitCodReconcile} className="ap-form-grid" style={{ marginTop: 14 }}>
                <div className="ap-field">
                  <label htmlFor="cod-shipper">Shipper / Người nộp</label>
                  <input id="cod-shipper" className="ap-input" value={codShipper} onChange={e => setCodShipper(e.target.value)} placeholder="Tên shipper" />
                </div>
                <div className="ap-field">
                  <label htmlFor="cod-actual">Tiền thực nhận (Phải thu: {money(expectedCod)})</label>
                  <input id="cod-actual" className="ap-input" type="number" min={0} value={codActual} onChange={e => setCodActual(Number(e.target.value))} />
                </div>
                <div className="ap-field wide">
                  <label htmlFor="cod-note">Ghi chú chênh lệch (nếu có)</label>
                  <input id="cod-note" className="ap-input" value={codNote} onChange={e => setCodNote(e.target.value)} />
                </div>
                <button type="submit" className="ap-btn primary ap-field wide">Chốt đối soát {codSelected.length} đơn</button>
              </form>
            )}
          </div>

          <div className="ap-panel">
            <div className="ap-panel-head">
              <div>
                <h3>Lịch sử biên bản đối soát COD</h3>
                <p>Đối chiếu tiền thực nhận và chênh lệch từng đợt thu hộ.</p>
              </div>
            </div>
            <div className="ap-table-wrap">
              {!recRows.length ? (
                <div className="ap-empty-box">
                  <CheckCircle size={38} weight="duotone" />
                  <strong>Chưa có biên bản đối soát nào</strong>
                  <p>Biên bản quyết toán COD sau khi chốt sẽ hiển thị tại đây.</p>
                </div>
              ) : (
                <table className="ap-table">
                  <thead>
                    <tr>
                      <th>Mã phiếu</th>
                      <th>Số đơn</th>
                      <th>Phải thu</th>
                      <th>Thực thu</th>
                      <th>Chênh lệch</th>
                      <th>Người chốt</th>
                    </tr>
                  </thead>
                  <tbody>
                    {recRows.map(r => (
                      <tr key={r.id}>
                        <td>
                          <strong>{r.id}</strong>
                          <div><small>{r.shipper_name || 'Cửa hàng'}</small></div>
                        </td>
                        <td>{r.orderIds.length} đơn</td>
                        <td>{money(r.expected_amount)}</td>
                        <td><strong>{money(r.actual_amount)}</strong></td>
                        <td>
                          <span className={`ap-badge ${r.variance === 0 ? 'green' : 'red'}`}>
                            {r.variance === 0 ? 'Khớp 0đ' : money(r.variance)}
                          </span>
                        </td>
                        <td><small>{r.actor}</small></td>
                      </tr>
                    ))}
                  </tbody>
                </table>
              )}
            </div>
            <PaginationBar page={codPage} total={reconciliations.length} label="biên bản" onChange={setCodPage} />
          </div>
        </div>
      </>
    );
  }

  if (mode === 'reports') {
    const pl = reports?.profitLoss;
    return (
      <>
        <div className="ap-page-head">
          <div>
            <h2>Báo cáo & Xuất CSV</h2>
            <p>Tổng hợp doanh thu thuần, giá vốn ước tính, hao hụt kho, hiệu quả khuyến mãi và hành vi tìm kiếm.</p>
          </div>
          <div className="ap-toolbar">
            <button type="button" className="ap-btn sm" onClick={() => downloadAdminFile(token, '/export/orders', 'konni-mart-orders.csv')}>
              <Download size={14} /> Đơn hàng CSV
            </button>
            <button type="button" className="ap-btn sm" onClick={() => downloadAdminFile(token, '/export/inventory', 'konni-mart-inventory.csv')}>
              <Download size={14} /> Tồn kho CSV
            </button>
            <button type="button" className="ap-btn sm" onClick={() => downloadAdminFile(token, '/export/movements', 'konni-mart-ledger.csv')}>
              <Download size={14} /> Sổ kho CSV
            </button>
            <button type="button" className="ap-btn primary sm" onClick={() => downloadAdminFile(token, '/export/cod', 'konni-mart-cod.csv')}>
              <Download size={14} /> Đối soát COD CSV
            </button>
          </div>
        </div>

        {pl && (
          <div className="ap-kpi-grid">
            <div className="ap-stat5">
              <span className="ap-stat5-icon mint"><ChartLineUp size={18} weight="duotone" /></span>
              <div>
                <small>Doanh thu thuần (hoàn tất)</small>
                <strong>{money(pl.netRevenue)}</strong>
                <span>Giảm giá: {money(pl.totalDiscounts)} · Hoàn: {money(pl.approvedRefunds)}</span>
              </div>
            </div>
            <div className="ap-stat5">
              <span className="ap-stat5-icon amber"><Coins size={18} weight="duotone" /></span>
              <div>
                <small>Giá vốn & Hao hụt</small>
                <strong>{money(pl.estimatedCogs + pl.wasteValue)}</strong>
                <span>Giá vốn: {money(pl.estimatedCogs)} · Hủy: {money(pl.wasteValue)}</span>
              </div>
            </div>
            <div className="ap-stat5">
              <span className={`ap-stat5-icon ${pl.grossProfit >= 0 ? 'blue' : 'rose'}`}><CurrencyCircleDollar size={18} weight="duotone" /></span>
              <div>
                <small>Lãi gộp ước tính</small>
                <strong>{money(pl.grossProfit)}</strong>
                <span>Biên lãi gộp: {pl.marginPercent}%</span>
              </div>
            </div>
            <div className="ap-stat5">
              <span className="ap-stat5-icon rose"><Package size={18} weight="duotone" /></span>
              <div>
                <small>Giá trị tồn kho hiện tại</small>
                <strong>{money(reports?.inventoryValuation || 0)}</strong>
                <span>Ship thu hộ: {money(pl.totalShippingCollected)}</span>
              </div>
            </div>
          </div>
        )}

        <div className="ap-grid-equal">
          <div className="ap-panel">
            <div className="ap-panel-head">
              <div>
                <h3>Hiệu quả chương trình ưu đãi</h3>
                <p>Đo lường số lượt sử dụng, chi phí giảm giá và doanh thu kéo theo.</p>
              </div>
            </div>
            <div className="ap-table-wrap">
              {!(reports?.promotionPerformance || []).length ? (
                <div className="ap-empty-box">
                  <Receipt size={36} weight="duotone" />
                  <strong>Chưa có dữ liệu sử dụng mã ưu đãi</strong>
                  <p>Khi khách hàng đặt đơn có áp dụng mã khuyến mãi, hiệu quả sẽ tổng hợp tại đây.</p>
                </div>
              ) : (
                <table className="ap-table">
                  <thead>
                    <tr>
                      <th>Mã ưu đãi</th>
                      <th>Lượt dùng</th>
                      <th>Tổng giảm giá</th>
                      <th>Doanh thu mang lại</th>
                    </tr>
                  </thead>
                  <tbody>
                    {(reports?.promotionPerformance || []).map(p => (
                      <tr key={p.code}>
                        <td><strong>{p.code}</strong></td>
                        <td>{p.uses}</td>
                        <td>{money(p.discountSum)}</td>
                        <td><strong>{money(p.revenueSum)}</strong></td>
                      </tr>
                    ))}
                  </tbody>
                </table>
              )}
            </div>
          </div>

          <div className="ap-panel">
            <div className="ap-panel-head">
              <div>
                <h3>Phân tích Tìm kiếm (Search & Zero-result)</h3>
                <p>Từ khóa khách tìm nhiều nhất và từ khóa chưa có sản phẩm phù hợp.</p>
              </div>
            </div>
            <div className="ap-table-wrap">
              {!reports?.searchAnalytics.topQueries.length ? (
                <div className="ap-empty-box">
                  <MagnifyingGlass size={36} weight="duotone" />
                  <strong>Chưa ghi nhận lượt tìm kiếm nào</strong>
                  <p>Thống kê hành vi tìm kiếm trên Mini App sẽ hiển thị tại đây.</p>
                </div>
              ) : (
                <table className="ap-table">
                  <thead>
                    <tr>
                      <th>Từ khóa</th>
                      <th>Lượt tìm</th>
                      <th>Kết quả ít nhất</th>
                    </tr>
                  </thead>
                  <tbody>
                    {reports.searchAnalytics.topQueries.map(q => (
                      <tr key={q.query}>
                        <td><strong>{q.query}</strong></td>
                        <td>{q.hits}</td>
                        <td>
                          {q.minResults === 0
                            ? <span className="ap-badge red">0 kết quả (Cần nhập thêm)</span>
                            : <span className="ap-badge green">{q.minResults} SP</span>}
                        </td>
                      </tr>
                    ))}
                  </tbody>
                </table>
              )}
            </div>
          </div>
        </div>
      </>
    );
  }

  if (mode === 'approvals') {
    const pendingCount = approvals.filter(a => a.status === 'pending').length;
    const approvedCount = approvals.filter(a => a.status === 'approved').length;
    const rejectedCount = approvals.filter(a => a.status === 'rejected').length;
    const rows = filteredApprovals.slice((appPage - 1) * PAGE_SIZE, appPage * PAGE_SIZE);

    return (
      <>
        <div className="ap-page-head">
          <div>
            <h2>Phê duyệt 2 lớp</h2>
            <p>Các thao tác điều chỉnh tồn kho lớn hoặc hoàn tiền vượt ngưỡng chờ Quản lý / Chủ cửa hàng phê duyệt.</p>
          </div>
        </div>

        <div className="ap-kpi-grid">
          <div className="ap-stat5">
            <span className="ap-stat5-icon blue"><ClipboardText size={18} weight="duotone" /></span>
            <div>
              <small>Tổng yêu cầu duyệt</small>
              <strong>{approvals.length}</strong>
              <span>Quy trình Maker-Checker</span>
            </div>
          </div>
          <div className="ap-stat5">
            <span className="ap-stat5-icon amber"><Clock size={18} weight="duotone" /></span>
            <div>
              <small>Đang chờ duyệt</small>
              <strong>{pendingCount}</strong>
              <span>Cần xử lý kịp thời</span>
            </div>
          </div>
          <div className="ap-stat5">
            <span className="ap-stat5-icon mint"><CheckCircle size={18} weight="duotone" /></span>
            <div>
              <small>Đã phê duyệt</small>
              <strong>{approvedCount}</strong>
              <span>Đã áp dụng xuống hệ thống</span>
            </div>
          </div>
          <div className="ap-stat5">
            <span className="ap-stat5-icon rose"><XCircle size={18} weight="duotone" /></span>
            <div>
              <small>Đã từ chối</small>
              <strong>{rejectedCount}</strong>
              <span>Chưa đạt điều kiện chứng từ</span>
            </div>
          </div>
        </div>

        <div className="ap-panel">
          <div className="ap-underline-tabs">
            <button type="button" className={appTab === 'all' ? 'active' : ''} onClick={() => { setAppTab('all'); setAppPage(1); }}>Tất cả ({approvals.length})</button>
            <button type="button" className={appTab === 'pending' ? 'active' : ''} onClick={() => { setAppTab('pending'); setAppPage(1); }}>Chờ duyệt ({pendingCount})</button>
            <button type="button" className={appTab === 'approved' ? 'active' : ''} onClick={() => { setAppTab('approved'); setAppPage(1); }}>Đã duyệt ({approvedCount})</button>
            <button type="button" className={appTab === 'rejected' ? 'active' : ''} onClick={() => { setAppTab('rejected'); setAppPage(1); }}>Đã từ chối ({rejectedCount})</button>
          </div>

          <div className="ap-toolbar" style={{ marginTop: 14 }}>
            <div className="ap-search-wrap" style={{ flex: 1 }}>
              <MagnifyingGlass size={16} />
              <input className="ap-input" placeholder="Tìm mã yêu cầu, nội dung, người đề xuất…" value={appSearch} onChange={e => { setAppSearch(e.target.value); setAppPage(1); }} />
            </div>
          </div>

          <div className="ap-table-wrap">
            {!rows.length ? (
              <div className="ap-empty-box">
                <ShieldCheck size={40} weight="duotone" />
                <strong>Chưa có yêu cầu phê duyệt nào</strong>
                <p>Các thao tác vượt ngưỡng an toàn sẽ tự động tạo phiếu chờ duyệt tại đây.</p>
              </div>
            ) : (
              <table className="ap-table">
                <thead>
                  <tr>
                    <th>Mã</th>
                    <th>Nội dung đề xuất</th>
                    <th>Giá trị ảnh hưởng</th>
                    <th>Người đề xuất</th>
                    <th>Trạng thái</th>
                    <th>Người duyệt</th>
                    <th>Thao tác</th>
                  </tr>
                </thead>
                <tbody>
                  {rows.map(a => (
                    <tr key={a.id}>
                      <td>
                        <strong>{a.id}</strong>
                        <div><small>{a.action_type}</small></div>
                      </td>
                      <td>{a.title}</td>
                      <td>{a.impact_amount ? <strong>{money(a.impact_amount)}</strong> : '—'}</td>
                      <td>{a.requested_by}</td>
                      <td>
                        <span className={`ap-badge ${a.status === 'approved' ? 'green' : a.status === 'rejected' ? 'red' : 'amber'}`}>
                          {a.status === 'approved' ? 'Đã duyệt' : a.status === 'rejected' ? 'Từ chối' : 'Chờ duyệt'}
                        </span>
                      </td>
                      <td><small>{a.reviewed_by || '—'}</small></td>
                      <td>
                        {a.status === 'pending' && can(role, 'approvals.review') && (
                          <div className="ap-toolbar">
                            <button
                              type="button"
                              className="ap-btn sm primary"
                              onClick={async () => {
                                await adminApi.reviewApproval(token, a.id, 'approved', 'Đã kiểm tra hợp lệ');
                                onNotify(`Đã duyệt ${a.id}`);
                                await load();
                                onRefreshOverview();
                              }}
                            >
                              Duyệt
                            </button>
                            <button
                              type="button"
                              className="ap-btn sm danger"
                              onClick={async () => {
                                await adminApi.reviewApproval(token, a.id, 'rejected', 'Chưa đủ chứng từ');
                                onNotify(`Đã từ chối ${a.id}`);
                                await load();
                              }}
                            >
                              Từ chối
                            </button>
                          </div>
                        )}
                      </td>
                    </tr>
                  ))}
                </tbody>
              </table>
            )}
          </div>

          <PaginationBar page={appPage} total={filteredApprovals.length} label="yêu cầu" onChange={setAppPage} />
        </div>
      </>
    );
  }

  if (mode === 'users') {
    const activeUsers = users.filter(u => u.active).length;
    const lockedUsers = users.filter(u => !u.active).length;

    return (
      <>
        <div className="ap-page-head">
          <div>
            <h2>Nhân viên & Phân quyền</h2>
            <p>Phân tách quyền Chủ cửa hàng, Quản lý, Nhân viên đơn hàng, Nhân viên kho và kiểm soát phiên đăng nhập.</p>
          </div>
          <div className="ap-toolbar">
            {role === 'owner' && (
              <button type="button" className="ap-btn primary sm" onClick={() => setUserModal(true)}>
                <Plus size={15} weight="bold" /> Thêm nhân viên
              </button>
            )}
          </div>
        </div>

        <div className="ap-kpi-grid">
          <div className="ap-stat5">
            <span className="ap-stat5-icon blue"><Users size={18} weight="duotone" /></span>
            <div>
              <small>Tổng tài khoản</small>
              <strong>{users.length}</strong>
              <span>Nhân sự quản trị hệ thống</span>
            </div>
          </div>
          <div className="ap-stat5">
            <span className="ap-stat5-icon mint"><CheckCircle size={18} weight="duotone" /></span>
            <div>
              <small>Đang hoạt động</small>
              <strong>{activeUsers}</strong>
              <span>Được phép truy cập Admin</span>
            </div>
          </div>
          <div className="ap-stat5">
            <span className="ap-stat5-icon rose"><Lock size={18} weight="duotone" /></span>
            <div>
              <small>Đã khóa tạm thời</small>
              <strong>{lockedUsers}</strong>
              <span>Không thể đăng nhập</span>
            </div>
          </div>
          <div className="ap-stat5">
            <span className="ap-stat5-icon amber"><Key size={18} weight="duotone" /></span>
            <div>
              <small>Phiên đang hoạt động</small>
              <strong>{sessions.length}</strong>
              <span>Quản lý thu hồi phiên từ xa</span>
            </div>
          </div>
        </div>

        <div className="ap-panel" style={{ marginBottom: 16 }}>
          <div className="ap-toolbar">
            <div className="ap-search-wrap" style={{ flex: 1 }}>
              <MagnifyingGlass size={16} />
              <input className="ap-input" placeholder="Tìm email hoặc họ tên nhân viên…" value={userSearch} onChange={e => setUserSearch(e.target.value)} />
            </div>
            <select className="ap-select" value={userRoleFilter} onChange={e => setUserRoleFilter(e.target.value as typeof userRoleFilter)}>
              <option value="all">Tất cả vai trò</option>
              {Object.entries(roleLabels).map(([k, v]) => (
                <option key={k} value={k}>{v}</option>
              ))}
            </select>
          </div>

          <div className="ap-table-wrap">
            <table className="ap-table">
              <thead>
                <tr>
                  <th>Email</th>
                  <th>Họ tên</th>
                  <th>Vai trò (RBAC)</th>
                  <th>Trạng thái</th>
                  <th>Thao tác</th>
                </tr>
              </thead>
              <tbody>
                {filteredUsers.map(u => (
                  <tr key={u.email}>
                    <td><strong>{u.email}</strong></td>
                    <td>{u.name}</td>
                    <td>
                      {role === 'owner' && u.email !== email ? (
                        <select
                          className="ap-select"
                          value={u.role}
                          onChange={async e => {
                            await adminApi.updateUser(token, u.email, { role: e.target.value });
                            onNotify(`Đã đổi vai trò ${u.email}`);
                            await load();
                          }}
                        >
                          {Object.entries(roleLabels).map(([k, v]) => (
                            <option key={k} value={k}>{v}</option>
                          ))}
                        </select>
                      ) : (
                        <span className="ap-badge blue">{roleLabels[u.role]}</span>
                      )}
                    </td>
                    <td>
                      <span className={`ap-badge ${u.active ? 'green' : 'red'}`}>
                        {u.active ? 'Hoạt động' : 'Đã khóa'}
                      </span>
                    </td>
                    <td>
                      {role === 'owner' && u.email !== email && (
                        <button
                          type="button"
                          className="ap-btn sm"
                          onClick={async () => {
                            await adminApi.updateUser(token, u.email, { active: !u.active });
                            onNotify('Đã cập nhật trạng thái tài khoản.');
                            await load();
                          }}
                        >
                          {u.active ? 'Khóa tài khoản' : 'Mở khóa'}
                        </button>
                      )}
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        </div>

        <div className="ap-grid-equal">
          <div className="ap-panel">
            <div className="ap-panel-head">
              <div>
                <h3>Phiên đăng nhập đang hoạt động</h3>
                <p>Thu hồi phiên từ xa nếu phát hiện thiết bị lạ.</p>
              </div>
            </div>
            <div className="ap-table-wrap">
              <table className="ap-table">
                <thead><tr><th>Tài khoản</th><th>Hết hạn</th><th>Thao tác</th></tr></thead>
                <tbody>
                  {sessions.map(s => (
                    <tr key={s.sessionId}>
                      <td>
                        <strong>{s.email}</strong>
                        <div><small>{s.sessionId} · {s.userAgent.slice(0, 42) || 'Browser'}</small></div>
                      </td>
                      <td><small>{new Date(s.expiresAt).toLocaleString('vi-VN')}</small></td>
                      <td>
                        {role === 'owner' && (
                          <button
                            type="button"
                            className="ap-btn sm danger"
                            onClick={async () => {
                              await adminApi.revokeSession(token, s.sessionId);
                              onNotify('Đã thu hồi phiên.');
                              await load();
                            }}
                          >
                            Thu hồi
                          </button>
                        )}
                      </td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          </div>

          <div className="ap-panel">
            <div className="ap-panel-head">
              <div>
                <h3>Đổi mật khẩu tài khoản hiện tại</h3>
                <p>Thu hồi toàn bộ phiên cũ sau khi cập nhật mật khẩu mới.</p>
              </div>
            </div>
            <form
              onSubmit={async e => {
                e.preventDefault();
                try {
                  await adminApi.changePassword(token, pwForm.currentPassword, pwForm.newPassword);
                  onNotify('Đã đổi mật khẩu. Vui lòng dùng mật khẩu mới cho lần đăng nhập tới.');
                  setPwForm({ currentPassword: '', newPassword: '' });
                } catch (err) {
                  onNotify((err as Error).message, true);
                }
              }}
              style={{ display: 'flex', flexDirection: 'column', gap: 12 }}
            >
              <div className="ap-field">
                <label htmlFor="pw-cur">Mật khẩu hiện tại</label>
                <input id="pw-cur" className="ap-input" type="password" required value={pwForm.currentPassword} onChange={e => setPwForm({ ...pwForm, currentPassword: e.target.value })} />
              </div>
              <div className="ap-field">
                <label htmlFor="pw-new">Mật khẩu mới (tối thiểu 6 ký tự)</label>
                <input id="pw-new" className="ap-input" type="password" required minLength={6} value={pwForm.newPassword} onChange={e => setPwForm({ ...pwForm, newPassword: e.target.value })} />
              </div>
              <button type="submit" className="ap-btn primary">Cập nhật mật khẩu</button>
            </form>
          </div>
        </div>

        {userModal && (
          <Modal title="Thêm tài khoản nhân viên" onClose={() => setUserModal(false)}>
            <form
              onSubmit={async e => {
                e.preventDefault();
                try {
                  await adminApi.createUser(token, userForm);
                  onNotify(`Đã tạo tài khoản ${userForm.email}`);
                  setUserModal(false);
                  setUserForm({ email: '', name: '', role: 'staff_orders', password: '', active: true });
                  await load();
                } catch (err) {
                  onNotify((err as Error).message, true);
                }
              }}
              className="ap-form-grid"
            >
              <div className="ap-field wide">
                <label htmlFor="usr-email">Email</label>
                <input id="usr-email" className="ap-input" type="email" required value={userForm.email} onChange={e => setUserForm({ ...userForm, email: e.target.value })} />
              </div>
              <div className="ap-field">
                <label htmlFor="usr-name">Họ tên</label>
                <input id="usr-name" className="ap-input" required value={userForm.name} onChange={e => setUserForm({ ...userForm, name: e.target.value })} />
              </div>
              <div className="ap-field">
                <label htmlFor="usr-role">Vai trò</label>
                <select id="usr-role" className="ap-select" value={userForm.role} onChange={e => setUserForm({ ...userForm, role: e.target.value as AdminRole })}>
                  {Object.entries(roleLabels).map(([k, v]) => (
                    <option key={k} value={k}>{v}</option>
                  ))}
                </select>
              </div>
              <div className="ap-field wide">
                <label htmlFor="usr-pw">Mật khẩu khởi tạo</label>
                <input id="usr-pw" className="ap-input" type="password" required minLength={6} value={userForm.password} onChange={e => setUserForm({ ...userForm, password: e.target.value })} />
              </div>
              <button type="submit" className="ap-btn primary ap-field wide">Tạo tài khoản nhân viên</button>
            </form>
          </Modal>
        )}
      </>
    );
  }

  if (mode === 'incidents') {
    const allInc = incidentsData?.incidents || [];
    const highCount = allInc.filter(i => i.severity === 'high').length;
    const medCount = allInc.filter(i => i.severity === 'medium').length;
    const lowCount = allInc.filter(i => i.severity === 'low').length;

    return (
      <>
        <div className="ap-page-head">
          <div>
            <h2>Sự cố & Sức khỏe</h2>
            <p>Tự động quét bất thường dữ liệu cửa hàng, giá vốn âm, tồn kho và trạng thái SQLite WAL.</p>
          </div>
          <div className="ap-toolbar">
            <button type="button" className="ap-btn sm" onClick={load}>
              <ArrowClockwise size={15} /> Quét lại
            </button>
            {role === 'owner' && (
              <button type="button" className="ap-btn primary sm" onClick={() => downloadAdminFile(token, '/backup', 'konni-mart-snapshot.json')}>
                <Download size={15} /> Sao lưu JSON
              </button>
            )}
          </div>
        </div>

        <div className="ap-kpi-grid">
          <div className="ap-stat5">
            <span className="ap-stat5-icon mint"><ShieldCheck size={18} weight="duotone" /></span>
            <div>
              <small>SQLite Journal Mode</small>
              <strong>{incidentsData?.health.sqliteWal.toUpperCase() || '—'}</strong>
              <span>{incidentsData?.health.checkedAt ? `Kiểm tra lúc ${new Date(incidentsData.health.checkedAt).toLocaleTimeString('vi-VN')}` : 'Đang kiểm tra'}</span>
            </div>
          </div>
          <div className="ap-stat5">
            <span className="ap-stat5-icon blue"><Receipt size={18} weight="duotone" /></span>
            <div>
              <small>Tổng đơn hàng</small>
              <strong>{incidentsData?.health.totalOrders ?? 0}</strong>
              <span>Trong cơ sở dữ liệu</span>
            </div>
          </div>
          <div className="ap-stat5">
            <span className="ap-stat5-icon amber"><Package size={18} weight="duotone" /></span>
            <div>
              <small>Tổng SKU & Bút toán kho</small>
              <strong>{incidentsData?.health.totalProducts ?? 0} / {incidentsData?.health.totalMovements ?? 0}</strong>
              <span>Sản phẩm / Sổ cái</span>
            </div>
          </div>
          <div className="ap-stat5">
            <span className={`ap-stat5-icon ${allInc.length ? 'rose' : 'mint'}`}><ShieldWarning size={18} weight="duotone" /></span>
            <div>
              <small>Cảnh báo bất thường</small>
              <strong>{allInc.length}</strong>
              <span>{highCount} nghiêm trọng · {medCount} trung bình</span>
            </div>
          </div>
        </div>

        <div className="ap-panel">
          <div className="ap-underline-tabs">
            <button type="button" className={incTab === 'all' ? 'active' : ''} onClick={() => setIncTab('all')}>Tất cả ({allInc.length})</button>
            <button type="button" className={incTab === 'high' ? 'active' : ''} onClick={() => setIncTab('high')}>Nghiêm trọng ({highCount})</button>
            <button type="button" className={incTab === 'medium' ? 'active' : ''} onClick={() => setIncTab('medium')}>Trung bình ({medCount})</button>
            <button type="button" className={incTab === 'low' ? 'active' : ''} onClick={() => setIncTab('low')}>Thấp ({lowCount})</button>
          </div>

          <div className="ap-toolbar" style={{ marginTop: 14 }}>
            <div className="ap-search-wrap" style={{ flex: 1 }}>
              <MagnifyingGlass size={16} />
              <input className="ap-input" placeholder="Tìm phân hệ, mô tả sự cố, đối tượng…" value={incSearch} onChange={e => setIncSearch(e.target.value)} />
            </div>
          </div>

          <div className="ap-table-wrap">
            {!filteredIncidents.length ? (
              <div className="ap-empty-box">
                <ShieldCheck size={40} weight="duotone" />
                <strong>Hệ thống vận hành bình thường</strong>
                <p>Không phát hiện sự cố dữ liệu hoặc sai lệch bất thường nào.</p>
              </div>
            ) : (
              <table className="ap-table">
                <thead>
                  <tr>
                    <th>Mức độ</th>
                    <th>Phân hệ</th>
                    <th>Mô tả sự cố</th>
                    <th>Đối tượng</th>
                  </tr>
                </thead>
                <tbody>
                  {filteredIncidents.map(inc => (
                    <tr key={inc.id}>
                      <td>
                        <span className={`ap-badge ${inc.severity === 'high' ? 'red' : inc.severity === 'medium' ? 'amber' : 'neutral'}`}>
                          {inc.severity === 'high' ? 'Nghiêm trọng' : inc.severity === 'medium' ? 'Trung bình' : 'Thấp'}
                        </span>
                      </td>
                      <td>{inc.area}</td>
                      <td>{inc.title}</td>
                      <td><code>{inc.target}</code></td>
                    </tr>
                  ))}
                </tbody>
              </table>
            )}
          </div>
        </div>
      </>
    );
  }

  // Audit Log (preserves `.audit-list` and `<strong>{a.action} · {a.target}</strong>` for E2E checks)
  const adminCountOnPage = auditItems.filter(a => !a.actor.startsWith('guest:')).length;
  const guestCountOnPage = auditItems.filter(a => a.actor.startsWith('guest:')).length;

  return (
    <>
      <div className="ap-page-head">
        <div>
          <h2>Nhật ký thao tác</h2>
          <p>Ghi vết đầy đủ hành động quản trị, khách hàng và diff trước → sau để truy vết minh bạch.</p>
        </div>
        <div className="ap-toolbar">
          <button type="button" className="ap-btn sm" onClick={load}>
            <ArrowClockwise size={15} /> Làm mới
          </button>
        </div>
      </div>

      <div className="ap-kpi-grid">
        <div className="ap-stat5">
          <span className="ap-stat5-icon blue"><ClipboardText size={18} weight="duotone" /></span>
          <div>
            <small>Tổng bản ghi nhật ký</small>
            <strong>{auditTotal}</strong>
            <span>Trang {auditPage} / {Math.max(1, Math.ceil(auditTotal / 25))}</span>
          </div>
        </div>
        <div className="ap-stat5">
          <span className="ap-stat5-icon mint"><ShieldCheck size={18} weight="duotone" /></span>
          <div>
            <small>Thao tác quản trị viên</small>
            <strong>{adminCountOnPage}</strong>
            <span>Trong trang hiện tại</span>
          </div>
        </div>
        <div className="ap-stat5">
          <span className="ap-stat5-icon amber"><Users size={18} weight="duotone" /></span>
          <div>
            <small>Thao tác từ khách hàng</small>
            <strong>{guestCountOnPage}</strong>
            <span>Đặt đơn / tương tác Mini App</span>
          </div>
        </div>
        <div className="ap-stat5">
          <span className="ap-stat5-icon rose"><Key size={18} weight="duotone" /></span>
          <div>
            <small>Bộ lọc hành động</small>
            <strong>{auditPrefix ? auditPrefix.replace('.', '').toUpperCase() : 'Tất cả'}</strong>
            <span>Theo nhóm nghiệp vụ</span>
          </div>
        </div>
      </div>

      <div className="ap-panel">
        <div className="ap-toolbar">
          <div className="ap-search-wrap" style={{ flex: 1 }}>
            <MagnifyingGlass size={16} />
            <input
              className="ap-input"
              placeholder="Tìm người thao tác, đối tượng, chi tiết…"
              value={auditQ}
              onChange={e => {
                setAuditQ(e.target.value);
                setAuditPage(1);
              }}
            />
          </div>
          <select
            className="ap-select"
            value={auditPrefix}
            onChange={e => {
              setAuditPrefix(e.target.value);
              setAuditPage(1);
            }}
          >
            <option value="">Tất cả loại hành động</option>
            <option value="order.">Đơn hàng</option>
            <option value="product.">Sản phẩm</option>
            <option value="inventory.">Tồn kho</option>
            <option value="cod.">Đối soát COD</option>
            <option value="promotion.">Khuyến mãi</option>
            <option value="user.">Nhân viên & Quyền</option>
            <option value="admin.">Đăng nhập / Bảo mật</option>
          </select>
        </div>

        <div className="ap-table-wrap audit-list">
          {!auditItems.length ? (
            <div className="ap-empty-box">
              <ClipboardText size={40} weight="duotone" />
              <strong>Chưa có nhật ký phù hợp</strong>
              <p>Thay đổi bộ lọc hoặc từ khóa tìm kiếm để xem lịch sử thao tác.</p>
            </div>
          ) : (
            <table className="ap-table">
              <thead>
                <tr>
                  <th>Thời gian</th>
                  <th>Tác nhân</th>
                  <th>Hành động</th>
                  <th>Chi tiết / Diff</th>
                </tr>
              </thead>
              <tbody>
                {auditItems.map(a => (
                  <tr key={a.id}>
                    <td><small>{new Date(a.created_at).toLocaleString('vi-VN')}</small></td>
                    <td>
                      <span className={`ap-badge ${a.actor.startsWith('guest:') ? 'neutral' : 'blue'}`}>
                        {a.actor.startsWith('guest:') ? 'Khách hàng' : a.actor}
                      </span>
                    </td>
                    <td><strong>{a.action} · {a.target}</strong></td>
                    <td>
                      <div className="ap-diff">{Object.keys(a.detail).length ? JSON.stringify(a.detail) : '—'}</div>
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          )}
        </div>

        <PaginationBar page={auditPage} total={auditTotal} pageSize={25} label="bản ghi" onChange={setAuditPage} />
      </div>
    </>
  );
}
