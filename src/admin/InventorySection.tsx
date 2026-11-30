import { useCallback, useEffect, useState, type FormEvent } from 'react';
import { Download, MagnifyingGlass, Plus } from '@phosphor-icons/react';
import { Image, Modal, money } from '../components';
import { adminApi, can, downloadAdminFile } from './adminApi';
import type { AdminCategory, AdminProduct, AdminRole, BranchItem, InventoryBatch, StockMovement, StocktakeItem, TransferItem } from './types';

interface Props {
  token: string;
  role: AdminRole;
  mode: 'products' | 'categories' | 'inventory' | 'batches' | 'stocktakes' | 'branches';
  initialHint?: string;
  onNotify: (msg: string, isErr?: boolean) => void;
  onRefreshOverview: () => void;
}

export function InventorySection({ token, role, mode, initialHint, onNotify, onRefreshOverview }: Props) {
  const [products, setProducts] = useState<AdminProduct[]>([]);
  const [categories, setCategories] = useState<AdminCategory[]>([]);
  const [movements, setMovements] = useState<StockMovement[]>([]);
  const [batches, setBatches] = useState<InventoryBatch[]>([]);
  const [stocktakes, setStocktakes] = useState<StocktakeItem[]>([]);
  const [branches, setBranches] = useState<BranchItem[]>([]);
  const [transfers, setTransfers] = useState<TransferItem[]>([]);

  // Filters
  const [q, setQ] = useState('');
  const [catFilter, setCatFilter] = useState('all');
  const [stockFilter, setStockFilter] = useState(initialHint === 'low' ? 'low' : 'all');
  const [mvTypeFilter, setMvTypeFilter] = useState('');
  const [batchFilter, setBatchFilter] = useState(initialHint === 'expiring' ? 'expiring' : 'all');

  // Modals
  const [editProd, setEditProd] = useState<AdminProduct | null>(null);
  const [isNewProd, setIsNewProd] = useState(false);
  const [adjTarget, setAdjTarget] = useState<AdminProduct | null>(null);
  const [adjForm, setAdjForm] = useState({ type: 'adjust', delta: 5, reason: '' });

  const [editCat, setEditCat] = useState<AdminCategory | null>(null);
  const [batchModal, setBatchModal] = useState(false);
  const [batchForm, setBatchForm] = useState({
    productId: '', batchCode: '', storageMode: 'chilled', receivedAt: new Date().toISOString().slice(0, 10),
    expiresAt: new Date(Date.now() + 5 * 86400000).toISOString().slice(0, 10), qty: 20, costPrice: 0, note: '',
  });
  const [stModal, setStModal] = useState(false);
  const [stTitle, setStTitle] = useState('Kiểm kê định kỳ');
  const [stCounts, setStCounts] = useState<Record<string, number>>({});
  const [branchModal, setBranchModal] = useState<Omit<BranchItem, 'isDefault'> | null>(null);
  const [trModal, setTrModal] = useState(false);
  const [trForm, setTrForm] = useState({ fromBranch: 'main', toBranch: '', productId: '', quantity: 5, note: '' });

  useEffect(() => {
    if (initialHint === 'low') setStockFilter('low');
    if (initialHint === 'expiring') setBatchFilter('expiring');
  }, [initialHint]);

  const loadAll = useCallback(async () => {
    try {
      const [catRes, cats] = await Promise.all([adminApi.catalog(), adminApi.categories(token)]);
      setProducts(catRes.products as AdminProduct[]);
      setCategories(cats);
      if (mode === 'inventory' && can(role, 'inventory.read')) setMovements(await adminApi.movements(token, '', mvTypeFilter));
      if (mode === 'batches' && can(role, 'batches.read')) setBatches(await adminApi.batches(token));
      if (mode === 'stocktakes' && can(role, 'stocktakes.read')) setStocktakes(await adminApi.stocktakes(token));
      if (mode === 'branches' && can(role, 'branches.read')) {
        const [br, tr] = await Promise.all([adminApi.branches(token), adminApi.transfers(token)]);
        setBranches(br);
        setTransfers(tr);
      }
    } catch (e) {
      onNotify((e as Error).message, true);
    }
  }, [token, role, mode, mvTypeFilter, onNotify]);

  useEffect(() => { loadAll(); }, [loadAll]);

  async function saveProduct(e: FormEvent) {
    e.preventDefault();
    if (!editProd) return;
    try {
      await adminApi.saveProduct(token, editProd);
      onNotify('Đã lưu sản phẩm.');
      setEditProd(null);
      await loadAll();
      onRefreshOverview();
    } catch (err) {
      onNotify((err as Error).message, true);
    }
  }

  async function submitAdjust(e: FormEvent) {
    e.preventDefault();
    if (!adjTarget) return;
    try {
      const res = await adminApi.adjustStock(token, { productId: adjTarget.id, ...adjForm });
      if (res.approvalRequired) onNotify(res.message || 'Đã gửi yêu cầu phê duyệt.');
      else onNotify(`Đã cập nhật tồn kho ${adjTarget.name}.`);
      setAdjTarget(null);
      await loadAll();
      onRefreshOverview();
    } catch (err) {
      onNotify((err as Error).message, true);
    }
  }

  async function saveCategory(e: FormEvent) {
    e.preventDefault();
    if (!editCat) return;
    try {
      await adminApi.saveCategory(token, editCat);
      onNotify('Đã lưu danh mục.');
      setEditCat(null);
      await loadAll();
    } catch (err) {
      onNotify((err as Error).message, true);
    }
  }

  async function removeCategory(id: string) {
    try {
      await adminApi.deleteCategory(token, id);
      onNotify('Đã xóa danh mục.');
      await loadAll();
    } catch (err) {
      onNotify((err as Error).message, true);
    }
  }

  async function createBatch(e: FormEvent) {
    e.preventDefault();
    try {
      await adminApi.createBatch(token, batchForm);
      onNotify('Đã nhập lô hàng mới.');
      setBatchModal(false);
      await loadAll();
      onRefreshOverview();
    } catch (err) {
      onNotify((err as Error).message, true);
    }
  }

  async function markdownBatch(id: string) {
    try {
      const res = await adminApi.markdownBatch(token, id, 25);
      onNotify(res.warningBelowCost ? 'Đã giảm giá xả hàng 25% (Cảnh báo: dưới giá vốn lô).' : 'Đã áp dụng giảm giá 25% xả hàng cận date.');
      await loadAll();
    } catch (err) {
      onNotify((err as Error).message, true);
    }
  }

  async function disposeBatch(id: string) {
    try {
      await adminApi.disposeBatch(token, id, 'Hết hạn / không đạt chuẩn tươi');
      onNotify('Đã xuất hủy lô hàng và ghi sổ hao hụt.');
      await loadAll();
      onRefreshOverview();
    } catch (err) {
      onNotify((err as Error).message, true);
    }
  }

  async function createStocktake(e: FormEvent) {
    e.preventDefault();
    const items = Object.entries(stCounts).map(([productId, countedQty]) => ({ productId, countedQty }));
    if (!items.length) return onNotify('Vui lòng chọn ít nhất 1 sản phẩm kiểm kê.', true);
    try {
      await adminApi.createStocktake(token, { title: stTitle, items });
      onNotify('Đã tạo phiếu kiểm kê nháp.');
      setStModal(false);
      await loadAll();
    } catch (err) {
      onNotify((err as Error).message, true);
    }
  }

  async function finalizeStocktake(id: string) {
    try {
      await adminApi.finalizeStocktake(token, id);
      onNotify('Đã chốt phiếu kiểm kê và cập nhật sổ cái kho.');
      await loadAll();
      onRefreshOverview();
    } catch (err) {
      onNotify((err as Error).message, true);
    }
  }

  async function saveBranch(e: FormEvent) {
    e.preventDefault();
    if (!branchModal) return;
    try {
      await adminApi.saveBranch(token, branchModal);
      onNotify('Đã lưu chi nhánh.');
      setBranchModal(null);
      await loadAll();
    } catch (err) {
      onNotify((err as Error).message, true);
    }
  }

  async function submitTransfer(e: FormEvent) {
    e.preventDefault();
    try {
      await adminApi.createTransfer(token, {
        fromBranch: trForm.fromBranch,
        toBranch: trForm.toBranch,
        items: [{ productId: trForm.productId, quantity: trForm.quantity }],
        note: trForm.note,
      });
      onNotify('Đã tạo phiếu điều chuyển kho.');
      setTrModal(false);
      await loadAll();
    } catch (err) {
      onNotify((err as Error).message, true);
    }
  }

  if (mode === 'categories') {
    return (
      <div className="ap-panel">
        <div className="ap-panel-head">
          <div><h2>Quản lý Danh mục (SQLite)</h2><p>Thêm, sửa, sắp xếp thứ tự hiển thị danh mục trên Mini App.</p></div>
          {can(role, 'categories.write') && (
            <button className="ap-btn primary sm" onClick={() => setEditCat({ id: '', name: '', subtitle: '', image: 'https://images.unsplash.com/photo-1518843875459-f738682238a6?auto=format&fit=crop&w=600&q=85', sortOrder: categories.length, active: true })}>
              <Plus size={15} /> Thêm danh mục
            </button>
          )}
        </div>
        <div className="ap-table-wrap admin-products">
          <table className="ap-table">
            <thead><tr><th>Ảnh</th><th>Mã</th><th>Tên danh mục</th><th>Mô tả ngắn</th><th>Thứ tự</th><th>Trạng thái</th><th>Thao tác</th></tr></thead>
            <tbody>
              {categories.map(c => (
                <tr key={c.id}>
                  <td><Image src={c.image} alt={c.name} className="ap-thumb" /></td>
                  <td><code>{c.id}</code></td>
                  <td><strong>{c.name}</strong></td>
                  <td>{c.subtitle}</td>
                  <td>{c.sortOrder}</td>
                  <td><span className={`ap-badge ${c.active ? 'green' : 'neutral'}`}>{c.active ? 'Hiển thị' : 'Đang ẩn'}</span></td>
                  <td>
                    {can(role, 'categories.write') && (
                      <div className="ap-toolbar">
                        <button className="ap-btn sm" onClick={() => setEditCat(c)}>Sửa</button>
                        <button className="ap-btn sm danger" onClick={() => removeCategory(c.id)}>Xóa</button>
                      </div>
                    )}
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
        {editCat && (
          <Modal title="Thông tin danh mục" onClose={() => setEditCat(null)}>
            <form onSubmit={saveCategory} className="ap-form-grid">
              <label className="ap-field">Mã danh mục (a-z0-9-)<input className="ap-input" required pattern="[a-z0-9-]{1,40}" value={editCat.id} onChange={e => setEditCat({ ...editCat, id: e.target.value })} /></label>
              <label className="ap-field">Thứ tự<input className="ap-input" type="number" min={0} value={editCat.sortOrder} onChange={e => setEditCat({ ...editCat, sortOrder: Number(e.target.value) })} /></label>
              <label className="ap-field wide">Tên danh mục<input className="ap-input" required value={editCat.name} onChange={e => setEditCat({ ...editCat, name: e.target.value })} /></label>
              <label className="ap-field wide">Mô tả ngắn<input className="ap-input" required value={editCat.subtitle} onChange={e => setEditCat({ ...editCat, subtitle: e.target.value })} /></label>
              <label className="ap-field wide">URL ảnh HTTPS<input className="ap-input" type="url" required value={editCat.image} onChange={e => setEditCat({ ...editCat, image: e.target.value })} /></label>
              <label className="ap-field wide" style={{ flexDirection: 'row', alignItems: 'center' }}><input type="checkbox" checked={editCat.active} onChange={e => setEditCat({ ...editCat, active: e.target.checked })} /> Hiển thị trên cửa hàng</label>
              <button className="ap-btn primary ap-field wide">Lưu danh mục</button>
            </form>
          </Modal>
        )}
      </div>
    );
  }

  if (mode === 'inventory') {
    return (
      <div className="ap-panel">
        <div className="ap-panel-head">
          <div><h2>Sổ cái Biến động Tồn kho (Inventory Ledger)</h2><p>Ghi vết mọi giao dịch nhập, xuất bán, hoàn hủy, điều chỉnh và hao hụt.</p></div>
          <div className="ap-toolbar">
            {can(role, 'reports.read') && <button className="ap-btn sm" onClick={() => downloadAdminFile(token, '/export/movements', 'konni-mart-stock-ledger.csv')}><Download size={15} /> Xuất CSV</button>}
            <select className="ap-select" value={mvTypeFilter} onChange={e => setMvTypeFilter(e.target.value)}>
              <option value="">Tất cả loại biến động</option>
              <option value="sale">Xuất bán</option>
              <option value="cancel_return">Hoàn hủy đơn</option>
              <option value="import">Nhập hàng / Lô</option>
              <option value="adjust">Điều chỉnh / Kiểm kê</option>
              <option value="waste">Hủy hỏng / Hao hụt</option>
            </select>
          </div>
        </div>
        <div className="ap-table-wrap admin-products">
          <table className="ap-table">
            <thead><tr><th>#</th><th>Mã SP</th><th>Loại</th><th>Biến động</th><th>Trước → Sau</th><th>Tham chiếu</th><th>Lý do</th><th>Người thao tác</th><th>Thời gian</th></tr></thead>
            <tbody>
              {!movements.length ? <tr><td colSpan={9}>Chưa có bút toán biến động kho.</td></tr> : movements.map(m => (
                <tr key={m.id}>
                  <td>{m.id}</td>
                  <td><strong>{m.product_id}</strong></td>
                  <td><span className={`ap-badge ${m.type === 'waste' ? 'red' : m.delta > 0 ? 'green' : 'blue'}`}>{m.type}</span></td>
                  <td><strong>{m.delta > 0 ? `+${m.delta}` : m.delta}</strong></td>
                  <td>{m.before_stock} → {m.after_stock}</td>
                  <td><small>{m.reference_type} {m.reference_id}</small></td>
                  <td>{m.reason}</td>
                  <td><small>{m.actor}</small></td>
                  <td><small>{new Date(m.created_at).toLocaleString('vi-VN')}</small></td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      </div>
    );
  }

  if (mode === 'batches') {
    const now = Date.now();
    const list = batches.filter(b => batchFilter === 'all' || ((Date.parse(b.expires_at) - now) <= 5 * 86400000 && b.remaining_qty > 0));
    return (
      <div className="ap-panel">
        <div className="ap-panel-head">
          <div><h2>Lô hàng, Chuỗi lạnh & Hạn sử dụng</h2><p>Theo dõi ngày hết hạn đồ tươi và xả hàng cận date / hủy hàng hỏng.</p></div>
          <div className="ap-toolbar">
            <select className="ap-select" value={batchFilter} onChange={e => setBatchFilter(e.target.value)}>
              <option value="all">Tất cả các lô</option>
              <option value="expiring">Cận hạn ≤ 5 ngày</option>
            </select>
            {can(role, 'batches.write') && (
              <button className="ap-btn primary sm" onClick={() => { setBatchForm({ ...batchForm, productId: products[0]?.id || '', batchCode: `LOT-${Date.now().toString().slice(-4)}` }); setBatchModal(true); }}>
                <Plus size={15} /> Nhập lô mới
              </button>
            )}
          </div>
        </div>
        <div className="ap-table-wrap admin-products">
          <table className="ap-table">
            <thead><tr><th>Mã lô</th><th>Sản phẩm</th><th>Bảo quản</th><th>Hạn sử dụng</th><th>Còn lại</th><th>Giá vốn</th><th>Thao tác</th></tr></thead>
            <tbody>
              {!list.length ? <tr><td colSpan={7}>Chưa có lô hàng nào được theo dõi.</td></tr> : list.map(b => {
                const daysLeft = Math.ceil((Date.parse(b.expires_at) - now) / 86400000);
                return (
                  <tr key={b.id}>
                    <td><strong>{b.batch_code}</strong><div><small>{b.id}</small></div></td>
                    <td>{b.product_id}</td>
                    <td><span className="ap-badge neutral">{b.storage_mode === 'frozen' ? 'Đông -18°C' : b.storage_mode === 'chilled' ? 'Mát 2-6°C' : 'Nhiệt độ thường'}</span></td>
                    <td>
                      {b.expires_at}
                      <div><span className={`ap-badge ${daysLeft <= 1 ? 'red' : daysLeft <= 5 ? 'amber' : 'green'}`}>{daysLeft <= 0 ? 'Đã hết hạn' : `Còn ${daysLeft} ngày`}</span></div>
                    </td>
                    <td><strong>{b.remaining_qty}</strong> / {b.initial_qty}</td>
                    <td>{money(b.cost_price)}</td>
                    <td>
                      {b.remaining_qty > 0 && can(role, 'batches.write') && (
                        <div className="ap-toolbar">
                          {can(role, 'products.write') && <button className="ap-btn sm" onClick={() => markdownBatch(b.id)}>Xả −25%</button>}
                          <button className="ap-btn sm danger" onClick={() => disposeBatch(b.id)}>Hủy bỏ</button>
                        </div>
                      )}
                    </td>
                  </tr>
                );
              })}
            </tbody>
          </table>
        </div>
        {batchModal && (
          <Modal title="Nhập lô hàng tươi mới" onClose={() => setBatchModal(false)}>
            <form onSubmit={createBatch} className="ap-form-grid">
              <label className="ap-field wide">Sản phẩm
                <select className="ap-select" value={batchForm.productId} onChange={e => setBatchForm({ ...batchForm, productId: e.target.value })}>
                  {products.map(p => <option key={p.id} value={p.id}>{p.name} (tồn: {p.stock})</option>)}
                </select>
              </label>
              <label className="ap-field">Mã lô<input className="ap-input" required value={batchForm.batchCode} onChange={e => setBatchForm({ ...batchForm, batchCode: e.target.value })} /></label>
              <label className="ap-field">Chế độ bảo quản
                <select className="ap-select" value={batchForm.storageMode} onChange={e => setBatchForm({ ...batchForm, storageMode: e.target.value })}>
                  <option value="chilled">Mát (2–6°C)</option><option value="frozen">Đông (-18°C)</option><option value="ambient">Nhiệt độ thường</option>
                </select>
              </label>
              <label className="ap-field">Ngày nhập<input className="ap-input" type="date" required value={batchForm.receivedAt} onChange={e => setBatchForm({ ...batchForm, receivedAt: e.target.value })} /></label>
              <label className="ap-field">Hạn sử dụng<input className="ap-input" type="date" required value={batchForm.expiresAt} onChange={e => setBatchForm({ ...batchForm, expiresAt: e.target.value })} /></label>
              <label className="ap-field">Số lượng<input className="ap-input" type="number" min={1} required value={batchForm.qty} onChange={e => setBatchForm({ ...batchForm, qty: Number(e.target.value) })} /></label>
              <label className="ap-field">Giá vốn / ĐVT (đ)<input className="ap-input" type="number" min={0} value={batchForm.costPrice} onChange={e => setBatchForm({ ...batchForm, costPrice: Number(e.target.value) })} /></label>
              <button className="ap-btn primary ap-field wide">Lưu lô & Cộng tồn kho</button>
            </form>
          </Modal>
        )}
      </div>
    );
  }

  if (mode === 'stocktakes') {
    return (
      <div className="ap-panel">
        <div className="ap-panel-head">
          <div><h2>Kiểm kê kho (Stocktake)</h2><p>Đối chiếu số thực đếm với tồn hệ thống và tự động hạch toán chênh lệch khi chốt.</p></div>
          {can(role, 'stocktakes.write') && (
            <button className="ap-btn primary sm" onClick={() => {
              const init: Record<string, number> = {};
              products.slice(0, 6).forEach(p => { init[p.id] = p.stock; });
              setStCounts(init);
              setStModal(true);
            }}><Plus size={15} /> Tạo phiếu kiểm kê</button>
          )}
        </div>
        <div className="ap-table-wrap admin-products">
          <table className="ap-table">
            <thead><tr><th>Mã phiếu</th><th>Tiêu đề</th><th>Số SP</th><th>Chênh lệch SL</th><th>Giá trị lệch</th><th>Trạng thái</th><th>Thao tác</th></tr></thead>
            <tbody>
              {!stocktakes.length ? <tr><td colSpan={7}>Chưa có phiếu kiểm kê.</td></tr> : stocktakes.map(s => (
                <tr key={s.id}>
                  <td><strong>{s.id}</strong></td><td>{s.title}</td><td>{s.items.length}</td>
                  <td><strong>{s.total_variance > 0 ? `+${s.total_variance}` : s.total_variance}</strong></td>
                  <td>{money(s.variance_value)}</td>
                  <td><span className={`ap-badge ${s.status === 'finalized' ? 'green' : 'amber'}`}>{s.status === 'finalized' ? 'Đã chốt' : 'Nháp'}</span></td>
                  <td>{s.status === 'draft' && can(role, 'stocktakes.write') && <button className="ap-btn sm primary" onClick={() => finalizeStocktake(s.id)}>Chốt điều chỉnh</button>}</td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
        {stModal && (
          <Modal title="Phiếu kiểm kê kho" wide onClose={() => setStModal(false)}>
            <form onSubmit={createStocktake} style={{ display: 'flex', flexDirection: 'column', gap: 12 }}>
              <label className="ap-field">Tên đợt kiểm kê<input className="ap-input" required value={stTitle} onChange={e => setStTitle(e.target.value)} /></label>
              <div className="ap-table-wrap" style={{ maxHeight: 320 }}>
                <table className="ap-table">
                  <thead><tr><th>Sản phẩm</th><th>Hệ thống</th><th>Thực đếm</th></tr></thead>
                  <tbody>
                    {products.slice(0, 10).map(p => (
                      <tr key={p.id}>
                        <td>{p.name}</td><td>{p.stock}</td>
                        <td><input className="ap-input" style={{ width: 90 }} type="number" min={0} value={stCounts[p.id] ?? p.stock} onChange={e => setStCounts({ ...stCounts, [p.id]: Number(e.target.value) })} /></td>
                      </tr>
                    ))}
                  </tbody>
                </table>
              </div>
              <button className="ap-btn primary">Lưu phiếu kiểm kê nháp</button>
            </form>
          </Modal>
        )}
      </div>
    );
  }

  if (mode === 'branches') {
    return (
      <div className="ap-grid-equal">
        <div className="ap-panel">
          <div className="ap-panel-head">
            <div><h3>Chi nhánh & Điểm kho</h3><p>Quản lý kho trung tâm và các điểm giao hàng khu vực.</p></div>
            {can(role, 'branches.write') && <button className="ap-btn sm primary" onClick={() => setBranchModal({ id: '', name: '', address: '', phone: '', areas: [], active: true })}><Plus size={14} /> Thêm chi nhánh</button>}
          </div>
          <div className="ap-table-wrap">
            <table className="ap-table">
              <thead><tr><th>Mã</th><th>Tên chi nhánh</th><th>Địa chỉ</th><th>Trạng thái</th></tr></thead>
              <tbody>
                {branches.map(b => (
                  <tr key={b.id}>
                    <td><code>{b.id}</code></td>
                    <td><strong>{b.name}</strong>{b.isDefault && <span className="ap-badge blue" style={{ marginLeft: 6 }}>Mặc định</span>}</td>
                    <td><small>{b.address}</small></td>
                    <td><span className={`ap-badge ${b.active ? 'green' : 'neutral'}`}>{b.active ? 'Hoạt động' : 'Tạm đóng'}</span></td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        </div>
        <div className="ap-panel">
          <div className="ap-panel-head">
            <div><h3>Điều chuyển kho nội bộ</h3><p>Luân chuyển hàng giữa các chi nhánh.</p></div>
            {can(role, 'branches.write') && branches.length >= 2 && (
              <button className="ap-btn sm primary" onClick={() => { setTrForm({ fromBranch: branches[0].id, toBranch: branches[1].id, productId: products[0]?.id || '', quantity: 5, note: '' }); setTrModal(true); }}><Plus size={14} /> Tạo phiếu chuyển</button>
            )}
          </div>
          <div className="ap-table-wrap">
            <table className="ap-table">
              <thead><tr><th>Mã</th><th>Từ → Đến</th><th>SL</th><th>Trạng thái</th><th></th></tr></thead>
              <tbody>
                {!transfers.length ? <tr><td colSpan={5}>Chưa có phiếu điều chuyển. Thêm chi nhánh thứ 2 để điều chuyển.</td></tr> : transfers.map(t => (
                  <tr key={t.id}>
                    <td><strong>{t.id}</strong></td><td>{t.from_branch} → {t.to_branch}</td><td>{t.items.reduce((s, i) => s + i.quantity, 0)}</td>
                    <td><span className={`ap-badge ${t.status === 'completed' ? 'green' : 'amber'}`}>{t.status === 'completed' ? 'Đã nhận' : 'Đang chuyển'}</span></td>
                    <td>{t.status !== 'completed' && can(role, 'branches.write') && <button className="ap-btn sm" onClick={async () => { await adminApi.completeTransfer(token, t.id); onNotify('Đã xác nhận nhận điều chuyển.'); loadAll(); }}>Xác nhận nhận</button>}</td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        </div>
        {branchModal && (
          <Modal title="Thông tin chi nhánh" onClose={() => setBranchModal(null)}>
            <form onSubmit={saveBranch} className="ap-form-grid">
              <label className="ap-field">Mã (a-z0-9-)<input className="ap-input" required pattern="[a-z0-9-]{1,40}" value={branchModal.id} onChange={e => setBranchModal({ ...branchModal, id: e.target.value })} /></label>
              <label className="ap-field">SĐT<input className="ap-input" value={branchModal.phone} onChange={e => setBranchModal({ ...branchModal, phone: e.target.value })} /></label>
              <label className="ap-field wide">Tên chi nhánh<input className="ap-input" required value={branchModal.name} onChange={e => setBranchModal({ ...branchModal, name: e.target.value })} /></label>
              <label className="ap-field wide">Địa chỉ<input className="ap-input" required value={branchModal.address} onChange={e => setBranchModal({ ...branchModal, address: e.target.value })} /></label>
              <button className="ap-btn primary ap-field wide">Lưu chi nhánh</button>
            </form>
          </Modal>
        )}
        {trModal && (
          <Modal title="Tạo phiếu điều chuyển" onClose={() => setTrModal(false)}>
            <form onSubmit={submitTransfer} className="ap-form-grid">
              <label className="ap-field">Kho xuất<select className="ap-select" value={trForm.fromBranch} onChange={e => setTrForm({ ...trForm, fromBranch: e.target.value })}>{branches.map(b => <option key={b.id} value={b.id}>{b.name}</option>)}</select></label>
              <label className="ap-field">Kho nhận<select className="ap-select" value={trForm.toBranch} onChange={e => setTrForm({ ...trForm, toBranch: e.target.value })}>{branches.map(b => <option key={b.id} value={b.id}>{b.name}</option>)}</select></label>
              <label className="ap-field wide">Sản phẩm<select className="ap-select" value={trForm.productId} onChange={e => setTrForm({ ...trForm, productId: e.target.value })}>{products.map(p => <option key={p.id} value={p.id}>{p.name}</option>)}</select></label>
              <label className="ap-field">Số lượng<input className="ap-input" type="number" min={1} value={trForm.quantity} onChange={e => setTrForm({ ...trForm, quantity: Number(e.target.value) })} /></label>
              <label className="ap-field">Ghi chú<input className="ap-input" value={trForm.note} onChange={e => setTrForm({ ...trForm, note: e.target.value })} /></label>
              <button className="ap-btn primary ap-field wide">Tạo phiếu điều chuyển</button>
            </form>
          </Modal>
        )}
      </div>
    );
  }

  // Default: Products & Quick Inventory
  const catMap = new Map(categories.map(c => [c.id, c.name]));
  const filtered = products.filter(p => {
    if (catFilter !== 'all' && p.categoryId !== catFilter) return false;
    const th = p.lowStockThreshold ?? 10;
    if (stockFilter === 'low' && !(p.active !== false && p.stock <= th)) return false;
    if (stockFilter === 'out' && p.stock !== 0) return false;
    if (stockFilter === 'inactive' && p.active !== false) return false;
    if (q && !`${p.id} ${p.name} ${p.origin} ${p.barcode || ''}`.toLowerCase().includes(q.toLowerCase())) return false;
    return true;
  });

  return (
    <>
      <div className="ap-panel">
        <div className="ap-panel-head">
          <div><h2>Sản phẩm & Tồn kho</h2><p>Tìm kiếm, lọc cảnh báo hết hàng, điều chỉnh sổ cái tồn và chỉnh sửa giá bán/giá vốn.</p></div>
          <div className="ap-toolbar">
            {can(role, 'reports.read') && <button className="ap-btn sm" onClick={() => downloadAdminFile(token, '/export/inventory', 'konni-mart-inventory.csv')}><Download size={15} /> Xuất CSV</button>}
            {can(role, 'products.write') && (
              <button className="ap-btn primary sm" onClick={() => {
                setIsNewProd(true);
                setEditProd({ id: '', name: '', categoryId: categories[0]?.id || 'vegetables', price: 25000, originalPrice: 0, costPrice: 17000, lowStockThreshold: 10, storageMode: 'chilled', unit: '500g', image: 'https://images.unsplash.com/photo-1546094096-0df4bcaaa337?auto=format&fit=crop&w=600&q=85', origin: 'Việt Nam', tags: [], stock: 20, rating: 4.8, description: 'Thực phẩm chọn lọc tươi ngon mỗi ngày từ KONNI MART.', active: true });
              }}><Plus size={15} /> Thêm sản phẩm mới</button>
            )}
          </div>
        </div>

        <div className="ap-toolbar">
          <div className="ap-search-wrap">
            <MagnifyingGlass size={16} />
            <input className="ap-input" placeholder="Tìm tên, mã SKU, xuất xứ, mã vạch…" value={q} onChange={e => setQ(e.target.value)} />
          </div>
          <select className="ap-select" value={catFilter} onChange={e => setCatFilter(e.target.value)}>
            <option value="all">Tất cả danh mục</option>
            {categories.map(c => <option key={c.id} value={c.id}>{c.name}</option>)}
          </select>
          <select className="ap-select" value={stockFilter} onChange={e => setStockFilter(e.target.value)}>
            <option value="all">Mọi trạng thái kho</option>
            <option value="low">Sắp hết hàng</option>
            <option value="out">Hết hàng (0)</option>
            <option value="inactive">Đang ngừng bán</option>
          </select>
        </div>

        <div className="ap-table-wrap admin-products">
          <table className="ap-table">
            <thead><tr><th>Sản phẩm</th><th>Danh mục</th><th>Giá bán / Gốc</th><th>Giá vốn</th><th>Tồn kho</th><th>Trạng thái</th><th>Thao tác</th></tr></thead>
            <tbody>
              {filtered.map(p => {
                const th = p.lowStockThreshold ?? 10;
                return (
                  <tr key={p.id}>
                    <td>
                      <div style={{ display: 'flex', alignItems: 'center', gap: 10 }}>
                        <Image src={p.image} alt={p.name} className="ap-thumb" />
                        <div><strong>{p.name}</strong><div><small style={{ color: 'var(--text-secondary)' }}>{p.id} · {p.unit} · {p.origin}</small></div></div>
                      </div>
                    </td>
                    <td>{catMap.get(p.categoryId) || p.categoryId}</td>
                    <td><strong>{money(p.price)}</strong>{p.originalPrice > p.price && <div><small style={{ textDecoration: 'line-through', color: 'var(--text-secondary)' }}>{money(p.originalPrice)}</small></div>}</td>
                    <td>{p.costPrice ? money(p.costPrice) : <small style={{ color: 'var(--text-secondary)' }}>~{money(Math.round(p.price * 0.68))}</small>}</td>
                    <td>
                      <span className={`ap-badge ${p.stock === 0 ? 'red' : p.stock <= th ? 'amber' : 'green'}`}>
                        {p.stock === 0 ? 'Hết hàng' : p.stock <= th ? `Sắp hết (${p.stock})` : `Còn ${p.stock}`}
                      </span>
                    </td>
                    <td><span className={`ap-badge ${p.active === false ? 'neutral' : 'green'}`}>{p.active === false ? 'Ngừng bán' : 'Đang bán'}</span></td>
                    <td>
                      <div className="ap-toolbar">
                        {can(role, 'inventory.write') && (
                          <button className="ap-btn sm" onClick={() => { setAdjTarget(p); setAdjForm({ type: 'adjust', delta: 5, reason: '' }); }}>Điều chỉnh kho</button>
                        )}
                        {can(role, 'products.write') && (
                          <button className="ap-btn sm" onClick={() => { setIsNewProd(false); setEditProd({ ...p, active: p.active !== false }); }}>Sửa</button>
                        )}
                      </div>
                    </td>
                  </tr>
                );
              })}
            </tbody>
          </table>
        </div>
      </div>

      {adjTarget && (
        <Modal title={`Điều chỉnh tồn kho: ${adjTarget.name}`} onClose={() => setAdjTarget(null)}>
          <form onSubmit={submitAdjust} style={{ display: 'flex', flexDirection: 'column', gap: 10 }}>
            <p style={{ margin: 0, fontSize: 13 }}>Tồn hiện tại: <strong>{adjTarget.stock}</strong> · Sau điều chỉnh: <strong>{adjTarget.stock + adjForm.delta}</strong></p>
            <label className="ap-field">Loại bút toán
              <select className="ap-select" value={adjForm.type} onChange={e => setAdjForm({ ...adjForm, type: e.target.value })}>
                <option value="import">Nhập thêm hàng (+)</option>
                <option value="adjust">Điều chỉnh kiểm kê (+/-)</option>
                <option value="waste">Hủy hàng hỏng / hết hạn (-)</option>
              </select>
            </label>
            <label className="ap-field">Số lượng thay đổi (âm để giảm)
              <input className="ap-input" type="number" required value={adjForm.delta} onChange={e => setAdjForm({ ...adjForm, delta: Number(e.target.value) })} />
            </label>
            <label className="ap-field">Lý do (bắt buộc ghi sổ cái)
              <input className="ap-input" required minLength={3} placeholder="Ví dụ: Nhập bổ sung ca sáng / Hỏng do vận chuyển" value={adjForm.reason} onChange={e => setAdjForm({ ...adjForm, reason: e.target.value })} />
            </label>
            <button className="ap-btn primary">Ghi sổ điều chỉnh</button>
          </form>
        </Modal>
      )}

      {editProd && (
        <Modal title={isNewProd ? 'Thêm sản phẩm mới' : `Chỉnh sửa: ${editProd.name}`} wide onClose={() => setEditProd(null)}>
          <form onSubmit={saveProduct} className="ap-form-grid">
            <div className="ap-field"><label htmlFor="prod-id">Mã sản phẩm</label><input id="prod-id" className="ap-input" required pattern="[a-z0-9-]{1,80}" disabled={!isNewProd} value={editProd.id} onChange={e => setEditProd({ ...editProd, id: e.target.value })} /></div>
            <label className="ap-field">Danh mục<select className="ap-select" value={editProd.categoryId} onChange={e => setEditProd({ ...editProd, categoryId: e.target.value })}>{categories.map(c => <option key={c.id} value={c.id}>{c.name}</option>)}</select></label>
            <div className="ap-field wide"><label htmlFor="prod-name">Tên sản phẩm</label><input id="prod-name" className="ap-input" required minLength={2} maxLength={120} value={editProd.name} onChange={e => setEditProd({ ...editProd, name: e.target.value })} /></div>
            <label className="ap-field">Giá bán (đ)<input className="ap-input" type="number" required min={1000} value={editProd.price} onChange={e => setEditProd({ ...editProd, price: Number(e.target.value) })} /></label>
            <label className="ap-field">Giá gốc (0 nếu không giảm)<input className="ap-input" type="number" min={0} value={editProd.originalPrice} onChange={e => setEditProd({ ...editProd, originalPrice: Number(e.target.value) })} /></label>
            <label className="ap-field">Giá vốn (đ)<input className="ap-input" type="number" min={0} value={editProd.costPrice ?? 0} onChange={e => setEditProd({ ...editProd, costPrice: Number(e.target.value) })} /></label>
            <label className="ap-field">Ngưỡng cảnh báo sắp hết<input className="ap-input" type="number" min={0} value={editProd.lowStockThreshold ?? 10} onChange={e => setEditProd({ ...editProd, lowStockThreshold: Number(e.target.value) })} /></label>
            <label className="ap-field">Quy cách<input className="ap-input" required value={editProd.unit} onChange={e => setEditProd({ ...editProd, unit: e.target.value })} /></label>
            <label className="ap-field">Xuất xứ<input className="ap-input" required value={editProd.origin} onChange={e => setEditProd({ ...editProd, origin: e.target.value })} /></label>
            <div className="ap-field"><label htmlFor="prod-stock">Tồn kho</label><input id="prod-stock" className="ap-input" type="number" min={0} required value={editProd.stock} onChange={e => setEditProd({ ...editProd, stock: Number(e.target.value) })} /></div>
            <label className="ap-field">Mã vạch<input className="ap-input" value={editProd.barcode || ''} onChange={e => setEditProd({ ...editProd, barcode: e.target.value })} /></label>
            <label className="ap-field wide">URL ảnh HTTPS
              <div style={{ display: 'flex', gap: 10, alignItems: 'center' }}>
                <input className="ap-input" style={{ flex: 1 }} type="url" required value={editProd.image} onChange={e => setEditProd({ ...editProd, image: e.target.value })} />
                {editProd.image.startsWith('https://') && <img src={editProd.image} alt="Preview" className="ap-thumb" />}
              </div>
            </label>
            <label className="ap-field wide">Nhãn (cách bởi dấu phẩy)<input className="ap-input" value={editProd.tags.join(', ')} onChange={e => setEditProd({ ...editProd, tags: e.target.value.split(',').map(v => v.trim()).filter(Boolean) })} /></label>
            <div className="ap-field wide"><label htmlFor="prod-desc">Mô tả</label><textarea id="prod-desc" className="ap-textarea" rows={3} required minLength={10} value={editProd.description} onChange={e => setEditProd({ ...editProd, description: e.target.value })} /></div>
            <label className="ap-field wide" style={{ flexDirection: 'row', alignItems: 'center' }}><input type="checkbox" checked={editProd.active !== false} onChange={e => setEditProd({ ...editProd, active: e.target.checked })} /> Đang bán</label>
            <button className="ap-btn primary ap-field wide">Lưu sản phẩm</button>
          </form>
        </Modal>
      )}
    </>
  );
}
