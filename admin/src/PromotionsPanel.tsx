import React, { useCallback, useEffect, useState } from 'react';
import { formatAdminCell, formatMoneyVnd } from './admin-format';
import './catalog.css';

interface PromotionItem {
  code: string;
  title: string;
  description?: string;
  promo_type: 'percent' | 'fixed' | 'freeship' | string;
  percent_off: number;
  fixed_amount_vnd: number;
  min_subtotal_vnd: number;
  max_discount_vnd: number;
  max_total_uses?: number | null;
  used_count: number;
  starts_at?: string | null;
  expires_at?: string | null;
  active: boolean;
}

type PromoFilter = 'all' | 'active' | 'inactive';

interface PromoFormState {
  mode: 'create' | 'edit';
  code: string;
  title: string;
  description: string;
  promoType: 'percent' | 'fixed' | 'freeship';
  value: string;
  maxDiscountVnd: string;
  minSubtotalVnd: string;
  maxTotalUses: string;
  startsAtLocal: string;
  expiresAtLocal: string;
  active: boolean;
}

const numberFmt = new Intl.NumberFormat('vi-VN');
const normalizeText = (text: string) =>
  text
    .toLocaleLowerCase('vi')
    .normalize('NFD')
    .replace(/\p{M}/gu, '')
    .replace(/đ/g, 'd');

function toDateTimeLocal(iso?: string | null): string {
  if (!iso) return '';
  const d = new Date(iso);
  if (Number.isNaN(d.getTime())) return '';
  const pad = (n: number) => String(n).padStart(2, '0');
  return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}T${pad(d.getHours())}:${pad(d.getMinutes())}`;
}

function promoBenefitLabel(p: PromotionItem): string {
  if (p.promo_type === 'freeship') return 'Miễn phí giao hàng';
  if (p.promo_type === 'fixed') return `Giảm ${formatMoneyVnd(Number(p.fixed_amount_vnd || 0))}`;
  const maxStr =
    Number(p.max_discount_vnd || 0) > 0
      ? ` (tối đa ${formatMoneyVnd(Number(p.max_discount_vnd))})`
      : '';
  return `Giảm ${p.percent_off}%${maxStr}`;
}

export function PromotionsPanel({
  branch,
  token,
  onExpired,
}: {
  branch: string;
  token: string;
  onExpired?: () => void;
}) {
  const [promos, setPromos] = useState<PromotionItem[]>();
  const [loadError, setLoadError] = useState('');
  const [revision, setRevision] = useState(0);
  const [search, setSearch] = useState('');
  const [filter, setFilter] = useState<PromoFilter>('all');
  const [toast, setToast] = useState<{ text: string; isError?: boolean } | null>(null);
  const [togglingCode, setTogglingCode] = useState<string | null>(null);

  const [form, setForm] = useState<PromoFormState | null>(null);
  const [saving, setSaving] = useState(false);
  const [formErr, setFormErr] = useState('');

  const refresh = useCallback(() => setRevision((v) => v + 1), []);

  useEffect(() => {
    if (!token) return;
    const controller = new AbortController();
    setLoadError('');

    fetch('/api/v1/admin/promotions/workspace?branch_id=' + encodeURIComponent(branch), {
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
        if (!res.ok) throw new Error(body.error?.message || 'Không tải được danh sách khuyến mại.');
        if (!controller.signal.aborted) {
          setPromos(Array.isArray(body.promotions) ? body.promotions : []);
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
    function onKey(e: KeyboardEvent) {
      if (e.key === 'Escape') setForm(null);
    }
    window.addEventListener('keydown', onKey);
    return () => window.removeEventListener('keydown', onKey);
  }, []);

  function openCreate() {
    setFormErr('');
    setForm({
      mode: 'create',
      code: '',
      title: '',
      description: '',
      promoType: 'percent',
      value: '10',
      maxDiscountVnd: '50000',
      minSubtotalVnd: '100000',
      maxTotalUses: '',
      startsAtLocal: '',
      expiresAtLocal: '',
      active: true,
    });
  }

  function openEdit(p: PromotionItem) {
    setFormErr('');
    const pType = (p.promo_type === 'fixed' || p.promo_type === 'freeship'
      ? p.promo_type
      : 'percent') as 'percent' | 'fixed' | 'freeship';
    setForm({
      mode: 'edit',
      code: p.code,
      title: p.title,
      description: p.description || '',
      promoType: pType,
      value: pType === 'fixed' ? String(p.fixed_amount_vnd || 20000) : String(p.percent_off || 10),
      maxDiscountVnd: String(p.max_discount_vnd || 0),
      minSubtotalVnd: String(p.min_subtotal_vnd || 0),
      maxTotalUses: p.max_total_uses != null ? String(p.max_total_uses) : '',
      startsAtLocal: toDateTimeLocal(p.starts_at),
      expiresAtLocal: toDateTimeLocal(p.expires_at),
      active: Boolean(p.active),
    });
  }

  async function togglePromo(p: PromotionItem) {
    if (!token || togglingCode) return;
    const next = !p.active;
    setTogglingCode(p.code);
    setToast(null);
    try {
      const res = await fetch(
        `/api/v1/admin/promotions/toggle?branch_id=${encodeURIComponent(branch)}`,
        {
          method: 'POST',
          headers: {
            Authorization: 'Bearer ' + token,
            'Content-Type': 'application/json',
          },
          body: JSON.stringify({ code: p.code, active: next }),
        }
      );
      if (res.status === 401) {
        onExpired?.();
        return;
      }
      const body = await res.json().catch(() => ({}));
      if (!res.ok) throw new Error(body.error?.message || 'Chưa đổi được trạng thái mã KM.');
      setPromos((prev) =>
        prev ? prev.map((item) => (item.code === p.code ? { ...item, active: next } : item)) : prev
      );
      setToast({
        text: next
          ? `Đã bật mã khuyến mại ${p.code} trên Zalo Mini App.`
          : `Đã tạm tắt mã ${p.code} khỏi Zalo Mini App.`,
      });
    } catch (err) {
      setToast({
        text: err instanceof Error ? err.message : 'Lỗi cập nhật mã khuyến mại.',
        isError: true,
      });
    } finally {
      setTogglingCode(null);
    }
  }

  async function submitForm(e: React.FormEvent) {
    e.preventDefault();
    if (!form || !token || saving) return;
    setSaving(true);
    setFormErr('');
    try {
      const res = await fetch(
        `/api/v1/admin/promotions/upsert?branch_id=${encodeURIComponent(branch)}`,
        {
          method: 'POST',
          headers: {
            Authorization: 'Bearer ' + token,
            'Content-Type': 'application/json',
          },
          body: JSON.stringify({
            code: form.code.trim().toUpperCase(),
            title: form.title.trim(),
            description: form.description.trim(),
            promoType: form.promoType,
            percentOff: form.promoType === 'percent' ? Number(form.value || 10) : 0,
            fixedAmountVnd: form.promoType === 'fixed' ? Number(form.value || 20000) : 0,
            maxDiscountVnd: form.promoType === 'percent' ? Number(form.maxDiscountVnd || 0) : 0,
            minSubtotalVnd: Number(form.minSubtotalVnd || 0),
            maxTotalUses: form.maxTotalUses.trim() ? Number(form.maxTotalUses) : null,
            startsAt: form.startsAtLocal ? new Date(form.startsAtLocal).toISOString() : null,
            expiresAt: form.expiresAtLocal ? new Date(form.expiresAtLocal).toISOString() : null,
            active: form.active,
          }),
        }
      );
      if (res.status === 401) {
        onExpired?.();
        return;
      }
      const body = await res.json().catch(() => ({}));
      if (!res.ok) throw new Error(body.error?.message || 'Chưa lưu được mã khuyến mại.');
      setToast({
        text:
          form.mode === 'create'
            ? `Đã tạo mã khuyến mại ${body.code} và đồng bộ sang Mini App.`
            : `Đã cập nhật mã khuyến mại ${body.code}.`,
      });
      setForm(null);
      refresh();
    } catch (err) {
      setFormErr(err instanceof Error ? err.message : 'Lỗi lưu mã khuyến mại.');
    } finally {
      setSaving(false);
    }
  }

  async function deletePromo(p: PromotionItem) {
    if (!token || togglingCode) return;
    if (!window.confirm(`Xóa vĩnh viễn mã khuyến mại "${p.code}"?`)) return;
    setTogglingCode('del:' + p.code);
    setToast(null);
    try {
      const res = await fetch(`/api/v1/admin/promotions/delete?branch_id=${encodeURIComponent(branch)}`, {
        method: 'POST',
        headers: { Authorization: 'Bearer ' + token, 'Content-Type': 'application/json' },
        body: JSON.stringify({ code: p.code }),
      });
      if (res.status === 401) { onExpired?.(); return; }
      const body = await res.json().catch(() => ({}));
      if (!res.ok) throw new Error(body.error?.message || 'Không thể xóa mã khuyến mại.');
      setToast({ text: `Đã xóa mã khuyến mại ${p.code}.` });
      refresh();
    } catch (err) {
      setToast({ text: err instanceof Error ? err.message : 'Lỗi xóa mã khuyến mại.', isError: true });
    } finally {
      setTogglingCode(null);
    }
  }

  const list = promos ?? [];
  const activeCount = list.filter((p) => p.active).length;
  const pausedCount = list.length - activeCount;
  const totalUses = list.reduce((s, p) => s + Number(p.used_count || 0), 0);

  const q = normalizeText(search.trim());
  const filtered = list.filter((p) => {
    if (filter === 'active' && !p.active) return false;
    if (filter === 'inactive' && p.active) return false;
    if (!q) return true;
    return normalizeText([p.code, p.title, p.promo_type].filter(Boolean).join(' ')).includes(q);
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

      <div className="summary-strip" aria-label="Tổng quan khuyến mại">
        <div className="summary-tile emerald">
          <span>Đang chạy trên App</span>
          <strong>{promos ? numberFmt.format(activeCount) : '—'}</strong>
        </div>
        <div className="summary-tile">
          <span>Tổng mã khuyến mại</span>
          <strong>{promos ? numberFmt.format(list.length) : '—'}</strong>
        </div>
        <div className="summary-tile amber">
          <span>Tổng lượt khách đã dùng</span>
          <strong>{promos ? numberFmt.format(totalUses) : '—'}</strong>
        </div>
        <div className="summary-tile">
          <span>Đang tạm tắt</span>
          <strong>{promos ? numberFmt.format(pausedCount) : '—'}</strong>
        </div>
      </div>

      <section className="card">
        <div className="list-toolbar">
          <div className="list-search-group">
            <input
              type="search"
              className="list-search-input"
              aria-label="Tìm mã khuyến mại"
              placeholder="Tìm mã code hoặc tên chương trình…"
              value={search}
              onChange={(e) => setSearch(e.target.value)}
            />
          </div>
          <div style={{ display: 'flex', gap: 8, flexWrap: 'wrap' }}>
            <button type="button" className="button subtle" onClick={refresh}>
              Làm mới
            </button>
            <button type="button" className="button primary" onClick={openCreate}>
              + Tạo mã khuyến mại
            </button>
          </div>
        </div>

        <div className="filter-pills" role="group" aria-label="Lọc trạng thái mã">
          <button
            type="button"
            className={filter === 'all' ? 'filter-pill is-active' : 'filter-pill'}
            onClick={() => setFilter('all')}
          >
            Tất cả <span>({list.length})</span>
          </button>
          <button
            type="button"
            className={filter === 'active' ? 'filter-pill is-active' : 'filter-pill'}
            onClick={() => setFilter('active')}
          >
            Đang chạy <span>({activeCount})</span>
          </button>
          <button
            type="button"
            className={filter === 'inactive' ? 'filter-pill is-active' : 'filter-pill'}
            onClick={() => setFilter('inactive')}
          >
            Đang tắt <span>({pausedCount})</span>
          </button>
        </div>

        {loadError && (
          <div className="alert-banner" role="alert" style={{ marginTop: 12 }}>
            <span>{loadError}</span>
            <button type="button" className="button sm" onClick={refresh}>
              Thử lại
            </button>
          </div>
        )}

        {!promos && !loadError && (
          <div className="skeleton-stack">
            <div className="skeleton-line" />
            <div className="skeleton-line" />
          </div>
        )}

        {promos &&
          (filtered.length ? (
            <div className="table-scroll">
              <table>
                <thead>
                  <tr>
                    <th scope="col">Mã &amp; Chương trình</th>
                    <th scope="col">Ưu đãi giảm</th>
                    <th scope="col" className="numeric">
                      Đơn tối thiểu
                    </th>
                    <th scope="col" className="numeric">
                      Lượt dùng
                    </th>
                    <th scope="col">Hạn sử dụng</th>
                    <th scope="col">Chạy trên App</th>
                    <th scope="col">Thao tác</th>
                  </tr>
                </thead>
                <tbody>
                  {filtered.map((p) => {
                    const isExpired = p.expires_at ? new Date(p.expires_at).getTime() <= Date.now() : false;
                    return (
                      <tr key={p.code} className="clickable-row" onClick={() => openEdit(p)}>
                        <td>
                          <div>
                            <span className="code-cell">{p.code}</span>
                          </div>
                          <strong style={{ display: 'block', marginTop: 2 }}>{p.title}</strong>
                        </td>
                        <td>{promoBenefitLabel(p)}</td>
                        <td className="numeric">
                          {p.min_subtotal_vnd > 0 ? formatMoneyVnd(p.min_subtotal_vnd) : '0 ₫'}
                        </td>
                        <td className="numeric">
                          <strong>{p.used_count}</strong>
                          {p.max_total_uses != null ? ` / ${p.max_total_uses}` : ' / ∞'}
                        </td>
                        <td>
                          {p.expires_at ? (
                            <span style={{ color: isExpired ? 'var(--danger)' : 'var(--ink-2)' }}>
                              {isExpired ? 'Đã hết hạn · ' : 'Đến '}
                              {formatAdminCell('expires_at', p.expires_at)}
                            </span>
                          ) : (
                            <span style={{ color: 'var(--muted)' }}>Không giới hạn</span>
                          )}
                        </td>
                        <td onClick={(e) => e.stopPropagation()}>
                          <div className="cat-switch-wrap">
                            <button
                              type="button"
                              role="switch"
                              aria-checked={p.active}
                              aria-label={`Kích hoạt mã ${p.code}`}
                              className="cat-switch"
                              disabled={togglingCode === p.code}
                              onClick={() => void togglePromo(p)}
                            >
                              <span className="cat-switch-thumb" />
                            </button>
                            <span
                              className={
                                p.active ? 'cat-switch-text' : 'cat-switch-text is-off'
                              }
                            >
                              {p.active ? 'Đang bật' : 'Đã tắt'}
                            </span>
                          </div>
                        </td>
                        <td onClick={(e) => e.stopPropagation()} style={{ whiteSpace: 'nowrap' }}>
                          <button
                            type="button"
                            className="button sm subtle"
                            onClick={() => openEdit(p)}
                          >
                            Sửa
                          </button>{' '}
                          <button
                            type="button"
                            className="button sm subtle"
                            style={{ color: 'var(--danger)' }}
                            disabled={togglingCode === 'del:' + p.code}
                            onClick={() => void deletePromo(p)}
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
            <div className="empty-state">Chưa có mã khuyến mại nào khớp bộ lọc.</div>
          ))}
      </section>

      {form && (
        <>
          <button
            type="button"
            className="drawer-backdrop"
            aria-label="Đóng biểu mẫu khuyến mại"
            onClick={() => setForm(null)}
          />
          <aside
            className="detail-drawer cat-drawer"
            aria-label={form.mode === 'create' ? 'Tạo mã khuyến mại' : `Sửa mã ${form.code}`}
          >
            <div className="drawer-header">
              <div>
                <small>Đồng bộ tức thì sang Giỏ hàng Zalo Mini App</small>
                <h2>
                  {form.mode === 'create' ? 'Tạo mã khuyến mại mới' : `Cập nhật mã ${form.code}`}
                </h2>
              </div>
              <button type="button" className="button sm subtle" onClick={() => setForm(null)}>
                Đóng
              </button>
            </div>

            <form className="cat-drawer-form" onSubmit={submitForm}>
              <div className="cat-drawer-scroll">
                <div className="cat-drawer-section">
                  <div className="cat-grid-2">
                    <label className="cat-field">
                      <span>Mã code (3–24 ký tự in hoa) *</span>
                      <input
                        type="text"
                        placeholder="VD: KONNI20"
                        value={form.code}
                        disabled={form.mode === 'edit'}
                        onChange={(e) =>
                          setForm((p) =>
                            p ? { ...p, code: e.target.value.toUpperCase() } : p
                          )
                        }
                        required
                      />
                    </label>
                    <label className="cat-field">
                      <span>Hình thức giảm</span>
                      <select
                        value={form.promoType}
                        onChange={(e) =>
                          setForm((p) =>
                            p
                              ? {
                                  ...p,
                                  promoType: e.target.value as 'percent' | 'fixed' | 'freeship',
                                }
                              : p
                          )
                        }
                      >
                        <option value="percent">Giảm theo phần trăm (%)</option>
                        <option value="fixed">Giảm tiền mặt (VND)</option>
                        <option value="freeship">Miễn phí giao hàng</option>
                      </select>
                    </label>
                  </div>

                  <label className="cat-field">
                    <span>Tên chương trình hiển thị cho khách *</span>
                    <input
                      type="text"
                      placeholder="VD: Giảm 15% cho đơn từ 100.000đ"
                      value={form.title}
                      onChange={(e) =>
                        setForm((p) => (p ? { ...p, title: e.target.value } : p))
                      }
                      required
                    />
                  </label>

                  {form.promoType !== 'freeship' && (
                    <div className="cat-grid-2">
                      <label className="cat-field">
                        <span>
                          {form.promoType === 'percent' ? 'Mức giảm (%) *' : 'Số tiền giảm (VND) *'}
                        </span>
                        <input
                          type="number"
                          min={1}
                          max={form.promoType === 'percent' ? 100 : undefined}
                          value={form.value}
                          onChange={(e) =>
                            setForm((p) => (p ? { ...p, value: e.target.value } : p))
                          }
                          required
                        />
                      </label>

                      {form.promoType === 'percent' && (
                        <label className="cat-field">
                          <span>Giảm tối đa / đơn (VND, 0 = không giới hạn)</span>
                          <input
                            type="number"
                            min={0}
                            step={1000}
                            value={form.maxDiscountVnd}
                            onChange={(e) =>
                              setForm((p) => (p ? { ...p, maxDiscountVnd: e.target.value } : p))
                            }
                          />
                        </label>
                      )}
                    </div>
                  )}

                  <div className="cat-grid-2">
                    <label className="cat-field">
                      <span>Đơn hàng tối thiểu (VND)</span>
                      <input
                        type="number"
                        min={0}
                        step={5000}
                        value={form.minSubtotalVnd}
                        onChange={(e) =>
                          setForm((p) => (p ? { ...p, minSubtotalVnd: e.target.value } : p))
                        }
                      />
                    </label>
                    <label className="cat-field">
                      <span>Tổng lượt dùng tối đa (để trống = không giới hạn)</span>
                      <input
                        type="number"
                        min={1}
                        placeholder="VD: 100"
                        value={form.maxTotalUses}
                        onChange={(e) =>
                          setForm((p) => (p ? { ...p, maxTotalUses: e.target.value } : p))
                        }
                      />
                    </label>
                  </div>

                  <div className="cat-grid-2">
                    <label className="cat-field">
                      <span>Bắt đầu áp dụng</span>
                      <input
                        type="datetime-local"
                        value={form.startsAtLocal}
                        onChange={(e) =>
                          setForm((p) => (p ? { ...p, startsAtLocal: e.target.value } : p))
                        }
                      />
                    </label>
                    <label className="cat-field">
                      <span>Hết hạn lúc</span>
                      <input
                        type="datetime-local"
                        value={form.expiresAtLocal}
                        onChange={(e) =>
                          setForm((p) => (p ? { ...p, expiresAtLocal: e.target.value } : p))
                        }
                      />
                    </label>
                  </div>
                </div>

                {formErr && (
                  <div className="alert-banner" role="alert">
                    <span>{formErr}</span>
                  </div>
                )}
              </div>

              <div className="cat-drawer-footer">
                <label className="cat-check-inline">
                  <input
                    type="checkbox"
                    checked={form.active}
                    onChange={(e) =>
                      setForm((p) => (p ? { ...p, active: e.target.checked } : p))
                    }
                  />
                  <span>Kích hoạt ngay trên Mini App</span>
                </label>

                <div style={{ display: 'flex', gap: 8 }}>
                  <button type="button" className="button subtle" onClick={() => setForm(null)}>
                    Hủy
                  </button>
                  <button type="submit" className="button primary" disabled={saving}>
                    {saving ? 'Đang lưu…' : form.mode === 'create' ? 'Tạo mã ưu đãi' : 'Lưu mã ưu đãi'}
                  </button>
                </div>
              </div>
            </form>
          </aside>
        </>
      )}
    </>
  );
}
