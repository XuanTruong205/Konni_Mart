import { useCallback, useEffect, useState, type FormEvent } from 'react';
import {
  CaretLeft,
  CaretRight,
  CheckCircle,
  Clock,
  CurrencyCircleDollar,
  Download,
  Eye,
  MagnifyingGlass,
  Package,
  Plus,
  Truck,
} from '@phosphor-icons/react';
import { Modal, money } from '../components';
import { adminApi, can } from './adminApi';
import type { AdminProduct, AdminRole, BranchItem, PurchaseOrder, ReorderSuggestion, SupplierItem } from './types';

interface Props {
  token: string;
  role: AdminRole;
  mode: 'purchasing' | 'suppliers';
  onNotify: (msg: string, isErr?: boolean) => void;
  onRefreshOverview: () => void;
}

export function PurchasingSection({ token, role, mode, onNotify, onRefreshOverview }: Props) {
  const [suppliers, setSuppliers] = useState<SupplierItem[]>([]);
  const [pos, setPos] = useState<PurchaseOrder[]>([]);
  const [suggestions, setSuggestions] = useState<ReorderSuggestion[]>([]);
  const [products, setProducts] = useState<AdminProduct[]>([]);
  const [branches, setBranches] = useState<BranchItem[]>([]);

  const [poQuery, setPoQuery] = useState('');
  const [poSupFilter, setPoSupFilter] = useState('all');
  const [poBranchFilter, setPoBranchFilter] = useState('all');
  const [poStatusFilter, setPoStatusFilter] = useState('all');
  const [poPage, setPoPage] = useState(1);
  const [poDetail, setPoDetail] = useState<PurchaseOrder | null>(null);

  const [editSup, setEditSup] = useState<Record<string, unknown> | null>(null);
  const [poModal, setPoModal] = useState(false);
  const [poForm, setPoForm] = useState({ supplierId: '', productId: '', orderedQty: 20, unitCost: 18000, note: '' });
  const [recvPo, setRecvPo] = useState<PurchaseOrder | null>(null);
  const [recvQtys, setRecvQtys] = useState<Record<string, { qty: number; expiresAt: string }>>({});

  const load = useCallback(async () => {
    try {
      const [sup, poList, sug, cat, brList] = await Promise.all([
        adminApi.suppliers(token),
        adminApi.purchaseOrders(token),
        adminApi.reorderSuggestions(token),
        adminApi.catalog(),
        can(role, 'branches.read') ? adminApi.branches(token) : Promise.resolve([]),
      ]);
      setSuppliers(sup);
      setPos(poList);
      setSuggestions(sug);
      setProducts(cat.products as AdminProduct[]);
      setBranches(brList);
    } catch (e) {
      onNotify((e as Error).message, true);
    }
  }, [token, role, onNotify]);

  useEffect(() => { load(); }, [load]);

  async function saveSupplier(e: FormEvent) {
    e.preventDefault();
    if (!editSup) return;
    try {
      await adminApi.saveSupplier(token, editSup);
      onNotify('Đã lưu nhà cung cấp.');
      setEditSup(null);
      await load();
    } catch (err) {
      onNotify((err as Error).message, true);
    }
  }

  async function createPo(e: FormEvent) {
    e.preventDefault();
    try {
      await adminApi.createPO(token, {
        supplierId: poForm.supplierId,
        note: poForm.note,
        items: [{ productId: poForm.productId, orderedQty: poForm.orderedQty, unitCost: poForm.unitCost }],
      });
      onNotify('Đã tạo đơn mua hàng (PO).');
      setPoModal(false);
      await load();
    } catch (err) {
      onNotify((err as Error).message, true);
    }
  }

  async function submitReceive(e: FormEvent) {
    e.preventDefault();
    if (!recvPo) return;
    try {
      const receivedItems = Object.entries(recvQtys).map(([productId, v]) => ({ productId, qty: v.qty, expiresAt: v.expiresAt }));
      await adminApi.receivePO(token, recvPo.id, receivedItems);
      onNotify(`Đã nhập kho & tạo lô từ phiếu ${recvPo.id}.`);
      setRecvPo(null);
      await load();
      onRefreshOverview();
    } catch (err) {
      onNotify((err as Error).message, true);
    }
  }

  async function payFull(po: PurchaseOrder) {
    const remaining = Math.max(0, po.total_cost - po.paid_amount);
    if (!remaining) return;
    try {
      await adminApi.payPO(token, po.id, remaining);
      onNotify(`Đã thanh toán công nợ ${money(remaining)} cho ${po.id}.`);
      await load();
    } catch (err) {
      onNotify((err as Error).message, true);
    }
  }

  function exportPoCsv() {
    const lines = [
      ['Mã PO', 'Nhà cung cấp', 'Ngày đặt', 'Tổng tiền', 'Đã trả', 'Trạng thái'].join(','),
      ...pos.map(p => [p.id, p.supplier_id, p.created_at, p.total_cost, p.paid_amount, p.status].join(',')),
    ];
    const blob = new Blob([`\uFEFF${lines.join('\r\n')}`], { type: 'text/csv;charset=utf-8;' });
    const url = URL.createObjectURL(blob);
    const a = document.createElement('a');
    a.href = url;
    a.download = 'konni-mart-purchase-orders.csv';
    a.click();
    URL.revokeObjectURL(url);
  }

  if (mode === 'suppliers') {
    const activeSups = suppliers.filter(s => s.active).length;
    const totalUnpaid = pos.reduce((s, p) => s + Math.max(0, p.total_cost - p.paid_amount), 0);
    const filteredSups = suppliers.filter(s => !poQuery || `${s.id} ${s.name} ${s.contact_name} ${s.phone}`.toLowerCase().includes(poQuery.toLowerCase()));

    return (
      <>
        <div className="ap-page-head">
          <div>
            <h2>Nhà cung cấp &amp; Công nợ</h2>
            <p>Quản lý nông trại, vựa hải sản, lò bánh và điều khoản thanh toán.</p>
          </div>
          {can(role, 'purchasing.write') && (
            <button className="ap-btn primary" onClick={() => setEditSup({ id: '', name: '', contactName: '', phone: '', email: '', address: '', paymentTerms: 'COD', active: true, note: '' })}>
              <Plus size={15} /> Thêm NCC
            </button>
          )}
        </div>

        <div className="ap-kpi-grid">
          <div className="ap-stat5"><span className="ap-stat5-icon rose"><Package size={18} /></span><div><small>Tổng NCC</small><strong>{suppliers.length}</strong></div></div>
          <div className="ap-stat5"><span className="ap-stat5-icon mint"><CheckCircle size={18} /></span><div><small>Đang hợp tác</small><strong>{activeSups}</strong></div></div>
          <div className="ap-stat5"><span className="ap-stat5-icon neutral"><Clock size={18} /></span><div><small>Tổng đơn PO</small><strong>{pos.length}</strong></div></div>
          <div className="ap-stat5"><span className="ap-stat5-icon rose"><CurrencyCircleDollar size={18} /></span><div><small>Công nợ phải trả</small><strong>{money(totalUnpaid)}</strong></div></div>
        </div>

        <div className="ap-panel">
          <div className="ap-toolbar">
            <div className="ap-search-wrap">
              <MagnifyingGlass size={16} />
              <input className="ap-input" placeholder="Tìm mã, tên NCC, người liên hệ, SĐT…" value={poQuery} onChange={e => setPoQuery(e.target.value)} />
            </div>
          </div>
          <div className="ap-table-wrap">
            <table className="ap-table">
              <thead><tr><th>Mã</th><th>Tên nhà cung cấp</th><th>Liên hệ</th><th>Thanh toán</th><th>Công nợ</th><th>Trạng thái</th><th></th></tr></thead>
              <tbody>
                {!filteredSups.length ? <tr><td colSpan={7}>Chưa có nhà cung cấp nào. Hãy thêm NCC để tạo đơn nhập hàng.</td></tr> : filteredSups.map(s => {
                  const supDebt = pos.filter(p => p.supplier_id === s.id).reduce((sum, p) => sum + Math.max(0, p.total_cost - p.paid_amount), 0);
                  return (
                    <tr key={s.id}>
                      <td><code>{s.id}</code></td>
                      <td><strong>{s.name}</strong><div><small>{s.address}</small></div></td>
                      <td>{s.contact_name} · {s.phone}</td>
                      <td>{s.payment_terms}</td>
                      <td><strong>{money(supDebt)}</strong></td>
                      <td><span className={`ap-badge ${s.active ? 'green' : 'neutral'}`}>{s.active ? 'Đang hợp tác' : 'Ngừng'}</span></td>
                      <td>{can(role, 'purchasing.write') && <button className="ap-btn sm" onClick={() => setEditSup({ id: s.id, name: s.name, contactName: s.contact_name, phone: s.phone, email: s.email, address: s.address, paymentTerms: s.payment_terms, active: s.active, note: s.note })}>Sửa</button>}</td>
                    </tr>
                  );
                })}
              </tbody>
            </table>
          </div>
        </div>
        {editSup && (
          <Modal title="Thông tin nhà cung cấp" onClose={() => setEditSup(null)}>
            <form onSubmit={saveSupplier} className="ap-form-grid">
              <label className="ap-field">Mã NCC (a-z0-9-)<input className="ap-input" required pattern="[a-z0-9-]{1,40}" value={String(editSup.id || '')} onChange={e => setEditSup({ ...editSup, id: e.target.value })} /></label>
              <label className="ap-field">Điều khoản TT<input className="ap-input" value={String(editSup.paymentTerms || '')} onChange={e => setEditSup({ ...editSup, paymentTerms: e.target.value })} /></label>
              <label className="ap-field wide">Tên NCC<input className="ap-input" required value={String(editSup.name || '')} onChange={e => setEditSup({ ...editSup, name: e.target.value })} /></label>
              <label className="ap-field">Người liên hệ<input className="ap-input" value={String(editSup.contactName || '')} onChange={e => setEditSup({ ...editSup, contactName: e.target.value })} /></label>
              <label className="ap-field">SĐT<input className="ap-input" value={String(editSup.phone || '')} onChange={e => setEditSup({ ...editSup, phone: e.target.value })} /></label>
              <label className="ap-field wide">Địa chỉ<input className="ap-input" value={String(editSup.address || '')} onChange={e => setEditSup({ ...editSup, address: e.target.value })} /></label>
              <button className="ap-btn primary ap-field wide">Lưu nhà cung cấp</button>
            </form>
          </Modal>
        )}
      </>
    );
  }

  const supMap = new Map(suppliers.map(s => [s.id, s.name]));
  const orderedCount = pos.filter(p => p.status === 'ordered').length;
  const partialCount = pos.filter(p => p.status === 'partial').length;
  const receivedCount = pos.filter(p => p.status === 'received').length;
  const unpaidTotal = pos.reduce((s, p) => s + Math.max(0, p.total_cost - p.paid_amount), 0);

  const filteredPos = pos.filter(po => {
    if (poSupFilter !== 'all' && po.supplier_id !== poSupFilter) return false;
    if (poBranchFilter !== 'all' && po.branch_id !== poBranchFilter) return false;
    if (poStatusFilter !== 'all' && po.status !== poStatusFilter) return false;
    const supName = supMap.get(po.supplier_id) || po.supplier_id;
    if (poQuery && !`${po.id} ${supName}`.toLowerCase().includes(poQuery.toLowerCase())) return false;
    return true;
  });

  const poTotalPages = Math.max(1, Math.ceil(filteredPos.length / 8));
  const pagedPos = filteredPos.slice((poPage - 1) * 8, poPage * 8);

  return (
    <div style={{ display: 'flex', flexDirection: 'column', gap: 16 }}>
      <div className="ap-page-head">
        <div>
          <h2>Đơn nhập hàng</h2>
          <p>Quản lý đơn mua hàng (PO), theo dõi tiến độ nhận hàng và công nợ nhà cung cấp.</p>
        </div>
        <div className="ap-toolbar">
          <button type="button" className="ap-btn" onClick={exportPoCsv}><Download size={15} /> Xuất CSV</button>
          {can(role, 'purchasing.write') && (
            <button type="button" className="ap-btn primary" disabled={!suppliers.length} onClick={() => { setPoForm({ supplierId: suppliers[0]?.id || '', productId: products[0]?.id || '', orderedQty: 20, unitCost: products[0]?.costPrice || 18000, note: '' }); setPoModal(true); }}>
              <Plus size={15} /> {suppliers.length ? 'Tạo đơn nhập' : 'Cần thêm NCC trước'}
            </button>
          )}
        </div>
      </div>

      <div className="ap-stat5-grid">
        <div className="ap-stat5">
          <span className="ap-stat5-icon rose"><Package size={18} /></span>
          <div><small>Tổng đơn PO</small><strong>{pos.length}</strong></div>
        </div>
        <div className="ap-stat5">
          <span className="ap-stat5-icon neutral"><Clock size={18} /></span>
          <div><small>Chờ nhận</small><strong>{orderedCount}</strong></div>
        </div>
        <div className="ap-stat5">
          <span className="ap-stat5-icon blue"><Truck size={18} /></span>
          <div><small>Nhận một phần</small><strong>{partialCount}</strong></div>
        </div>
        <div className="ap-stat5">
          <span className="ap-stat5-icon mint"><CheckCircle size={18} /></span>
          <div><small>Đã nhận đủ</small><strong>{receivedCount}</strong></div>
        </div>
        <div className="ap-stat5">
          <span className="ap-stat5-icon rose"><CurrencyCircleDollar size={18} /></span>
          <div><small>Công nợ NCC</small><strong>{money(unpaidTotal)}</strong></div>
        </div>
      </div>

      <div className="ap-panel">
        <div className="ap-toolbar">
          <div className="ap-search-wrap">
            <MagnifyingGlass size={16} />
            <input className="ap-input" placeholder="Tìm mã PO, tên nhà cung cấp…" value={poQuery} onChange={e => { setPoQuery(e.target.value); setPoPage(1); }} />
          </div>
          <select className="ap-select" value={poSupFilter} onChange={e => setPoSupFilter(e.target.value)}>
            <option value="all">Nhà cung cấp: Tất cả</option>
            {suppliers.map(s => <option key={s.id} value={s.id}>{s.name}</option>)}
          </select>
          <select className="ap-select" value={poBranchFilter} onChange={e => setPoBranchFilter(e.target.value)}>
            <option value="all">Chi nhánh: Tất cả</option>
            {branches.map(b => <option key={b.id} value={b.id}>{b.name}</option>)}
          </select>
          <select className="ap-select" value={poStatusFilter} onChange={e => setPoStatusFilter(e.target.value)}>
            <option value="all">Trạng thái: Tất cả</option>
            <option value="ordered">Chờ nhận</option>
            <option value="partial">Nhận một phần</option>
            <option value="received">Đã nhận</option>
          </select>
        </div>

        <div className="ap-table-wrap">
          <table className="ap-table">
            <thead><tr><th>Mã PO</th><th>Nhà cung cấp</th><th>Ngày đặt</th><th>Mặt hàng</th><th>Tổng tiền</th><th>TT Thanh toán</th><th>TT Nhận hàng</th><th>Thao tác</th></tr></thead>
            <tbody>
              {!pagedPos.length ? <tr><td colSpan={8}>Chưa có đơn mua hàng nào.</td></tr> : pagedPos.map(po => {
                const paid = po.paid_amount >= po.total_cost;
                return (
                  <tr key={po.id}>
                    <td><strong>{po.id}</strong></td>
                    <td>{supMap.get(po.supplier_id) || po.supplier_id}</td>
                    <td><small>{new Date(po.created_at).toLocaleDateString('vi-VN')}</small></td>
                    <td>{po.items.map(i => `${i.name} (${i.receivedQty}/${i.orderedQty})`).join(', ')}</td>
                    <td><strong>{money(po.total_cost)}</strong></td>
                    <td><span className={`ap-badge ${paid ? 'green' : 'red'}`}>{paid ? 'Đã thanh toán' : 'Chưa thanh toán'}</span></td>
                    <td><span className={`ap-badge ${po.status === 'received' ? 'green' : po.status === 'partial' ? 'blue' : 'neutral'}`}>{po.status === 'received' ? 'Đã nhận' : po.status === 'partial' ? 'Nhận một phần' : 'Chờ nhận'}</span></td>
                    <td>
                      <div className="ap-toolbar">
                        <button type="button" className="ap-btn sm" aria-label={`Xem ${po.id}`} onClick={() => setPoDetail(po)}><Eye size={14} /></button>
                        {po.status !== 'received' && can(role, 'purchasing.write') && (
                          <button type="button" className="ap-btn sm primary" onClick={() => {
                            const map: Record<string, { qty: number; expiresAt: string }> = {};
                            const exp = new Date(Date.now() + 7 * 86400000).toISOString().slice(0, 10);
                            po.items.forEach(i => { map[i.productId] = { qty: Math.max(0, i.orderedQty - i.receivedQty), expiresAt: exp }; });
                            setRecvQtys(map);
                            setRecvPo(po);
                          }}>Nhận hàng</button>
                        )}
                        {!paid && can(role, 'purchasing.write') && (
                          <button type="button" className="ap-btn sm" onClick={() => payFull(po)}>Trả NCC</button>
                        )}
                      </div>
                    </td>
                  </tr>
                );
              })}
            </tbody>
          </table>
        </div>

        <div className="ap-pagination">
          <span>Hiển thị {pagedPos.length} trên {filteredPos.length} đơn</span>
          <div className="ap-page-nums">
            <button type="button" disabled={poPage <= 1} aria-label="Trang trước" onClick={() => setPoPage(p => p - 1)}><CaretLeft size={14} /></button>
            <button type="button" className="active">{poPage}</button>
            <button type="button" disabled={poPage >= poTotalPages} aria-label="Trang sau" onClick={() => setPoPage(p => p + 1)}><CaretRight size={14} /></button>
          </div>
        </div>
      </div>

      <div className="ap-panel">
        <div className="ap-panel-head"><div><h3>Gợi ý nhập hàng theo tốc độ bán (14 ngày)</h3><p>Tính toán lượng tồn an toàn dựa trên doanh số thực tế.</p></div></div>
        <div className="ap-table-wrap">
          <table className="ap-table">
            <thead><tr><th>Sản phẩm</th><th>Tồn hiện tại</th><th>Ngưỡng</th><th>Bán 14 ngày</th><th>Còn đủ bán</th><th>Đề xuất nhập</th></tr></thead>
            <tbody>
              {suggestions.slice(0, 8).map(s => (
                <tr key={s.productId}>
                  <td><strong>{s.name}</strong></td><td>{s.stock}</td><td>{s.threshold}</td><td>{s.sold14Days}</td>
                  <td>{s.daysOfSupply !== null ? `${s.daysOfSupply} ngày` : 'Chưa có dữ liệu'}</td>
                  <td><span className="ap-badge amber">+{s.suggestedQty}</span></td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      </div>

      {poDetail && (
        <Modal title={`Chi tiết PO ${poDetail.id}`} onClose={() => setPoDetail(null)}>
          <div style={{ display: 'flex', flexDirection: 'column', gap: 8, fontSize: 13 }}>
            <div>Nhà cung cấp: <strong>{supMap.get(poDetail.supplier_id) || poDetail.supplier_id}</strong></div>
            <div>Tổng giá trị: <strong>{money(poDetail.total_cost)}</strong> · Đã thanh toán: <strong>{money(poDetail.paid_amount)}</strong></div>
            <div>Ghi chú: {poDetail.note || '—'}</div>
            <ul>{poDetail.items.map(i => <li key={i.productId}>{i.name}: đã nhận {i.receivedQty}/{i.orderedQty} ({money(i.unitCost)}/đv)</li>)}</ul>
          </div>
        </Modal>
      )}

      {poModal && (
        <Modal title="Tạo đơn mua hàng (PO)" onClose={() => setPoModal(false)}>
          <form onSubmit={createPo} className="ap-form-grid">
            <label className="ap-field wide">Nhà cung cấp<select className="ap-select" value={poForm.supplierId} onChange={e => setPoForm({ ...poForm, supplierId: e.target.value })}>{suppliers.map(s => <option key={s.id} value={s.id}>{s.name}</option>)}</select></label>
            <label className="ap-field wide">Sản phẩm<select className="ap-select" value={poForm.productId} onChange={e => setPoForm({ ...poForm, productId: e.target.value })}>{products.map(p => <option key={p.id} value={p.id}>{p.name}</option>)}</select></label>
            <label className="ap-field">SL đặt<input className="ap-input" type="number" min={1} value={poForm.orderedQty} onChange={e => setPoForm({ ...poForm, orderedQty: Number(e.target.value) })} /></label>
            <label className="ap-field">Giá nhập (đ)<input className="ap-input" type="number" min={0} value={poForm.unitCost} onChange={e => setPoForm({ ...poForm, unitCost: Number(e.target.value) })} /></label>
            <label className="ap-field wide">Ghi chú<input className="ap-input" value={poForm.note} onChange={e => setPoForm({ ...poForm, note: e.target.value })} /></label>
            <button className="ap-btn primary ap-field wide">Tạo đơn nhập hàng</button>
          </form>
        </Modal>
      )}

      {recvPo && (
        <Modal title={`Nhận hàng cho ${recvPo.id}`} wide onClose={() => setRecvPo(null)}>
          <form onSubmit={submitReceive} style={{ display: 'flex', flexDirection: 'column', gap: 12 }}>
            <div className="ap-table-wrap">
              <table className="ap-table">
                <thead><tr><th>Sản phẩm</th><th>Còn thiếu</th><th>Thực nhận lần này</th><th>Hạn sử dụng lô</th></tr></thead>
                <tbody>
                  {recvPo.items.map(i => (
                    <tr key={i.productId}>
                      <td>{i.name}</td><td>{Math.max(0, i.orderedQty - i.receivedQty)}</td>
                      <td><input className="ap-input" style={{ width: 90 }} type="number" min={0} value={recvQtys[i.productId]?.qty ?? 0} onChange={e => setRecvQtys({ ...recvQtys, [i.productId]: { ...recvQtys[i.productId], qty: Number(e.target.value) } })} /></td>
                      <td><input className="ap-input" type="date" value={recvQtys[i.productId]?.expiresAt || ''} onChange={e => setRecvQtys({ ...recvQtys, [i.productId]: { ...recvQtys[i.productId], expiresAt: e.target.value } })} /></td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
            <button className="ap-btn primary">Xác nhận nhập kho &amp; Tạo lô</button>
          </form>
        </Modal>
      )}
    </div>
  );
}
