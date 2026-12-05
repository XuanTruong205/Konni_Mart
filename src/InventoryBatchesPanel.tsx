import React, { useCallback, useEffect, useState } from 'react';
import { formatAdminCell, formatMoneyVnd } from './admin-format';
import './catalog.css';

interface BatchRow {
  id: string;
  product_id: string;
  product_name: string;
  sku_code: string;
  unit_label: string;
  batch_code: string;
  storage_mode: string;
  status: 'sellable' | 'quarantined' | 'expired' | 'disposed' | string;
  received_at: string;
  expires_at: string;
  near_expiry_warn_days: number;
  initial_qty: number;
  remaining_qty: number;
  unit_cost_vnd: number;
  markdown_pct: number;
  note: string;
}

interface ProductOption {
  id: string;
  sku_code: string;
  name: string;
  unit_label: string;
  on_hand_qty: number;
}

interface BatchFormState {
  mode: 'create' | 'edit';
  id?: string;
  productId: string;
  batchCode: string;
  expiresDate: string;
  nearExpiryWarnDays: string;
  qty: string;
  unitCostVnd: string;
  storageMode: 'ambient' | 'chilled';
  status: 'sellable' | 'quarantined' | 'expired' | 'disposed';
  note: string;
  syncStock: boolean;
}

const numberFmt = new Intl.NumberFormat('vi-VN');
const normalizeText = (text: string) =>
  text.toLocaleLowerCase('vi').normalize('NFD').replace(/\p{M}/gu, '').replace(/đ/g, 'd');

function toDateInput(iso?: string | null): string {
  if (!iso) return '';
  const d = new Date(iso);
  if (Number.isNaN(d.getTime())) return '';
  const pad = (n: number) => String(n).padStart(2, '0');
  return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`;
}

function daysUntil(iso: string): number {
  const diff = new Date(iso).getTime() - Date.now();
  return Math.ceil(diff / (24 * 60 * 60 * 1000));
}

export function InventoryBatchesPanel({
  branch,
  token,
  onExpired,
}: {
  branch: string;
  token: string;
  onExpired?: () => void;
}) {
  const [batches, setBatches] = useState<BatchRow[]>();
  const [products, setProducts] = useState<ProductOption[]>([]);
  const [loadError, setLoadError] = useState('');
  const [revision, setRevision] = useState(0);
  const [search, setSearch] = useState('');
  const [filter, setFilter] = useState<'all' | 'sellable' | 'near' | 'inactive'>('all');
  const [toast, setToast] = useState<{ text: string; isError?: boolean } | null>(null);
  const [busyId, setBusyId] = useState<string | null>(null);

  const [form, setForm] = useState<BatchFormState | null>(null);
  const [saving, setSaving] = useState(false);
  const [formErr, setFormErr] = useState('');

  const refresh = useCallback(() => setRevision((v) => v + 1), []);

  useEffect(() => {
    if (!token) return;
    const controller = new AbortController();
    setLoadError('');
    fetch('/api/v1/admin/inventory/batches/workspace?branch_id=' + encodeURIComponent(branch), {
      headers: { Authorization: 'Bearer ' + token },
      signal: controller.signal,
      cache: 'no-store',
    })
      .then(async (res) => {
        if (controller.signal.aborted) return;
        if (res.status === 401) {
          onExpired?.();
          return;
        }
        const body = await res.json().catch(() => ({}));
        if (!res.ok) throw new Error(body.error?.message || 'Không tải được danh sách lô hạn dùng.');
        if (!controller.signal.aborted) {
          setBatches(Array.isArray(body.batches) ? body.batches : []);
          setProducts(Array.isArray(body.products) ? body.products : []);
        }
      })
      .catch((err) => {
        if (!controller.signal.aborted) {
          setLoadError(err instanceof Error ? err.message : 'Chưa kết nối được máy chủ.');
        }
      });
    return () => controller.abort();
  }, [branch, token, revision, onExpired]);

  useEffect(() => {
    if (form && form.mode === 'create' && !form.productId && products.length > 0) {
      setForm((prev) => (prev ? { ...prev, productId: products[0].id } : prev));
    }
  }, [form, products]);

  useEffect(() => {
    if (!form) return;
    function onKey(e: KeyboardEvent) {
      if (e.key === 'Escape') setForm(null);
    }
    window.addEventListener('keydown', onKey);
    return () => window.removeEventListener('keydown', onKey);
  }, [form]);

  function openCreate() {
    setFormErr('');
    const d = new Date(Date.now() + 180 * 24 * 60 * 60 * 1000);
    setForm({
      mode: 'create',
      productId: products[0]?.id ?? '',
      batchCode: `LOT-${d.getFullYear()}${String(d.getMonth() + 1).padStart(2, '0')}-${Math.floor(100 + Math.random() * 899)}`,
      expiresDate: toDateInput(d.toISOString()),
      nearExpiryWarnDays: '60',
      qty: '10',
      unitCostVnd: '0',
      storageMode: 'ambient',
      status: 'sellable',
      note: '',
      syncStock: true,
    });
  }

  function openEdit(b: BatchRow) {
    setFormErr('');
    setForm({
      mode: 'edit',
      id: b.id,
      productId: b.product_id,
      batchCode: b.batch_code,
      expiresDate: toDateInput(b.expires_at),
      nearExpiryWarnDays: String(b.near_expiry_warn_days ?? 30),
      qty: String(b.remaining_qty ?? 0),
      unitCostVnd: String(b.unit_cost_vnd ?? 0),
      storageMode: b.storage_mode === 'chilled' ? 'chilled' : 'ambient',
      status: (['sellable', 'quarantined', 'expired', 'disposed'].includes(b.status)
        ? b.status
        : 'sellable') as BatchFormState['status'],
      note: b.note || '',
      syncStock: true,
    });
  }

  async function submitForm(e: React.FormEvent) {
    e.preventDefault();
    if (!form || !token || saving) return;
    setSaving(true);
    setFormErr('');
    try {
      const expiresIso = form.expiresDate ? new Date(`${form.expiresDate}T23:59:59+07:00`).toISOString() : '';
      const res = await fetch(
        `/api/v1/admin/inventory/batches/upsert?branch_id=${encodeURIComponent(branch)}`,
        {
          method: 'POST',
          headers: { Authorization: 'Bearer ' + token, 'Content-Type': 'application/json' },
          body: JSON.stringify({
            mode: form.mode,
            id: form.id,
            productId: form.productId,
            batchCode: form.batchCode.trim().toUpperCase(),
            expiresAt: expiresIso,
            nearExpiryWarnDays: Number(form.nearExpiryWarnDays || 30),
            initialQty: form.mode === 'create' ? Number(form.qty || 0) : undefined,
            remainingQty: form.mode === 'edit' ? Number(form.qty || 0) : undefined,
            unitCostVnd: Number(form.unitCostVnd || 0),
            storageMode: form.storageMode,
            status: form.status,
            note: form.note.trim(),
            syncStock: form.syncStock,
          }),
        }
      );
      if (res.status === 401) {
        onExpired?.();
        return;
      }
      const body = await res.json().catch(() => ({}));
      if (!res.ok) throw new Error(body.error?.message || 'Chưa lưu được lô hàng.');
      setToast({
        text:
          form.mode === 'create'
            ? `Đã nhập lô Date ${body.batch_code} và đồng bộ tồn kho.`
            : `Đã cập nhật lô Date ${body.batch_code}.`,
      });
      setForm(null);
      refresh();
    } catch (err) {
      setFormErr(err instanceof Error ? err.message : 'Lỗi lưu lô hàng.');
    } finally {
      setSaving(false);
    }
  }

  async function disposeBatch(b: BatchRow) {
    if (!token || busyId) return;
    const reason = window.prompt(
      `Xuất hủy lô "${b.batch_code}" (${b.product_name}) — tồn còn ${b.remaining_qty} ${b.unit_label}. Nhập lý do xuất hủy:`,
      'Hết hạn sử dụng / Hư hỏng bao bì'
    );
    if (reason === null) return;
    setBusyId('disp:' + b.id);
    setToast(null);
    try {
      const res = await fetch(
        `/api/v1/admin/inventory/batches/dispose?branch_id=${encodeURIComponent(branch)}`,
        {
          method: 'POST',
          headers: { Authorization: 'Bearer ' + token, 'Content-Type': 'application/json' },
          body: JSON.stringify({ id: b.id, reason: reason.trim() || 'Xuất hủy lô hết hạn' }),
        }
      );
      if (res.status === 401) {
        onExpired?.();
        return;
      }
      const body = await res.json().catch(() => ({}));
      if (!res.ok) throw new Error(body.error?.message || 'Chưa xuất hủy được lô.');
      setToast({ text: `Đã xuất hủy lô ${b.batch_code} và trừ tồn kho tương ứng.` });
      refresh();
    } catch (err) {
      setToast({ text: err instanceof Error ? err.message : 'Lỗi xuất hủy lô.', isError: true });
    } finally {
      setBusyId(null);
    }
  }

  async function deleteBatch(b: BatchRow) {
    if (!token || busyId) return;
    if (!window.confirm(`Xóa vĩnh viễn lô "${b.batch_code}"? (Chỉ xóa được nếu lô chưa xuất nhặt cho đơn hàng.)`)) return;
    setBusyId('del:' + b.id);
    setToast(null);
    try {
      const res = await fetch(
        `/api/v1/admin/inventory/batches/delete?branch_id=${encodeURIComponent(branch)}`,
        {
          method: 'POST',
          headers: { Authorization: 'Bearer ' + token, 'Content-Type': 'application/json' },
          body: JSON.stringify({ id: b.id }),
        }
      );
      if (res.status === 401) {
        onExpired?.();
        return;
      }
      const body = await res.json().catch(() => ({}));
      if (!res.ok) throw new Error(body.error?.message || 'Không thể xóa lô hàng.');
      setToast({ text: `Đã xóa lô ${b.batch_code}.` });
      refresh();
    } catch (err) {
      setToast({ text: err instanceof Error ? err.message : 'Lỗi xóa lô hàng.', isError: true });
    } finally {
      setBusyId(null);
    }
  }

  const list = batches ?? [];
  const sellableCount = list.filter((b) => b.status === 'sellable' && b.remaining_qty > 0).length;
  const nearCount = list.filter(
    (b) => b.status === 'sellable' && b.remaining_qty > 0 && daysUntil(b.expires_at) <= b.near_expiry_warn_days
  ).length;
  const inactiveCount = list.filter((b) => b.status !== 'sellable').length;

  const q = normalizeText(search.trim());
  const filtered = list.filter((b) => {
    const dLeft = daysUntil(b.expires_at);
    if (filter === 'sellable' && b.status !== 'sellable') return false;
    if (filter === 'near' && !(b.status === 'sellable' && dLeft <= b.near_expiry_warn_days)) return false;
    if (filter === 'inactive' && b.status === 'sellable') return false;
    if (!q) return true;
    return normalizeText(`${b.batch_code} ${b.product_name} ${b.sku_code} ${b.note}`).includes(q);
  });

  return (
    <>
      {toast && (
        <div className={toast.isError ? 'cat-toast is-error' : 'cat-toast'} role="status">
          <span>{toast.text}</span>
          <button type="button" onClick={() => setToast(null)}>
            Đóng
          </button>
        </div>
      )}

      <div className="summary-strip" aria-label="Tổng quan lô hạn dùng Date">
        <div className="summary-tile">
          <span>Tổng số lô theo dõi</span>
          <strong>{batches ? numberFmt.format(list.length) : '—'}</strong>
        </div>
        <div className="summary-tile emerald">
          <span>Lô đang bán tốt</span>
          <strong>{batches ? numberFmt.format(sellableCount) : '—'}</strong>
        </div>
        <div className="summary-tile amber">
          <span>Cận Date cần chú ý</span>
          <strong>{batches ? numberFmt.format(nearCount) : '—'}</strong>
        </div>
        <div className="summary-tile danger">
          <span>Hết hạn / Cách ly / Đã hủy</span>
          <strong>{batches ? numberFmt.format(inactiveCount) : '—'}</strong>
        </div>
      </div>

      {loadError && (
        <div className="alert-banner" role="alert" style={{ marginBottom: 16 }}>
          <span>{loadError}</span>
          <button type="button" className="button sm" onClick={refresh}>
            Thử lại
          </button>
        </div>
      )}

      <section className="card">
        <div className="list-toolbar">
          <div className="list-search-group">
            <input
              type="search"
              className="list-search-input"
              aria-label="Tìm lô hàng"
              placeholder="Tìm mã lô, tên sữa / sản phẩm, SKU…"
              value={search}
              onChange={(e) => setSearch(e.target.value)}
            />
          </div>
          <div style={{ display: 'flex', gap: 8 }}>
            <button type="button" className="button subtle" onClick={refresh}>
              Làm mới
            </button>
            <button type="button" className="button primary" onClick={openCreate}>
              + Nhập lô Date mới
            </button>
          </div>
        </div>

        <div className="filter-pills" style={{ marginBottom: 14 }}>
          <button type="button" className={filter === 'all' ? 'filter-pill active' : 'filter-pill'} onClick={() => setFilter('all')}>
            Tất cả <span>({list.length})</span>
          </button>
          <button type="button" className={filter === 'sellable' ? 'filter-pill active' : 'filter-pill'} onClick={() => setFilter('sellable')}>
            Đủ chuẩn bán <span>({sellableCount})</span>
          </button>
          <button type="button" className={filter === 'near' ? 'filter-pill active' : 'filter-pill'} onClick={() => setFilter('near')}>
            Cận Date <span>({nearCount})</span>
          </button>
          <button type="button" className={filter === 'inactive' ? 'filter-pill active' : 'filter-pill'} onClick={() => setFilter('inactive')}>
            Hết hạn / Đã hủy <span>({inactiveCount})</span>
          </button>
        </div>

        {!batches && !loadError ? (
          <div className="skeleton-stack">
            <div className="skeleton-line" />
            <div className="skeleton-line" />
          </div>
        ) : filtered.length ? (
          <div className="table-scroll">
            <table>
              <thead>
                <tr>
                  <th scope="col">Mã lô</th>
                  <th scope="col">Sản phẩm</th>
                  <th scope="col">Hạn sử dụng (Date)</th>
                  <th scope="col" className="numeric">Còn lại / Nhập</th>
                  <th scope="col" className="numeric">Giá vốn</th>
                  <th scope="col">Trạng thái</th>
                  <th scope="col">Thao tác</th>
                </tr>
              </thead>
              <tbody>
                {filtered.map((b) => {
                  const dLeft = daysUntil(b.expires_at);
                  const isNear = b.status === 'sellable' && dLeft <= b.near_expiry_warn_days;
                  return (
                    <tr key={b.id} className="clickable-row" onClick={() => openEdit(b)}>
                      <td>
                        <span className="code-cell">{b.batch_code}</span>
                      </td>
                      <td>
                        <strong>{b.product_name}</strong>
                        <div>
                          <small style={{ color: 'var(--muted)' }}>{b.sku_code} · {b.unit_label}</small>
                        </div>
                      </td>
                      <td>
                        <strong>{toDateInput(b.expires_at)}</strong>
                        <div>
                          <small style={{ color: dLeft <= 0 ? 'var(--danger)' : isNear ? 'var(--amber)' : 'var(--muted)' }}>
                            {dLeft <= 0 ? 'Đã quá hạn' : `Còn ${dLeft} ngày`}
                          </small>
                        </div>
                      </td>
                      <td className="numeric">
                        <strong>{numberFmt.format(b.remaining_qty)}</strong> / {numberFmt.format(b.initial_qty)}
                      </td>
                      <td className="numeric">
                        {b.unit_cost_vnd > 0 ? formatMoneyVnd(b.unit_cost_vnd) : '—'}
                      </td>
                      <td>
                        <span
                          className={
                            b.status === 'sellable'
                              ? isNear
                                ? 'status-pill amber'
                                : 'status-pill emerald'
                              : 'status-pill danger'
                          }
                        >
                          {formatAdminCell('status', b.status)}
                        </span>
                      </td>
                      <td onClick={(e) => e.stopPropagation()} style={{ whiteSpace: 'nowrap' }}>
                        <button type="button" className="button sm subtle" onClick={() => openEdit(b)}>
                          Sửa
                        </button>{' '}
                        {b.status !== 'disposed' && (
                          <>
                            <button
                              type="button"
                              className="button sm subtle"
                              disabled={busyId === 'disp:' + b.id}
                              onClick={() => void disposeBatch(b)}
                            >
                              Xuất hủy
                            </button>{' '}
                          </>
                        )}
                        <button
                          type="button"
                          className="button sm subtle"
                          style={{ color: 'var(--danger)' }}
                          disabled={busyId === 'del:' + b.id}
                          onClick={() => void deleteBatch(b)}
                        >
                          Xóa
                        </button>
                      </td>
                    </tr>
                  );
                })}
              </tbody>
            </table>
          </div>
        ) : (
          <div className="empty-state">Chưa có lô hạn dùng nào khớp bộ lọc.</div>
        )}
      </section>

      {form && (
        <>
          <button type="button" className="drawer-backdrop" aria-label="Đóng biểu mẫu lô hàng" onClick={() => setForm(null)} />
          <aside className="detail-drawer cat-drawer" aria-label="Biểu mẫu lô hạn dùng">
            <div className="drawer-header">
              <div>
                <small>{form.mode === 'create' ? 'Nhập kho lô hàng theo Hạn sử dụng (FEFO)' : 'Chỉnh sửa lô hàng'}</small>
                <h2>{form.mode === 'create' ? 'Nhập lô Date mới' : form.batchCode}</h2>
              </div>
              <button type="button" className="button sm subtle" onClick={() => setForm(null)}>
                Đóng
              </button>
            </div>
            <form className="cat-drawer-form" onSubmit={submitForm}>
              <div className="cat-drawer-scroll">
                {formErr && <div className="alert-banner" role="alert">{formErr}</div>}

                {form.mode === 'create' && (
                  <label className="cat-field">
                    <span>Sản phẩm *</span>
                    <select
                      value={form.productId}
                      onChange={(e) => setForm((p) => (p ? { ...p, productId: e.target.value } : p))}
                      required
                    >
                      <option value="">— Chọn sản phẩm —</option>
                      {products.map((pr) => (
                        <option key={pr.id} value={pr.id}>
                          {pr.name} ({pr.sku_code} · Tồn: {pr.on_hand_qty})
                        </option>
                      ))}
                    </select>
                  </label>
                )}

                <div className="cat-grid-2">
                  <label className="cat-field">
                    <span>Mã lô hàng *</span>
                    <input
                      type="text"
                      value={form.batchCode}
                      onChange={(e) => setForm((p) => (p ? { ...p, batchCode: e.target.value.toUpperCase() } : p))}
                      required
                    />
                  </label>
                  <label className="cat-field">
                    <span>Hạn sử dụng (Date) *</span>
                    <input
                      type="date"
                      value={form.expiresDate}
                      onChange={(e) => setForm((p) => (p ? { ...p, expiresDate: e.target.value } : p))}
                      required
                    />
                  </label>
                </div>

                <div className="cat-grid-2">
                  <label className="cat-field">
                    <span>{form.mode === 'create' ? 'Số lượng nhập lô *' : 'Số lượng còn lại trong lô *'}</span>
                    <input
                      type="number"
                      min={form.mode === 'create' ? 1 : 0}
                      step={1}
                      value={form.qty}
                      onChange={(e) => setForm((p) => (p ? { ...p, qty: e.target.value } : p))}
                      required
                    />
                  </label>
                  <label className="cat-field">
                    <span>Giá vốn nhập / đơn vị (VND)</span>
                    <input
                      type="number"
                      min={0}
                      step={500}
                      value={form.unitCostVnd}
                      onChange={(e) => setForm((p) => (p ? { ...p, unitCostVnd: e.target.value } : p))}
                    />
                  </label>
                </div>

                <div className="cat-grid-2">
                  <label className="cat-field">
                    <span>Cảnh báo cận Date trước (ngày)</span>
                    <input
                      type="number"
                      min={1}
                      max={365}
                      value={form.nearExpiryWarnDays}
                      onChange={(e) => setForm((p) => (p ? { ...p, nearExpiryWarnDays: e.target.value } : p))}
                    />
                  </label>
                  <label className="cat-field">
                    <span>Trạng thái lô</span>
                    <select
                      value={form.status}
                      onChange={(e) =>
                        setForm((p) => (p ? { ...p, status: e.target.value as BatchFormState['status'] } : p))
                      }
                    >
                      <option value="sellable">Đủ chuẩn bán</option>
                      <option value="quarantined">Đang cách ly kiểm tra</option>
                      <option value="expired">Hết hạn sử dụng</option>
                      <option value="disposed">Đã xuất hủy</option>
                    </select>
                  </label>
                </div>

                <label className="cat-field">
                  <span>Ghi chú nhập lô / Nhà cung cấp</span>
                  <input
                    type="text"
                    placeholder="VD: Lô nhập chính ngạch Meiji tháng 12"
                    value={form.note}
                    onChange={(e) => setForm((p) => (p ? { ...p, note: e.target.value } : p))}
                  />
                </label>

                <label className="cat-check-inline">
                  <input
                    type="checkbox"
                    checked={form.syncStock}
                    onChange={(e) => setForm((p) => (p ? { ...p, syncStock: e.target.checked } : p))}
                  />
                  <span>Tự động cộng/trừ số lượng thay đổi vào tồn kho bán Online</span>
                </label>
              </div>
              <div className="cat-drawer-footer">
                <button type="button" className="button subtle" onClick={() => setForm(null)}>
                  Hủy
                </button>
                <button type="submit" className="button primary" disabled={saving}>
                  {saving ? 'Đang lưu…' : form.mode === 'create' ? 'Lưu & Nhập lô' : 'Lưu thay đổi'}
                </button>
              </div>
            </form>
          </aside>
        </>
      )}
    </>
  );
}
