import { useCallback, useEffect, useState, type FormEvent } from 'react';
import { Download, MagnifyingGlass, Plus, ShieldCheck } from '@phosphor-icons/react';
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

export function FinanceSystemSection({ token, email, role, mode, onNotify, onRefreshOverview }: Props) {
  // COD
  const [unreconciled, setUnreconciled] = useState<AdminOrder[]>([]);
  const [reconciliations, setReconciliations] = useState<CodReconciliation[]>([]);
  const [codSelected, setCodSelected] = useState<string[]>([]);
  const [codShipper, setCodShipper] = useState('');
  const [codActual, setCodActual] = useState(0);
  const [codNote, setCodNote] = useState('');

  // Reports & Incidents
  const [reports, setReports] = useState<ReportsData | null>(null);
  const [incidentsData, setIncidentsData] = useState<{ incidents: ReportsData['incidents']; health: ReportsData['health'] } | null>(null);

  // Approvals
  const [approvals, setApprovals] = useState<ApprovalItem[]>([]);

  // Users & Sessions
  const [users, setUsers] = useState<AdminUserItem[]>([]);
  const [sessions, setSessions] = useState<AdminSessionItem[]>([]);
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

  useEffect(() => { load(); }, [load]);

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

  if (mode === 'cod') {
    return (
      <div className="ap-grid-equal">
        <div className="ap-panel">
          <div className="ap-panel-head">
            <div><h3>Đơn hoàn tất chờ đối soát COD</h3><p>Chọn các đơn shipper đã giao để lập biên bản thu tiền.</p></div>
            {can(role, 'reports.read') && <button className="ap-btn sm" onClick={() => downloadAdminFile(token, '/export/cod', 'konni-mart-cod.csv')}><Download size={14} /> Xuất CSV</button>}
          </div>
          <div className="ap-table-wrap">
            <table className="ap-table">
              <thead><tr><th></th><th>Mã đơn</th><th>Shipper</th><th>Phải thu</th></tr></thead>
              <tbody>
                {!unreconciled.length ? <tr><td colSpan={4}>Tất cả đơn hoàn tất đã được đối soát.</td></tr> : unreconciled.map(o => (
                  <tr key={o.id}>
                    <td><input type="checkbox" checked={codSelected.includes(o.id)} onChange={e => setCodSelected(prev => e.target.checked ? [...prev, o.id] : prev.filter(x => x !== o.id))} /></td>
                    <td><strong>{o.id}</strong><div><small>{o.customer.name}</small></div></td>
                    <td>{o.shipperName || 'Chưa gán'}</td>
                    <td><strong>{money(o.total)}</strong></td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
          {can(role, 'cod.write') && codSelected.length > 0 && (
            <form onSubmit={submitCodReconcile} className="ap-form-grid">
              <label className="ap-field">Shipper / Người nộp<input className="ap-input" value={codShipper} onChange={e => setCodShipper(e.target.value)} placeholder="Tên shipper" /></label>
              <label className="ap-field">Tiền thực nhận (Phải thu: {money(expectedCod)})<input className="ap-input" type="number" min={0} value={codActual} onChange={e => setCodActual(Number(e.target.value))} /></label>
              <label className="ap-field wide">Ghi chú chênh lệch (nếu có)<input className="ap-input" value={codNote} onChange={e => setCodNote(e.target.value)} /></label>
              <button className="ap-btn primary ap-field wide">Chốt đối soát {codSelected.length} đơn</button>
            </form>
          )}
        </div>

        <div className="ap-panel">
          <div className="ap-panel-head"><div><h3>Lịch sử biên bản đối soát COD</h3><p>Đối chiếu tiền thực nhận và chênh lệch.</p></div></div>
          <div className="ap-table-wrap">
            <table className="ap-table">
              <thead><tr><th>Mã phiếu</th><th>Số đơn</th><th>Phải thu</th><th>Thực thu</th><th>Chênh lệch</th><th>Người chốt</th></tr></thead>
              <tbody>
                {!reconciliations.length ? <tr><td colSpan={6}>Chưa có biên bản đối soát nào.</td></tr> : reconciliations.map(r => (
                  <tr key={r.id}>
                    <td><strong>{r.id}</strong><div><small>{r.shipper_name || 'Cửa hàng'}</small></div></td>
                    <td>{r.orderIds.length}</td>
                    <td>{money(r.expected_amount)}</td>
                    <td><strong>{money(r.actual_amount)}</strong></td>
                    <td><span className={`ap-badge ${r.variance === 0 ? 'green' : 'red'}`}>{money(r.variance)}</span></td>
                    <td><small>{r.actor}</small></td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        </div>
      </div>
    );
  }

  if (mode === 'reports') {
    const pl = reports?.profitLoss;
    return (
      <div style={{ display: 'flex', flexDirection: 'column', gap: 16 }}>
        <div className="ap-panel">
          <div className="ap-panel-head">
            <div><h2>Báo cáo Tài chính, Lãi gộp & Xuất dữ liệu</h2><p>Tính toán doanh thu thuần, giá vốn ước tính, hao hụt kho và giá trị tồn.</p></div>
            <div className="ap-toolbar">
              <button className="ap-btn sm" onClick={() => downloadAdminFile(token, '/export/orders', 'konni-mart-orders.csv')}><Download size={14} /> Đơn hàng CSV</button>
              <button className="ap-btn sm" onClick={() => downloadAdminFile(token, '/export/inventory', 'konni-mart-inventory.csv')}><Download size={14} /> Tồn kho CSV</button>
              <button className="ap-btn sm" onClick={() => downloadAdminFile(token, '/export/movements', 'konni-mart-ledger.csv')}><Download size={14} /> Sổ kho CSV</button>
              <button className="ap-btn sm" onClick={() => downloadAdminFile(token, '/export/cod', 'konni-mart-cod.csv')}><Download size={14} /> Đối soát COD CSV</button>
            </div>
          </div>
          {pl && (
            <div className="ap-kpi-grid">
              <div className="ap-kpi"><div className="ap-kpi-head"><span>Doanh thu thuần (hoàn tất)</span></div><strong>{money(pl.netRevenue)}</strong><small>Giảm giá: {money(pl.totalDiscounts)} · Hoàn tiền: {money(pl.approvedRefunds)}</small></div>
              <div className="ap-kpi"><div className="ap-kpi-head"><span>Giá vốn & Hao hụt</span></div><strong>{money(pl.estimatedCogs + pl.wasteValue)}</strong><small>Giá vốn: {money(pl.estimatedCogs)} · Hủy hỏng: {money(pl.wasteValue)}</small></div>
              <div className="ap-kpi"><div className="ap-kpi-head"><span>Lãi gộp ước tính</span></div><strong style={{ color: pl.grossProfit >= 0 ? '#1f6b38' : '#a91029' }}>{money(pl.grossProfit)}</strong><small>Biên lãi gộp: {pl.marginPercent}%</small></div>
              <div className="ap-kpi"><div className="ap-kpi-head"><span>Giá trị tồn kho hiện tại</span></div><strong>{money(reports?.inventoryValuation || 0)}</strong><small>Ship thu hộ: {money(pl.totalShippingCollected)}</small></div>
            </div>
          )}
        </div>

        <div className="ap-grid-equal">
          <div className="ap-panel">
            <div className="ap-panel-head"><div><h3>Hiệu quả chương trình ưu đãi</h3></div></div>
            <div className="ap-table-wrap">
              <table className="ap-table">
                <thead><tr><th>Mã</th><th>Lượt dùng</th><th>Tổng giảm</th><th>Doanh thu mang lại</th></tr></thead>
                <tbody>
                  {(reports?.promotionPerformance || []).map(p => (
                    <tr key={p.code}><td><strong>{p.code}</strong></td><td>{p.uses}</td><td>{money(p.discountSum)}</td><td><strong>{money(p.revenueSum)}</strong></td></tr>
                  ))}
                </tbody>
              </table>
            </div>
          </div>

          <div className="ap-panel">
            <div className="ap-panel-head"><div><h3>Phân tích Tìm kiếm (Search & Zero-result)</h3><p>Từ khóa khách tìm nhiều nhất và từ khóa không có sản phẩm phù hợp.</p></div></div>
            <div className="ap-table-wrap">
              <table className="ap-table">
                <thead><tr><th>Từ khóa</th><th>Lượt tìm</th><th>Kết quả ít nhất</th></tr></thead>
                <tbody>
                  {!reports?.searchAnalytics.topQueries.length ? <tr><td colSpan={3}>Chưa ghi nhận lượt tìm kiếm nào từ cửa hàng.</td></tr> : reports.searchAnalytics.topQueries.map(q => (
                    <tr key={q.query}><td><strong>{q.query}</strong></td><td>{q.hits}</td><td>{q.minResults === 0 ? <span className="ap-badge red">0 kết quả (Cần nhập thêm?)</span> : q.minResults}</td></tr>
                  ))}
                </tbody>
              </table>
            </div>
          </div>
        </div>
      </div>
    );
  }

  if (mode === 'approvals') {
    return (
      <div className="ap-panel">
        <div className="ap-panel-head"><div><h2>Phê duyệt 2 lớp (Maker-Checker)</h2><p>Các thao tác điều chỉnh tồn kho lớn hoặc hoàn tiền vượt ngưỡng chờ Quản lý/Chủ cửa hàng duyệt.</p></div></div>
        <div className="ap-table-wrap">
          <table className="ap-table">
            <thead><tr><th>Mã</th><th>Nội dung</th><th>Người đề xuất</th><th>Trạng thái</th><th>Người duyệt</th><th>Thao tác</th></tr></thead>
            <tbody>
              {!approvals.length ? <tr><td colSpan={6}>Chưa có yêu cầu phê duyệt nào.</td></tr> : approvals.map(a => (
                <tr key={a.id}>
                  <td><strong>{a.id}</strong><div><small>{a.action_type}</small></div></td>
                  <td>{a.title}</td>
                  <td>{a.requested_by}</td>
                  <td><span className={`ap-badge ${a.status === 'approved' ? 'green' : a.status === 'rejected' ? 'red' : 'amber'}`}>{a.status === 'approved' ? 'Đã duyệt' : a.status === 'rejected' ? 'Từ chối' : 'Chờ duyệt'}</span></td>
                  <td><small>{a.reviewed_by || '—'}</small></td>
                  <td>
                    {a.status === 'pending' && can(role, 'approvals.review') && (
                      <div className="ap-toolbar">
                        <button className="ap-btn sm primary" onClick={async () => { await adminApi.reviewApproval(token, a.id, 'approved', 'Đã kiểm tra hợp lệ'); onNotify(`Đã duyệt ${a.id}`); load(); onRefreshOverview(); }}>Duyệt</button>
                        <button className="ap-btn sm danger" onClick={async () => { await adminApi.reviewApproval(token, a.id, 'rejected', 'Chưa đủ chứng từ'); onNotify(`Đã từ chối ${a.id}`); load(); }}>Từ chối</button>
                      </div>
                    )}
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      </div>
    );
  }

  if (mode === 'users') {
    return (
      <div style={{ display: 'flex', flexDirection: 'column', gap: 16 }}>
        <div className="ap-panel">
          <div className="ap-panel-head">
            <div><h2>Tài khoản nhân viên & Phân quyền (RBAC)</h2><p>Phân tách quyền Chủ cửa hàng, Quản lý, Nhân viên đơn hàng và Nhân viên kho.</p></div>
            {role === 'owner' && <button className="ap-btn primary sm" onClick={() => setUserModal(true)}><Plus size={15} /> Thêm nhân viên</button>}
          </div>
          <div className="ap-table-wrap">
            <table className="ap-table">
              <thead><tr><th>Email</th><th>Họ tên</th><th>Vai trò</th><th>Trạng thái</th><th>Thao tác</th></tr></thead>
              <tbody>
                {users.map(u => (
                  <tr key={u.email}>
                    <td><strong>{u.email}</strong></td>
                    <td>{u.name}</td>
                    <td>
                      {role === 'owner' && u.email !== email ? (
                        <select className="ap-select" value={u.role} onChange={async e => { await adminApi.updateUser(token, u.email, { role: e.target.value }); onNotify(`Đã đổi vai trò ${u.email}`); load(); }}>
                          {Object.entries(roleLabels).map(([k, v]) => <option key={k} value={k}>{v}</option>)}
                        </select>
                      ) : <span className="ap-badge blue">{roleLabels[u.role]}</span>}
                    </td>
                    <td><span className={`ap-badge ${u.active ? 'green' : 'red'}`}>{u.active ? 'Hoạt động' : 'Đã khóa'}</span></td>
                    <td>
                      {role === 'owner' && u.email !== email && (
                        <button className="ap-btn sm" onClick={async () => { await adminApi.updateUser(token, u.email, { active: !u.active }); onNotify('Đã cập nhật trạng thái tài khoản.'); load(); }}>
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
            <div className="ap-panel-head"><div><h3>Phiên đăng nhập đang hoạt động</h3><p>Thu hồi phiên từ xa nếu phát hiện đăng nhập bất thường.</p></div></div>
            <div className="ap-table-wrap">
              <table className="ap-table">
                <thead><tr><th>Tài khoản</th><th>Hết hạn</th><th></th></tr></thead>
                <tbody>
                  {sessions.map(s => (
                    <tr key={s.sessionId}>
                      <td><strong>{s.email}</strong><div><small>{s.sessionId} · {s.userAgent.slice(0, 42) || 'Browser'}</small></div></td>
                      <td><small>{new Date(s.expiresAt).toLocaleString('vi-VN')}</small></td>
                      <td>{role === 'owner' && <button className="ap-btn sm danger" onClick={async () => { await adminApi.revokeSession(token, s.sessionId); onNotify('Đã thu hồi phiên.'); load(); }}>Thu hồi</button>}</td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          </div>

          <div className="ap-panel">
            <div className="ap-panel-head"><div><h3>Đổi mật khẩu tài khoản hiện tại</h3><p>Thu hồi toàn bộ phiên cũ sau khi đổi mật khẩu.</p></div></div>
            <form onSubmit={async e => {
              e.preventDefault();
              try {
                await adminApi.changePassword(token, pwForm.currentPassword, pwForm.newPassword);
                onNotify('Đã đổi mật khẩu. Vui lòng dùng mật khẩu mới cho lần đăng nhập tới.');
                setPwForm({ currentPassword: '', newPassword: '' });
              } catch (err) {
                onNotify((err as Error).message, true);
              }
            }} style={{ display: 'flex', flexDirection: 'column', gap: 10 }}>
              <label className="ap-field">Mật khẩu hiện tại<input className="ap-input" type="password" required value={pwForm.currentPassword} onChange={e => setPwForm({ ...pwForm, currentPassword: e.target.value })} /></label>
              <label className="ap-field">Mật khẩu mới (tối thiểu 6 ký tự)<input className="ap-input" type="password" required minLength={6} value={pwForm.newPassword} onChange={e => setPwForm({ ...pwForm, newPassword: e.target.value })} /></label>
              <button className="ap-btn primary">Cập nhật mật khẩu</button>
            </form>
          </div>
        </div>

        {userModal && (
          <Modal title="Thêm tài khoản nhân viên" onClose={() => setUserModal(false)}>
            <form onSubmit={async e => {
              e.preventDefault();
              try {
                await adminApi.createUser(token, userForm);
                onNotify(`Đã tạo tài khoản ${userForm.email}`);
                setUserModal(false);
                setUserForm({ email: '', name: '', role: 'staff_orders', password: '', active: true });
                load();
              } catch (err) {
                onNotify((err as Error).message, true);
              }
            }} className="ap-form-grid">
              <label className="ap-field wide">Email<input className="ap-input" type="email" required value={userForm.email} onChange={e => setUserForm({ ...userForm, email: e.target.value })} /></label>
              <label className="ap-field">Họ tên<input className="ap-input" required value={userForm.name} onChange={e => setUserForm({ ...userForm, name: e.target.value })} /></label>
              <label className="ap-field">Vai trò<select className="ap-select" value={userForm.role} onChange={e => setUserForm({ ...userForm, role: e.target.value as AdminRole })}>{Object.entries(roleLabels).map(([k, v]) => <option key={k} value={k}>{v}</option>)}</select></label>
              <label className="ap-field wide">Mật khẩu khởi tạo<input className="ap-input" type="password" required minLength={6} value={userForm.password} onChange={e => setUserForm({ ...userForm, password: e.target.value })} /></label>
              <button className="ap-btn primary ap-field wide">Tạo tài khoản nhân viên</button>
            </form>
          </Modal>
        )}
      </div>
    );
  }

  if (mode === 'incidents') {
    return (
      <div className="ap-panel">
        <div className="ap-panel-head">
          <div><h2>Trung tâm Sự cố & Sức khỏe hệ thống</h2><p>Tự động quét bất thường dữ liệu cửa hàng, giá vốn và trạng thái SQLite WAL.</p></div>
          <div className="ap-toolbar">
            <button className="ap-btn sm" onClick={load}>Quét lại</button>
            {role === 'owner' && <button className="ap-btn primary sm" onClick={() => downloadAdminFile(token, '/backup', 'konni-mart-snapshot.json')}><Download size={15} /> Sao lưu JSON</button>}
          </div>
        </div>
        {incidentsData?.health && (
          <div className="ap-kpi-grid">
            <div className="ap-kpi"><div className="ap-kpi-head"><span>SQLite Mode</span><ShieldCheck size={17} /></div><strong>{incidentsData.health.sqliteWal.toUpperCase()}</strong><small>Cập nhật: {new Date(incidentsData.health.checkedAt).toLocaleTimeString('vi-VN')}</small></div>
            <div className="ap-kpi"><div className="ap-kpi-head"><span>Tổng đơn hàng</span></div><strong>{incidentsData.health.totalOrders}</strong></div>
            <div className="ap-kpi"><div className="ap-kpi-head"><span>Tổng SKU</span></div><strong>{incidentsData.health.totalProducts}</strong></div>
            <div className="ap-kpi"><div className="ap-kpi-head"><span>Bút toán sổ kho</span></div><strong>{incidentsData.health.totalMovements}</strong></div>
          </div>
        )}
        <div className="ap-table-wrap">
          <table className="ap-table">
            <thead><tr><th>Mức độ</th><th>Phân hệ</th><th>Mô tả sự cố</th><th>Đối tượng</th></tr></thead>
            <tbody>
              {!incidentsData?.incidents.length ? <tr><td colSpan={4}>Không phát hiện sự cố dữ liệu nào.</td></tr> : incidentsData.incidents.map(inc => (
                <tr key={inc.id}>
                  <td><span className={`ap-badge ${inc.severity === 'high' ? 'red' : inc.severity === 'medium' ? 'amber' : 'neutral'}`}>{inc.severity}</span></td>
                  <td>{inc.area}</td><td>{inc.title}</td><td><code>{inc.target}</code></td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      </div>
    );
  }

  // Audit Log
  const totalPages = Math.max(1, Math.ceil(auditTotal / 25));
  return (
    <div className="ap-panel">
      <div className="ap-panel-head">
        <div><h2>Nhật ký thao tác & Truy vết hệ thống</h2><p>Ghi vết đầy đủ hành động quản trị, khách hàng và diff trước → sau.</p></div>
        <button className="ap-btn sm" onClick={load}>Làm mới</button>
      </div>
      <div className="ap-toolbar">
        <div className="ap-search-wrap"><MagnifyingGlass size={16} /><input className="ap-input" placeholder="Tìm người thao tác, đối tượng, chi tiết…" value={auditQ} onChange={e => { setAuditQ(e.target.value); setAuditPage(1); }} /></div>
        <select className="ap-select" value={auditPrefix} onChange={e => { setAuditPrefix(e.target.value); setAuditPage(1); }}>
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
        <table className="ap-table">
          <thead><tr><th>Thời gian</th><th>Tác nhân</th><th>Hành động</th><th>Chi tiết / Diff</th></tr></thead>
          <tbody>
            {!auditItems.length ? <tr><td colSpan={4}>Chưa có nhật ký phù hợp.</td></tr> : auditItems.map(a => (
              <tr key={a.id}>
                <td><small>{new Date(a.created_at).toLocaleString('vi-VN')}</small></td>
                <td><span className={`ap-badge ${a.actor.startsWith('guest:') ? 'neutral' : 'blue'}`}>{a.actor.startsWith('guest:') ? 'Khách hàng' : a.actor}</span></td>
                <td><strong>{a.action} · {a.target}</strong></td>
                <td><div className="ap-diff">{Object.keys(a.detail).length ? JSON.stringify(a.detail) : '—'}</div></td>
              </tr>
            ))}
          </tbody>
        </table>
      </div>
      <div className="ap-pagination">
        <span>Tổng {auditTotal} bản ghi (Trang {auditPage}/{totalPages})</span>
        <div className="ap-toolbar">
          <button className="ap-btn sm" disabled={auditPage <= 1} onClick={() => setAuditPage(p => p - 1)}>Trang trước</button>
          <button className="ap-btn sm" disabled={auditPage >= totalPages} onClick={() => setAuditPage(p => p + 1)}>Trang sau</button>
        </div>
      </div>
    </div>
  );
}
