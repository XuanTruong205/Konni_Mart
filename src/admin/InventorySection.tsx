import { useCallback, useEffect, useState, type FormEvent } from 'react';
import {
  ArrowDown,
  ArrowsClockwise,
  ArrowsLeftRight,
  ArrowUp,
  Buildings,
  CaretLeft,
  CaretRight,
  CheckCircle,
  Clock,
  Cube,
  Download,
  Eye,
  FileText,
  MagnifyingGlass,
  PencilSimple,
  Plus,
  SlidersHorizontal,
  Truck,
  Warning,
  XCircle,
} from '@phosphor-icons/react';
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

  // Filters & Pagination
  const [q, setQ] = useState('');
  const [catFilter, setCatFilter] = useState('all');
  const [stockFilter, setStockFilter] = useState(initialHint === 'low' ? 'low' : 'all');
  const [mvTypeFilter, setMvTypeFilter] = useState('');
  const [mvProdFilter, setMvProdFilter] = useState('');
  const [mvBranchFilter, setMvBranchFilter] = useState('');
  const [mvFrom, setMvFrom] = useState('');
  const [mvTo, setMvTo] = useState('');
  const [mvPage, setMvPage] = useState(1);
  const [mvDetail, setMvDetail] = useState<StockMovement | null>(null);

  const [batchFilter, setBatchFilter] = useState(initialHint === 'expiring' ? 'expiring' : 'all');
  const [batchBranch, setBatchBranch] = useState('all');
  const [batchFrom, setBatchFrom] = useState('');
  const [batchTo, setBatchTo] = useState('');
  const [batchPage, setBatchPage] = useState(1);
  const [batchDetail, setBatchDetail] = useState<InventoryBatch | null>(null);

  const [stBranch, setStBranch] = useState('all');
  const [stStatus, setStStatus] = useState('all');
  const [stPage, setStPage] = useState(1);
  const [stDetail, setStDetail] = useState<StocktakeItem | null>(null);

  const [brTab, setBrTab] = useState<'all' | 'branches' | 'transfers'>('all');
  const [trFromBr, setTrFromBr] = useState('all');
  const [trToBr, setTrToBr] = useState('all');
  const [trStatus, setTrStatus] = useState('all');
  const [trPage, setTrPage] = useState(1);
  const [trDetail, setTrDetail] = useState<TransferItem | null>(null);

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
      const [catRes, cats, brList] = await Promise.all([
        adminApi.catalog(),
        adminApi.categories(token),
        can(role, 'branches.read') ? adminApi.branches(token) : Promise.resolve([]),
      ]);
      setProducts(catRes.products as AdminProduct[]);
      setCategories(cats);
      setBranches(brList);
      if (mode === 'inventory' && can(role, 'inventory.read')) setMovements(await adminApi.movements(token, mvProdFilter, mvTypeFilter));
      if (mode === 'batches' && can(role, 'batches.read')) setBatches(await adminApi.batches(token));
      if (mode === 'stocktakes' && can(role, 'stocktakes.read')) setStocktakes(await adminApi.stocktakes(token));
      if (mode === 'branches' && can(role, 'branches.read')) setTransfers(await adminApi.transfers(token));
    } catch (e) {
      onNotify((e as Error).message, true);
    }
  }, [token, role, mode, mvProdFilter, mvTypeFilter, onNotify]);

  useEffect(() => { loadAll(); }, [loadAll]);

  async function saveProduct(e: FormEvent) {
    e.preventDefault();
    if (!editProd) return;
    try {
      await adminApi.saveProduct(token, editProd, isNewProd ? '' : (editProd.updatedAt || ''));
      onNotify('Đã lưu sản phẩm.');
      setEditProd(null);
      await loadAll();
      onRefreshOverview();
    } catch (err) {
      if ((err as { status?: number }).status === 409) {
        setEditProd(null);
        await loadAll();
      }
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
      setBatchDetail(null);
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
      setStDetail(null);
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

  const prodMap = new Map(products.map(p => [p.id, p]));
  const brMap = new Map(branches.map(b => [b.id, b.name]));

  if (mode === 'categories') {
    const activeCats = categories.filter(c => c.active).length;
    const hiddenCats = categories.length - activeCats;
    const filteredCats = categories.filter(c => !q || `${c.id} ${c.name} ${c.subtitle}`.toLowerCase().includes(q.toLowerCase()));

    return (
      <>
        <div className="ap-page-head">
          <div>
            <h2>Danh mục sản phẩm</h2>
            <p>Quản lý nhóm hàng, mô tả ngắn và thứ tự hiển thị trên Zalo Mini App.</p>
          </div>
          {can(role, 'categories.write') && (
            <button type="button" className="ap-btn primary" onClick={() => setEditCat({ id: '', name: '', subtitle: '', image: 'https://images.unsplash.com/photo-1518843875459-f738682238a6?auto=format&fit=crop&w=600&q=85', sortOrder: categories.length, active: true })}>
              <Plus size={15} /> Thêm danh mục
            </button>
          )}
        </div>

        <div className="ap-kpi-grid">
          <div className="ap-stat5"><span className="ap-stat5-icon rose"><Cube size={18} /></span><div><small>Tổng danh mục</small><strong>{categories.length}</strong></div></div>
          <div className="ap-stat5"><span className="ap-stat5-icon mint"><CheckCircle size={18} /></span><div><small>Đang hiển thị</small><strong>{activeCats}</strong></div></div>
          <div className="ap-stat5"><span className="ap-stat5-icon neutral"><XCircle size={18} /></span><div><small>Đang ẩn</small><strong>{hiddenCats}</strong></div></div>
          <div className="ap-stat5"><span className="ap-stat5-icon blue"><FileText size={18} /></span><div><small>Tổng sản phẩm</small><strong>{products.length}</strong></div></div>
        </div>

        <div className="ap-panel">
          <div className="ap-toolbar">
            <div className="ap-search-wrap">
              <MagnifyingGlass size={16} />
              <input className="ap-input" placeholder="Tìm mã hoặc tên danh mục…" value={q} onChange={e => setQ(e.target.value)} />
            </div>
          </div>
          <div className="ap-table-wrap">
            <table className="ap-table">
              <thead><tr><th>Ảnh</th><th>Mã</th><th>Tên danh mục</th><th>Mô tả ngắn</th><th>Số SP</th><th>Thứ tự</th><th>Trạng thái</th><th>Thao tác</th></tr></thead>
              <tbody>
                {filteredCats.map(c => {
                  const spCount = products.filter(p => p.categoryId === c.id).length;
                  return (
                    <tr key={c.id}>
                      <td><Image src={c.image} alt={c.name} className="ap-thumb" /></td>
                      <td><code>{c.id}</code></td>
                      <td><strong>{c.name}</strong></td>
                      <td>{c.subtitle}</td>
                      <td><strong>{spCount}</strong></td>
                      <td>{c.sortOrder}</td>
                      <td><span className={`ap-badge ${c.active ? 'green' : 'neutral'}`}>{c.active ? 'Hiển thị' : 'Đang ẩn'}</span></td>
                      <td>
                        {can(role, 'categories.write') && (
                          <div className="ap-toolbar">
                            <button className="ap-btn sm" onClick={() => setEditCat(c)}><PencilSimple size={14} /> Sửa</button>
                            <button className="ap-btn sm danger" onClick={() => removeCategory(c.id)}>Xóa</button>
                          </div>
                        )}
                      </td>
                    </tr>
                  );
                })}
              </tbody>
            </table>
          </div>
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
      </>
    );
  }

  // --- SỔ CÁI TỒN KHO ---
  if (mode === 'inventory') {
    const filteredMv = movements.filter(m => {
      if (mvBranchFilter && m.branch_id !== mvBranchFilter) return false;
      if (mvFrom && m.created_at < mvFrom) return false;
      if (mvTo && m.created_at > `${mvTo}T23:59:59.999Z`) return false;
      return true;
    });
    const totalIn = filteredMv.filter(m => m.delta > 0).reduce((s, m) => s + m.delta, 0);
    const totalOut = filteredMv.filter(m => m.delta < 0 && m.type !== 'adjust').reduce((s, m) => s + Math.abs(m.delta), 0);
    const netAdj = filteredMv.filter(m => m.type === 'adjust').reduce((s, m) => s + m.delta, 0);
    const totalStock = products.reduce((s, p) => s + p.stock, 0);

    const mvTotalPages = Math.max(1, Math.ceil(filteredMv.length / 8));
    const pagedMv = filteredMv.slice((mvPage - 1) * 8, mvPage * 8);

    const mvTypeLabel = (m: StockMovement) => {
      if (m.type === 'import' || m.type === 'return' || m.type === 'cancel_return') return 'Nhập kho';
      if (m.type === 'sale' || m.type === 'waste') return m.type === 'waste' ? 'Hủy hỏng' : 'Xuất kho';
      return m.delta >= 0 ? 'Điều chỉnh (+)' : 'Điều chỉnh (-)';
    };

    return (
      <>
        <div className="ap-page-head">
          <div>
            <h2>Sổ cái tồn kho</h2>
            <p>Theo dõi chi tiết biến động nhập, xuất, điều chỉnh và số tồn của từng sản phẩm theo thời gian.</p>
          </div>
          <div className="ap-toolbar">
            {can(role, 'reports.read') && (
              <button type="button" className="ap-btn" onClick={() => downloadAdminFile(token, '/export/movements', 'konni-mart-stock-ledger.csv')}>
                <Download size={15} /> Xuất CSV
              </button>
            )}
            <button type="button" className="ap-btn" style={{ background: '#fff1f3', borderColor: '#f5ccd4', color: '#c8102e' }} onClick={loadAll}>
              <FileText size={15} /> Làm mới sổ cái
            </button>
          </div>
        </div>

        <div className="ap-kpi-grid">
          <div className="ap-stat5">
            <span className="ap-stat5-icon rose"><ArrowDown size={18} /></span>
            <div><small>Nhập kho</small><strong>{totalIn.toLocaleString('vi-VN')}</strong><span>Đơn vị</span></div>
          </div>
          <div className="ap-stat5">
            <span className="ap-stat5-icon amber"><ArrowUp size={18} /></span>
            <div><small>Xuất kho</small><strong>{totalOut.toLocaleString('vi-VN')}</strong><span>Đơn vị</span></div>
          </div>
          <div className="ap-stat5">
            <span className="ap-stat5-icon rose"><SlidersHorizontal size={18} /></span>
            <div><small>Điều chỉnh</small><strong>{netAdj > 0 ? `+${netAdj}` : netAdj}</strong><span>Đơn vị</span></div>
          </div>
          <div className="ap-stat5">
            <span className="ap-stat5-icon rose"><Cube size={18} /></span>
            <div><small>Tồn hiện tại</small><strong>{totalStock.toLocaleString('vi-VN')}</strong><span>Đơn vị</span></div>
          </div>
        </div>

        <div className="ap-panel">
          <div className="ap-toolbar">
            <input className="ap-input" type="date" aria-label="Từ ngày" value={mvFrom} onChange={e => { setMvFrom(e.target.value); setMvPage(1); }} />
            <input className="ap-input" type="date" aria-label="Đến ngày" value={mvTo} onChange={e => { setMvTo(e.target.value); setMvPage(1); }} />
            <select className="ap-select" aria-label="Lọc chi nhánh" value={mvBranchFilter} onChange={e => { setMvBranchFilter(e.target.value); setMvPage(1); }}>
              <option value="">Tất cả chi nhánh</option>
              {branches.map(b => <option key={b.id} value={b.id}>{b.name}</option>)}
            </select>
            <select className="ap-select" aria-label="Lọc sản phẩm" value={mvProdFilter} onChange={e => { setMvProdFilter(e.target.value); setMvPage(1); }}>
              <option value="">Tất cả sản phẩm</option>
              {products.map(p => <option key={p.id} value={p.id}>{p.name}</option>)}
            </select>
            <select className="ap-select" aria-label="Lọc loại giao dịch" value={mvTypeFilter} onChange={e => { setMvTypeFilter(e.target.value); setMvPage(1); }}>
              <option value="">Tất cả loại giao dịch</option>
              <option value="import">Nhập hàng / Lô</option>
              <option value="sale">Xuất bán</option>
              <option value="cancel_return">Hoàn hủy đơn</option>
              <option value="adjust">Điều chỉnh / Kiểm kê</option>
              <option value="waste">Hủy hỏng / Hao hụt</option>
            </select>
          </div>

          <div className="ap-table-wrap">
            <table className="ap-table">
              <thead>
                <tr><th>#</th><th>Mã chứng từ</th><th>Thời gian</th><th>Sản phẩm</th><th>Tham chiếu</th><th>Loại giao dịch</th><th>Nhập</th><th>Xuất</th><th>Tồn sau GD</th><th>Người thực hiện</th><th>Thao tác</th></tr>
              </thead>
              <tbody>
                {!pagedMv.length ? (
                  <tr><td colSpan={11}>Chưa có bút toán biến động kho nào.</td></tr>
                ) : pagedMv.map((m, idx) => {
                  const prod = prodMap.get(m.product_id);
                  return (
                    <tr key={m.id}>
                      <td>{(mvPage - 1) * 8 + idx + 1}</td>
                      <td><strong>{m.reference_id || `MV-${m.id}`}</strong></td>
                      <td><small>{new Date(m.created_at).toLocaleString('vi-VN')}</small></td>
                      <td>
                        <div style={{ display: 'flex', alignItems: 'center', gap: 8 }}>
                          {prod?.image && <Image src={prod.image} alt={prod.name} className="ap-thumb-sm" />}
                          <div><strong>{prod?.name || m.product_id}</strong>{prod?.unit && <div><small style={{ color: 'var(--text-secondary)' }}>{prod.unit}</small></div>}</div>
                        </div>
                      </td>
                      <td><small>{m.reference_type || '—'}</small></td>
                      <td><span className={`ap-badge ${m.delta > 0 ? 'red' : 'rose'}`}>{mvTypeLabel(m)}</span></td>
                      <td>{m.delta > 0 ? <strong>{m.delta}</strong> : '—'}</td>
                      <td>{m.delta < 0 ? <strong>{Math.abs(m.delta)}</strong> : '—'}</td>
                      <td><strong>{m.after_stock}</strong></td>
                      <td><small>{m.actor}</small></td>
                      <td><button type="button" className="ap-btn sm" onClick={() => setMvDetail(m)}><Eye size={14} /> Xem</button></td>
                    </tr>
                  );
                })}
              </tbody>
            </table>
          </div>

          <div className="ap-pagination">
            <span>Hiển thị {pagedMv.length} trên {filteredMv.length} giao dịch</span>
            <div className="ap-page-nums">
              <button type="button" disabled={mvPage <= 1} aria-label="Trang trước" onClick={() => setMvPage(p => p - 1)}><CaretLeft size={14} /></button>
              <button type="button" className="active">{mvPage}</button>
              <button type="button" disabled={mvPage >= mvTotalPages} aria-label="Trang sau" onClick={() => setMvPage(p => p + 1)}><CaretRight size={14} /></button>
            </div>
          </div>
        </div>

        {mvDetail && (
          <Modal title={`Chứng từ biến động #${mvDetail.id}`} onClose={() => setMvDetail(null)}>
            <div style={{ display: 'flex', flexDirection: 'column', gap: 8, fontSize: 13 }}>
              <div>Sản phẩm: <strong>{prodMap.get(mvDetail.product_id)?.name || mvDetail.product_id}</strong></div>
              <div>Chi nhánh: <strong>{brMap.get(mvDetail.branch_id) || mvDetail.branch_id}</strong></div>
              <div>Loại bút toán: <code>{mvDetail.type}</code> · Biến động: <strong>{mvDetail.delta > 0 ? `+${mvDetail.delta}` : mvDetail.delta}</strong></div>
              <div>Tồn trước → sau: <strong>{mvDetail.before_stock} → {mvDetail.after_stock}</strong></div>
              <div>Tham chiếu: <strong>{mvDetail.reference_type} {mvDetail.reference_id}</strong></div>
              <div>Lý do: {mvDetail.reason || '—'}</div>
              <div>Người thực hiện: {mvDetail.actor} · {new Date(mvDetail.created_at).toLocaleString('vi-VN')}</div>
            </div>
          </Modal>
        )}
      </>
    );
  }

  // --- LÔ & HẠN SỬ DỤNG ---
  if (mode === 'batches') {
    const now = Date.now();
    const expiringCount = batches.filter(b => b.remaining_qty > 0 && Date.parse(b.expires_at) > now && Date.parse(b.expires_at) <= now + 5 * 86400000).length;
    const expiredCount = batches.filter(b => b.remaining_qty > 0 && Date.parse(b.expires_at) <= now).length;
    const activeBatches = batches.filter(b => b.remaining_qty > 0).length;

    const filteredBatches = batches.filter(b => {
      const expMs = Date.parse(b.expires_at);
      if (batchBranch !== 'all' && b.branch_id !== batchBranch) return false;
      if (batchFrom && b.expires_at < batchFrom) return false;
      if (batchTo && b.expires_at > batchTo) return false;
      if (batchFilter === 'expiring' && !(b.remaining_qty > 0 && expMs <= now + 5 * 86400000)) return false;
      if (batchFilter === 'expired' && !(b.remaining_qty > 0 && expMs <= now)) return false;
      if (batchFilter === 'valid' && !(b.remaining_qty > 0 && expMs > now + 5 * 86400000)) return false;
      const prod = prodMap.get(b.product_id);
      if (q && !`${b.batch_code} ${b.id} ${b.product_id} ${prod?.name || ''}`.toLowerCase().includes(q.toLowerCase())) return false;
      return true;
    });

    const bTotalPages = Math.max(1, Math.ceil(filteredBatches.length / 8));
    const pagedBatches = filteredBatches.slice((batchPage - 1) * 8, batchPage * 8);

    return (
      <>
        <div className="ap-page-head">
          <div>
            <h2>Lô &amp; Hạn sử dụng</h2>
            <p>Quản lý lô hàng, hạn sử dụng và cảnh báo hàng cận hạn, hết hạn.</p>
          </div>
          <div className="ap-toolbar">
            {can(role, 'batches.write') && (
              <button type="button" className="ap-btn primary" onClick={() => { setBatchForm({ ...batchForm, productId: products[0]?.id || '', batchCode: `LOT-${Date.now().toString().slice(-4)}` }); setBatchModal(true); }}>
                <Plus size={15} /> Nhập lô mới
              </button>
            )}
          </div>
        </div>

        <div className="ap-kpi-grid">
          <div className="ap-stat5">
            <span className="ap-stat5-icon rose"><Cube size={18} /></span>
            <div><small>Tổng số lô</small><strong>{batches.length}</strong></div>
          </div>
          <div className="ap-stat5">
            <span className="ap-stat5-icon amber"><Warning size={18} /></span>
            <div><small>Sắp hết hạn</small><strong>{expiringCount}</strong></div>
          </div>
          <div className="ap-stat5">
            <span className="ap-stat5-icon rose"><XCircle size={18} /></span>
            <div><small>Đã hết hạn</small><strong>{expiredCount}</strong></div>
          </div>
          <div className="ap-stat5">
            <span className="ap-stat5-icon neutral"><Cube size={18} /></span>
            <div><small>Đang theo dõi</small><strong>{activeBatches}</strong></div>
          </div>
        </div>

        <div className="ap-panel">
          <div className="ap-toolbar">
            <div className="ap-search-wrap">
              <MagnifyingGlass size={16} />
              <input className="ap-input" placeholder="Tìm sản phẩm, mã lô, SKU…" value={q} onChange={e => { setQ(e.target.value); setBatchPage(1); }} />
            </div>
            <select className="ap-select" value={batchBranch} onChange={e => { setBatchBranch(e.target.value); setBatchPage(1); }}>
              <option value="all">Chi nhánh: Tất cả</option>
              {branches.map(b => <option key={b.id} value={b.id}>{b.name}</option>)}
            </select>
            <input className="ap-input" type="date" aria-label="Hạn từ" value={batchFrom} onChange={e => setBatchFrom(e.target.value)} />
            <input className="ap-input" type="date" aria-label="Hạn đến" value={batchTo} onChange={e => setBatchTo(e.target.value)} />
            <select className="ap-select" value={batchFilter} onChange={e => { setBatchFilter(e.target.value); setBatchPage(1); }}>
              <option value="all">Trạng thái: Tất cả</option>
              <option value="expiring">Cận hạn ≤ 5 ngày</option>
              <option value="expired">Đã hết hạn</option>
              <option value="valid">Còn hạn</option>
            </select>
          </div>

          <div className="ap-table-wrap">
            <table className="ap-table">
              <thead><tr><th>Mã lô</th><th>Sản phẩm</th><th>Ngày nhập</th><th>Hạn sử dụng</th><th>Tồn kho</th><th>Bảo quản / Kho</th><th>Trạng thái</th><th>Thao tác</th></tr></thead>
              <tbody>
                {!pagedBatches.length ? <tr><td colSpan={8}>Chưa có lô hàng nào phù hợp bộ lọc.</td></tr> : pagedBatches.map(b => {
                  const daysLeft = Math.ceil((Date.parse(b.expires_at) - now) / 86400000);
                  const prod = prodMap.get(b.product_id);
                  return (
                    <tr key={b.id}>
                      <td><strong>{b.batch_code}</strong><div><small>{b.id}</small></div></td>
                      <td>
                        <div style={{ display: 'flex', alignItems: 'center', gap: 8 }}>
                          {prod?.image && <Image src={prod.image} alt={prod.name} className="ap-thumb-sm" />}
                          <div><strong>{prod?.name || b.product_id}</strong>{prod?.unit && <div><small style={{ color: 'var(--text-secondary)' }}>{prod.unit}</small></div>}</div>
                        </div>
                      </td>
                      <td>{b.received_at}</td>
                      <td>{b.expires_at}</td>
                      <td><strong>{b.remaining_qty}</strong> / {b.initial_qty}</td>
                      <td>{b.storage_mode === 'frozen' ? 'Đông -18°C' : b.storage_mode === 'chilled' ? 'Kho mát 2-6°C' : 'Nhiệt độ thường'}</td>
                      <td>
                        <span className={`ap-badge ${daysLeft <= 0 ? 'red' : daysLeft <= 5 ? 'amber' : 'green'}`}>
                          {daysLeft <= 0 ? `Đã hết hạn (${Math.abs(daysLeft)} ngày)` : daysLeft <= 5 ? `Sắp hết hạn (${daysLeft} ngày)` : `Còn hạn (${daysLeft} ngày)`}
                        </span>
                      </td>
                      <td>
                        <div className="ap-toolbar">
                          <button type="button" className="ap-btn sm" onClick={() => setBatchDetail(b)}>Xem chi tiết</button>
                          {b.remaining_qty > 0 && can(role, 'products.write') && <button type="button" className="ap-btn sm" onClick={() => markdownBatch(b.id)}>Xả −25%</button>}
                        </div>
                      </td>
                    </tr>
                  );
                })}
              </tbody>
            </table>
          </div>

          <div className="ap-pagination">
            <span>Hiển thị {pagedBatches.length} trên {filteredBatches.length} lô</span>
            <div className="ap-page-nums">
              <button type="button" disabled={batchPage <= 1} aria-label="Trang trước" onClick={() => setBatchPage(p => p - 1)}><CaretLeft size={14} /></button>
              <button type="button" className="active">{batchPage}</button>
              <button type="button" disabled={batchPage >= bTotalPages} aria-label="Trang sau" onClick={() => setBatchPage(p => p + 1)}><CaretRight size={14} /></button>
            </div>
          </div>
        </div>

        {batchDetail && (
          <Modal title={`Chi tiết lô ${batchDetail.batch_code}`} onClose={() => setBatchDetail(null)}>
            <div style={{ display: 'flex', flexDirection: 'column', gap: 10, fontSize: 13 }}>
              <div>Sản phẩm: <strong>{prodMap.get(batchDetail.product_id)?.name || batchDetail.product_id}</strong></div>
              <div>Số lượng còn lại: <strong>{batchDetail.remaining_qty}</strong> / {batchDetail.initial_qty}</div>
              <div>Giá vốn: <strong>{money(batchDetail.cost_price)}</strong> · Hạn dùng: <strong>{batchDetail.expires_at}</strong></div>
              <div>Ghi chú: {batchDetail.note || '—'}</div>
              {batchDetail.remaining_qty > 0 && can(role, 'batches.write') && (
                <div className="ap-toolbar">
                  {can(role, 'products.write') && <button className="ap-btn sm" onClick={() => markdownBatch(batchDetail.id)}>Giảm giá xả −25%</button>}
                  <button className="ap-btn sm danger" onClick={() => disposeBatch(batchDetail.id)}>Xuất hủy lô</button>
                </div>
              )}
            </div>
          </Modal>
        )}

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
              <button className="ap-btn primary ap-field wide">Lưu lô &amp; Cộng tồn kho</button>
            </form>
          </Modal>
        )}
      </>
    );
  }

  // --- KIỂM KÊ KHO ---
  if (mode === 'stocktakes') {
    const draftCount = stocktakes.filter(s => s.status === 'draft').length;
    const doneCount = stocktakes.filter(s => s.status === 'finalized').length;
    const totalVarianceQty = stocktakes.reduce((s, x) => s + x.total_variance, 0);
    const totalVarianceMoney = stocktakes.reduce((s, x) => s + x.variance_value, 0);

    const filteredSt = stocktakes.filter(s => {
      if (stBranch !== 'all' && s.branch_id !== stBranch) return false;
      if (stStatus !== 'all' && s.status !== stStatus) return false;
      if (q && !`${s.id} ${s.title} ${s.created_by}`.toLowerCase().includes(q.toLowerCase())) return false;
      return true;
    });
    const stTotalPages = Math.max(1, Math.ceil(filteredSt.length / 8));
    const pagedSt = filteredSt.slice((stPage - 1) * 8, stPage * 8);

    return (
      <>
        <div className="ap-page-head">
          <div>
            <h2>Kiểm kê kho</h2>
            <p>Quản lý các phiếu kiểm kê, đối chiếu số lượng tồn kho và xử lý chênh lệch.</p>
          </div>
          {can(role, 'stocktakes.write') && (
            <button type="button" className="ap-btn primary" onClick={() => {
              const init: Record<string, number> = {};
              products.slice(0, 6).forEach(p => { init[p.id] = p.stock; });
              setStCounts(init);
              setStModal(true);
            }}><Plus size={15} /> Tạo phiếu kiểm kê</button>
          )}
        </div>

        <div className="ap-kpi-grid">
          <div className="ap-stat5">
            <span className="ap-stat5-icon rose"><FileText size={18} /></span>
            <div><small>Tổng phiếu kiểm kê</small><strong>{stocktakes.length}</strong></div>
          </div>
          <div className="ap-stat5">
            <span className="ap-stat5-icon neutral"><ArrowsClockwise size={18} /></span>
            <div><small>Chờ duyệt / Nháp</small><strong>{draftCount}</strong></div>
          </div>
          <div className="ap-stat5">
            <span className="ap-stat5-icon mint"><CheckCircle size={18} /></span>
            <div><small>Hoàn thành</small><strong>{doneCount}</strong></div>
          </div>
          <div className="ap-stat5">
            <span className="ap-stat5-icon rose"><Cube size={18} /></span>
            <div><small>Chênh lệch tồn kho</small><strong>{totalVarianceQty > 0 ? `+${totalVarianceQty}` : totalVarianceQty}</strong><span>{money(totalVarianceMoney)}</span></div>
          </div>
        </div>

        <div className="ap-panel">
          <div className="ap-toolbar">
            <div className="ap-search-wrap">
              <MagnifyingGlass size={16} />
              <input className="ap-input" placeholder="Tìm mã phiếu, tên đợt kiểm kê, người phụ trách…" value={q} onChange={e => { setQ(e.target.value); setStPage(1); }} />
            </div>
            <select className="ap-select" value={stBranch} onChange={e => setStBranch(e.target.value)}>
              <option value="all">Tất cả chi nhánh</option>
              {branches.map(b => <option key={b.id} value={b.id}>{b.name}</option>)}
            </select>
            <select className="ap-select" value={stStatus} onChange={e => setStStatus(e.target.value)}>
              <option value="all">Tất cả trạng thái</option>
              <option value="draft">Chờ duyệt / Nháp</option>
              <option value="finalized">Hoàn thành</option>
            </select>
          </div>

          <div className="ap-table-wrap">
            <table className="ap-table">
              <thead><tr><th>Mã phiếu</th><th>Kho / Chi nhánh</th><th>Người phụ trách</th><th>Thời gian kiểm kê</th><th>Số mặt hàng</th><th>Chênh lệch</th><th>Trạng thái</th><th>Thao tác</th></tr></thead>
              <tbody>
                {!pagedSt.length ? <tr><td colSpan={8}>Chưa có phiếu kiểm kê nào.</td></tr> : pagedSt.map(s => (
                  <tr key={s.id}>
                    <td><strong>{s.id}</strong><div><small>{s.title}</small></div></td>
                    <td>{brMap.get(s.branch_id) || s.branch_id}</td>
                    <td><small>{s.created_by}</small></td>
                    <td><small>{new Date(s.created_at).toLocaleString('vi-VN')}</small></td>
                    <td>{s.items.length}</td>
                    <td><strong style={{ color: s.total_variance !== 0 ? '#c8102e' : undefined }}>{s.total_variance > 0 ? `+${s.total_variance}` : s.total_variance}</strong></td>
                    <td><span className={`ap-badge ${s.status === 'finalized' ? 'green' : 'red'}`}>{s.status === 'finalized' ? 'Hoàn thành' : 'Chờ duyệt'}</span></td>
                    <td>
                      <div className="ap-toolbar">
                        <button type="button" className="ap-btn sm" onClick={() => setStDetail(s)}><Eye size={14} /> Chi tiết</button>
                        {s.status === 'draft' && can(role, 'stocktakes.write') && (
                          <button type="button" className="ap-btn sm primary" onClick={() => finalizeStocktake(s.id)}>Phê duyệt</button>
                        )}
                      </div>
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>

          <div className="ap-pagination">
            <span>Hiển thị {pagedSt.length} trên {filteredSt.length} phiếu</span>
            <div className="ap-page-nums">
              <button type="button" disabled={stPage <= 1} aria-label="Trang trước" onClick={() => setStPage(p => p - 1)}><CaretLeft size={14} /></button>
              <button type="button" className="active">{stPage}</button>
              <button type="button" disabled={stPage >= stTotalPages} aria-label="Trang sau" onClick={() => setStPage(p => p + 1)}><CaretRight size={14} /></button>
            </div>
          </div>
        </div>

        {stDetail && (
          <Modal title={`Chi tiết kiểm kê ${stDetail.id}`} wide onClose={() => setStDetail(null)}>
            <div style={{ display: 'flex', flexDirection: 'column', gap: 10 }}>
              <p style={{ margin: 0, fontSize: 13 }}><strong>{stDetail.title}</strong> · Chênh lệch giá trị: <strong>{money(stDetail.variance_value)}</strong></p>
              <div className="ap-table-wrap">
                <table className="ap-table">
                  <thead><tr><th>Sản phẩm</th><th>Hệ thống</th><th>Thực đếm</th><th>Chênh lệch</th></tr></thead>
                  <tbody>
                    {stDetail.items.map(i => (
                      <tr key={i.productId}><td>{i.name}</td><td>{i.systemQty}</td><td>{i.countedQty}</td><td><strong>{i.variance > 0 ? `+${i.variance}` : i.variance}</strong></td></tr>
                    ))}
                  </tbody>
                </table>
              </div>
              {stDetail.status === 'draft' && can(role, 'stocktakes.write') && (
                <button className="ap-btn primary" onClick={() => finalizeStocktake(stDetail.id)}>Phê duyệt &amp; Chốt điều chỉnh kho</button>
              )}
            </div>
          </Modal>
        )}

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
      </>
    );
  }

  // --- CHI NHÁNH & ĐIỀU CHUYỂN ---
  if (mode === 'branches') {
    const activeBranches = branches.filter(b => b.active).length;
    const inTransitCount = transfers.filter(t => t.status === 'in_transit').length;
    const doneTrCount = transfers.filter(t => t.status === 'completed').length;

    const filteredTr = transfers.filter(t => {
      if (trFromBr !== 'all' && t.from_branch !== trFromBr) return false;
      if (trToBr !== 'all' && t.to_branch !== trToBr) return false;
      if (trStatus !== 'all' && t.status !== trStatus) return false;
      if (q && !`${t.id} ${t.created_by}`.toLowerCase().includes(q.toLowerCase())) return false;
      return true;
    });
    const trTotalPages = Math.max(1, Math.ceil(filteredTr.length / 6));
    const pagedTr = filteredTr.slice((trPage - 1) * 6, trPage * 6);

    return (
      <>
        <div className="ap-page-head">
          <div>
            <h2>Chi nhánh &amp; Điều chuyển</h2>
            <p>Quản lý các chi nhánh, điểm kho và điều chuyển hàng hóa giữa các chi nhánh.</p>
          </div>
          <div className="ap-toolbar">
            {can(role, 'branches.write') && (
              <>
                <button type="button" className="ap-btn" onClick={() => setBranchModal({ id: '', name: '', address: '', phone: '', areas: [], active: true })}>
                  <Plus size={15} /> Thêm chi nhánh
                </button>
                <button type="button" className="ap-btn primary" disabled={branches.length < 2} onClick={() => {
                  setTrForm({ fromBranch: branches[0]?.id || 'main', toBranch: branches[1]?.id || '', productId: products[0]?.id || '', quantity: 5, note: '' });
                  setTrModal(true);
                }}>
                  <Plus size={15} /> Tạo phiếu điều chuyển
                </button>
              </>
            )}
          </div>
        </div>

        <div className="ap-kpi-grid">
          <div className="ap-stat5">
            <span className="ap-stat5-icon rose"><Buildings size={18} /></span>
            <div><small>Tổng chi nhánh</small><strong>{branches.length}</strong></div>
          </div>
          <div className="ap-stat5">
            <span className="ap-stat5-icon mint"><CheckCircle size={18} /></span>
            <div><small>Đang hoạt động</small><strong>{activeBranches}</strong></div>
          </div>
          <div className="ap-stat5">
            <span className="ap-stat5-icon blue"><Truck size={18} /></span>
            <div><small>Đang vận chuyển</small><strong>{inTransitCount}</strong></div>
          </div>
          <div className="ap-stat5">
            <span className="ap-stat5-icon neutral"><ArrowsLeftRight size={18} /></span>
            <div><small>Đã hoàn tất chuyển</small><strong>{doneTrCount}</strong></div>
          </div>
        </div>

        <div className="ap-underline-tabs">
          <button type="button" className={brTab === 'all' ? 'active' : ''} onClick={() => setBrTab('all')}>Tất cả</button>
          <button type="button" className={brTab === 'branches' ? 'active' : ''} onClick={() => setBrTab('branches')}>Danh sách chi nhánh ({branches.length})</button>
          <button type="button" className={brTab === 'transfers' ? 'active' : ''} onClick={() => setBrTab('transfers')}>Phiếu điều chuyển ({transfers.length})</button>
        </div>

        {(brTab === 'all' || brTab === 'branches') && (
          <div className="ap-panel">
            <div className="ap-panel-head"><div><h3>Danh sách chi nhánh ({branches.length})</h3></div></div>
            <div className="ap-table-wrap">
              <table className="ap-table">
                <thead><tr><th>Mã</th><th>Tên chi nhánh</th><th>Địa chỉ</th><th>Loại</th><th>Trạng thái</th><th>Tồn kho (SKU)</th><th>Thao tác</th></tr></thead>
                <tbody>
                  {branches.map(b => (
                    <tr key={b.id}>
                      <td><strong>{b.id.toUpperCase()}</strong></td>
                      <td><strong>{b.name}</strong>{b.isDefault && <span className="ap-badge red" style={{ marginLeft: 6 }}>Kho chính</span>}</td>
                      <td>{b.address}</td>
                      <td>{b.isDefault ? 'Kho trung tâm' : 'Chi nhánh'}</td>
                      <td><span className={`ap-badge ${b.active ? 'green' : 'neutral'}`}>{b.active ? 'Đang hoạt động' : 'Tạm đóng'}</span></td>
                      <td><strong>{products.length}</strong></td>
                      <td>
                        {can(role, 'branches.write') && (
                          <button type="button" className="ap-btn sm" aria-label={`Sửa ${b.name}`} onClick={() => setBranchModal({ id: b.id, name: b.name, address: b.address, phone: b.phone, areas: b.areas, active: b.active })}>
                            <PencilSimple size={14} />
                          </button>
                        )}
                      </td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          </div>
        )}

        {(brTab === 'all' || brTab === 'transfers') && (
          <div className="ap-panel">
            <div className="ap-panel-head"><div><h3>Phiếu điều chuyển hàng</h3></div></div>
            <div className="ap-toolbar">
              <select className="ap-select" value={trFromBr} onChange={e => setTrFromBr(e.target.value)}>
                <option value="all">Chi nhánh nguồn: Tất cả</option>
                {branches.map(b => <option key={b.id} value={b.id}>{b.name}</option>)}
              </select>
              <select className="ap-select" value={trToBr} onChange={e => setTrToBr(e.target.value)}>
                <option value="all">Chi nhánh đích: Tất cả</option>
                {branches.map(b => <option key={b.id} value={b.id}>{b.name}</option>)}
              </select>
              <select className="ap-select" value={trStatus} onChange={e => setTrStatus(e.target.value)}>
                <option value="all">Trạng thái: Tất cả</option>
                <option value="in_transit">Đang vận chuyển</option>
                <option value="completed">Đã hoàn tất</option>
              </select>
              <div className="ap-search-wrap">
                <MagnifyingGlass size={16} />
                <input className="ap-input" placeholder="Tìm mã phiếu…" value={q} onChange={e => setQ(e.target.value)} />
              </div>
            </div>

            <div className="ap-table-wrap">
              <table className="ap-table">
                <thead><tr><th>Mã phiếu</th><th>Kho xuất</th><th>Kho nhận</th><th>Số sản phẩm</th><th>Ngày tạo</th><th>Trạng thái</th><th>Người phụ trách</th><th>Thao tác</th></tr></thead>
                <tbody>
                  {!pagedTr.length ? (
                    <tr><td colSpan={8}>Chưa có phiếu điều chuyển nào. Thêm chi nhánh thứ 2 để tạo điều chuyển.</td></tr>
                  ) : pagedTr.map(t => (
                    <tr key={t.id}>
                      <td><strong>{t.id}</strong></td>
                      <td>{brMap.get(t.from_branch) || t.from_branch}</td>
                      <td>{brMap.get(t.to_branch) || t.to_branch}</td>
                      <td>{t.items.reduce((s, i) => s + i.quantity, 0)}</td>
                      <td><small>{new Date(t.created_at).toLocaleString('vi-VN')}</small></td>
                      <td><span className={`ap-badge ${t.status === 'completed' ? 'green' : 'blue'}`}>{t.status === 'completed' ? 'Đã hoàn tất' : 'Đang vận chuyển'}</span></td>
                      <td><small>{t.created_by}</small></td>
                      <td>
                        <div className="ap-toolbar">
                          <button type="button" className="ap-btn sm" onClick={() => setTrDetail(t)}><Eye size={14} /></button>
                          {t.status !== 'completed' && can(role, 'branches.write') && (
                            <button type="button" className="ap-btn sm primary" onClick={async () => { await adminApi.completeTransfer(token, t.id); onNotify('Đã xác nhận nhận điều chuyển.'); loadAll(); }}>Xác nhận nhận</button>
                          )}
                        </div>
                      </td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>

            <div className="ap-pagination">
              <span>Hiển thị {pagedTr.length} trên {filteredTr.length} phiếu</span>
              <div className="ap-page-nums">
                <button type="button" disabled={trPage <= 1} aria-label="Trang trước" onClick={() => setTrPage(p => p - 1)}><CaretLeft size={14} /></button>
                <button type="button" className="active">{trPage}</button>
                <button type="button" disabled={trPage >= trTotalPages} aria-label="Trang sau" onClick={() => setTrPage(p => p + 1)}><CaretRight size={14} /></button>
              </div>
            </div>
          </div>
        )}

        {trDetail && (
          <Modal title={`Phiếu điều chuyển ${trDetail.id}`} onClose={() => setTrDetail(null)}>
            <div style={{ display: 'flex', flexDirection: 'column', gap: 8, fontSize: 13 }}>
              <div>Từ: <strong>{brMap.get(trDetail.from_branch) || trDetail.from_branch}</strong> → Đến: <strong>{brMap.get(trDetail.to_branch) || trDetail.to_branch}</strong></div>
              <div>Ghi chú: {trDetail.note || '—'}</div>
              <ul>{trDetail.items.map((i, idx) => <li key={idx}>{prodMap.get(i.productId)?.name || i.productId}: <strong>{i.quantity}</strong></li>)}</ul>
            </div>
          </Modal>
        )}

        {branchModal && (
          <Modal title="Thông tin chi nhánh" onClose={() => setBranchModal(null)}>
            <form onSubmit={saveBranch} className="ap-form-grid">
              <label className="ap-field">Mã (a-z0-9-)<input className="ap-input" required pattern="[a-z0-9-]{1,40}" value={branchModal.id} onChange={e => setBranchModal({ ...branchModal, id: e.target.value })} /></label>
              <label className="ap-field">SĐT<input className="ap-input" value={branchModal.phone} onChange={e => setBranchModal({ ...branchModal, phone: e.target.value })} /></label>
              <label className="ap-field wide">Tên chi nhánh<input className="ap-input" required value={branchModal.name} onChange={e => setBranchModal({ ...branchModal, name: e.target.value })} /></label>
              <label className="ap-field wide">Địa chỉ<input className="ap-input" required value={branchModal.address} onChange={e => setBranchModal({ ...branchModal, address: e.target.value })} /></label>
              <label className="ap-field wide" style={{ flexDirection: 'row', alignItems: 'center' }}><input type="checkbox" checked={branchModal.active} onChange={e => setBranchModal({ ...branchModal, active: e.target.checked })} /> Đang hoạt động</label>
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
      </>
    );
  }

  // --- SẢN PHẨM & TỒN KHO (kept 100% compatible with interactions.spec.ts) ---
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

  const activeProds = products.filter(p => p.active !== false).length;
  const lowOrOutProds = products.filter(p => p.active !== false && p.stock <= (p.lowStockThreshold ?? 10)).length;
  const inactiveProds = products.length - activeProds;

  return (
    <>
      <div className="ap-page-head">
        <div>
          <h2>Sản phẩm &amp; Tồn kho</h2>
          <p>Tìm kiếm, lọc cảnh báo hết hàng, điều chỉnh sổ cái tồn và chỉnh sửa giá bán/giá vốn.</p>
        </div>
        <div className="ap-toolbar">
          {can(role, 'reports.read') && <button className="ap-btn" onClick={() => downloadAdminFile(token, '/export/inventory', 'konni-mart-inventory.csv')}><Download size={15} /> Xuất CSV</button>}
          {can(role, 'products.write') && (
            <button className="ap-btn primary" onClick={() => {
              setIsNewProd(true);
              setEditProd({ id: '', name: '', categoryId: categories[0]?.id || 'vegetables', price: 25000, originalPrice: 0, costPrice: 17000, lowStockThreshold: 10, storageMode: 'chilled', unit: '500g', image: 'https://images.unsplash.com/photo-1546094096-0df4bcaaa337?auto=format&fit=crop&w=600&q=85', origin: 'Việt Nam', tags: [], stock: 20, rating: 4.8, description: 'Thực phẩm chọn lọc tươi ngon mỗi ngày từ KONNI MART.', active: true });
            }}><Plus size={15} /> Thêm sản phẩm mới</button>
          )}
        </div>
      </div>

      <div className="ap-kpi-grid">
        <div className="ap-stat5"><span className="ap-stat5-icon rose"><Cube size={18} /></span><div><small>Tổng sản phẩm</small><strong>{products.length}</strong></div></div>
        <div className="ap-stat5"><span className="ap-stat5-icon mint"><CheckCircle size={18} /></span><div><small>Đang bán</small><strong>{activeProds}</strong></div></div>
        <div className="ap-stat5"><span className="ap-stat5-icon amber"><Warning size={18} /></span><div><small>Sắp hết / Hết hàng</small><strong>{lowOrOutProds}</strong></div></div>
        <div className="ap-stat5"><span className="ap-stat5-icon neutral"><XCircle size={18} /></span><div><small>Ngừng bán</small><strong>{inactiveProds}</strong></div></div>
      </div>

      <div className="ap-panel">
        <div className="ap-underline-tabs">
          {([
            ['all', `Tất cả (${products.length})`],
            ['low', `Sắp hết (${lowOrOutProds})`],
            ['out', `Hết hàng (${products.filter(p => p.stock === 0).length})`],
            ['inactive', `Ngừng bán (${inactiveProds})`],
          ] as const).map(([id, label]) => (
            <button key={id} type="button" className={stockFilter === id ? 'active' : ''} onClick={() => setStockFilter(id)}>{label}</button>
          ))}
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
