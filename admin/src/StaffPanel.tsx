import React, { useCallback, useEffect, useState } from 'react';
import { formatAdminCell, formatRoleLabel } from './admin-format';
import './catalog.css';

interface StaffMember {
  id: string;
  email: string;
  phone?: string | null;
  full_name: string;
  is_owner: boolean;
  can_search_customer_phone: boolean;
  status: 'active' | 'locked' | 'disabled' | string;
  session_version: number;
  last_login_at?: string | null;
  created_at: string;
  roles: string[];
  active_sessions: number;
}

interface StaffFormState {
  mode: 'create' | 'edit';
  id: string;
  fullName: string;
  email: string;
  phone: string;
  password: string;
  roles: string[];
  canSearchCustomerPhone: boolean;
  status: 'active' | 'locked' | 'disabled';
}

const ROLE_OPTIONS: { code: string; label: string; hint: string }[] = [
  { code: 'branch_manager', label: 'Quản lý chi nhánh', hint: 'Điều hành đơn, kho, duyệt hoàn <= 500k' },
  { code: 'picker', label: 'Soạn hàng', hint: 'Nhặt hàng đúng size/số sữa theo lô Date FEFO' },
  { code: 'warehouse', label: 'Thủ kho', hint: 'Quản lý lô hạn dùng & sổ cái tồn kho' },
  { code: 'shipper', label: 'Giao nhận (Shipper)', hint: 'Nhận chuyến giao & thu tiền COD' },
  { code: 'cskh', label: 'Chăm sóc khách hàng', hint: 'Xử lý phiếu hỗ trợ, đổi trả & đánh giá' },
  { code: 'accountant', label: 'Kế toán & Đối soát', hint: 'Chốt ca COD, chi hoàn tiền & xem giao dịch' },
  { code: 'content_editor', label: 'Biên tập Mini App', hint: 'Sửa sản phẩm, trang chủ CMS & mã khuyến mại' },
  { code: 'owner', label: 'Chủ cửa hàng (Owner)', hint: 'Toàn quyền chuỗi & duyệt kép > 500k' },
];

const numberFmt = new Intl.NumberFormat('vi-VN');
const normalizeText = (text: string) =>
  text
    .toLocaleLowerCase('vi')
    .normalize('NFD')
    .replace(/\p{M}/gu, '')
    .replace(/đ/g, 'd');

export function StaffPanel({
  branch,
  token,
  isOwner = false,
  currentEmail = '',
  onExpired,
}: {
  branch: string;
  token: string;
  isOwner?: boolean;
  currentEmail?: string;
  onExpired?: () => void;
}) {
  const [staffList, setStaffList] = useState<StaffMember[]>();
  const [loadError, setLoadError] = useState('');
  const [revision, setRevision] = useState(0);
  const [search, setSearch] = useState('');
  const [toast, setToast] = useState<{ text: string; isError?: boolean } | null>(null);
  const [revokingId, setRevokingId] = useState<string | null>(null);

  const [form, setForm] = useState<StaffFormState | null>(null);
  const [saving, setSaving] = useState(false);
  const [formErr, setFormErr] = useState('');

  const refresh = useCallback(() => setRevision((v) => v + 1), []);

  useEffect(() => {
    if (!token) return;
    const controller = new AbortController();
    setLoadError('');

    fetch('/api/v1/admin/staff/workspace?branch_id=' + encodeURIComponent(branch), {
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
        if (!res.ok) {
          throw new Error(body.error?.message || 'Không tải được danh sách nhân sự.');
        }
        if (!controller.signal.aborted) {
          setStaffList(Array.isArray(body.staff) ? body.staff : []);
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
      id: '',
      fullName: '',
      email: '',
      phone: '',
      password: '',
      roles: ['picker'],
      canSearchCustomerPhone: false,
      status: 'active',
    });
  }

  function openEdit(member: StaffMember) {
    setFormErr('');
    setForm({
      mode: 'edit',
      id: member.id,
      fullName: member.full_name,
      email: member.email,
      phone: member.phone || '',
      password: '',
      roles: member.roles?.length ? [...member.roles] : member.is_owner ? ['owner'] : ['picker'],
      canSearchCustomerPhone: Boolean(member.can_search_customer_phone),
      status: (member.status === 'locked' || member.status === 'disabled'
        ? member.status
        : 'active') as 'active' | 'locked' | 'disabled',
    });
  }

  function toggleRole(roleCode: string) {
    setForm((prev) => {
      if (!prev) return prev;
      const exists = prev.roles.includes(roleCode);
      return {
        ...prev,
        roles: exists ? prev.roles.filter((r) => r !== roleCode) : [...prev.roles, roleCode],
      };
    });
  }

  async function submitForm(e: React.FormEvent) {
    e.preventDefault();
    if (!form || !token || saving) return;
    setSaving(true);
    setFormErr('');
    try {
      const res = await fetch(
        `/api/v1/admin/staff/upsert?branch_id=${encodeURIComponent(branch)}`,
        {
          method: 'POST',
          headers: {
            Authorization: 'Bearer ' + token,
            'Content-Type': 'application/json',
          },
          body: JSON.stringify({
            mode: form.mode,
            id: form.id || undefined,
            fullName: form.fullName.trim(),
            email: form.email.trim(),
            phone: form.phone.trim(),
            password: form.password,
            roles: form.roles,
            canSearchCustomerPhone: form.canSearchCustomerPhone,
            status: form.status,
          }),
        }
      );
      if (res.status === 401) {
        onExpired?.();
        return;
      }
      const body = await res.json().catch(() => ({}));
      if (!res.ok) throw new Error(body.error?.message || 'Chưa lưu được tài khoản nhân sự.');
      setToast({
        text:
          form.mode === 'create'
            ? `Đã cấp tài khoản cho "${form.fullName.trim()}".`
            : form.password
              ? `Đã cập nhật & đặt lại mật khẩu mới cho "${form.fullName.trim()}" (đã đăng xuất các phiên cũ).`
              : `Đã cập nhật quyền cho "${form.fullName.trim()}".`,
      });
      setForm(null);
      refresh();
    } catch (err) {
      setFormErr(err instanceof Error ? err.message : 'Lỗi cập nhật nhân sự.');
    } finally {
      setSaving(false);
    }
  }

  async function revokeSessions(member: StaffMember, lockAccount = false) {
    if (!token || revokingId) return;
    setRevokingId(member.id);
    setToast(null);
    try {
      const res = await fetch(
        `/api/v1/admin/staff/revoke-sessions?branch_id=${encodeURIComponent(branch)}`,
        {
          method: 'POST',
          headers: {
            Authorization: 'Bearer ' + token,
            'Content-Type': 'application/json',
          },
          body: JSON.stringify({ staffId: member.id, lockAccount }),
        }
      );
      if (res.status === 401) {
        onExpired?.();
        return;
      }
      const body = await res.json().catch(() => ({}));
      if (!res.ok) throw new Error(body.error?.message || 'Chưa thu hồi được phiên.');
      setToast({
        text: lockAccount
          ? `Đã khóa tài khoản "${member.full_name}" và thu hồi toàn bộ phiên đăng nhập.`
          : `Đã đăng xuất từ xa tất cả thiết bị của "${member.full_name}".`,
      });
      refresh();
    } catch (err) {
      setToast({
        text: err instanceof Error ? err.message : 'Lỗi thu hồi phiên.',
        isError: true,
      });
    } finally {
      setRevokingId(null);
    }
  }

  const list = staffList ?? [];
  const activeCount = list.filter((u) => u.status === 'active').length;
  const onlineSessions = list.reduce((s, u) => s + Number(u.active_sessions || 0), 0);
  const piiCount = list.filter((u) => u.can_search_customer_phone).length;

  const q = normalizeText(search.trim());
  const filtered = list.filter((u) => {
    if (!q) return true;
    return normalizeText(
      [u.full_name, u.email, u.phone, ...(u.roles ?? []).map(formatRoleLabel)].filter(Boolean).join(' ')
    ).includes(q);
  });

  const visibleRoleOptions = ROLE_OPTIONS.filter((r) => isOwner || r.code !== 'owner');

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

      <div className="summary-strip" aria-label="Tổng quan nhân sự">
        <div className="summary-tile">
          <span>Nhân sự chi nhánh</span>
          <strong>{staffList ? numberFmt.format(list.length) : '—'}</strong>
        </div>
        <div className="summary-tile emerald">
          <span>Đang hoạt động</span>
          <strong>{staffList ? numberFmt.format(activeCount) : '—'}</strong>
        </div>
        <div className="summary-tile amber">
          <span>Phiên đang mở</span>
          <strong>{staffList ? numberFmt.format(onlineSessions) : '—'}</strong>
        </div>
        <div className="summary-tile">
          <span>Được xem SĐT (PII)</span>
          <strong>{staffList ? numberFmt.format(piiCount) : '—'}</strong>
        </div>
      </div>

      <section className="card">
        <div className="list-toolbar">
          <div className="list-search-group">
            <input
              type="search"
              className="list-search-input"
              aria-label="Tìm nhân sự"
              placeholder="Tìm họ tên, email hoặc vai trò…"
              value={search}
              onChange={(e) => setSearch(e.target.value)}
            />
          </div>
          <div style={{ display: 'flex', gap: 8, flexWrap: 'wrap' }}>
            <button type="button" className="button subtle" onClick={refresh}>
              Làm mới
            </button>
            <button type="button" className="button primary" onClick={openCreate}>
              + Cấp tài khoản nhân viên
            </button>
          </div>
        </div>

        {loadError && (
          <div className="alert-banner" role="alert" style={{ marginTop: 12 }}>
            <span>{loadError}</span>
            <button type="button" className="button sm" onClick={refresh}>
              Thử lại
            </button>
          </div>
        )}

        {!staffList && !loadError && (
          <div className="skeleton-stack">
            <div className="skeleton-line" />
            <div className="skeleton-line" />
            <div className="skeleton-line" />
          </div>
        )}

        {staffList &&
          (filtered.length ? (
            <div className="table-scroll">
              <table>
                <thead>
                  <tr>
                    <th scope="col">Nhân sự</th>
                    <th scope="col">Vai trò chi nhánh</th>
                    <th scope="col">Tra SĐT khách</th>
                    <th scope="col">Phiên làm việc</th>
                    <th scope="col">Trạng thái</th>
                    <th scope="col">Thao tác</th>
                  </tr>
                </thead>
                <tbody>
                  {filtered.map((member) => {
                    const isSelf = member.email.toLowerCase() === currentEmail.toLowerCase();
                    const canEdit = isOwner || !member.is_owner;
                    return (
                      <tr
                        key={member.id}
                        className={canEdit ? 'clickable-row' : undefined}
                        onClick={() => canEdit && openEdit(member)}
                      >
                        <td>
                          <div className="cat-product-title">
                            {member.full_name}
                            {member.is_owner && (
                              <span className="status-pill brand" style={{ marginLeft: 8 }}>
                                Owner
                              </span>
                            )}
                            {isSelf && (
                              <span className="status-pill" style={{ marginLeft: 6 }}>
                                Bạn
                              </span>
                            )}
                          </div>
                          <div className="cat-product-sub">
                            <span className="code-cell">{member.email}</span>
                            {member.phone && <span>· {member.phone}</span>}
                          </div>
                        </td>
                        <td>
                          <div style={{ display: 'flex', flexWrap: 'wrap', gap: 5 }}>
                            {(member.roles?.length ? member.roles : member.is_owner ? ['owner'] : []).map(
                              (role) => (
                                <span key={role} className="status-pill">
                                  {formatRoleLabel(role)}
                                </span>
                              )
                            )}
                          </div>
                        </td>
                        <td>
                          <span
                            className={
                              member.can_search_customer_phone ? 'status-pill amber' : 'status-pill'
                            }
                          >
                            {member.can_search_customer_phone ? 'Được mở SĐT' : 'Bị ẩn SĐT'}
                          </span>
                        </td>
                        <td onClick={(e) => e.stopPropagation()}>
                          <div style={{ display: 'flex', alignItems: 'center', gap: 8 }}>
                            <span>{member.active_sessions} phiên</span>
                            {member.active_sessions > 0 && canEdit && !isSelf && (
                              <button
                                type="button"
                                className="button sm subtle"
                                disabled={revokingId === member.id}
                                onClick={() => void revokeSessions(member, false)}
                              >
                                Đăng xuất
                              </button>
                            )}
                          </div>
                        </td>
                        <td>
                          <span
                            className={
                              member.status === 'active'
                                ? 'status-pill emerald'
                                : 'status-pill danger'
                            }
                          >
                            {formatAdminCell('status', member.status)}
                          </span>
                        </td>
                        <td onClick={(e) => e.stopPropagation()}>
                          {canEdit ? (
                            <button
                              type="button"
                              className="button sm subtle"
                              onClick={() => openEdit(member)}
                            >
                              Sửa / Đổi MK
                            </button>
                          ) : (
                            <span style={{ fontSize: 12, color: 'var(--muted)' }}>Chỉ Owner sửa</span>
                          )}
                        </td>
                      </tr>
                    );
                  })}
                </tbody>
              </table>
            </div>
          ) : (
            <div className="empty-state">Không tìm thấy nhân sự nào khớp từ khóa.</div>
          ))}
      </section>

      {form && (
        <>
          <button
            type="button"
            className="drawer-backdrop"
            aria-label="Đóng biểu mẫu nhân sự"
            onClick={() => setForm(null)}
          />
          <aside
            className="detail-drawer cat-drawer"
            aria-label={form.mode === 'create' ? 'Cấp tài khoản nhân viên' : 'Sửa nhân sự'}
          >
            <div className="drawer-header">
              <div>
                <small>
                  {form.mode === 'create'
                    ? 'Cấp tài khoản đăng nhập Konni Mart Admin'
                    : `Cập nhật hồ sơ & mật khẩu · ${form.email}`}
                </small>
                <h2>
                  {form.mode === 'create'
                    ? 'Cấp tài khoản nhân viên'
                    : form.fullName || 'Sửa tài khoản'}
                </h2>
              </div>
              <button type="button" className="button sm subtle" onClick={() => setForm(null)}>
                Đóng
              </button>
            </div>

            <form className="cat-drawer-form" onSubmit={submitForm}>
              <div className="cat-drawer-scroll">
                <div className="cat-drawer-section">
                  <span className="cat-section-label">1. Thông tin &amp; Mật khẩu đăng nhập</span>
                  <label className="cat-field">
                    <span>Họ và tên nhân viên *</span>
                    <input
                      type="text"
                      placeholder="VD: Nguyễn Minh Anh"
                      value={form.fullName}
                      onChange={(e) =>
                        setForm((p) => (p ? { ...p, fullName: e.target.value } : p))
                      }
                      required
                    />
                  </label>

                  <div className="cat-grid-2">
                    <label className="cat-field">
                      <span>Email đăng nhập *</span>
                      <input
                        type="email"
                        placeholder="ten@konnimart.vn"
                        value={form.email}
                        onChange={(e) =>
                          setForm((p) => (p ? { ...p, email: e.target.value } : p))
                        }
                        required
                      />
                    </label>
                    <label className="cat-field">
                      <span>Số điện thoại</span>
                      <input
                        type="text"
                        placeholder="090..."
                        value={form.phone}
                        onChange={(e) =>
                          setForm((p) => (p ? { ...p, phone: e.target.value } : p))
                        }
                      />
                    </label>
                  </div>

                  <div className="cat-grid-2">
                    <label className="cat-field">
                      <span>
                        {form.mode === 'create'
                          ? 'Mật khẩu khởi tạo (tối thiểu 6 ký tự) *'
                          : 'Đặt lại mật khẩu mới (để trống nếu giữ nguyên)'}
                      </span>
                      <input
                        type="password"
                        minLength={form.mode === 'create' ? 6 : undefined}
                        placeholder={form.mode === 'create' ? 'Nhập mật khẩu…' : 'Nhập mật khẩu mới…'}
                        value={form.password}
                        onChange={(e) =>
                          setForm((p) => (p ? { ...p, password: e.target.value } : p))
                        }
                        required={form.mode === 'create'}
                      />
                    </label>

                    <label className="cat-field">
                      <span>Trạng thái tài khoản</span>
                      <select
                        value={form.status}
                        disabled={form.email.toLowerCase() === currentEmail.toLowerCase()}
                        onChange={(e) =>
                          setForm((p) =>
                            p
                              ? { ...p, status: e.target.value as 'active' | 'locked' | 'disabled' }
                              : p
                          )
                        }
                      >
                        <option value="active">Đang hoạt động</option>
                        <option value="locked">Tạm khóa tài khoản</option>
                        <option value="disabled">Ngưng sử dụng</option>
                      </select>
                    </label>
                  </div>
                </div>

                <div className="cat-drawer-section">
                  <span className="cat-section-label">2. Vai trò tại chi nhánh đang chọn</span>
                  <div style={{ display: 'grid', gap: 8 }}>
                    {visibleRoleOptions.map((r) => {
                      const checked = form.roles.includes(r.code);
                      return (
                        <label
                          key={r.code}
                          style={{
                            display: 'flex',
                            alignItems: 'flex-start',
                            gap: 10,
                            padding: '9px 11px',
                            borderRadius: 10,
                            border: checked ? '1px solid var(--brand)' : '1px solid var(--border)',
                            background: checked ? '#fdf3f5' : 'var(--surface-subtle)',
                            cursor: 'pointer',
                          }}
                        >
                          <input
                            type="checkbox"
                            style={{ marginTop: 3, accentColor: 'var(--brand)' }}
                            checked={checked}
                            onChange={() => toggleRole(r.code)}
                          />
                          <div>
                            <strong style={{ display: 'block', fontSize: 13 }}>{r.label}</strong>
                            <small style={{ color: 'var(--muted)', fontSize: 11.5 }}>{r.hint}</small>
                          </div>
                        </label>
                      );
                    })}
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
                    checked={form.canSearchCustomerPhone}
                    onChange={(e) =>
                      setForm((p) =>
                        p ? { ...p, canSearchCustomerPhone: e.target.checked } : p
                      )
                    }
                  />
                  <span>Cho phép mở xem SĐT khách (PII)</span>
                </label>

                <div style={{ display: 'flex', gap: 8 }}>
                  <button type="button" className="button subtle" onClick={() => setForm(null)}>
                    Hủy
                  </button>
                  <button type="submit" className="button primary" disabled={saving}>
                    {saving
                      ? 'Đang lưu…'
                      : form.mode === 'create'
                        ? 'Cấp tài khoản'
                        : 'Lưu thay đổi'}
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
