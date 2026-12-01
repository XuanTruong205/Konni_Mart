import React, { useEffect, useState } from 'react';
import { formatAdminCell, formatMoneyVnd, vocabulary } from './admin-format';

interface Category {
  id: string;
  name: string;
}

interface Product {
  id: string;
  sku_code?: string;
  category_id?: string;
  name: string;
  brand?: string | null;
  origin?: string | null;
  unit_label?: string | null;
  sale_mode?: string;
  storage_mode?: string;
  substitution_policy?: string;
  description?: string | null;
  price_vnd: number;
  compare_at_price_vnd?: number | null;
  stock: number;
}

interface CatalogResponse {
  products: Product[];
  categories?: Category[];
  branch: { id?: string; name: string; supportPhone?: string };
}

type StockFilter = 'all' | 'in_stock' | 'low_stock' | 'out_of_stock';

const normalizeText = (text: string) =>
  text
    .toLocaleLowerCase('vi')
    .normalize('NFD')
    .replace(/\p{M}/gu, '')
    .replace(/đ/g, 'd');

const numberFmt = new Intl.NumberFormat('vi-VN');

const substitutionLabels: Record<string, string> = {
  standard: 'Thay thế cùng nhóm tiêu chuẩn',
  allow_same_group: 'Cho phép thay cùng nhóm hàng',
  contact_customer_first: 'Hỏi ý kiến khách trước khi thay',
  explicit_customer_approval_only: 'Bắt buộc khách xác nhận (Mặt hàng nhạy cảm)',
  no_substitution: 'Không thay thế',
  do_not_substitute: 'Không thay thế',
};

export function CatalogPanel({
  branch,
  token,
}: {
  branch: string;
  token?: string;
}) {
  const [data, setData] = useState<CatalogResponse>();
  const [error, setError] = useState(false);
  const [revision, setRevision] = useState(0);
  const [search, setSearch] = useState('');
  const [categoryId, setCategoryId] = useState('all');
  const [stockFilter, setStockFilter] = useState<StockFilter>('all');
  const [selected, setSelected] = useState<Product | null>(null);

  const [editPrice, setEditPrice] = useState('');
  const [editDelta, setEditDelta] = useState('0');
  const [savingSku, setSavingSku] = useState(false);
  const [saveMsg, setSaveMsg] = useState('');

  useEffect(() => {
    const controller = new AbortController();
    const refresh = () => setRevision((v) => v + 1);
    fetch('/api/v1/catalog?branch_id=' + encodeURIComponent(branch), {
      signal: controller.signal,
      cache: 'no-store',
    })
      .then(async (response) => {
        if (!response.ok) throw new Error();
        const result = await response.json();
        if (!Array.isArray(result.products) || !result.branch?.name) {
          throw new Error();
        }
        if (!controller.signal.aborted) {
          setData(result);
          setError(false);
        }
      })
      .catch(() => {
        if (!controller.signal.aborted) setError(true);
      });
    window.addEventListener('focus', refresh);
    return () => {
      controller.abort();
      window.removeEventListener('focus', refresh);
    };
  }, [revision, branch]);

  useEffect(() => {
    if (!selected) return;
    setEditPrice(String(selected.price_vnd || 0));
    setEditDelta('0');
    setSaveMsg('');
    function onKey(e: KeyboardEvent) {
      if (e.key === 'Escape') setSelected(null);
    }
    window.addEventListener('keydown', onKey);
    return () => window.removeEventListener('keydown', onKey);
  }, [selected]);

  async function saveBranchProduct(e: React.FormEvent) {
    e.preventDefault();
    if (!selected || !token || savingSku) return;
    setSavingSku(true);
    setSaveMsg('');
    try {
      const res = await fetch(
        `/api/v1/admin/products/${encodeURIComponent(selected.id)}/branch-update?branch_id=${encodeURIComponent(branch)}`,
        {
          method: 'POST',
          headers: {
            Authorization: 'Bearer ' + token,
            'Content-Type': 'application/json',
          },
          body: JSON.stringify({
            regularPriceVnd: Number(editPrice),
            promoPriceVnd: null,
            stockDelta: Number(editDelta || 0),
            reason: 'Điều chỉnh trực tiếp từ trang Sản phẩm & kho',
          }),
        }
      );
      const body = await res.json().catch(() => ({}));
      if (!res.ok) {
        throw new Error(body.error?.message || 'Chưa cập nhật được sản phẩm.');
      }
      setSaveMsg('Đã lưu & đồng bộ ngay sang App khách hàng.');
      setEditDelta('0');
      setRevision((v) => v + 1);
    } catch (err) {
      setSaveMsg(err instanceof Error ? err.message : 'Lỗi cập nhật.');
    } finally {
      setSavingSku(false);
    }
  }

  const products = data?.products ?? [];
  const categoryMap = new Map(
    (data?.categories ?? []).map((cat) => [cat.id, cat.name])
  );

  const totalUnits = products.reduce((sum, p) => sum + Number(p.stock || 0), 0);
  const lowCount = products.filter((p) => {
    const s = Number(p.stock || 0);
    return s > 0 && s <= 10;
  }).length;
  const outCount = products.filter((p) => Number(p.stock || 0) <= 0).length;
  const healthyCount = products.filter((p) => Number(p.stock || 0) > 10).length;

  const q = normalizeText(search.trim());
  const filtered = products.filter((p) => {
    const s = Number(p.stock || 0);
    if (categoryId !== 'all' && p.category_id !== categoryId) return false;
    if (stockFilter === 'in_stock' && s <= 10) return false;
    if (stockFilter === 'low_stock' && (s <= 0 || s > 10)) return false;
    if (stockFilter === 'out_of_stock' && s > 0) return false;
    if (!q) return true;
    const haystack = normalizeText(
      [p.name, p.sku_code, p.id, p.origin, p.brand].filter(Boolean).join(' ')
    );
    return haystack.includes(q);
  });

  return (
    <>
      <div className="summary-strip" aria-label="Tổng quan tồn kho chi nhánh">
        <div className="summary-tile">
          <span>Tổng SKU đang mở bán</span>
          <strong>{data ? numberFmt.format(products.length) : '—'}</strong>
        </div>
        <div className="summary-tile emerald">
          <span>Tổng đơn vị có thể bán</span>
          <strong>{data ? numberFmt.format(totalUnits) : '—'}</strong>
        </div>
        <div className="summary-tile amber">
          <span>Sắp chạm đáy tồn (&le; 10)</span>
          <strong>{data ? numberFmt.format(lowCount) : '—'}</strong>
        </div>
        <div className="summary-tile danger">
          <span>Tạm hết hàng (0)</span>
          <strong>{data ? numberFmt.format(outCount) : '—'}</strong>
        </div>
      </div>

      <section className="card">
        <div className="list-toolbar">
          <div className="list-search-group">
            <input
              type="search"
              className="list-search-input"
              aria-label="Tìm kiếm sản phẩm trong kho"
              placeholder="Tìm tên sản phẩm, mã SKU, xuất xứ…"
              value={search}
              onChange={(e) => setSearch(e.target.value)}
            />
            {Boolean(data?.categories?.length) && (
              <select
                aria-label="Lọc theo danh mục hàng hóa"
                value={categoryId}
                onChange={(e) => setCategoryId(e.target.value)}
              >
                <option value="all">Tất cả danh mục</option>
                {data?.categories?.map((cat) => (
                  <option key={cat.id} value={cat.id}>
                    {cat.name}
                  </option>
                ))}
              </select>
            )}
          </div>

          <button
            type="button"
            className="button subtle"
            onClick={() => setRevision((v) => v + 1)}
          >
            Làm mới tồn kho
          </button>
        </div>

        <div className="filter-pills" role="group" aria-label="Lọc theo mức tồn">
          <button
            type="button"
            className={stockFilter === 'all' ? 'filter-pill is-active' : 'filter-pill'}
            onClick={() => setStockFilter('all')}
          >
            Tất cả <span>({products.length})</span>
          </button>
          <button
            type="button"
            className={
              stockFilter === 'in_stock' ? 'filter-pill is-active' : 'filter-pill'
            }
            onClick={() => setStockFilter('in_stock')}
          >
            Đủ tồn kho <span>({healthyCount})</span>
          </button>
          <button
            type="button"
            className={
              stockFilter === 'low_stock' ? 'filter-pill is-active' : 'filter-pill'
            }
            onClick={() => setStockFilter('low_stock')}
          >
            Sắp hết hàng <span>({lowCount})</span>
          </button>
          <button
            type="button"
            className={
              stockFilter === 'out_of_stock'
                ? 'filter-pill is-active'
                : 'filter-pill'
            }
            onClick={() => setStockFilter('out_of_stock')}
          >
            Tạm hết <span>({outCount})</span>
          </button>
        </div>

        {error && (
          <div className="alert-banner" role="alert" style={{ marginTop: 12 }}>
            <span>Chưa đồng bộ được danh mục sản phẩm từ sổ tồn trung tâm.</span>
            <button
              type="button"
              className="button sm"
              onClick={() => setRevision((v) => v + 1)}
            >
              Thử lại
            </button>
          </div>
        )}

        {!data && !error && (
          <div className="skeleton-stack">
            <div className="skeleton-line" />
            <div className="skeleton-line" />
            <div className="skeleton-line" />
            <div className="skeleton-line" />
          </div>
        )}

        {data &&
          (filtered.length ? (
            <div className="table-scroll">
              <table>
                <thead>
                  <tr>
                    <th scope="col">Mã SKU</th>
                    <th scope="col">Sản phẩm</th>
                    <th scope="col">Danh mục</th>
                    <th scope="col">Bảo quản</th>
                    <th scope="col">Hình thức</th>
                    <th scope="col" className="numeric">
                      Giá bán hiện hành
                    </th>
                    <th scope="col" className="numeric">
                      Có thể bán
                    </th>
                  </tr>
                </thead>
                <tbody>
                  {filtered.map((p) => {
                    const stockNum = Number(p.stock || 0);
                    const stockTone =
                      stockNum <= 0
                        ? 'danger'
                        : stockNum <= 10
                          ? 'amber'
                          : 'emerald';
                    const storageTone =
                      p.storage_mode === 'chilled' || p.storage_mode === 'frozen'
                        ? 'indigo'
                        : 'neutral';
                    const comparePrice = Number(p.compare_at_price_vnd || 0);
                    const currentPrice = Number(p.price_vnd || 0);

                    return (
                      <tr
                        key={p.id}
                        className={
                          selected?.id === p.id
                            ? 'clickable-row is-selected'
                            : 'clickable-row'
                        }
                        onClick={() => setSelected(p)}
                      >
                        <td>
                          <span className="code-cell">
                            {p.sku_code || p.id}
                          </span>
                        </td>
                        <td>
                          <div style={{ fontWeight: 600, color: 'var(--ink)' }}>
                            {p.name}
                          </div>
                          {(p.unit_label || p.origin) && (
                            <small style={{ color: 'var(--muted)' }}>
                              {[p.unit_label, p.origin].filter(Boolean).join(' · ')}
                            </small>
                          )}
                        </td>
                        <td>
                          {p.category_id
                            ? categoryMap.get(p.category_id) ?? p.category_id
                            : '—'}
                        </td>
                        <td>
                          <span className={`status-pill ${storageTone}`}>
                            {formatAdminCell('storage_mode', p.storage_mode || 'ambient')}
                          </span>
                        </td>
                        <td>
                          {formatAdminCell('sale_mode', p.sale_mode || 'fixed_pack')}
                        </td>
                        <td className="numeric">
                          <strong>{formatMoneyVnd(currentPrice)}</strong>
                          {comparePrice > currentPrice && (
                            <div>
                              <small
                                style={{
                                  color: 'var(--subtle)',
                                  textDecoration: 'line-through',
                                }}
                              >
                                {formatMoneyVnd(comparePrice)}
                              </small>
                            </div>
                          )}
                        </td>
                        <td className="numeric">
                          <span className={`status-pill ${stockTone}`}>
                            {stockNum <= 0
                              ? 'Hết hàng (0)'
                              : `${numberFmt.format(stockNum)} ${p.unit_label || 'đv'}`}
                          </span>
                        </td>
                      </tr>
                    );
                  })}
                </tbody>
              </table>
            </div>
          ) : (
            <div className="empty-state">
              Không có sản phẩm nào khớp điều kiện lọc hiện tại.
            </div>
          ))}

        {data && (
          <div className="list-pagination">
            <span>
              Hiển thị {filtered.length} / {products.length} sản phẩm tại{' '}
              {data.branch.name} · Chạm vào dòng bất kỳ để xem hồ sơ SKU
            </span>
          </div>
        )}
      </section>

      {selected && (
        <>
          <button
            type="button"
            className="drawer-backdrop"
            aria-label="Đóng chi tiết sản phẩm"
            onClick={() => setSelected(null)}
          />
          <aside
            className="detail-drawer"
            aria-label={'Chi tiết sản phẩm ' + selected.name}
          >
            <div className="drawer-header">
              <div>
                <small>Hồ sơ sản phẩm &amp; Tồn kho</small>
                <h2>{selected.name}</h2>
              </div>
              <button
                type="button"
                className="button sm subtle"
                onClick={() => setSelected(null)}
              >
                Đóng
              </button>
            </div>
            <dl className="drawer-body">
              <div className="drawer-field">
                <dt>Mã định danh</dt>
                <dd className="code-cell">{selected.id}</dd>
              </div>
              <div className="drawer-field">
                <dt>Mã SKU</dt>
                <dd className="code-cell">{selected.sku_code || '—'}</dd>
              </div>
              <div className="drawer-field">
                <dt>Danh mục</dt>
                <dd>
                  {selected.category_id
                    ? categoryMap.get(selected.category_id) ?? selected.category_id
                    : '—'}
                </dd>
              </div>
              <div className="drawer-field">
                <dt>Quy cách đơn vị</dt>
                <dd>{selected.unit_label || '—'}</dd>
              </div>
              <div className="drawer-field">
                <dt>Nguồn gốc / Xuất xứ</dt>
                <dd>{selected.origin || '—'}</dd>
              </div>
              <div className="drawer-field">
                <dt>Hình thức bán</dt>
                <dd>
                  {vocabulary[selected.sale_mode ?? ''] ??
                    selected.sale_mode ??
                    'Đóng gói sẵn'}
                </dd>
              </div>
              <div className="drawer-field">
                <dt>Điều kiện bảo quản</dt>
                <dd>
                  {vocabulary[selected.storage_mode ?? ''] ??
                    selected.storage_mode ??
                    'Nhiệt độ thường'}
                </dd>
              </div>
              <div className="drawer-field">
                <dt>Quy tắc thay thế khi thiếu</dt>
                <dd>
                  {substitutionLabels[selected.substitution_policy ?? ''] ??
                    selected.substitution_policy ??
                    '—'}
                </dd>
              </div>
              <div className="drawer-field">
                <dt>Giá bán tại chi nhánh</dt>
                <dd>{formatMoneyVnd(Number(selected.price_vnd || 0))}</dd>
              </div>
              {Number(selected.compare_at_price_vnd || 0) > 0 && (
                <div className="drawer-field">
                  <dt>Giá niêm yết gốc</dt>
                  <dd>
                    {formatMoneyVnd(Number(selected.compare_at_price_vnd))}
                  </dd>
                </div>
              )}
              <div className="drawer-field">
                <dt>Tồn có thể bán trực tuyến</dt>
                <dd>{numberFmt.format(Number(selected.stock || 0))}</dd>
              </div>
              {selected.description && (
                <div className="drawer-field">
                  <dt>Mô tả sản phẩm</dt>
                  <dd style={{ fontWeight: 400, maxWidth: '65%' }}>
                    {selected.description}
                  </dd>
                </div>
              )}

              {token && (
                <form
                  onSubmit={saveBranchProduct}
                  style={{
                    marginTop: 14,
                    paddingTop: 14,
                    borderTop: '1px solid var(--border)',
                    display: 'grid',
                    gap: 10,
                  }}
                >
                  <strong style={{ fontSize: 13 }}>
                    Cập nhật Giá bán &amp; Tồn kho đồng bộ sang App
                  </strong>
                  <label style={{ display: 'grid', gap: 4, fontSize: 12 }}>
                    <span>Giá bán hiện hành (VND)</span>
                    <input
                      type="number"
                      min={0}
                      step={500}
                      value={editPrice}
                      onChange={(e) => setEditPrice(e.target.value)}
                      required
                    />
                  </label>
                  <label style={{ display: 'grid', gap: 4, fontSize: 12 }}>
                    <span>Nhập thêm / Điều chỉnh tồn kho (+/- đơn vị)</span>
                    <input
                      type="number"
                      step={1}
                      value={editDelta}
                      onChange={(e) => setEditDelta(e.target.value)}
                    />
                  </label>
                  {saveMsg && (
                    <p
                      role="status"
                      style={{
                        fontSize: 12,
                        color: saveMsg.startsWith('Đã lưu')
                          ? 'var(--emerald)'
                          : 'var(--danger)',
                        fontWeight: 600,
                      }}
                    >
                      {saveMsg}
                    </p>
                  )}
                  <button
                    type="submit"
                    className="button primary"
                    disabled={savingSku}
                  >
                    {savingSku ? 'Đang đồng bộ…' : 'Lưu & Đồng bộ sang Mini App'}
                  </button>
                </form>
              )}
            </dl>
          </aside>
        </>
      )}
    </>
  );
}
