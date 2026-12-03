import React, { useCallback, useEffect, useState } from 'react';
import { formatAdminCell, formatMoneyVnd } from './admin-format';
import './catalog.css';

interface PendingCodShipment {
  shipment_id: string;
  order_id: string;
  shipper_staff_id?: string | null;
  shipper_name: string;
  shipper_phone: string;
  expected_vnd: number;
  completed_at: string;
  recipient_name: string;
}

interface CodReconciliationRow {
  id: string;
  shipper_name: string;
  expected_total_vnd: number;
  handed_over_total_vnd: number;
  variance_vnd: number;
  status: 'open' | 'variance_open' | 'closed' | string;
  note: string;
  created_at: string;
  closed_at?: string | null;
  shipment_count: number;
}

interface CodWorkspacePayload {
  pendingShipments: PendingCodShipment[];
  reconciliations: CodReconciliationRow[];
}

const numberFmt = new Intl.NumberFormat('vi-VN');

export function CodReconciliationPanel({
  branch,
  token,
  onExpired,
}: {
  branch: string;
  token: string;
  onExpired?: () => void;
}) {
  const [data, setData] = useState<CodWorkspacePayload>();
  const [loadError, setLoadError] = useState('');
  const [revision, setRevision] = useState(0);
  const [toast, setToast] = useState<{ text: string; isError?: boolean } | null>(null);

  // Reconcile Drawer State
  const [handoverShipper, setHandoverShipper] = useState<string | null>(null);
  const [selectedIds, setSelectedIds] = useState<string[]>([]);
  const [handedOverInput, setHandedOverInput] = useState('');
  const [reconcileNote, setReconcileNote] = useState('');
  const [submittingRec, setSubmittingRec] = useState(false);
  const [recErr, setRecErr] = useState('');

  // Resolve Variance Drawer
  const [resolvingRow, setResolvingRow] = useState<CodReconciliationRow | null>(null);
  const [resolveAmount, setResolveAmount] = useState('');
  const [resolveNote, setResolveNote] = useState('');
  const [submittingResolve, setSubmittingResolve] = useState(false);
  const [resolveErr, setResolveErr] = useState('');

  const refresh = useCallback(() => setRevision((v) => v + 1), []);

  useEffect(() => {
    if (!token) return;
    const controller = new AbortController();
    setLoadError('');

    fetch('/api/v1/admin/cod/workspace?branch_id=' + encodeURIComponent(branch), {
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
        if (!res.ok) throw new Error(body.error?.message || 'Không tải được dữ liệu đối soát COD.');
        if (!controller.signal.aborted) setData(body);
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
        setHandoverShipper(null);
        setResolvingRow(null);
      }
    }
    window.addEventListener('keydown', onKey);
    return () => window.removeEventListener('keydown', onKey);
  }, []);

  const pending = data?.pendingShipments ?? [];
  const recs = data?.reconciliations ?? [];

  const shipperGroups = new Map<string, PendingCodShipment[]>();
  for (const item of pending) {
    const key = item.shipper_name || 'Chưa rõ Shipper';
    const arr = shipperGroups.get(key) ?? [];
    arr.push(item);
    shipperGroups.set(key, arr);
  }

  function openHandoverDrawer(shipperName: string, items: PendingCodShipment[]) {
    const total = items.reduce((s, it) => s + Number(it.expected_vnd || 0), 0);
    setRecErr('');
    setHandoverShipper(shipperName);
    setSelectedIds(items.map((it) => it.shipment_id));
    setHandedOverInput(String(total));
    setReconcileNote('');
  }

  const drawerShipments = handoverShipper ? shipperGroups.get(handoverShipper) ?? [] : [];
  const drawerExpectedTotal = drawerShipments
    .filter((s) => selectedIds.includes(s.shipment_id))
    .reduce((sum, s) => sum + Number(s.expected_vnd || 0), 0);
  const drawerVariance = Number(handedOverInput || 0) - drawerExpectedTotal;

  async function submitReconciliation(e: React.FormEvent) {
    e.preventDefault();
    if (!handoverShipper || !token || submittingRec) return;
    setSubmittingRec(true);
    setRecErr('');
    try {
      const res = await fetch(
        `/api/v1/admin/cod/reconcile?branch_id=${encodeURIComponent(branch)}`,
        {
          method: 'POST',
          headers: {
            Authorization: 'Bearer ' + token,
            'Content-Type': 'application/json',
          },
          body: JSON.stringify({
            shipperName: handoverShipper,
            shipmentIds: selectedIds,
            handedOverTotalVnd: Number(handedOverInput || 0),
            note: reconcileNote.trim(),
          }),
        }
      );
      if (res.status === 401) {
        onExpired?.();
        return;
      }
      const body = await res.json().catch(() => ({}));
      if (!res.ok) throw new Error(body.error?.message || 'Chưa lập được biên bản COD.');
      setToast({
        text:
          body.status === 'closed'
            ? `Đã chốt ca COD ${body.id} (${handoverShipper}) — Thu đủ ${formatMoneyVnd(Number(body.handed_over_total_vnd))}.`
            : `Đã ghi nhận biên bản ${body.id} với chênh lệch ${formatMoneyVnd(Number(body.variance_vnd))}.`,
      });
      setHandoverShipper(null);
      refresh();
    } catch (err) {
      setRecErr(err instanceof Error ? err.message : 'Lỗi chốt ca COD.');
    } finally {
      setSubmittingRec(false);
    }
  }

  async function submitResolveVariance(e: React.FormEvent) {
    e.preventDefault();
    if (!resolvingRow || !token || submittingResolve) return;
    setSubmittingResolve(true);
    setResolveErr('');
    try {
      const res = await fetch(
        `/api/v1/admin/cod/resolve-variance?branch_id=${encodeURIComponent(branch)}`,
        {
          method: 'POST',
          headers: {
            Authorization: 'Bearer ' + token,
            'Content-Type': 'application/json',
          },
          body: JSON.stringify({
            reconciliationId: resolvingRow.id,
            handedOverTotalVnd: Number(resolveAmount || resolvingRow.handed_over_total_vnd),
            note: resolveNote.trim(),
          }),
        }
      );
      if (res.status === 401) {
        onExpired?.();
        return;
      }
      const body = await res.json().catch(() => ({}));
      if (!res.ok) throw new Error(body.error?.message || 'Chưa đóng được biên bản lệch.');
      setToast({ text: `Đã xử lý & đóng sổ biên bản COD ${resolvingRow.id}.` });
      setResolvingRow(null);
      refresh();
    } catch (err) {
      setResolveErr(err instanceof Error ? err.message : 'Lỗi xử lý chênh lệch.');
    } finally {
      setSubmittingResolve(false);
    }
  }

  const pendingCashTotal = pending.reduce((s, p) => s + Number(p.expected_vnd || 0), 0);
  const varianceOpenCount = recs.filter((r) => r.status === 'variance_open').length;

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

      <div className="summary-strip" aria-label="Tổng quan tiền mặt COD">
        <div className="summary-tile amber">
          <span>Đơn COD chờ nộp tiền</span>
          <strong>{data ? numberFmt.format(pending.length) : '—'}</strong>
        </div>
        <div className="summary-tile emerald">
          <span>Tiền mặt chờ Shipper nộp</span>
          <strong>{data ? formatMoneyVnd(pendingCashTotal) : '—'}</strong>
        </div>
        <div className="summary-tile">
          <span>Biên bản đã chốt</span>
          <strong>{data ? numberFmt.format(recs.length) : '—'}</strong>
        </div>
        <div className="summary-tile danger">
          <span>Ca đang lệch tiền</span>
          <strong>{data ? numberFmt.format(varianceOpenCount) : '—'}</strong>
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

      {/* Section 1: Pending Shipper Cash Handover */}
      <section className="card" style={{ marginBottom: 16 }}>
        <div className="panel-heading">
          <div>
            <h2>Tiền mặt COD Shipper chưa bàn giao</h2>
            <p>Tổng hợp các đơn COD đã giao hoàn tất nhưng chưa chốt biên bản thu tiền tại két</p>
          </div>
          <button type="button" className="button subtle" onClick={refresh}>
            Làm mới
          </button>
        </div>

        {!data && !loadError ? (
          <div className="skeleton-stack">
            <div className="skeleton-line" />
          </div>
        ) : shipperGroups.size > 0 ? (
          <div className="table-scroll">
            <table>
              <thead>
                <tr>
                  <th scope="col">Nhân viên giao hàng</th>
                  <th scope="col" className="numeric">
                    Số đơn COD
                  </th>
                  <th scope="col">Mã đơn chờ nộp</th>
                  <th scope="col" className="numeric">
                    Tổng COD phải nộp
                  </th>
                  <th scope="col">Thao tác</th>
                </tr>
              </thead>
              <tbody>
                {[...shipperGroups.entries()].map(([shipperName, items]) => {
                  const groupTotal = items.reduce((s, it) => s + Number(it.expected_vnd || 0), 0);
                  return (
                    <tr key={shipperName}>
                      <td>
                        <strong>{shipperName}</strong>
                        {items[0]?.shipper_phone && (
                          <div>
                            <small style={{ color: 'var(--muted)' }}>{items[0].shipper_phone}</small>
                          </div>
                        )}
                      </td>
                      <td className="numeric">
                        <strong>{items.length} đơn</strong>
                      </td>
                      <td style={{ maxWidth: 320 }}>
                        <div style={{ display: 'flex', flexWrap: 'wrap', gap: 5 }}>
                          {items.map((it) => (
                            <span key={it.shipment_id} className="code-cell">
                              {it.order_id}
                            </span>
                          ))}
                        </div>
                      </td>
                      <td className="numeric">
                        <strong style={{ color: 'var(--brand)' }}>{formatMoneyVnd(groupTotal)}</strong>
                      </td>
                      <td>
                        <button
                          type="button"
                          className="button sm primary"
                          onClick={() => openHandoverDrawer(shipperName, items)}
                        >
                          Chốt ca thu tiền
                        </button>
                      </td>
                    </tr>
                  );
                })}
              </tbody>
            </table>
          </div>
        ) : (
          <div className="empty-state">
            Tất cả đơn COD đã giao hoàn tất đều đã được bàn giao tiền mặt đầy đủ.
          </div>
        )}
      </section>

      {/* Section 2: COD Reconciliation History */}
      <section className="card">
        <div className="panel-heading">
          <div>
            <h2>Lịch sử Biên bản Đối soát COD</h2>
            <p>Theo dõi số tiền thực thu từ Shipper và xử lý các ca có chênh lệch tiền mặt</p>
          </div>
        </div>

        {recs.length ? (
          <div className="table-scroll">
            <table>
              <thead>
                <tr>
                  <th scope="col">Mã biên bản</th>
                  <th scope="col">Shipper</th>
                  <th scope="col" className="numeric">
                    Số đơn
                  </th>
                  <th scope="col" className="numeric">
                    Phải nộp
                  </th>
                  <th scope="col" className="numeric">
                    Thực nhận
                  </th>
                  <th scope="col" className="numeric">
                    Chênh lệch
                  </th>
                  <th scope="col">Trạng thái</th>
                  <th scope="col">Thao tác</th>
                </tr>
              </thead>
              <tbody>
                {recs.map((rec) => (
                  <tr key={rec.id}>
                    <td>
                      <span className="code-cell">{rec.id}</span>
                    </td>
                    <td>
                      <strong>{rec.shipper_name}</strong>
                      {rec.note && (
                        <div>
                          <small style={{ color: 'var(--muted)' }}>{rec.note}</small>
                        </div>
                      )}
                    </td>
                    <td className="numeric">{rec.shipment_count}</td>
                    <td className="numeric">{formatMoneyVnd(Number(rec.expected_total_vnd))}</td>
                    <td className="numeric">
                      <strong>{formatMoneyVnd(Number(rec.handed_over_total_vnd))}</strong>
                    </td>
                    <td className="numeric">
                      <span
                        style={{
                          fontWeight: 700,
                          color:
                            Number(rec.variance_vnd) === 0
                              ? 'var(--emerald)'
                              : 'var(--danger)',
                        }}
                      >
                        {formatMoneyVnd(Number(rec.variance_vnd || 0))}
                      </span>
                    </td>
                    <td>
                      <span
                        className={
                          rec.status === 'closed'
                            ? 'status-pill emerald'
                            : 'status-pill danger'
                        }
                      >
                        {formatAdminCell('status', rec.status)}
                      </span>
                    </td>
                    <td>
                      {rec.status === 'variance_open' ? (
                        <button
                          type="button"
                          className="button sm subtle"
                          onClick={() => {
                            setResolveErr('');
                            setResolvingRow(rec);
                            setResolveAmount(String(rec.expected_total_vnd));
                            setResolveNote('Shipper đã nộp bù phần chênh lệch');
                          }}
                        >
                          Xử lý &amp; Đóng ca
                        </button>
                      ) : (
                        <span style={{ fontSize: 12, color: 'var(--muted)' }}>Đã khóa ca</span>
                      )}
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        ) : (
          <div className="empty-state">Chưa phát sinh biên bản đối soát COD tại chi nhánh.</div>
        )}
      </section>

      {/* Handover Settlement Drawer */}
      {handoverShipper && (
        <>
          <button
            type="button"
            className="drawer-backdrop"
            aria-label="Đóng biểu mẫu chốt ca COD"
            onClick={() => setHandoverShipper(null)}
          />
          <aside className="detail-drawer cat-drawer" aria-label={'Chốt ca COD ' + handoverShipper}>
            <div className="drawer-header">
              <div>
                <small>Lập biên bản bàn giao tiền mặt COD</small>
                <h2>{handoverShipper}</h2>
              </div>
              <button
                type="button"
                className="button sm subtle"
                onClick={() => setHandoverShipper(null)}
              >
                Đóng
              </button>
            </div>

            <form className="cat-drawer-form" onSubmit={submitReconciliation}>
              <div className="cat-drawer-scroll">
                <div className="cat-drawer-section">
                  <span className="cat-section-label">1. Danh sách đơn hàng bàn giao tiền</span>
                  <div style={{ display: 'grid', gap: 8 }}>
                    {drawerShipments.map((s) => {
                      const checked = selectedIds.includes(s.shipment_id);
                      return (
                        <label
                          key={s.shipment_id}
                          style={{
                            display: 'flex',
                            alignItems: 'center',
                            justifyContent: 'space-between',
                            gap: 10,
                            padding: '9px 11px',
                            borderRadius: 10,
                            border: checked ? '1px solid var(--brand)' : '1px solid var(--border)',
                            background: checked ? '#fdf3f5' : 'var(--surface-subtle)',
                            cursor: 'pointer',
                          }}
                        >
                          <span style={{ display: 'flex', alignItems: 'center', gap: 9 }}>
                            <input
                              type="checkbox"
                              style={{ accentColor: 'var(--brand)' }}
                              checked={checked}
                              onChange={() =>
                                setSelectedIds((prev) =>
                                  prev.includes(s.shipment_id)
                                    ? prev.filter((id) => id !== s.shipment_id)
                                    : [...prev, s.shipment_id]
                                )
                              }
                            />
                            <span>
                              <strong style={{ display: 'block', fontSize: 13 }}>{s.order_id}</strong>
                              <small style={{ color: 'var(--muted)' }}>{s.recipient_name}</small>
                            </span>
                          </span>
                          <strong>{formatMoneyVnd(Number(s.expected_vnd || 0))}</strong>
                        </label>
                      );
                    })}
                  </div>
                </div>

                <div className="cat-drawer-section">
                  <span className="cat-section-label">2. Kiểm đếm tiền mặt thực nhận</span>
                  <div className="cat-calc-box">
                    <span>Tổng tiền COD phải nộp ({selectedIds.length} đơn):</span>
                    <strong>{formatMoneyVnd(drawerExpectedTotal)}</strong>
                  </div>

                  <label className="cat-field">
                    <span>Số tiền mặt thực nhận tại két (VND) *</span>
                    <input
                      type="number"
                      min={0}
                      step={1000}
                      value={handedOverInput}
                      onChange={(e) => setHandedOverInput(e.target.value)}
                      required
                    />
                    <small style={{ color: drawerVariance === 0 ? 'var(--emerald)' : 'var(--danger)', fontWeight: 600 }}>
                      {drawerVariance === 0
                        ? 'Khớp 100% — Biên bản sẽ tự động khóa sổ ngay.'
                        : `Chênh lệch: ${formatMoneyVnd(drawerVariance)} (Sẽ mở trạng thái Cần xử lý chênh lệch)`}
                    </small>
                  </label>

                  <label className="cat-field">
                    <span>Ghi chú bàn giao</span>
                    <input
                      type="text"
                      placeholder="VD: Thu đủ tiền mặt cuối ca chiều"
                      value={reconcileNote}
                      onChange={(e) => setReconcileNote(e.target.value)}
                    />
                  </label>
                </div>

                {recErr && (
                  <div className="alert-banner" role="alert">
                    <span>{recErr}</span>
                  </div>
                )}
              </div>

              <div className="cat-drawer-footer">
                <span style={{ fontSize: 12, color: 'var(--muted)' }}>
                  Cập nhật trạng thái COD trên từng đơn
                </span>
                <div style={{ display: 'flex', gap: 8 }}>
                  <button
                    type="button"
                    className="button subtle"
                    onClick={() => setHandoverShipper(null)}
                  >
                    Hủy
                  </button>
                  <button
                    type="submit"
                    className="button primary"
                    disabled={submittingRec || selectedIds.length === 0}
                  >
                    {submittingRec ? 'Đang chốt…' : 'Xác nhận chốt ca COD'}
                  </button>
                </div>
              </div>
            </form>
          </aside>
        </>
      )}

      {/* Resolve Variance Drawer */}
      {resolvingRow && (
        <>
          <button
            type="button"
            className="drawer-backdrop"
            aria-label="Đóng xử lý chênh lệch COD"
            onClick={() => setResolvingRow(null)}
          />
          <aside className="detail-drawer cat-drawer" aria-label={'Xử lý chênh lệch ' + resolvingRow.id}>
            <div className="drawer-header">
              <div>
                <small>Xử lý chênh lệch biên bản {resolvingRow.id}</small>
                <h2>{resolvingRow.shipper_name}</h2>
              </div>
              <button
                type="button"
                className="button sm subtle"
                onClick={() => setResolvingRow(null)}
              >
                Đóng
              </button>
            </div>

            <form className="cat-drawer-form" onSubmit={submitResolveVariance}>
              <div className="cat-drawer-scroll">
                <div className="cat-drawer-section">
                  <div className="cat-calc-box">
                    <span>Phải nộp / Đã nộp trước đó:</span>
                    <strong>
                      {formatMoneyVnd(Number(resolvingRow.expected_total_vnd))} /{' '}
                      {formatMoneyVnd(Number(resolvingRow.handed_over_total_vnd))}
                    </strong>
                  </div>
                  <label className="cat-field">
                    <span>Tổng số tiền thực nhận sau đối soát lại (VND) *</span>
                    <input
                      type="number"
                      min={0}
                      step={1000}
                      value={resolveAmount}
                      onChange={(e) => setResolveAmount(e.target.value)}
                      required
                    />
                  </label>
                  <label className="cat-field">
                    <span>Lý do / Kết luận xử lý chênh lệch *</span>
                    <input
                      type="text"
                      value={resolveNote}
                      onChange={(e) => setResolveNote(e.target.value)}
                      required
                    />
                  </label>
                </div>
                {resolveErr && (
                  <div className="alert-banner" role="alert">
                    <span>{resolveErr}</span>
                  </div>
                )}
              </div>

              <div className="cat-drawer-footer">
                <span />
                <div style={{ display: 'flex', gap: 8 }}>
                  <button
                    type="button"
                    className="button subtle"
                    onClick={() => setResolvingRow(null)}
                  >
                    Hủy
                  </button>
                  <button type="submit" className="button primary" disabled={submittingResolve}>
                    {submittingResolve ? 'Đang đóng ca…' : 'Đóng ca đối soát'}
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
