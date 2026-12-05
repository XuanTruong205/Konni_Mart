import React, { useCallback, useEffect, useState } from 'react';
import { formatMoneyVnd } from './admin-format';
import './catalog.css';

interface BranchInfo {
  id: string;
  code?: string;
  name: string;
  address: string;
  support_phone: string;
  accepting_new_orders: boolean;
  pause_reason?: string;
  manager_approval_limit_vnd?: number;
}

interface ThresholdConfig {
  confirm_sla_minutes?: number;
  substitution_wait_minutes?: number;
  online_payment_hold_minutes?: number;
  default_underweight_pct?: number | string;
  max_order_overage_cap_vnd?: number;
  preserve_promo_on_store_shortage?: boolean;
  near_expiry_warn_days?: number;
  config_version?: number;
  updated_by_label?: string;
}

interface DeliveryZone {
  id: string;
  code: string;
  name: string;
  district_name: string;
  ward_keywords: string[];
  base_fee_vnd: number;
  free_ship_threshold_vnd: number;
  min_order_vnd: number;
  sort_order: number;
  active: boolean;
}

interface SlotTemplate {
  id: string;
  label: string;
  start_time: string;
  end_time: string;
  cutoff_minutes: number;
  default_capacity: number;
  surcharge_vnd: number;
  sort_order: number;
  active: boolean;
}

interface OperationsWorkspacePayload {
  branch: BranchInfo;
  thresholds: ThresholdConfig | null;
  zones: DeliveryZone[];
  slots: SlotTemplate[];
}

interface ZoneFormState {
  mode: 'create' | 'edit';
  id: string;
  code: string;
  name: string;
  districtName: string;
  wardKeywordsText: string;
  baseFeeVnd: string;
  freeShipThresholdVnd: string;
  minOrderVnd: string;
  sortOrder: string;
  active: boolean;
}

interface SlotFormState {
  mode: 'create' | 'edit';
  id: string;
  label: string;
  startTime: string;
  endTime: string;
  cutoffMinutes: string;
  defaultCapacity: string;
  surchargeVnd: string;
  sortOrder: string;
  active: boolean;
}

const PAUSE_PRESETS = [
  'Đang quá tải đơn giờ cao điểm, quay lại sau 30 phút',
  'Tạm ngưng giao nhận do thời tiết mưa lớn',
  'Cửa hàng đang kiểm kê & sắp xếp lại kho cuối ngày',
];

export function OperationsConfig({
  branch,
  token,
  mode,
  onExpired,
}: {
  branch: string;
  token: string;
  mode: 'delivery' | 'branch';
  onExpired?: () => void;
}) {
  const [data, setData] = useState<OperationsWorkspacePayload>();
  const [loadError, setLoadError] = useState('');
  const [revision, setRevision] = useState(0);
  const [toast, setToast] = useState<{ text: string; isError?: boolean } | null>(null);

  // Order Intake Pause / Resume
  const [pauseBoxOpen, setPauseBoxOpen] = useState(false);
  const [pauseReasonInput, setPauseReasonInput] = useState('');
  const [togglingIntake, setTogglingIntake] = useState(false);

  // Zone / Slot drawers & switches
  const [togglingId, setTogglingId] = useState<string | null>(null);
  const [zoneForm, setZoneForm] = useState<ZoneFormState | null>(null);
  const [savingZone, setSavingZone] = useState(false);
  const [zoneErr, setZoneErr] = useState('');

  const [slotForm, setSlotForm] = useState<SlotFormState | null>(null);
  const [savingSlot, setSavingSlot] = useState(false);
  const [slotErr, setSlotErr] = useState('');

  // Branch & Thresholds form state
  const [branchName, setBranchName] = useState('');
  const [supportPhone, setSupportPhone] = useState('');
  const [branchAddress, setBranchAddress] = useState('');
  const [confirmSla, setConfirmSla] = useState('10');
  const [subWait, setSubWait] = useState('10');
  const [holdMins, setHoldMins] = useState('15');
  const [underweightPct, setUnderweightPct] = useState('5');
  const [overageCapVnd, setOverageCapVnd] = useState('10000');
  const [preservePromo, setPreservePromo] = useState(true);
  const [nearExpiryDays, setNearExpiryDays] = useState('3');
  const [savingThresholds, setSavingThresholds] = useState(false);

  const refresh = useCallback(() => setRevision((v) => v + 1), []);

  useEffect(() => {
    if (!token) return;
    const controller = new AbortController();
    setLoadError('');

    fetch('/api/v1/admin/operations/workspace?branch_id=' + encodeURIComponent(branch), {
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
          throw new Error(body.error?.message || 'Không tải được cấu hình vận hành.');
        }
        if (controller.signal.aborted) return;
        setData(body);
        const br: BranchInfo = body.branch;
        const t: ThresholdConfig = body.thresholds ?? {};
        setBranchName(br.name || '');
        setSupportPhone(br.support_phone || '');
        setBranchAddress(br.address || '');
        setConfirmSla(String(t.confirm_sla_minutes ?? 10));
        setSubWait(String(t.substitution_wait_minutes ?? 10));
        setHoldMins(String(t.online_payment_hold_minutes ?? 15));
        setUnderweightPct(String(Number(t.default_underweight_pct ?? 5)));
        setOverageCapVnd(String(t.max_order_overage_cap_vnd ?? 10000));
        setPreservePromo(t.preserve_promo_on_store_shortage !== false);
        setNearExpiryDays(String(t.near_expiry_warn_days ?? 3));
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
        setZoneForm(null);
        setSlotForm(null);
      }
    }
    window.addEventListener('keydown', onKey);
    return () => window.removeEventListener('keydown', onKey);
  }, []);

  async function updateOrderIntake(acceptingNewOrders: boolean, reason = '') {
    if (togglingIntake || !token) return;
    setTogglingIntake(true);
    setToast(null);
    try {
      const res = await fetch(
        `/api/v1/admin/operations/branch/order-intake?branch_id=${encodeURIComponent(branch)}`,
        {
          method: 'POST',
          headers: {
            Authorization: 'Bearer ' + token,
            'Content-Type': 'application/json',
          },
          body: JSON.stringify({ acceptingNewOrders, pauseReason: reason }),
        }
      );
      if (res.status === 401) {
        onExpired?.();
        return;
      }
      const body = await res.json().catch(() => ({}));
      if (!res.ok) throw new Error(body.error?.message || 'Chưa cập nhật được trạng thái nhận đơn.');
      setData((prev) => (prev ? { ...prev, branch: body.branch } : prev));
      setPauseBoxOpen(false);
      setPauseReasonInput('');
      setToast({
        text: acceptingNewOrders
          ? 'Đã mở nhận đơn hàng trên Zalo Mini App trở lại!'
          : `Đã tạm ngưng nhận đơn Online (${body.branch.pause_reason}).`,
      });
    } catch (err) {
      setToast({
        text: err instanceof Error ? err.message : 'Lỗi cập nhật trạng thái nhận đơn.',
        isError: true,
      });
    } finally {
      setTogglingIntake(false);
    }
  }

  function openCreateZone() {
    setZoneErr('');
    const maxSort = (data?.zones ?? []).reduce((m, z) => Math.max(m, Number(z.sort_order || 0)), 0);
    setZoneForm({
      mode: 'create',
      id: '',
      code: '',
      name: '',
      districtName: 'Quận 7',
      wardKeywordsText: '',
      baseFeeVnd: '20000',
      freeShipThresholdVnd: '300000',
      minOrderVnd: '0',
      sortOrder: String(maxSort + 1),
      active: true,
    });
  }

  function openEditZone(z: DeliveryZone) {
    setZoneErr('');
    setZoneForm({
      mode: 'edit',
      id: z.id,
      code: z.code,
      name: z.name,
      districtName: z.district_name || '',
      wardKeywordsText: Array.isArray(z.ward_keywords) ? z.ward_keywords.join(', ') : '',
      baseFeeVnd: String(z.base_fee_vnd ?? 0),
      freeShipThresholdVnd: String(z.free_ship_threshold_vnd ?? 0),
      minOrderVnd: String(z.min_order_vnd ?? 0),
      sortOrder: String(z.sort_order ?? 10),
      active: Boolean(z.active),
    });
  }

  async function submitZoneForm(e: React.FormEvent) {
    e.preventDefault();
    if (!zoneForm || savingZone || !token) return;
    setSavingZone(true);
    setZoneErr('');
    try {
      const res = await fetch(
        `/api/v1/admin/operations/zones/upsert?branch_id=${encodeURIComponent(branch)}`,
        {
          method: 'POST',
          headers: {
            Authorization: 'Bearer ' + token,
            'Content-Type': 'application/json',
          },
          body: JSON.stringify({
            mode: zoneForm.mode,
            id: zoneForm.id || undefined,
            code: zoneForm.code.trim() || undefined,
            name: zoneForm.name.trim(),
            districtName: zoneForm.districtName.trim(),
            wardKeywords: zoneForm.wardKeywordsText,
            baseFeeVnd: Number(zoneForm.baseFeeVnd || 0),
            freeShipThresholdVnd: Number(zoneForm.freeShipThresholdVnd || 0),
            minOrderVnd: Number(zoneForm.minOrderVnd || 0),
            sortOrder: Number(zoneForm.sortOrder || 0),
            active: zoneForm.active,
          }),
        }
      );
      if (res.status === 401) {
        onExpired?.();
        return;
      }
      const body = await res.json().catch(() => ({}));
      if (!res.ok) throw new Error(body.error?.message || 'Chưa lưu được vùng giao.');
      setZoneForm(null);
      setToast({ text: `Đã lưu vùng giao "${zoneForm.name.trim()}" và đồng bộ sang Mini App.` });
      refresh();
    } catch (err) {
      setZoneErr(err instanceof Error ? err.message : 'Lỗi lưu vùng giao.');
    } finally {
      setSavingZone(false);
    }
  }

  async function toggleZoneActive(z: DeliveryZone) {
    if (!token || togglingId) return;
    const next = !z.active;
    setTogglingId('zone:' + z.id);
    setToast(null);
    try {
      const res = await fetch(
        `/api/v1/admin/operations/zones/toggle?branch_id=${encodeURIComponent(branch)}`,
        {
          method: 'POST',
          headers: {
            Authorization: 'Bearer ' + token,
            'Content-Type': 'application/json',
          },
          body: JSON.stringify({ zoneId: z.id, active: next }),
        }
      );
      if (res.status === 401) {
        onExpired?.();
        return;
      }
      const body = await res.json().catch(() => ({}));
      if (!res.ok) throw new Error(body.error?.message || 'Chưa cập nhật được trạng thái vùng giao.');
      setData((prev) =>
        prev
          ? {
              ...prev,
              zones: prev.zones.map((item) => (item.id === z.id ? { ...item, active: next } : item)),
            }
          : prev
      );
      setToast({ text: next ? `Đã mở lại vùng giao "${z.name}".` : `Đã tạm ngưng vùng giao "${z.name}".` });
    } catch (err) {
      setToast({ text: err instanceof Error ? err.message : 'Lỗi cập nhật vùng giao.', isError: true });
    } finally {
      setTogglingId(null);
    }
  }

  function openCreateSlot() {
    setSlotErr('');
    const maxSort = (data?.slots ?? []).reduce((m, s) => Math.max(m, Number(s.sort_order || 0)), 0);
    setSlotForm({
      mode: 'create',
      id: '',
      label: '',
      startTime: '17:00',
      endTime: '19:00',
      cutoffMinutes: '30',
      defaultCapacity: '20',
      surchargeVnd: '0',
      sortOrder: String(maxSort + 1),
      active: true,
    });
  }

  function openEditSlot(slot: SlotTemplate) {
    setSlotErr('');
    setSlotForm({
      mode: 'edit',
      id: slot.id,
      label: slot.label,
      startTime: String(slot.start_time).slice(0, 5),
      endTime: String(slot.end_time).slice(0, 5),
      cutoffMinutes: String(slot.cutoff_minutes ?? 30),
      defaultCapacity: String(slot.default_capacity ?? 20),
      surchargeVnd: String(slot.surcharge_vnd ?? 0),
      sortOrder: String(slot.sort_order ?? 10),
      active: Boolean(slot.active),
    });
  }

  async function submitSlotForm(e: React.FormEvent) {
    e.preventDefault();
    if (!slotForm || savingSlot || !token) return;
    setSavingSlot(true);
    setSlotErr('');
    try {
      const res = await fetch(
        `/api/v1/admin/operations/slots/upsert?branch_id=${encodeURIComponent(branch)}`,
        {
          method: 'POST',
          headers: {
            Authorization: 'Bearer ' + token,
            'Content-Type': 'application/json',
          },
          body: JSON.stringify({
            mode: slotForm.mode,
            id: slotForm.id || undefined,
            label: slotForm.label.trim(),
            startTime: slotForm.startTime,
            endTime: slotForm.endTime,
            cutoffMinutes: Number(slotForm.cutoffMinutes || 30),
            defaultCapacity: Number(slotForm.defaultCapacity || 20),
            surchargeVnd: Number(slotForm.surchargeVnd || 0),
            sortOrder: Number(slotForm.sortOrder || 0),
            active: slotForm.active,
          }),
        }
      );
      if (res.status === 401) {
        onExpired?.();
        return;
      }
      const body = await res.json().catch(() => ({}));
      if (!res.ok) throw new Error(body.error?.message || 'Chưa lưu được khung giờ.');
      setSlotForm(null);
      setToast({ text: `Đã lưu khung giờ "${slotForm.label.trim()}" lên Mini App.` });
      refresh();
    } catch (err) {
      setSlotErr(err instanceof Error ? err.message : 'Lỗi lưu khung giờ.');
    } finally {
      setSavingSlot(false);
    }
  }

  async function deleteZone(z: DeliveryZone) {
    if (!token || togglingId) return;
    if (!window.confirm(`Xóa vĩnh viễn vùng giao "${z.name}"?`)) return;
    setTogglingId('del-zone:' + z.id);
    setToast(null);
    try {
      const res = await fetch(`/api/v1/admin/operations/zones/delete?branch_id=${encodeURIComponent(branch)}`, {
        method: 'POST',
        headers: { Authorization: 'Bearer ' + token, 'Content-Type': 'application/json' },
        body: JSON.stringify({ id: z.id }),
      });
      if (res.status === 401) { onExpired?.(); return; }
      const body = await res.json().catch(() => ({}));
      if (!res.ok) throw new Error(body.error?.message || 'Không thể xóa vùng giao.');
      setToast({ text: `Đã xóa vùng giao "${z.name}".` });
      refresh();
    } catch (err) {
      setToast({ text: err instanceof Error ? err.message : 'Lỗi xóa vùng giao.', isError: true });
    } finally {
      setTogglingId(null);
    }
  }

  async function deleteSlot(slot: SlotTemplate) {
    if (!token || togglingId) return;
    if (!window.confirm(`Xóa vĩnh viễn khung giờ "${slot.label}"?`)) return;
    setTogglingId('del-slot:' + slot.id);
    setToast(null);
    try {
      const res = await fetch(`/api/v1/admin/operations/slots/delete?branch_id=${encodeURIComponent(branch)}`, {
        method: 'POST',
        headers: { Authorization: 'Bearer ' + token, 'Content-Type': 'application/json' },
        body: JSON.stringify({ id: slot.id }),
      });
      if (res.status === 401) { onExpired?.(); return; }
      const body = await res.json().catch(() => ({}));
      if (!res.ok) throw new Error(body.error?.message || 'Không thể xóa khung giờ.');
      setToast({ text: `Đã xóa khung giờ "${slot.label}".` });
      refresh();
    } catch (err) {
      setToast({ text: err instanceof Error ? err.message : 'Lỗi xóa khung giờ.', isError: true });
    } finally {
      setTogglingId(null);
    }
  }

  async function toggleSlotActive(slot: SlotTemplate) {
    if (!token || togglingId) return;
    const next = !slot.active;
    setTogglingId('slot:' + slot.id);
    setToast(null);
    try {
      const res = await fetch(
        `/api/v1/admin/operations/slots/toggle?branch_id=${encodeURIComponent(branch)}`,
        {
          method: 'POST',
          headers: {
            Authorization: 'Bearer ' + token,
            'Content-Type': 'application/json',
          },
          body: JSON.stringify({ slotId: slot.id, active: next }),
        }
      );
      if (res.status === 401) {
        onExpired?.();
        return;
      }
      const body = await res.json().catch(() => ({}));
      if (!res.ok) throw new Error(body.error?.message || 'Chưa cập nhật được khung giờ.');
      setData((prev) =>
        prev
          ? {
              ...prev,
              slots: prev.slots.map((item) => (item.id === slot.id ? { ...item, active: next } : item)),
            }
          : prev
      );
      setToast({ text: next ? `Đã mở khung giờ "${slot.label}".` : `Đã tạm đóng khung giờ "${slot.label}".` });
    } catch (err) {
      setToast({ text: err instanceof Error ? err.message : 'Lỗi cập nhật khung giờ.', isError: true });
    } finally {
      setTogglingId(null);
    }
  }

  async function saveBranchThresholds(e: React.FormEvent) {
    e.preventDefault();
    if (savingThresholds || !token) return;
    setSavingThresholds(true);
    setToast(null);
    try {
      const res = await fetch(
        `/api/v1/admin/operations/thresholds/update?branch_id=${encodeURIComponent(branch)}`,
        {
          method: 'POST',
          headers: {
            Authorization: 'Bearer ' + token,
            'Content-Type': 'application/json',
          },
          body: JSON.stringify({
            branchName: branchName.trim(),
            supportPhone: supportPhone.trim(),
            branchAddress: branchAddress.trim(),
            confirmSlaMinutes: Number(confirmSla),
            substitutionWaitMinutes: Number(subWait),
            onlinePaymentHoldMinutes: Number(holdMins),
            defaultUnderweightPct: Number(underweightPct),
            maxOrderOverageCapVnd: Number(overageCapVnd),
            preservePromoOnStoreShortage: preservePromo,
            nearExpiryWarnDays: Number(nearExpiryDays),
          }),
        }
      );
      if (res.status === 401) {
        onExpired?.();
        return;
      }
      const body = await res.json().catch(() => ({}));
      if (!res.ok) throw new Error(body.error?.message || 'Chưa lưu được cấu hình chi nhánh.');
      setData((prev) => (prev ? { ...prev, branch: body.branch, thresholds: body.thresholds } : prev));
      setToast({ text: 'Đã cập nhật thông tin cửa hàng và ngưỡng SLA chi nhánh.' });
    } catch (err) {
      setToast({
        text: err instanceof Error ? err.message : 'Lỗi lưu cấu hình chi nhánh.',
        isError: true,
      });
    } finally {
      setSavingThresholds(false);
    }
  }

  if (loadError) {
    return (
      <div className="alert-banner" role="alert">
        <span>{loadError}</span>
        <button type="button" className="button sm" onClick={refresh}>
          Thử lại
        </button>
      </div>
    );
  }

  if (!data) {
    return (
      <div className="skeleton-stack">
        <div className="skeleton-line" style={{ height: 84 }} />
        <div className="skeleton-line" style={{ height: 180 }} />
      </div>
    );
  }

  const zones = data.zones ?? [];
  const slots = data.slots ?? [];
  const activeZones = zones.filter((z) => z.active);
  const activeSlots = slots.filter((s) => s.active);
  const dailyCapacity = activeSlots.reduce((s, slot) => s + Number(slot.default_capacity ?? 0), 0);
  const accepting = Boolean(data.branch.accepting_new_orders);

  return (
    <div className="ops-config-stack">
      {toast && (
        <div className={toast.isError ? 'cat-toast is-error' : 'cat-toast'} role="status">
          <span>{toast.text}</span>
          <button type="button" onClick={() => setToast(null)}>
            Đóng
          </button>
        </div>
      )}

      {/* Emergency Order Intake Switch */}
      <section
        className={accepting ? 'ops-intake-card' : 'ops-intake-card is-paused'}
        aria-label="Trạng thái nhận đơn Online"
      >
        <div className="ops-intake-head">
          <div className="ops-intake-title">
            <span className="ops-intake-dot" aria-hidden="true" />
            <div>
              <strong>
                {accepting
                  ? `Đang mở nhận đơn hàng trên Zalo Mini App (${data.branch.name})`
                  : `Đang TẠM NGƯNG nhận đơn mới trên Mini App (${data.branch.name})`}
              </strong>
              <small>
                {accepting
                  ? `Hotline hiển thị: ${data.branch.support_phone || '—'} · Có thể tạm ngưng khẩn cấp khi quá tải hoặc mưa bão`
                  : `Thông báo hiển thị khi khách đặt đơn: "${data.branch.pause_reason || 'Cửa hàng đang tạm ngưng nhận đơn mới.'}"`}
              </small>
            </div>
          </div>

          {accepting ? (
            <button
              type="button"
              className="button subtle"
              onClick={() => {
                setPauseReasonInput(PAUSE_PRESETS[0]);
                setPauseBoxOpen((v) => !v);
              }}
            >
              {pauseBoxOpen ? 'Đóng' : 'Tạm ngưng nhận đơn'}
            </button>
          ) : (
            <button
              type="button"
              className="button primary"
              disabled={togglingIntake}
              onClick={() => void updateOrderIntake(true)}
            >
              {togglingIntake ? 'Đang mở lại…' : 'Mở nhận đơn trở lại'}
            </button>
          )}
        </div>

        {accepting && pauseBoxOpen && (
          <form
            className="ops-pause-form"
            onSubmit={(e) => {
              e.preventDefault();
              void updateOrderIntake(false, pauseReasonInput);
            }}
          >
            <div className="ops-preset-row">
              {PAUSE_PRESETS.map((preset) => (
                <button
                  key={preset}
                  type="button"
                  className="ops-preset-chip"
                  onClick={() => setPauseReasonInput(preset)}
                >
                  {preset}
                </button>
              ))}
            </div>
            <div className="ops-pause-inputs">
              <input
                type="text"
                placeholder="Nhập lý do tạm ngưng hiển thị cho khách trên Mini App..."
                value={pauseReasonInput}
                onChange={(e) => setPauseReasonInput(e.target.value)}
                required
              />
              <button type="submit" className="button primary" disabled={togglingIntake}>
                {togglingIntake ? 'Đang khóa…' : 'Xác nhận tạm ngưng'}
              </button>
            </div>
          </form>
        )}
      </section>

      {mode === 'delivery' ? (
        <>
          <div className="summary-strip">
            <div className="summary-tile emerald">
              <span>Vùng giao đang mở</span>
              <strong>
                {activeZones.length} / {zones.length} vùng
              </strong>
            </div>
            <div className="summary-tile">
              <span>Khung giờ đang áp dụng</span>
              <strong>
                {activeSlots.length} / {slots.length} khung
              </strong>
            </div>
            <div className="summary-tile amber">
              <span>Tổng trần đơn / ngày</span>
              <strong>{dailyCapacity} đơn</strong>
            </div>
            <div className="summary-tile">
              <span>Giữ chỗ thanh toán Online</span>
              <strong>{data.thresholds?.online_payment_hold_minutes ?? 15} phút</strong>
            </div>
          </div>

          <section className="card" style={{ marginBottom: 16 }}>
            <div className="panel-heading">
              <div>
                <h2>Vùng giao hàng &amp; Biểu phí ({data.branch.name})</h2>
                <p>Áp dụng trực tiếp khi kiểm tra địa chỉ và tính phí ship lúc khách đặt hàng trên Mini App</p>
              </div>
              <div style={{ display: 'flex', gap: 8, flexWrap: 'wrap' }}>
                <button type="button" className="button subtle" onClick={refresh}>
                  Làm mới
                </button>
                <button type="button" className="button primary" onClick={openCreateZone}>
                  + Thêm vùng giao
                </button>
              </div>
            </div>

            {zones.length ? (
              <div className="table-scroll">
                <table>
                  <thead>
                    <tr>
                      <th scope="col">Khu vực phục vụ</th>
                      <th scope="col">Từ khóa khớp phường/xã</th>
                      <th scope="col" className="numeric">
                        Phí giao chuẩn
                      </th>
                      <th scope="col" className="numeric">
                        Ngưỡng Freeship
                      </th>
                      <th scope="col" className="numeric">
                        Đơn tối thiểu
                      </th>
                      <th scope="col">Hiển thị App</th>
                      <th scope="col">Thao tác</th>
                    </tr>
                  </thead>
                  <tbody>
                    {zones.map((z) => {
                      const wards = z.ward_keywords ?? [];
                      return (
                        <tr key={z.id} className="clickable-row" onClick={() => openEditZone(z)}>
                          <td>
                            <strong>{z.name}</strong>
                            <div>
                              <small style={{ color: 'var(--muted)' }}>
                                <span className="code-cell">{z.code}</span> · {z.district_name}
                              </small>
                            </div>
                          </td>
                          <td style={{ color: 'var(--ink-2)', maxWidth: 260 }}>
                            {wards.length ? wards.join(', ') : z.district_name || '—'}
                          </td>
                          <td className="numeric">
                            <strong>{formatMoneyVnd(Number(z.base_fee_vnd || 0))}</strong>
                          </td>
                          <td className="numeric">
                            {formatMoneyVnd(Number(z.free_ship_threshold_vnd || 0))}
                          </td>
                          <td className="numeric">
                            {z.min_order_vnd > 0 ? formatMoneyVnd(z.min_order_vnd) : '—'}
                          </td>
                          <td onClick={(e) => e.stopPropagation()}>
                            <div className="cat-switch-wrap">
                              <button
                                type="button"
                                role="switch"
                                aria-checked={z.active}
                                aria-label={`Mở giao vùng ${z.name}`}
                                className="cat-switch"
                                disabled={togglingId === 'zone:' + z.id}
                                onClick={() => void toggleZoneActive(z)}
                              >
                                <span className="cat-switch-thumb" />
                              </button>
                              <span
                                className={
                                  z.active ? 'cat-switch-text' : 'cat-switch-text is-off'
                                }
                              >
                                {z.active ? 'Đang mở' : 'Tạm ngưng'}
                              </span>
                            </div>
                          </td>
                          <td onClick={(e) => e.stopPropagation()} style={{ whiteSpace: 'nowrap' }}>
                            <button
                              type="button"
                              className="button sm subtle"
                              onClick={() => openEditZone(z)}
                            >
                              Sửa
                            </button>{' '}
                            <button
                              type="button"
                              className="button sm subtle"
                              style={{ color: 'var(--danger)' }}
                              disabled={togglingId === 'del-zone:' + z.id}
                              onClick={() => void deleteZone(z)}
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
              <div className="empty-state">Chi nhánh chưa cấu hình vùng giao hàng.</div>
            )}
          </section>

          <section className="card">
            <div className="panel-heading">
              <div>
                <h2>Khung giờ Giao hàng &amp; Trần công suất</h2>
                <p>Khóa nhận đơn tự động trên Mini App khi sát giờ chốt đơn hoặc đầy trần công suất mỗi ca</p>
              </div>
              <button type="button" className="button primary" onClick={openCreateSlot}>
                + Thêm khung giờ
              </button>
            </div>

            {slots.length ? (
              <div className="table-scroll">
                <table>
                  <thead>
                    <tr>
                      <th scope="col">Khung giờ</th>
                      <th scope="col">Thời gian giao</th>
                      <th scope="col" className="numeric">
                        Chốt trước
                      </th>
                      <th scope="col" className="numeric">
                        Trần đơn
                      </th>
                      <th scope="col" className="numeric">
                        Phụ phí
                      </th>
                      <th scope="col">Hiển thị App</th>
                      <th scope="col">Thao tác</th>
                    </tr>
                  </thead>
                  <tbody>
                    {slots.map((slot) => (
                      <tr
                        key={slot.id}
                        className="clickable-row"
                        onClick={() => openEditSlot(slot)}
                      >
                        <td>
                          <strong>{slot.label}</strong>
                          <div>
                            <small className="code-cell">{slot.id}</small>
                          </div>
                        </td>
                        <td>
                          {String(slot.start_time).slice(0, 5)} – {String(slot.end_time).slice(0, 5)}
                        </td>
                        <td className="numeric">{slot.cutoff_minutes ?? 30} phút</td>
                        <td className="numeric">
                          <strong>{slot.default_capacity ?? 20} đơn</strong>
                        </td>
                        <td className="numeric">
                          {slot.surcharge_vnd > 0 ? formatMoneyVnd(slot.surcharge_vnd) : '0 ₫'}
                        </td>
                        <td onClick={(e) => e.stopPropagation()}>
                          <div className="cat-switch-wrap">
                            <button
                              type="button"
                              role="switch"
                              aria-checked={slot.active}
                              aria-label={`Mở khung giờ ${slot.label}`}
                              className="cat-switch"
                              disabled={togglingId === 'slot:' + slot.id}
                              onClick={() => void toggleSlotActive(slot)}
                            >
                              <span className="cat-switch-thumb" />
                            </button>
                            <span
                              className={
                                slot.active ? 'cat-switch-text' : 'cat-switch-text is-off'
                              }
                            >
                              {slot.active ? 'Đang mở' : 'Tạm đóng'}
                            </span>
                          </div>
                        </td>
                        <td onClick={(e) => e.stopPropagation()} style={{ whiteSpace: 'nowrap' }}>
                          <button
                            type="button"
                            className="button sm subtle"
                            onClick={() => openEditSlot(slot)}
                          >
                            Sửa
                          </button>{' '}
                          <button
                            type="button"
                            className="button sm subtle"
                            style={{ color: 'var(--danger)' }}
                            disabled={togglingId === 'del-slot:' + slot.id}
                            onClick={() => void deleteSlot(slot)}
                          >
                            Xóa
                          </button>
                        </td>
                      </tr>
                    ))}
                  </tbody>
                </table>
              </div>
            ) : (
              <div className="empty-state">Chưa thiết lập mẫu khung giờ giao hàng.</div>
            )}
          </section>
        </>
      ) : (
        <form onSubmit={saveBranchThresholds} className="card">
          <div className="panel-heading">
            <div>
              <h2>Thông tin Cửa hàng &amp; Ngưỡng SLA ({data.branch.name})</h2>
              <p>
                Phiên bản cấu hình #{data.thresholds?.config_version ?? 1} · Cập nhật trực tiếp hotline trên Mini App và quy tắc xử lý đơn hàng
              </p>
            </div>
            <button type="submit" className="button primary" disabled={savingThresholds}>
              {savingThresholds ? 'Đang lưu…' : 'Lưu cấu hình chi nhánh'}
            </button>
          </div>

          <div className="ops-two-col" style={{ marginTop: 14 }}>
            <div style={{ display: 'grid', gap: 12, alignContent: 'start' }}>
              <span className="cat-section-label">1. Hồ sơ hiển thị trên Zalo Mini App</span>
              <label className="cat-field">
                <span>Tên hiển thị cửa hàng *</span>
                <input
                  type="text"
                  value={branchName}
                  onChange={(e) => setBranchName(e.target.value)}
                  required
                />
              </label>
              <label className="cat-field">
                <span>Hotline CSKH (hiển thị trên trang chủ &amp; đơn hàng) *</span>
                <input
                  type="text"
                  value={supportPhone}
                  onChange={(e) => setSupportPhone(e.target.value)}
                  required
                />
              </label>
              <label className="cat-field">
                <span>Địa chỉ cửa hàng (dùng cho đơn Nhận tại quầy) *</span>
                <input
                  type="text"
                  value={branchAddress}
                  onChange={(e) => setBranchAddress(e.target.value)}
                  required
                />
              </label>
              <label className="cat-check-inline" style={{ marginTop: 4 }}>
                <input
                  type="checkbox"
                  checked={preservePromo}
                  onChange={(e) => setPreservePromo(e.target.checked)}
                />
                <span>Giữ nguyên Freeship &amp; Mã giảm giá khi cửa hàng giao thiếu món</span>
              </label>
            </div>

            <div style={{ display: 'grid', gap: 12, alignContent: 'start' }}>
              <span className="cat-section-label">2. Ngưỡng SLA &amp; Cảnh báo Hạn dùng (Date)</span>
              <div className="cat-grid-2">
                <label className="cat-field">
                  <span>SLA xác nhận đơn COD (phút)</span>
                  <input
                    type="number"
                    min={1}
                    max={180}
                    value={confirmSla}
                    onChange={(e) => setConfirmSla(e.target.value)}
                    required
                  />
                </label>
                <label className="cat-field">
                  <span>Chờ khách duyệt thay món (phút)</span>
                  <input
                    type="number"
                    min={2}
                    max={120}
                    value={subWait}
                    onChange={(e) => setSubWait(e.target.value)}
                    required
                  />
                </label>
              </div>

              <div className="cat-grid-2">
                <label className="cat-field">
                  <span>Giữ tồn thanh toán Online (phút)</span>
                  <input
                    type="number"
                    min={3}
                    max={120}
                    value={holdMins}
                    onChange={(e) => setHoldMins(e.target.value)}
                    required
                  />
                </label>
                <label className="cat-field">
                  <span>Cảnh báo sớm lô cận hạn Date (ngày)</span>
                  <input
                    type="number"
                    min={1}
                    max={180}
                    value={nearExpiryDays}
                    onChange={(e) => setNearExpiryDays(e.target.value)}
                    required
                  />
                </label>
              </div>
            </div>
          </div>
        </form>
      )}

      {/* Delivery Zone Create / Edit Drawer */}
      {zoneForm && (
        <>
          <button
            type="button"
            className="drawer-backdrop"
            aria-label="Đóng biểu mẫu vùng giao"
            onClick={() => setZoneForm(null)}
          />
          <aside className="detail-drawer cat-drawer" aria-label="Cấu hình vùng giao hàng">
            <div className="drawer-header">
              <div>
                <small>{zoneForm.mode === 'create' ? 'Tạo khu vực giao mới' : `Mã vùng ${zoneForm.code}`}</small>
                <h2>{zoneForm.mode === 'create' ? 'Thêm vùng giao hàng' : zoneForm.name || 'Sửa vùng giao'}</h2>
              </div>
              <button type="button" className="button sm subtle" onClick={() => setZoneForm(null)}>
                Đóng
              </button>
            </div>

            <form className="cat-drawer-form" onSubmit={submitZoneForm}>
              <div className="cat-drawer-scroll">
                <div className="cat-drawer-section">
                  <label className="cat-field">
                    <span>Tên vùng hiển thị trên Mini App *</span>
                    <input
                      type="text"
                      placeholder="VD: Phường Tân Phong, Quận 7"
                      value={zoneForm.name}
                      onChange={(e) =>
                        setZoneForm((p) => (p ? { ...p, name: e.target.value } : p))
                      }
                      required
                    />
                  </label>

                  <div className="cat-grid-2">
                    <label className="cat-field">
                      <span>Quận / Huyện *</span>
                      <input
                        type="text"
                        placeholder="VD: Quận 7"
                        value={zoneForm.districtName}
                        onChange={(e) =>
                          setZoneForm((p) => (p ? { ...p, districtName: e.target.value } : p))
                        }
                        required
                      />
                    </label>
                    <label className="cat-field">
                      <span>Thứ tự hiển thị</span>
                      <input
                        type="number"
                        min={0}
                        value={zoneForm.sortOrder}
                        onChange={(e) =>
                          setZoneForm((p) => (p ? { ...p, sortOrder: e.target.value } : p))
                        }
                      />
                    </label>
                  </div>

                  <label className="cat-field">
                    <span>Từ khóa phường/địa chỉ khớp tự động (ngăn cách bởi dấu phẩy)</span>
                    <input
                      type="text"
                      placeholder="VD: tân phong, phú mỹ hưng, nguyễn văn linh"
                      value={zoneForm.wardKeywordsText}
                      onChange={(e) =>
                        setZoneForm((p) => (p ? { ...p, wardKeywordsText: e.target.value } : p))
                      }
                    />
                  </label>

                  <div className="cat-grid-2">
                    <label className="cat-field">
                      <span>Phí giao chuẩn (VND) *</span>
                      <input
                        type="number"
                        min={0}
                        step={1000}
                        value={zoneForm.baseFeeVnd}
                        onChange={(e) =>
                          setZoneForm((p) => (p ? { ...p, baseFeeVnd: e.target.value } : p))
                        }
                        required
                      />
                    </label>
                    <label className="cat-field">
                      <span>Ngưỡng Freeship (VND) *</span>
                      <input
                        type="number"
                        min={0}
                        step={10000}
                        value={zoneForm.freeShipThresholdVnd}
                        onChange={(e) =>
                          setZoneForm((p) =>
                            p ? { ...p, freeShipThresholdVnd: e.target.value } : p
                          )
                        }
                        required
                      />
                    </label>
                  </div>

                  <label className="cat-field">
                    <span>Giá trị đơn hàng tối thiểu (VND)</span>
                    <input
                      type="number"
                      min={0}
                      step={10000}
                      value={zoneForm.minOrderVnd}
                      onChange={(e) =>
                        setZoneForm((p) => (p ? { ...p, minOrderVnd: e.target.value } : p))
                      }
                    />
                  </label>
                </div>

                {zoneErr && (
                  <div className="alert-banner" role="alert">
                    <span>{zoneErr}</span>
                  </div>
                )}
              </div>

              <div className="cat-drawer-footer">
                <label className="cat-check-inline">
                  <input
                    type="checkbox"
                    checked={zoneForm.active}
                    onChange={(e) =>
                      setZoneForm((p) => (p ? { ...p, active: e.target.checked } : p))
                    }
                  />
                  <span>Mở giao vùng này</span>
                </label>
                <div style={{ display: 'flex', gap: 8 }}>
                  <button type="button" className="button subtle" onClick={() => setZoneForm(null)}>
                    Hủy
                  </button>
                  <button type="submit" className="button primary" disabled={savingZone}>
                    {savingZone ? 'Đang lưu…' : zoneForm.mode === 'create' ? 'Tạo vùng giao' : 'Lưu vùng giao'}
                  </button>
                </div>
              </div>
            </form>
          </aside>
        </>
      )}

      {/* Delivery Slot Create / Edit Drawer */}
      {slotForm && (
        <>
          <button
            type="button"
            className="drawer-backdrop"
            aria-label="Đóng biểu mẫu khung giờ"
            onClick={() => setSlotForm(null)}
          />
          <aside className="detail-drawer cat-drawer" aria-label="Cấu hình khung giờ giao">
            <div className="drawer-header">
              <div>
                <small>{slotForm.mode === 'create' ? 'Tạo khung giờ mới' : `Mã khung ${slotForm.id}`}</small>
                <h2>{slotForm.mode === 'create' ? 'Thêm khung giờ giao' : slotForm.label || 'Sửa khung giờ'}</h2>
              </div>
              <button type="button" className="button sm subtle" onClick={() => setSlotForm(null)}>
                Đóng
              </button>
            </div>

            <form className="cat-drawer-form" onSubmit={submitSlotForm}>
              <div className="cat-drawer-scroll">
                <div className="cat-drawer-section">
                  <label className="cat-field">
                    <span>Tên khung giờ hiển thị *</span>
                    <input
                      type="text"
                      placeholder="VD: Tối muộn 19:00 – 21:00"
                      value={slotForm.label}
                      onChange={(e) =>
                        setSlotForm((p) => (p ? { ...p, label: e.target.value } : p))
                      }
                      required
                    />
                  </label>

                  <div className="cat-grid-2">
                    <label className="cat-field">
                      <span>Giờ bắt đầu *</span>
                      <input
                        type="time"
                        value={slotForm.startTime}
                        onChange={(e) =>
                          setSlotForm((p) => (p ? { ...p, startTime: e.target.value } : p))
                        }
                        required
                      />
                    </label>
                    <label className="cat-field">
                      <span>Giờ kết thúc *</span>
                      <input
                        type="time"
                        value={slotForm.endTime}
                        onChange={(e) =>
                          setSlotForm((p) => (p ? { ...p, endTime: e.target.value } : p))
                        }
                        required
                      />
                    </label>
                  </div>

                  <div className="cat-grid-2">
                    <label className="cat-field">
                      <span>Chốt đơn trước giờ giao (phút)</span>
                      <input
                        type="number"
                        min={0}
                        max={720}
                        value={slotForm.cutoffMinutes}
                        onChange={(e) =>
                          setSlotForm((p) => (p ? { ...p, cutoffMinutes: e.target.value } : p))
                        }
                      />
                    </label>
                    <label className="cat-field">
                      <span>Trần đơn tối đa mỗi ca</span>
                      <input
                        type="number"
                        min={0}
                        max={9999}
                        value={slotForm.defaultCapacity}
                        onChange={(e) =>
                          setSlotForm((p) => (p ? { ...p, defaultCapacity: e.target.value } : p))
                        }
                      />
                    </label>
                  </div>

                  <div className="cat-grid-2">
                    <label className="cat-field">
                      <span>Phụ phí khung giờ (VND)</span>
                      <input
                        type="number"
                        min={0}
                        step={1000}
                        value={slotForm.surchargeVnd}
                        onChange={(e) =>
                          setSlotForm((p) => (p ? { ...p, surchargeVnd: e.target.value } : p))
                        }
                      />
                    </label>
                    <label className="cat-field">
                      <span>Thứ tự hiển thị</span>
                      <input
                        type="number"
                        min={0}
                        value={slotForm.sortOrder}
                        onChange={(e) =>
                          setSlotForm((p) => (p ? { ...p, sortOrder: e.target.value } : p))
                        }
                      />
                    </label>
                  </div>
                </div>

                {slotErr && (
                  <div className="alert-banner" role="alert">
                    <span>{slotErr}</span>
                  </div>
                )}
              </div>

              <div className="cat-drawer-footer">
                <label className="cat-check-inline">
                  <input
                    type="checkbox"
                    checked={slotForm.active}
                    onChange={(e) =>
                      setSlotForm((p) => (p ? { ...p, active: e.target.checked } : p))
                    }
                  />
                  <span>Mở nhận đặt khung giờ này</span>
                </label>
                <div style={{ display: 'flex', gap: 8 }}>
                  <button type="button" className="button subtle" onClick={() => setSlotForm(null)}>
                    Hủy
                  </button>
                  <button type="submit" className="button primary" disabled={savingSlot}>
                    {savingSlot ? 'Đang lưu…' : slotForm.mode === 'create' ? 'Tạo khung giờ' : 'Lưu khung giờ'}
                  </button>
                </div>
              </div>
            </form>
          </aside>
        </>
      )}
    </div>
  );
}
