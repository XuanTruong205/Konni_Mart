import React, { useCallback, useEffect, useState } from 'react';
import { formatMoneyVnd } from './admin-format';
import './catalog.css';

interface CustomerRow {
  id: string;
  full_name: string;
  phone_masked: string;
  risk_level: 'normal' | 'watch' | 'cod_blocked' | string;
  internal_tags: string[];
  internal_note: string;
  created_at: string;
  tier_id: string;
  tier_name: string;
  points_balance: number;
  lifetime_spent_vnd: number;
  order_count: number;
}

interface CustomerFormState {
  mode: 'create' | 'edit';
  id?: string;
  fullName: string;
  phone: string;
  riskLevel: 'normal' | 'watch' | 'cod_blocked';
  internalTagsText: string;
  internalNote: string;
}

interface PointsFormState {
  customer: CustomerRow;
  pointsDelta: string;
  reason: string;
}

const numberFmt = new Intl.NumberFormat('vi-VN');
const normalizeText = (text: string) =>
  text.toLocaleLowerCase('vi').normalize('NFD').replace(/\p{M}/gu, '').replace(/đ/g, 'd');

const riskLabelMap: Record<string, { label: string; tone: string }> = {
  normal: { label: 'Bình thường', tone: 'emerald' },
  watch: { label: 'Cần lưu ý', tone: 'amber' },
  cod_blocked: { label: 'Chặn đặt COD', tone: 'danger' },
};

export function CustomersPanel({
  branch,
  token,
  onExpired,
}: {
  branch: string;
  token: string;
  onExpired?: () => void;
}) {
  const [customers, setCustomers] = useState<CustomerRow[]>();
  const [canSearchPhone, setCanSearchPhone] = useState(false);
  const [loadError, setLoadError] = useState('');
  const [revision, setRevision] = useState(0);
  const [search, setSearch] = useState('');
  const [toast, setToast] = useState<{ text: string; isError?: boolean } | null>(null);

  // Audited Phone Lookup
  const [piiOpen, setPiiOpen] = useState(false);
  const [piiPhone, setPiiPhone] = useState('');
  const [piiReason, setPiiReason] = useState('Khách gọi Hotline 0906 50 01 04 nhờ kiểm tra đơn / điểm');
  const [piiBusy, setPiiBusy] = useState(false);
  const [piiResult, setPiiResult] = useState<Record<string, unknown> | null>(null);

  // Create / Edit Customer Drawer
  const [form, setForm] = useState<CustomerFormState | null>(null);
  const [saving, setSaving] = useState(false);
  const [formErr, setFormErr] = useState('');

  // Points Adjust Drawer
  const [ptsForm, setPtsForm] = useState<PointsFormState | null>(null);
  const [savingPts, setSavingPts] = useState(false);
  const [ptsErr, setPtsErr] = useState('');

  const refresh = useCallback(() => setRevision((v) => v + 1), []);

  useEffect(() => {
    if (!token) return;
    const controller = new AbortController();
    setLoadError('');
    fetch('/api/v1/admin/customers/workspace?branch_id=' + encodeURIComponent(branch), {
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
        if (!res.ok) throw new Error(body.error?.message || 'Không tải được danh sách khách hàng.');
        if (!controller.signal.aborted) {
          setCustomers(Array.isArray(body.customers) ? body.customers : []);
          setCanSearchPhone(Boolean(body.canSearchPhone));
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
      if (e.key === 'Escape') {
        setForm(null);
        setPtsForm(null);
      }
    }
    window.addEventListener('keydown', onKey);
    return () => window.removeEventListener('keydown', onKey);
  }, []);

  function openCreate() {
    setFormErr('');
    setForm({
      mode: 'create',
      fullName: '',
      phone: '',
      riskLevel: 'normal',
      internalTagsText: 'Mẹ & Bé',
      internalNote: '',
    });
  }

  function openEdit(c: CustomerRow) {
    setFormErr('');
    setForm({
      mode: 'edit',
      id: c.id,
      fullName: c.full_name || '',
      phone: '',
      riskLevel: (['normal', 'watch', 'cod_blocked'].includes(c.risk_level)
        ? c.risk_level
        : 'normal') as CustomerFormState['riskLevel'],
      internalTagsText: Array.isArray(c.internal_tags) ? c.internal_tags.join(', ') : '',
      internalNote: c.internal_note || '',
    });
  }

  async function submitCustomer(e: React.FormEvent) {
    e.preventDefault();
    if (!form || !token || saving) return;
    setSaving(true);
    setFormErr('');
    try {
      const res = await fetch(`/api/v1/admin/customers/upsert?branch_id=${encodeURIComponent(branch)}`, {
        method: 'POST',
        headers: { Authorization: 'Bearer ' + token, 'Content-Type': 'application/json' },
        body: JSON.stringify({
          mode: form.mode,
          id: form.id,
          fullName: form.fullName.trim(),
          phone: form.phone.trim(),
          riskLevel: form.riskLevel,
          internalTags: form.internalTagsText
            .split(',')
            .map((t) => t.trim())
            .filter(Boolean),
          internalNote: form.internalNote.trim(),
        }),
      });
      if (res.status === 401) {
        onExpired?.();
        return;
      }
      const body = await res.json().catch(() => ({}));
      if (!res.ok) throw new Error(body.error?.message || 'Chưa lưu được hồ sơ khách hàng.');
      setToast({
        text:
          form.mode === 'create'
            ? `Đã thêm hồ sơ khách hàng "${form.fullName.trim()}".`
            : `Đã cập nhật hồ sơ khách hàng "${form.fullName.trim()}".`,
      });
      setForm(null);
      refresh();
    } catch (err) {
      setFormErr(err instanceof Error ? err.message : 'Lỗi lưu khách hàng.');
    } finally {
      setSaving(false);
    }
  }

  async function submitPoints(e: React.FormEvent) {
    e.preventDefault();
    if (!ptsForm || !token || savingPts) return;
    setSavingPts(true);
    setPtsErr('');
    try {
      const res = await fetch(`/api/v1/admin/customers/adjust-points?branch_id=${encodeURIComponent(branch)}`, {
        method: 'POST',
        headers: { Authorization: 'Bearer ' + token, 'Content-Type': 'application/json' },
        body: JSON.stringify({
          customerId: ptsForm.customer.id,
          pointsDelta: Number(ptsForm.pointsDelta || 0),
          reason: ptsForm.reason.trim(),
        }),
      });
      if (res.status === 401) {
        onExpired?.();
        return;
      }
      const body = await res.json().catch(() => ({}));
      if (!res.ok) throw new Error(body.error?.message || 'Chưa điều chỉnh được điểm thưởng.');
      setToast({
        text: `Đã cập nhật điểm cho "${ptsForm.customer.full_name}" — Số dư mới: ${numberFmt.format(body.pointsBalance)} điểm.`,
      });
      setPtsForm(null);
      refresh();
    } catch (err) {
      setPtsErr(err instanceof Error ? err.message : 'Lỗi điều chỉnh điểm.');
    } finally {
      setSavingPts(false);
    }
  }

  async function runPiiLookup(e: React.FormEvent) {
    e.preventDefault();
    if (!token || piiBusy) return;
    setPiiBusy(true);
    setPiiResult(null);
    setToast(null);
    try {
      const cleaned = piiPhone.replace(/[\s().-]/g, '');
      const normalizedPhone = cleaned.startsWith('+84')
        ? cleaned
        : cleaned.startsWith('0')
          ? `+84${cleaned.slice(1)}`
          : cleaned;
      const res = await fetch(`/api/v1/admin/customers/search-by-phone?branch_id=${encodeURIComponent(branch)}`, {
        method: 'POST',
        headers: { Authorization: 'Bearer ' + token, 'Content-Type': 'application/json' },
        body: JSON.stringify({ phone: normalizedPhone, reason: piiReason.trim() }),
      });
      if (res.status === 401) {
        onExpired?.();
        return;
      }
      const body = await res.json().catch(() => ({}));
      if (!res.ok) throw new Error(body.error?.message || 'Không tra cứu được SĐT khách hàng.');
      setPiiResult(body);
      setToast({ text: 'Đã tra cứu SĐT khách hàng và lưu vết vào Nhật ký kiểm toán (Audit Log).' });
    } catch (err) {
      setToast({ text: err instanceof Error ? err.message : 'Lỗi tra cứu SĐT.', isError: true });
    } finally {
      setPiiBusy(false);
    }
  }

  const list = customers ?? [];
  const repeatCount = list.filter((c) => c.order_count >= 2).length;
  const totalPoints = list.reduce((s, c) => s + Number(c.points_balance || 0), 0);
  const flaggedCount = list.filter((c) => c.risk_level !== 'normal').length;

  const q = normalizeText(search.trim());
  const filtered = list.filter((c) => {
    if (!q) return true;
    return normalizeText(`${c.full_name} ${c.phone_masked} ${(c.internal_tags || []).join(' ')} ${c.internal_note}`).includes(q);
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

      <div className="summary-strip" aria-label="Tổng quan khách hàng và hội viên">
        <div className="summary-tile">
          <span>Tổng hồ sơ khách hàng</span>
          <strong>{customers ? numberFmt.format(list.length) : '—'}</strong>
        </div>
        <div className="summary-tile emerald">
          <span>Khách mua lặp lại (&gt;= 2 đơn)</span>
          <strong>{customers ? numberFmt.format(repeatCount) : '—'}</strong>
        </div>
        <div className="summary-tile amber">
          <span>Tổng điểm thưởng lưu hành</span>
          <strong>{customers ? numberFmt.format(totalPoints) : '—'}</strong>
        </div>
        <div className="summary-tile danger">
          <span>Cần lưu ý / Chặn COD</span>
          <strong>{customers ? numberFmt.format(flaggedCount) : '—'}</strong>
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

      {piiOpen && (
        <section className="card" style={{ marginBottom: 16 }}>
          <form onSubmit={runPiiLookup} style={{ display: 'grid', gap: 10 }}>
            <div className="panel-heading" style={{ marginBottom: 0 }}>
              <div>
                <h2>Tra cứu Khách hàng theo SĐT (Có kiểm toán PII)</h2>
                <p>Mọi lượt tra cứu SĐT đầy đủ đều được ghi nhận người tra và lý do vào Audit Log</p>
              </div>
              <button type="button" className="button sm subtle" onClick={() => setPiiOpen(false)}>
                Ẩn khung tra cứu
              </button>
            </div>
            <div className="cat-grid-2">
              <label className="cat-field">
                <span>Số điện thoại khách hàng *</span>
                <input
                  type="tel"
                  placeholder="VD: 0906500104"
                  value={piiPhone}
                  onChange={(e) => setPiiPhone(e.target.value)}
                  required
                />
              </label>
              <label className="cat-field">
                <span>Lý do tra cứu (ghi Audit Log) *</span>
                <input
                  type="text"
                  value={piiReason}
                  onChange={(e) => setPiiReason(e.target.value)}
                  required
                />
              </label>
            </div>
            <div>
              <button type="submit" className="button primary" disabled={piiBusy}>
                {piiBusy ? 'Đang tra cứu…' : 'Tra cứu SĐT'}
              </button>
            </div>
            {piiResult && (
              <div style={{ padding: 12, borderRadius: 10, background: 'var(--surface-subtle)', fontSize: 13 }}>
                <strong>Kết quả tra cứu:</strong>{' '}
                {Array.isArray(piiResult.items) && piiResult.items.length > 0
                  ? `Tìm thấy ${piiResult.items.length} hồ sơ khớp.`
                  : 'Không tìm thấy khách hàng nào trùng SĐT này.'}
              </div>
            )}
          </form>
        </section>
      )}

      <section className="card">
        <div className="list-toolbar">
          <div className="list-search-group">
            <input
              type="search"
              className="list-search-input"
              aria-label="Tìm khách hàng"
              placeholder="Tìm tên khách, thẻ (Mẹ bầu, Bé 0-6m...), ghi chú…"
              value={search}
              onChange={(e) => setSearch(e.target.value)}
            />
          </div>
          <div style={{ display: 'flex', gap: 8, flexWrap: 'wrap' }}>
            {canSearchPhone && (
              <button type="button" className="button subtle" onClick={() => setPiiOpen((v) => !v)}>
                Tra cứu SĐT (PII)
              </button>
            )}
            <button type="button" className="button subtle" onClick={refresh}>
              Làm mới
            </button>
            <button type="button" className="button primary" onClick={openCreate}>
              + Thêm khách hàng
            </button>
          </div>
        </div>

        {!customers && !loadError ? (
          <div className="skeleton-stack">
            <div className="skeleton-line" />
            <div className="skeleton-line" />
          </div>
        ) : filtered.length ? (
          <div className="table-scroll">
            <table>
              <thead>
                <tr>
                  <th scope="col">Khách hàng &amp; Thẻ</th>
                  <th scope="col">SĐT (ẩn PII)</th>
                  <th scope="col">Hạng &amp; Điểm</th>
                  <th scope="col" className="numeric">Đơn / Chi tiêu</th>
                  <th scope="col">Rủi ro</th>
                  <th scope="col">Thao tác</th>
                </tr>
              </thead>
              <tbody>
                {filtered.map((c) => {
                  const risk = riskLabelMap[c.risk_level] || { label: c.risk_level, tone: 'neutral' };
                  return (
                    <tr key={c.id} className="clickable-row" onClick={() => openEdit(c)}>
                      <td>
                        <strong>{c.full_name || 'Khách hàng Konni Mart'}</strong>
                        {Array.isArray(c.internal_tags) && c.internal_tags.length > 0 && (
                          <div style={{ display: 'flex', flexWrap: 'wrap', gap: 4, marginTop: 4 }}>
                            {c.internal_tags.map((tag) => (
                              <span key={tag} className="code-cell" style={{ fontSize: 11 }}>
                                {tag}
                              </span>
                            ))}
                          </div>
                        )}
                        {c.internal_note && (
                          <div>
                            <small style={{ color: 'var(--muted)' }}>{c.internal_note}</small>
                          </div>
                        )}
                      </td>
                      <td>
                        <span className="code-cell">{c.phone_masked}</span>
                      </td>
                      <td>
                        <strong>{c.tier_name}</strong>
                        <div>
                          <small style={{ color: 'var(--brand)', fontWeight: 700 }}>
                            {numberFmt.format(c.points_balance)} điểm
                          </small>
                        </div>
                      </td>
                      <td className="numeric">
                        <strong>{c.order_count} đơn</strong>
                        <div>
                          <small style={{ color: 'var(--muted)' }}>
                            {formatMoneyVnd(Number(c.lifetime_spent_vnd || 0))}
                          </small>
                        </div>
                      </td>
                      <td>
                        <span className={`status-pill ${risk.tone}`}>{risk.label}</span>
                      </td>
                      <td onClick={(e) => e.stopPropagation()} style={{ whiteSpace: 'nowrap' }}>
                        <button type="button" className="button sm subtle" onClick={() => openEdit(c)}>
                          Sửa
                        </button>{' '}
                        <button
                          type="button"
                          className="button sm primary"
                          onClick={() => {
                            setPtsErr('');
                            setPtsForm({ customer: c, pointsDelta: '10', reason: '' });
                          }}
                        >
                          Điểm +/-
                        </button>
                      </td>
                    </tr>
                  );
                })}
              </tbody>
            </table>
          </div>
        ) : (
          <div className="empty-state">Chưa có hồ sơ khách hàng nào khớp tìm kiếm.</div>
        )}
      </section>

      {/* Create / Edit Customer Drawer */}
      {form && (
        <>
          <button type="button" className="drawer-backdrop" aria-label="Đóng biểu mẫu khách hàng" onClick={() => setForm(null)} />
          <aside className="detail-drawer cat-drawer" aria-label="Hồ sơ khách hàng">
            <div className="drawer-header">
              <div>
                <small>{form.mode === 'create' ? 'Tạo hồ sơ khách hàng mua tại quầy / Zalo' : 'Chỉnh sửa hồ sơ khách hàng'}</small>
                <h2>{form.mode === 'create' ? 'Thêm khách hàng mới' : form.fullName}</h2>
              </div>
              <button type="button" className="button sm subtle" onClick={() => setForm(null)}>
                Đóng
              </button>
            </div>
            <form className="cat-drawer-form" onSubmit={submitCustomer}>
              <div className="cat-drawer-scroll">
                {formErr && <div className="alert-banner" role="alert">{formErr}</div>}

                <label className="cat-field">
                  <span>Họ và tên khách hàng *</span>
                  <input
                    type="text"
                    placeholder="VD: Chị Lan Anh"
                    value={form.fullName}
                    onChange={(e) => setForm((p) => (p ? { ...p, fullName: e.target.value } : p))}
                    required
                  />
                </label>

                {form.mode === 'create' && (
                  <label className="cat-field">
                    <span>Số điện thoại (tích điểm &amp; đồng bộ đơn)</span>
                    <input
                      type="tel"
                      placeholder="VD: 0906123456"
                      value={form.phone}
                      onChange={(e) => setForm((p) => (p ? { ...p, phone: e.target.value } : p))}
                    />
                  </label>
                )}

                <label className="cat-field">
                  <span>Phân loại rủi ro giao nhận</span>
                  <select
                    value={form.riskLevel}
                    onChange={(e) =>
                      setForm((p) => (p ? { ...p, riskLevel: e.target.value as CustomerFormState['riskLevel'] } : p))
                    }
                  >
                    <option value="normal">Bình thường</option>
                    <option value="watch">Cần lưu ý (gọi xác nhận trước khi giao)</option>
                    <option value="cod_blocked">Chặn đặt COD (yêu cầu chuyển khoản trước)</option>
                  </select>
                </label>

                <label className="cat-field">
                  <span>Thẻ phân loại (phân cách bằng dấu phẩy)</span>
                  <input
                    type="text"
                    placeholder="VD: Mẹ bầu, Bé 6-12m, Dùng Meiji số 0, Khách VIP"
                    value={form.internalTagsText}
                    onChange={(e) => setForm((p) => (p ? { ...p, internalTagsText: e.target.value } : p))}
                  />
                </label>

                <label className="cat-field">
                  <span>Ghi chú nội bộ CSKH</span>
                  <textarea
                    rows={3}
                    placeholder="Ghi chú thói quen mua sữa/bỉm, địa chỉ giao quen thuộc…"
                    value={form.internalNote}
                    onChange={(e) => setForm((p) => (p ? { ...p, internalNote: e.target.value } : p))}
                  />
                </label>
              </div>
              <div className="cat-drawer-footer">
                <button type="button" className="button subtle" onClick={() => setForm(null)}>
                  Hủy
                </button>
                <button type="submit" className="button primary" disabled={saving}>
                  {saving ? 'Đang lưu…' : form.mode === 'create' ? 'Tạo hồ sơ' : 'Lưu thay đổi'}
                </button>
              </div>
            </form>
          </aside>
        </>
      )}

      {/* Adjust Points Drawer */}
      {ptsForm && (
        <>
          <button type="button" className="drawer-backdrop" aria-label="Đóng biểu mẫu điều chỉnh điểm" onClick={() => setPtsForm(null)} />
          <aside className="detail-drawer cat-drawer" aria-label="Cộng trừ điểm thưởng">
            <div className="drawer-header">
              <div>
                <small>Sổ cái điểm thưởng (manual_adjust)</small>
                <h2>{ptsForm.customer.full_name}</h2>
              </div>
              <button type="button" className="button sm subtle" onClick={() => setPtsForm(null)}>
                Đóng
              </button>
            </div>
            <form className="cat-drawer-form" onSubmit={submitPoints}>
              <div className="cat-drawer-scroll">
                {ptsErr && <div className="alert-banner" role="alert">{ptsErr}</div>}

                <div className="cat-calc-box">
                  <span>Số dư điểm hiện tại:</span>
                  <strong>{numberFmt.format(ptsForm.customer.points_balance)} điểm</strong>
                </div>

                <label className="cat-field">
                  <span>Số điểm điều chỉnh (+ cộng / - trừ) *</span>
                  <input
                    type="number"
                    step={1}
                    value={ptsForm.pointsDelta}
                    onChange={(e) => setPtsForm((p) => (p ? { ...p, pointsDelta: e.target.value } : p))}
                    required
                  />
                </label>

                <label className="cat-field">
                  <span>Lý do cộng/trừ điểm (lưu vào Sổ cái &amp; Audit Log) *</span>
                  <input
                    type="text"
                    placeholder="VD: Tặng điểm khách mua Combo đi sinh tại cửa hàng"
                    value={ptsForm.reason}
                    onChange={(e) => setPtsForm((p) => (p ? { ...p, reason: e.target.value } : p))}
                    required
                  />
                </label>
              </div>
              <div className="cat-drawer-footer">
                <button type="button" className="button subtle" onClick={() => setPtsForm(null)}>
                  Hủy
                </button>
                <button type="submit" className="button primary" disabled={savingPts}>
                  {savingPts ? 'Đang cập nhật…' : 'Xác nhận điều chỉnh điểm'}
                </button>
              </div>
            </form>
          </aside>
        </>
      )}
    </>
  );
}
