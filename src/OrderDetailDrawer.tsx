import React, { useCallback, useEffect, useState } from 'react';
import { formatAdminCell, formatMoneyVnd, getStatusTone } from './admin-format';

export interface StaffOption {
  id: string;
  full_name: string;
  role: string;
}

interface DossierItem {
  id: string;
  line_no: number;
  product_id: string;
  sku_snapshot: string;
  product_name_snapshot: string;
  unit_label_snapshot: string;
  image_url_snapshot: string;
  sale_mode: 'unit' | 'weight';
  storage_mode: 'ambient' | 'chilled' | 'frozen';
  is_must_have: boolean;
  ordered_qty: number;
  ordered_grams: number | null;
  agreed_unit_price_vnd: number;
  agreed_price_per_kg_vnd: number | null;
  agreed_line_total_vnd: number;
  fulfilled_qty: number;
  fulfilled_grams: number | null;
  fulfilled_line_total_vnd: number;
  shortage_qty: number;
  shortage_resolution: string;
  line_status: string;
  picks?: { batch_code?: string; picked_qty: number; picked_grams?: number | null }[];
}

interface DossierResponse {
  order: Record<string, unknown>;
  items: DossierItem[];
  history: Record<string, unknown>[];
  confirmations: Record<string, unknown>[];
  cancelRequests: Record<string, unknown>[];
  shipments: Record<string, unknown>[];
  payments: Record<string, unknown>[];
  tickets: Record<string, unknown>[];
  returns: Record<string, unknown>[];
}

const oosLabelMap: Record<string, string> = {
  remove_item: 'Tự động bỏ món hết & trừ tiền',
  substitute_preapproved: 'Đổi sang sản phẩm tương đương đã chọn',
  ask_me: 'Gửi xác nhận / Gọi hỏi khách trước khi đổi',
};

const storageLabelMap: Record<string, string> = {
  ambient: 'Nhiệt độ thường',
  chilled: 'Bảo quản mát (0–4°C)',
  frozen: 'Đông lạnh (-18°C)',
};

const dtFmt = new Intl.DateTimeFormat('vi-VN', {
  timeZone: 'Asia/Ho_Chi_Minh',
  day: '2-digit',
  month: '2-digit',
  year: 'numeric',
  hour: '2-digit',
  minute: '2-digit',
});

function fmtTime(val: unknown): string {
  if (!val) return '—';
  const d = new Date(String(val));
  return Number.isNaN(d.getTime()) ? String(val) : dtFmt.format(d);
}

function escapeHtml(raw: unknown): string {
  return String(raw ?? '')
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;');
}

export function printOrderSlip(dossier: DossierResponse, revealedPhone?: string) {
  const o = dossier.order;
  const win = window.open('', '_blank', 'width=760,height=860');
  if (!win) return;

  const codDue =
    o.payment_status === 'paid'
      ? 0
      : Math.max(Number(o.collect_more_due_vnd ?? o.final_payable_vnd ?? 0), 0);

  const rowsHtml = dossier.items
    .map((it, idx) => {
      const qtyText =
        it.sale_mode === 'weight'
          ? `${it.fulfilled_grams ?? it.ordered_grams ?? 0}g (Đặt ${it.ordered_grams ?? 0}g)`
          : `${it.fulfilled_qty}/${it.ordered_qty} ${it.unit_label_snapshot}`;
      return `<tr>
        <td>${idx + 1}</td>
        <td><strong>${escapeHtml(it.product_name_snapshot)}</strong><br/><small>${escapeHtml(it.sku_snapshot)} · ${escapeHtml(storageLabelMap[it.storage_mode] || it.storage_mode)}</small></td>
        <td style="text-align:center">${escapeHtml(qtyText)}</td>
        <td style="text-align:right">${escapeHtml(formatMoneyVnd(it.fulfilled_line_total_vnd))}</td>
      </tr>`;
    })
    .join('');

  win.document.write(`<!doctype html>
<html lang="vi">
<head>
  <meta charset="utf-8" />
  <title>Phiếu Đơn Hàng ${escapeHtml(o.id)}</title>
  <style>
    body { font-family: system-ui, -apple-system, sans-serif; color: #1c1917; padding: 20px; max-width: 680px; margin: 0 auto; font-size: 13px; }
    .head { display: flex; justify-content: space-between; border-bottom: 2px solid #1c1917; padding-bottom: 10px; margin-bottom: 12px; }
    h1 { margin: 0; font-size: 20px; }
    .box { border: 1px solid #d6d3d1; border-radius: 8px; padding: 10px 12px; margin-bottom: 12px; }
    .note { background: #fef9c3; border: 1px solid #facc15; padding: 8px 10px; border-radius: 6px; margin-bottom: 12px; font-weight: 600; }
    table { width: 100%; border-collapse: collapse; margin-bottom: 12px; }
    th, td { border-bottom: 1px solid #e7e5e4; padding: 7px 6px; text-align: left; vertical-align: top; }
    th { background: #f5f5f4; font-size: 11px; text-transform: uppercase; }
    .totals { margin-left: auto; width: 280px; }
    .totals div { display: flex; justify-content: space-between; padding: 3px 0; }
    .cod { font-size: 16px; font-weight: 800; border-top: 2px solid #1c1917; padding-top: 6px; margin-top: 4px; }
    .signs { display: grid; grid-template-columns: 1fr 1fr 1fr; text-align: center; margin-top: 26px; font-size: 12px; }
  </style>
</head>
<body>
  <div class="head">
    <div>
      <h1>KONNI MART — PHIẾU SOẠN & GIAO HÀNG</h1>
      <div>Chi nhánh: <strong>${escapeHtml(o.branch_name || o.branch_id)}</strong> · ĐT: ${escapeHtml(o.branch_hotline || '')}</div>
    </div>
    <div style="text-align:right">
      <div style="font-size:17px;font-weight:800">${escapeHtml(o.id)}</div>
      <div>Đặt lúc: ${escapeHtml(fmtTime(o.created_at))}</div>
    </div>
  </div>
  <div class="box">
    <div><strong>Người nhận:</strong> ${escapeHtml(o.recipient_name)} — <strong>SĐT:</strong> ${escapeHtml(revealedPhone || o.recipient_phone_masked)}</div>
    <div><strong>Hình thức:</strong> ${o.fulfillment_method === 'counter_pickup' ? 'Nhận tại cửa hàng' : 'Giao tận nơi'} · <strong>Địa chỉ:</strong> ${escapeHtml(o.delivery_address)}</div>
    <div><strong>Xử lý hết hàng:</strong> ${escapeHtml(oosLabelMap[String(o.default_oos_action)] || o.default_oos_action)}</div>
  </div>
  ${o.delivery_note ? `<div class="note">GHI CHÚ KHÁCH HÀNG: ${escapeHtml(o.delivery_note)}</div>` : ''}
  <table>
    <thead><tr><th>#</th><th>Sản phẩm / Bảo quản</th><th style="text-align:center">Thực giao</th><th style="text-align:right">Thành tiền</th></tr></thead>
    <tbody>${rowsHtml}</tbody>
  </table>
  <div class="totals">
    <div><span>Tạm tính thực giao:</span><strong>${escapeHtml(formatMoneyVnd(Number(o.fulfilled_subtotal_vnd || 0)))}</strong></div>
    <div><span>Giảm giá / Điểm thưởng:</span><strong>-${escapeHtml(formatMoneyVnd(Number(o.final_discount_vnd || 0) + Number(o.final_points_discount_vnd || 0)))}</strong></div>
    <div><span>Phí giao hàng:</span><strong>${escapeHtml(formatMoneyVnd(Number(o.final_shipping_vnd || 0)))}</strong></div>
    <div><span>Tổng giá trị đơn:</span><strong>${escapeHtml(formatMoneyVnd(Number(o.final_payable_vnd || 0)))}</strong></div>
    <div><span>Đã thanh toán trước:</span><strong>${escapeHtml(formatMoneyVnd(Number(o.paid_total_vnd || 0) - Number(o.refunded_total_vnd || 0)))}</strong></div>
    <div class="cod"><span>CẦN THU COD:</span><span>${escapeHtml(formatMoneyVnd(codDue))}</span></div>
  </div>
  <div class="signs">
    <div><strong>Nhân viên soạn</strong><br/><br/><br/>${escapeHtml(o.picker_name || '................')}</div>
    <div><strong>Nhân viên giao</strong><br/><br/><br/>${escapeHtml(o.shipper_name || '................')}</div>
    <div><strong>Khách hàng nhận</strong><br/><br/><br/>................</div>
  </div>
  <script>window.onload = () => { window.print(); };</script>
</body>
</html>`);
  win.document.close();
}

export function OrderDetailDrawer({
  orderId,
  branch,
  token,
  staffOptions,
  onClose,
  onMutated,
  onExpired,
  onOpenModule,
}: {
  orderId: string;
  branch: string;
  token: string;
  staffOptions: StaffOption[];
  onClose: () => void;
  onMutated: () => void;
  onExpired: () => void;
  onOpenModule?: (page: string) => void;
}) {
  const [dossier, setDossier] = useState<DossierResponse | null>(null);
  const [loading, setLoading] = useState(true);
  const [err, setErr] = useState('');
  const [feedback, setFeedback] = useState('');
  const [busy, setBusy] = useState(false);

  // PII Reveal State
  const [revealedPhone, setRevealedPhone] = useState('');
  const [piiPromptOpen, setPiiPromptOpen] = useState(false);
  const [piiReason, setPiiReason] = useState('Liên hệ xác nhận giao hàng / thiếu món');

  // Inline Weighing State
  const [weighDrafts, setWeighDrafts] = useState<Record<string, string>>({});

  // Dispatch / Cancel / Failed Modals inside Drawer
  const [selectedShipper, setSelectedShipper] = useState('');
  const [cancelPanelOpen, setCancelPanelOpen] = useState(false);
  const [cancelReason, setCancelReason] = useState('Khách hàng liên hệ nhờ hủy đơn');
  const [failPanelOpen, setFailPanelOpen] = useState(false);
  const [failOutcome, setFailOutcome] = useState('no_answer');
  const [failNote, setFailNote] = useState('Gọi 3 cuộc khách chưa nghe máy');

  const loadDossier = useCallback(async () => {
    setLoading(true);
    setErr('');
    try {
      const res = await fetch(
        `/api/v1/admin/oms/orders/${encodeURIComponent(orderId)}?branch_id=${encodeURIComponent(branch)}`,
        { headers: { Authorization: 'Bearer ' + token } }
      );
      if (res.status === 401) {
        onExpired();
        return;
      }
      const body = await res.json().catch(() => ({}));
      if (!res.ok) {
        setErr(body?.error?.message || 'Không tải được hồ sơ chi tiết đơn hàng.');
        setLoading(false);
        return;
      }
      setDossier(body as DossierResponse);
      const drafts: Record<string, string> = {};
      for (const it of (body.items || []) as DossierItem[]) {
        drafts[it.id] =
          it.sale_mode === 'weight'
            ? String(it.fulfilled_grams ?? it.ordered_grams ?? '')
            : String(it.fulfilled_qty ?? it.ordered_qty ?? '');
      }
      setWeighDrafts(drafts);
    } catch {
      setErr('Mất kết nối tới máy chủ quản trị.');
    } finally {
      setLoading(false);
    }
  }, [orderId, branch, token, onExpired]);

  useEffect(() => {
    setRevealedPhone('');
    setPiiPromptOpen(false);
    setFeedback('');
    setCancelPanelOpen(false);
    setFailPanelOpen(false);
    void loadDossier();
  }, [loadDossier]);

  async function callOrderApi(path: string, payload: Record<string, unknown>, successMsg: string) {
    if (!dossier) return;
    const effBranch = branch === 'all' ? String(dossier.order.branch_id) : branch;
    setBusy(true);
    setErr('');
    setFeedback('');
    try {
      const res = await fetch(`${path}?branch_id=${encodeURIComponent(effBranch)}`, {
        method: 'POST',
        headers: {
          Authorization: 'Bearer ' + token,
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({
          expectedVersion: dossier.order.version,
          ...payload,
        }),
      });
      if (res.status === 401) {
        onExpired();
        return;
      }
      const body = await res.json().catch(() => ({}));
      if (!res.ok) {
        setErr(body?.error?.message || 'Không thể thực hiện thao tác trên đơn hàng.');
        if (res.status === 409) void loadDossier();
        return;
      }
      setFeedback(body?.message || successMsg);
      await loadDossier();
      onMutated();
    } catch {
      setErr('Lỗi kết nối khi cập nhật đơn hàng.');
    } finally {
      setBusy(false);
    }
  }

  async function handleRevealPhone() {
    if (!dossier) return;
    setBusy(true);
    setErr('');
    try {
      const effBranch = branch === 'all' ? String(dossier.order.branch_id) : branch;
      const res = await fetch(
        `/api/v1/admin/oms/orders/${encodeURIComponent(orderId)}/reveal-phone?branch_id=${encodeURIComponent(effBranch)}`,
        {
          method: 'POST',
          headers: { Authorization: 'Bearer ' + token, 'Content-Type': 'application/json' },
          body: JSON.stringify({ reason: piiReason }),
        }
      );
      const body = await res.json().catch(() => ({}));
      if (!res.ok) {
        setErr(body?.error?.message || 'Không thể mở khóa SĐT.');
        return;
      }
      setRevealedPhone(String(body.recipientPhone || ''));
      setPiiPromptOpen(false);
      setFeedback('Đã mở khóa SĐT người nhận và ghi lưu vào Nhật ký kiểm toán (Audit Log).');
    } finally {
      setBusy(false);
    }
  }

  const o = dossier?.order;
  const orderStatus = String(o?.order_status || '');
  const fulStatus = String(o?.fulfillment_status || '');
  const payStatus = String(o?.payment_status || '');
  const canEditPicking =
    ['pending', 'confirmed'].includes(orderStatus) &&
    ['unassigned', 'picking', 'awaiting_customer'].includes(fulStatus);

  const shippers = staffOptions.filter((s) => ['shipper', 'warehouse', 'branch_manager'].includes(s.role));

  return (
    <>
      <button
        type="button"
        className="drawer-backdrop"
        aria-label="Đóng hồ sơ đơn hàng"
        onClick={onClose}
      />
      <aside className="oms-drawer" aria-label={`Hồ sơ đơn hàng ${orderId}`}>
        <div className="oms-drawer-head">
          <div className="oms-drawer-toprow">
            <div>
              <div className="oms-drawer-title">
                <h2>{orderId}</h2>
                {o && (
                  <>
                    <span className={`status-pill ${getStatusTone('order_status', o.order_status) || 'neutral'}`}>
                      {formatAdminCell('order_status', o.order_status)}
                    </span>
                    <span className={`status-pill ${getStatusTone('fulfillment_status', o.fulfillment_status) || 'neutral'}`}>
                      {formatAdminCell('fulfillment_status', o.fulfillment_status)}
                    </span>
                    <span className={`status-pill ${getStatusTone('payment_status', o.payment_status) || 'neutral'}`}>
                      {formatAdminCell('payment_status', o.payment_status)}
                    </span>
                  </>
                )}
              </div>
              {o && (
                <small style={{ color: 'var(--muted)', display: 'block', marginTop: 4 }}>
                  Đặt lúc {fmtTime(o.created_at)} · Chi nhánh: <strong>{String(o.branch_name || o.branch_id)}</strong> · Phiên bản #{String(o.version)}
                </small>
              )}
            </div>

            <div style={{ display: 'flex', gap: 6 }}>
              {dossier && (
                <button
                  type="button"
                  className="oms-btn sm"
                  onClick={() => printOrderSlip(dossier, revealedPhone)}
                >
                  In phiếu đơn
                </button>
              )}
              <button type="button" className="oms-btn sm" onClick={onClose}>
                Đóng
              </button>
            </div>
          </div>

          {/* Contextual Operational Action Bar */}
          {o && !['cancelled', 'completed'].includes(orderStatus) && (
            <div className="oms-drawer-bar">
              <div style={{ display: 'flex', gap: 6, flexWrap: 'wrap', alignItems: 'center' }}>
                {orderStatus === 'pending' && fulStatus === 'unassigned' && (
                  <button
                    type="button"
                    className="oms-btn sm primary"
                    disabled={busy}
                    onClick={() =>
                      void callOrderApi(
                        `/api/v1/admin/orders/${encodeURIComponent(orderId)}/claim`,
                        {},
                        'Đã tiếp nhận đơn hàng thành công.'
                      )
                    }
                  >
                    Nhận đơn ngay
                  </button>
                )}

                {orderStatus === 'confirmed' && fulStatus === 'unassigned' && (
                  <button
                    type="button"
                    className="oms-btn sm primary"
                    disabled={busy}
                    onClick={() =>
                      void callOrderApi(
                        `/api/v1/admin/orders/${encodeURIComponent(orderId)}/start-picking`,
                        {},
                        'Đã chuyển đơn sang trạng thái Đang soạn hàng.'
                      )
                    }
                  >
                    Bắt đầu soạn kệ
                  </button>
                )}

                {orderStatus === 'confirmed' && ['picking', 'unassigned'].includes(fulStatus) && (
                  <button
                    type="button"
                    className="oms-btn sm primary"
                    disabled={busy}
                    onClick={() =>
                      void callOrderApi(
                        `/api/v1/admin/orders/${encodeURIComponent(orderId)}/pack`,
                        {},
                        'Đã đóng gói và niêm phong túi hàng.'
                      )
                    }
                  >
                    Xác nhận Đóng gói xong
                  </button>
                )}

                {orderStatus === 'confirmed' && fulStatus === 'packed' && (
                  <>
                    {shippers.length > 0 && (
                      <select
                        aria-label="Chọn nhân viên giao hàng"
                        value={selectedShipper}
                        onChange={(e) => setSelectedShipper(e.target.value)}
                        style={{ minHeight: 32, fontSize: 12, borderRadius: 8 }}
                      >
                        <option value="">-- Giao cho Shipper --</option>
                        {shippers.map((s) => (
                          <option key={s.id} value={s.full_name}>
                            {s.full_name}
                          </option>
                        ))}
                      </select>
                    )}
                    <button
                      type="button"
                      className="oms-btn sm primary"
                      disabled={busy}
                      onClick={() =>
                        void callOrderApi(
                          `/api/v1/admin/orders/${encodeURIComponent(orderId)}/dispatch`,
                          selectedShipper ? { shipperName: selectedShipper } : {},
                          'Đã trừ kho trung tâm và bàn giao xuất giao.'
                        )
                      }
                    >
                      Xuất giao Shipper
                    </button>
                  </>
                )}

                {orderStatus === 'confirmed' && ['out_for_delivery', 'delivery_failed'].includes(fulStatus) && (
                  <>
                    <button
                      type="button"
                      className="oms-btn sm primary"
                      disabled={busy}
                      onClick={() =>
                        void callOrderApi(
                          `/api/v1/admin/orders/${encodeURIComponent(orderId)}/complete`,
                          {},
                          'Đã hoàn tất giao hàng, hạch toán doanh thu và cộng điểm hội viên.'
                        )
                      }
                    >
                      Hoàn tất &amp; Thu tiền
                    </button>
                    {fulStatus === 'out_for_delivery' && (
                      <button
                        type="button"
                        className="oms-btn sm"
                        disabled={busy}
                        onClick={() => setFailPanelOpen((v) => !v)}
                      >
                        Báo giao thất bại
                      </button>
                    )}
                  </>
                )}
              </div>

              {orderStatus !== 'cancel_requested' && (
                <button
                  type="button"
                  className="oms-btn sm danger-soft"
                  disabled={busy}
                  onClick={() => setCancelPanelOpen((v) => !v)}
                >
                  Hủy đơn &amp; Hoàn tồn
                </button>
              )}
            </div>
          )}
        </div>

        <div className="oms-drawer-body">
          {err && (
            <div className="alert-banner" role="alert">
              <span>{err}</span>
            </div>
          )}
          {feedback && (
            <div
              role="status"
              style={{
                padding: '10px 14px',
                borderRadius: 12,
                background: 'var(--emerald-soft)',
                border: '1px solid var(--emerald-border)',
                color: 'var(--emerald)',
                fontSize: 12.5,
                fontWeight: 600,
              }}
            >
              {feedback}
            </div>
          )}

          {/* Customer Cancel Request Decision Banner */}
          {o && orderStatus === 'cancel_requested' && (
            <div className="oms-section-card" style={{ borderColor: '#fecaca', background: '#fff5f5' }}>
              <div className="oms-section-title" style={{ color: 'var(--danger)' }}>
                <span>Khách hàng gửi yêu cầu hủy đơn khi đang xử lý</span>
              </div>
              <p style={{ fontSize: 12.5, color: 'var(--ink-2)' }}>
                Lý do khách gửi:{' '}
                <strong>
                  {String(dossier?.cancelRequests?.[0]?.requested_reason || 'Khách yêu cầu hủy trên ứng dụng')}
                </strong>
              </p>
              <div style={{ display: 'flex', gap: 8, flexWrap: 'wrap' }}>
                <button
                  type="button"
                  className="oms-btn sm primary"
                  disabled={busy}
                  onClick={() =>
                    void callOrderApi(
                      `/api/v1/admin/oms/orders/${encodeURIComponent(orderId)}/handle-cancel-request`,
                      { decision: 'approve', note: 'Chấp thuận yêu cầu hủy của khách và hoàn tồn kho' },
                      'Đã chấp thuận hủy đơn và giải phóng tồn kho.'
                    )
                  }
                >
                  Chấp thuận Hủy &amp; Hoàn tồn
                </button>
                <button
                  type="button"
                  className="oms-btn sm"
                  disabled={busy}
                  onClick={() =>
                    void callOrderApi(
                      `/api/v1/admin/oms/orders/${encodeURIComponent(orderId)}/handle-cancel-request`,
                      { decision: 'reject', note: 'Hàng tươi đã cắt/đóng gói, khách đồng ý nhận tiếp' },
                      'Đã từ chối yêu cầu hủy — tiếp tục luồng giao đơn.'
                    )
                  }
                >
                  Từ chối hủy · Tiếp tục giao
                </button>
              </div>
            </div>
          )}

          {/* Staff Cancel Form */}
          {cancelPanelOpen && (
            <div className="oms-section-card" style={{ borderColor: 'var(--danger-border)' }}>
              <div className="oms-section-title" style={{ color: 'var(--danger)' }}>
                <span>Xác nhận hủy đơn hàng &amp; hoàn trả tồn kho / khung giờ</span>
              </div>
              <select
                aria-label="Chọn lý do hủy đơn"
                value={cancelReason}
                onChange={(e) => setCancelReason(e.target.value)}
              >
                <option value="Khách hàng liên hệ nhờ hủy đơn">Khách hàng liên hệ nhờ hủy đơn</option>
                <option value="Hết hàng tươi sống trong ngày, khách không đổi món">Hết hàng tươi sống trong ngày, khách không đổi món</option>
                <option value="Không liên hệ được người nhận sau 3 lần gọi">Không liên hệ được người nhận sau 3 lần gọi</option>
                <option value="Địa chỉ nằm ngoài phạm vi phục vụ hàng lạnh">Địa chỉ nằm ngoài phạm vi phục vụ hàng lạnh</option>
              </select>
              <div style={{ display: 'flex', gap: 8 }}>
                <button
                  type="button"
                  className="oms-btn sm danger-soft"
                  disabled={busy}
                  onClick={() => {
                    setCancelPanelOpen(false);
                    void callOrderApi(
                      `/api/v1/admin/orders/${encodeURIComponent(orderId)}/cancel`,
                      { reason: cancelReason },
                      'Đã hủy đơn hàng và hoàn trả tồn kho giữ chỗ.'
                    );
                  }}
                >
                  Xác nhận hủy đơn
                </button>
                <button type="button" className="oms-btn sm" onClick={() => setCancelPanelOpen(false)}>
                  Đóng
                </button>
              </div>
            </div>
          )}

          {/* Delivery Failed Recorder */}
          {failPanelOpen && (
            <div className="oms-section-card">
              <div className="oms-section-title">Ghi nhận lần giao chưa thành công</div>
              <div className="oms-info-grid">
                <select value={failOutcome} onChange={(e) => setFailOutcome(e.target.value)}>
                  <option value="no_answer">Khách không nghe máy</option>
                  <option value="rescheduled">Khách hẹn lại khung giờ khác</option>
                  <option value="wrong_address">Sai địa chỉ nhận hàng</option>
                  <option value="customer_refused">Khách từ chối nhận</option>
                </select>
                <input
                  type="text"
                  value={failNote}
                  onChange={(e) => setFailNote(e.target.value)}
                  placeholder="Ghi chú thực tế của Shipper..."
                />
              </div>
              <div style={{ display: 'flex', gap: 8 }}>
                <button
                  type="button"
                  className="oms-btn sm primary"
                  disabled={busy}
                  onClick={() => {
                    setFailPanelOpen(false);
                    void callOrderApi(
                      `/api/v1/admin/oms/orders/${encodeURIComponent(orderId)}/delivery-failed`,
                      { outcome: failOutcome, note: failNote },
                      'Đã lưu biên bản giao thất bại.'
                    );
                  }}
                >
                  Lưu kết quả giao
                </button>
                <button type="button" className="oms-btn sm" onClick={() => setFailPanelOpen(false)}>
                  Hủy
                </button>
              </div>
            </div>
          )}

          {loading && !dossier ? (
            <div className="skeleton-stack">
              <div className="skeleton-line" />
              <div className="skeleton-line" />
              <div className="skeleton-line" />
            </div>
          ) : dossier && o ? (
            <>
              {/* Highlighted Customer Delivery Note */}
              {Boolean(o.delivery_note) && (
                <div className="oms-note-callout">
                  <strong>Ghi chú giao hàng từ khách (Lưu ý bắt buộc)</strong>
                  {String(o.delivery_note)}
                </div>
              )}

              {/* Block 1: Recipient, Delivery Slot & OOS Agreement */}
              <section className="oms-section-card">
                <div className="oms-section-title">
                  <span>Thông tin Người nhận &amp; Cam kết giao nhận</span>
                  {Boolean(o.can_reveal_phone) && !revealedPhone && (
                    <button
                      type="button"
                      className="oms-btn sm"
                      onClick={() => setPiiPromptOpen((v) => !v)}
                    >
                      Mở khóa SĐT đầy đủ (PII)
                    </button>
                  )}
                </div>

                {piiPromptOpen && (
                  <div style={{ display: 'flex', gap: 8, flexWrap: 'wrap', padding: '8px 10px', background: '#faf7f3', borderRadius: 10 }}>
                    <input
                      type="text"
                      style={{ flex: 1, minWidth: 200 }}
                      value={piiReason}
                      onChange={(e) => setPiiReason(e.target.value)}
                      placeholder="Nhập lý do xem SĐT (ghi vào Audit Log)..."
                    />
                    <button type="button" className="oms-btn sm primary" disabled={busy} onClick={() => void handleRevealPhone()}>
                      Xác nhận mở khóa
                    </button>
                  </div>
                )}

                <div className="oms-info-grid">
                  <div className="oms-info-item">
                    <span>Người nhận &amp; Điện thoại</span>
                    <strong>
                      {String(o.recipient_name)} ·{' '}
                      <span style={{ fontFamily: 'var(--font-mono)', color: revealedPhone ? 'var(--brand)' : 'inherit' }}>
                        {revealedPhone || String(o.recipient_phone_masked)}
                      </span>
                    </strong>
                  </div>
                  <div className="oms-info-item">
                    <span>Hình thức &amp; Kênh đặt</span>
                    <strong>
                      {o.fulfillment_method === 'counter_pickup' ? 'Nhận tại cửa hàng' : 'Giao tận nơi'} ·{' '}
                      {o.source_channel === 'zalo_mini_app' ? 'Zalo Mini App' : 'Web / App'}
                    </strong>
                  </div>
                  <div className="oms-info-item" style={{ gridColumn: '1 / -1' }}>
                    <span>Địa chỉ nhận hàng {o.zone_name ? `(${String(o.zone_name)})` : ''}</span>
                    <strong>{String(o.delivery_address || 'Nhận trực tiếp tại quầy cửa hàng')}</strong>
                  </div>
                  <div className="oms-info-item">
                    <span>Khung giờ hẹn giao / Hạn đóng gói</span>
                    <strong>
                      {o.customer_agreed_start_at
                        ? `${fmtTime(o.customer_agreed_start_at)} – ${fmtTime(o.customer_agreed_end_at)}`
                        : `Hạn đóng gói: ${fmtTime(o.pack_due_at)}`}
                    </strong>
                  </div>
                  <div className="oms-info-item">
                    <span>Chỉ thị khi hết món / cân ký</span>
                    <strong>
                      {oosLabelMap[String(o.default_oos_action)] || String(o.default_oos_action)} (Dung sai -{String(o.allow_underweight_pct)}%)
                    </strong>
                  </div>
                </div>
              </section>

              {/* Block 2: Itemized Lines + Inline Gram/Qty Weighing */}
              <section className="oms-section-card">
                <div className="oms-section-title">
                  <span>Chi tiết giỏ hàng &amp; Cân ký thực tế ({dossier.items.length} dòng)</span>
                  <small style={{ color: 'var(--muted)', fontWeight: 500 }}>
                    {canEditPicking ? 'Có thể nhập gram thực cân / SL nhặt trực tiếp bên dưới' : 'Đã chốt số lượng thực giao'}
                  </small>
                </div>

                <div className="oms-line-list">
                  {dossier.items.map((it) => {
                    const isWeight = it.sale_mode === 'weight';
                    const draftVal = weighDrafts[it.id] ?? '';
                    return (
                      <div className="oms-line-row" key={it.id}>
                        <img src={it.image_url_snapshot} alt="" loading="lazy" />
                        <div className="oms-line-meta">
                          <strong>
                            {it.product_name_snapshot}{' '}
                            {it.is_must_have && <span className="oms-mini-tag danger">Món bắt buộc</span>}
                          </strong>
                          <div className="oms-line-tags">
                            <span className="oms-mini-tag">{it.sku_snapshot}</span>
                            <span className="oms-mini-tag">{storageLabelMap[it.storage_mode] || it.storage_mode}</span>
                            <span>
                              Đặt:{' '}
                              <strong>
                                {isWeight
                                  ? `${it.ordered_grams}g (${formatMoneyVnd(Number(it.agreed_price_per_kg_vnd || 0))}/kg)`
                                  : `${it.ordered_qty} ${it.unit_label_snapshot}`}
                              </strong>
                            </span>
                            <span>·</span>
                            <span>
                              Thực giao:{' '}
                              <strong>
                                {isWeight
                                  ? `${it.fulfilled_grams ?? it.ordered_grams}g`
                                  : `${it.fulfilled_qty}/${it.ordered_qty} ${it.unit_label_snapshot}`}
                              </strong>
                            </span>
                            {it.picks && it.picks.length > 0 && it.picks[0].batch_code && (
                              <span className="oms-mini-tag">Lô FEFO: {it.picks[0].batch_code}</span>
                            )}
                          </div>

                          {canEditPicking && (
                            <div className="oms-weigh-inline">
                              <input
                                type="number"
                                min={0}
                                step={isWeight ? 10 : 1}
                                value={draftVal}
                                aria-label={isWeight ? 'Nhập gram thực cân' : 'Nhập số lượng thực nhặt'}
                                onChange={(e) =>
                                  setWeighDrafts((prev) => ({ ...prev, [it.id]: e.target.value }))
                                }
                              />
                              <span style={{ fontSize: 11.5, color: 'var(--muted)' }}>
                                {isWeight ? 'gram thực cân' : it.unit_label_snapshot}
                              </span>
                              <button
                                type="button"
                                className="oms-btn sm"
                                disabled={busy}
                                onClick={() =>
                                  void callOrderApi(
                                    `/api/v1/admin/oms/orders/${encodeURIComponent(orderId)}/weigh-item`,
                                    isWeight
                                      ? { orderItemId: it.id, actualGrams: Number(draftVal) }
                                      : { orderItemId: it.id, fulfilledQty: Number(draftVal) },
                                    'Đã cập nhật thực giao dòng sản phẩm.'
                                  )
                                }
                              >
                                Lưu cân / SL
                              </button>
                            </div>
                          )}
                        </div>

                        <div className="oms-cell-stack right">
                          <span className="oms-money-main">{formatMoneyVnd(it.fulfilled_line_total_vnd)}</span>
                          {it.fulfilled_line_total_vnd !== it.agreed_line_total_vnd && (
                            <span className="oms-money-agreed">Đặt: {formatMoneyVnd(it.agreed_line_total_vnd)}</span>
                          )}
                          <span className={`status-pill ${getStatusTone('line_status', it.line_status) || 'neutral'}`}>
                            {formatAdminCell('line_status', it.line_status)}
                          </span>
                        </div>
                      </div>
                    );
                  })}
                </div>
              </section>

              {/* Block 3: 3-Truth Financial Reconciliation */}
              <section className="oms-section-card">
                <div className="oms-section-title">
                  <span>Đối chiếu Tài chính 3 Giá trị (Đặt · Thực giao · Thực thu)</span>
                  <span className="oms-mini-tag">
                    {formatAdminCell('payment_method', o.payment_method)}
                  </span>
                </div>

                <div className="oms-truth-grid">
                  <div className="oms-truth-box">
                    <small>1. Khách đặt ban đầu</small>
                    <strong>{formatMoneyVnd(Number(o.agreed_payable_vnd || 0))}</strong>
                    <span>
                      Tạm tính {formatMoneyVnd(Number(o.agreed_subtotal_vnd || 0))} · Ship{' '}
                      {formatMoneyVnd(Number(o.agreed_shipping_vnd || 0))}
                      {Number(o.agreed_discount_vnd || 0) > 0
                        ? ` · KM -${formatMoneyVnd(Number(o.agreed_discount_vnd))}`
                        : ''}
                    </span>
                  </div>

                  <div className="oms-truth-box highlight">
                    <small>2. Thực giao sau cân/soạn</small>
                    <strong>{formatMoneyVnd(Number(o.final_payable_vnd || 0))}</strong>
                    <span>
                      Lệch so với đặt:{' '}
                      <strong>
                        {formatMoneyVnd(Number(o.final_payable_vnd || 0) - Number(o.agreed_payable_vnd || 0))}
                      </strong>
                    </span>
                  </div>

                  <div className="oms-truth-box">
                    <small>3. Thực thu &amp; Công nợ</small>
                    <strong style={{ color: payStatus === 'paid' ? 'var(--emerald)' : 'var(--ink)' }}>
                      {formatMoneyVnd(Number(o.paid_total_vnd || 0) - Number(o.refunded_total_vnd || 0))}
                    </strong>
                    <span>
                      {Number(o.collect_more_due_vnd || 0) > 0
                        ? `Cần thu thêm: ${formatMoneyVnd(Number(o.collect_more_due_vnd))}`
                        : Number(o.refund_due_vnd || 0) > 0
                          ? `Cần hoàn lại: ${formatMoneyVnd(Number(o.refund_due_vnd))}`
                          : 'Đã cân bằng công nợ'}
                    </span>
                  </div>
                </div>
              </section>

              {/* Block 4: Linked After-sales Tickets / Returns */}
              {(dossier.tickets.length > 0 || dossier.returns.length > 0) && (
                <section className="oms-section-card">
                  <div className="oms-section-title">
                    <span>Khiếu nại &amp; Yêu cầu hoàn tiền liên quan</span>
                    {onOpenModule && (
                      <button
                        type="button"
                        className="oms-btn sm"
                        onClick={() => {
                          onClose();
                          onOpenModule(dossier.returns.length ? 'Yêu cầu hoàn & Duyệt kép' : 'Hỗ trợ & đổi trả');
                        }}
                      >
                        Mở phân hệ xử lý
                      </button>
                    )}
                  </div>
                  {dossier.tickets.map((t) => (
                    <div key={String(t.id)} style={{ fontSize: 12.5 }}>
                      Phiếu hỗ trợ <strong>{String(t.id)}</strong>: {String(t.subject || t.category)} (
                      {formatAdminCell('status', t.status)})
                    </div>
                  ))}
                  {dossier.returns.map((r) => (
                    <div key={String(r.id)} style={{ fontSize: 12.5 }}>
                      Hồ sơ hoàn <strong>{String(r.id)}</strong>: Duyệt hoàn{' '}
                      <strong>{formatMoneyVnd(Number(r.approved_refund_vnd || 0))}</strong> (
                      {formatAdminCell('status', r.status)})
                    </div>
                  ))}
                </section>
              )}

              {/* Block 5: Audit & Status History Timeline */}
              <section className="oms-section-card">
                <div className="oms-section-title">
                  <span>Lịch sử xử lý đơn hàng ({dossier.history.length} mốc)</span>
                </div>
                {dossier.history.length === 0 ? (
                  <small style={{ color: 'var(--muted)' }}>Đơn hàng vừa được tạo, chưa phát sinh bước chuyển trạng thái.</small>
                ) : (
                  <div className="oms-timeline">
                    {dossier.history.map((h) => (
                      <div className="oms-timeline-item" key={String(h.id)}>
                        <span className="oms-timeline-dot" aria-hidden="true" />
                        <strong>
                          {formatAdminCell('order_status', h.to_order_status)}
                          {h.to_fulfillment_status
                            ? ` · ${formatAdminCell('fulfillment_status', h.to_fulfillment_status)}`
                            : ''}
                        </strong>
                        <small>
                          {fmtTime(h.created_at)} — Thực hiện bởi <strong>{String(h.actor_label)}</strong>
                          {h.reason ? ` · "${String(h.reason)}"` : ''}
                        </small>
                      </div>
                    ))}
                  </div>
                )}
              </section>
            </>
          ) : null}
        </div>
      </aside>
    </>
  );
}
