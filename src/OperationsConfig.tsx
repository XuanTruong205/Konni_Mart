import React, { useEffect, useState } from 'react';
import { formatMoneyVnd } from './admin-format';

interface ThresholdConfig {
  confirm_sla_minutes?: number;
  substitution_wait_minutes?: number;
  online_payment_hold_minutes?: number;
  default_underweight_pct?: number | string;
  default_overweight_pct?: number | string;
  max_order_overage_cap_vnd?: number;
  preserve_promo_on_store_shortage?: boolean;
  near_expiry_warn_days?: number;
  config_version?: number;
  updated_by_label?: string;
}

interface DeliveryZone {
  id: string;
  code?: string;
  name: string;
  district_name?: string;
  ward_keywords?: string[];
  ward_names?: string[];
  base_fee_vnd: number;
  free_ship_threshold_vnd?: number | null;
  min_order_vnd?: number;
  active: boolean;
}

interface SlotTemplate {
  id: string;
  code?: string;
  label?: string;
  start_time: string;
  end_time: string;
  cutoff_minutes?: number;
  cutoff_minutes_before?: number;
  default_capacity?: number;
  max_orders?: number;
  surcharge_vnd?: number;
  active: boolean;
}

interface CatalogConfigPayload {
  branch: {
    id: string;
    name: string;
    acceptingNewOrders: boolean;
    supportPhone: string;
  };
  thresholds: ThresholdConfig | null;
  deliveryZones: DeliveryZone[];
  slotTemplates: SlotTemplate[];
}

interface HealthPayload {
  ok: boolean;
  database?: { total_tables: number; rls_tables: number };
  outboxPending?: number;
}

export function OperationsConfig({
  branch,
  mode,
}: {
  branch: string;
  mode: 'delivery' | 'branch';
}) {
  const [config, setConfig] = useState<CatalogConfigPayload>();
  const [health, setHealth] = useState<HealthPayload>();
  const [error, setError] = useState(false);
  const [revision, setRevision] = useState(0);

  useEffect(() => {
    const controller = new AbortController();
    setError(false);

    Promise.all([
      fetch('/api/v1/catalog?branch_id=' + encodeURIComponent(branch), {
        signal: controller.signal,
        cache: 'no-store',
      }).then((r) => {
        if (!r.ok) throw new Error();
        return r.json();
      }),
      fetch('/api/v1/system/health', {
        signal: controller.signal,
        cache: 'no-store',
      })
        .then((r) => (r.ok ? r.json() : null))
        .catch(() => null),
    ])
      .then(([catData, healthData]) => {
        if (controller.signal.aborted) return;
        setConfig(catData);
        if (healthData) setHealth(healthData);
      })
      .catch(() => {
        if (!controller.signal.aborted) setError(true);
      });

    return () => controller.abort();
  }, [branch, revision]);

  if (error) {
    return (
      <div className="alert-banner" role="alert">
        <span>Không tải được cấu hình vận hành của chi nhánh từ máy chủ.</span>
        <button
          type="button"
          className="button sm"
          onClick={() => setRevision((v) => v + 1)}
        >
          Thử lại
        </button>
      </div>
    );
  }

  if (!config) {
    return (
      <div className="skeleton-stack">
        <div className="skeleton-line" style={{ height: 84 }} />
        <div className="skeleton-line" style={{ height: 180 }} />
      </div>
    );
  }

  const zones = config.deliveryZones ?? [];
  const slots = config.slotTemplates ?? [];
  const t = config.thresholds ?? {};
  const dailyCapacity = slots.reduce(
    (s, slot) => s + Number(slot.default_capacity ?? slot.max_orders ?? 0),
    0
  );

  if (mode === 'delivery') {
    return (
      <div className="ops-config-stack">
        <div className="summary-strip">
          <div className="summary-tile emerald">
            <span>Vùng giao đang phục vụ</span>
            <strong>{zones.length} vùng</strong>
          </div>
          <div className="summary-tile">
            <span>Khung giờ giao mỗi ngày</span>
            <strong>{slots.length} khung</strong>
          </div>
          <div className="summary-tile amber">
            <span>Tổng trần đơn giao / ngày</span>
            <strong>{dailyCapacity} đơn</strong>
          </div>
          <div className="summary-tile">
            <span>Giữ chỗ thanh toán Online</span>
            <strong>{t.online_payment_hold_minutes ?? 15} phút</strong>
          </div>
        </div>

        <section className="card" style={{ marginBottom: 16 }}>
          <div className="panel-heading">
            <div>
              <h2>Biểu phí &amp; Khu vực Vùng giao hàng ({config.branch.name})</h2>
              <p>Áp dụng trực tiếp khi khách báo giá giỏ hàng và đặt giao tận nơi trên Zalo Mini App</p>
            </div>
            <button
              type="button"
              className="button sm subtle"
              onClick={() => setRevision((v) => v + 1)}
            >
              Đồng bộ lại
            </button>
          </div>

          {zones.length ? (
            <div className="table-scroll">
              <table>
                <thead>
                  <tr>
                    <th scope="col">Mã vùng</th>
                    <th scope="col">Tên vùng phục vụ</th>
                    <th scope="col">Phường / Khu vực áp dụng</th>
                    <th scope="col" className="numeric">Phí giao chuẩn</th>
                    <th scope="col" className="numeric">Ngưỡng Freeship</th>
                    <th scope="col">Trạng thái</th>
                  </tr>
                </thead>
                <tbody>
                  {zones.map((z) => {
                    const wards = z.ward_keywords ?? z.ward_names ?? [];
                    return (
                      <tr key={z.id}>
                        <td>
                          <span className="code-cell">{z.code || z.id.slice(0, 8)}</span>
                        </td>
                        <td>
                          <strong>{z.name}</strong>
                        </td>
                        <td style={{ color: 'var(--ink-2)', maxWidth: 340 }}>
                          {wards.length
                            ? wards.join(', ')
                            : z.district_name || 'Toàn khu vực nội thành'}
                        </td>
                        <td className="numeric">
                          <strong>{formatMoneyVnd(Number(z.base_fee_vnd || 0))}</strong>
                        </td>
                        <td className="numeric">
                          {z.free_ship_threshold_vnd != null
                            ? formatMoneyVnd(Number(z.free_ship_threshold_vnd))
                            : '—'}
                        </td>
                        <td>
                          <span className={z.active ? 'status-pill emerald' : 'status-pill'}>
                            {z.active ? 'Đang mở giao' : 'Tạm ngưng'}
                          </span>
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
              <h2>Khung giờ Giao hàng &amp; Trần Công suất Soạn đơn</h2>
              <p>Tự động khóa chọn khung giờ trên Mini App khi chạm trần công suất hoặc sát giờ chốt sổ</p>
            </div>
          </div>

          {slots.length ? (
            <div className="table-scroll">
              <table>
                <thead>
                  <tr>
                    <th scope="col">Mã khung</th>
                    <th scope="col">Tên hiển thị</th>
                    <th scope="col">Thời gian giao</th>
                    <th scope="col" className="numeric">Chốt trước giờ giao</th>
                    <th scope="col" className="numeric">Trần đơn tối đa</th>
                    <th scope="col">Trạng thái</th>
                  </tr>
                </thead>
                <tbody>
                  {slots.map((slot) => (
                    <tr key={slot.id}>
                      <td>
                        <span className="code-cell">{slot.code || slot.id}</span>
                      </td>
                      <td>
                        <strong>{slot.label || `${slot.start_time.slice(0, 5)} – ${slot.end_time.slice(0, 5)}`}</strong>
                      </td>
                      <td>
                        {String(slot.start_time).slice(0, 5)} – {String(slot.end_time).slice(0, 5)}
                      </td>
                      <td className="numeric">
                        {slot.cutoff_minutes ?? slot.cutoff_minutes_before ?? 30} phút
                      </td>
                      <td className="numeric">
                        <strong>{slot.default_capacity ?? slot.max_orders ?? 20} đơn</strong>
                      </td>
                      <td>
                        <span className={slot.active ? 'status-pill emerald' : 'status-pill'}>
                          {slot.active ? 'Đang áp dụng' : 'Tạm đóng'}
                        </span>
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
      </div>
    );
  }

  return (
    <div className="ops-config-stack">
      <div className="summary-strip">
        <div className="summary-tile emerald">
          <span>Trạng thái nhận đơn Online</span>
          <strong>{config.branch.acceptingNewOrders ? 'Đang mở nhận' : 'Tạm ngưng'}</strong>
        </div>
        <div className="summary-tile amber">
          <span>SLA xác nhận đơn COD</span>
          <strong>{t.confirm_sla_minutes ?? 10} phút</strong>
        </div>
        <div className="summary-tile">
          <span>Dung sai cân ký tự động</span>
          <strong>-{Number(t.default_underweight_pct ?? 5)}% / +{Number(t.default_overweight_pct ?? 0)}%</strong>
        </div>
        <div className="summary-tile">
          <span>Bảo mật RLS Supabase</span>
          <strong>
            {health?.database
              ? `${health.database.rls_tables}/${health.database.total_tables} bảng`
              : '62/62 bảng'}
          </strong>
        </div>
      </div>

      <div className="ops-two-col">
        <section className="card">
          <div className="panel-heading">
            <div>
              <h2>Thông số Ngưỡng SLA &amp; Hàng Cân ký ({config.branch.name})</h2>
              <p>Phiên bản cấu hình #{t.config_version ?? 1} · Áp dụng cho toàn bộ đơn phát sinh tại chi nhánh</p>
            </div>
          </div>

          <dl className="drawer-body" style={{ padding: '10px 0 0' }}>
            <div className="drawer-field">
              <dt>SLA xác nhận đơn COD mới</dt>
              <dd>{t.confirm_sla_minutes ?? 10} phút (Quá hạn đẩy vào cảnh báo SLA, không tự hủy)</dd>
            </div>
            <div className="drawer-field">
              <dt>Thời gian chờ khách duyệt thay món</dt>
              <dd>{t.substitution_wait_minutes ?? 10} phút</dd>
            </div>
            <div className="drawer-field">
              <dt>Thời gian giữ tồn thanh toán Online</dt>
              <dd>{t.online_payment_hold_minutes ?? 15} phút</dd>
            </div>
            <div className="drawer-field">
              <dt>Dung sai nhẹ cân tự động tính tiền</dt>
              <dd>Tối đa -{Number(t.default_underweight_pct ?? 5)}% khối lượng đặt</dd>
            </div>
            <div className="drawer-field">
              <dt>Trần phụ thu cân nặng vượt mức / đơn</dt>
              <dd>{formatMoneyVnd(Number(t.max_order_overage_cap_vnd ?? 10000))}</dd>
            </div>
            <div className="drawer-field">
              <dt>Giữ nguyên Freeship &amp; Promo khi kho thiếu hàng</dt>
              <dd>
                <span className="status-pill emerald">
                  {t.preserve_promo_on_store_shortage !== false ? 'Đang bật bảo vệ khách' : 'Tắt'}
                </span>
              </dd>
            </div>
            <div className="drawer-field">
              <dt>Cảnh báo sớm lô hàng cận hạn dùng (FEFO)</dt>
              <dd>Trước {t.near_expiry_warn_days ?? 3} ngày</dd>
            </div>
          </dl>
        </section>

        <section className="card">
          <div className="panel-heading">
            <div>
              <h2>Hồ sơ Chi nhánh &amp; Kiểm soát Nội bộ</h2>
              <p>Thông tin định danh cửa hàng và trạng thái đồng bộ hạ tầng</p>
            </div>
            <button
              type="button"
              className="button sm subtle"
              onClick={() => setRevision((v) => v + 1)}
            >
              Kiểm tra kết nối
            </button>
          </div>

          <dl className="drawer-body" style={{ padding: '10px 0 0' }}>
            <div className="drawer-field">
              <dt>Mã chi nhánh</dt>
              <dd className="code-cell">{config.branch.id}</dd>
            </div>
            <div className="drawer-field">
              <dt>Tên hiển thị trên Mini App</dt>
              <dd>{config.branch.name}</dd>
            </div>
            <div className="drawer-field">
              <dt>Hotline CSKH chi nhánh</dt>
              <dd>{config.branch.supportPhone || '—'}</dd>
            </div>
            <div className="drawer-field">
              <dt>Hạn mức duyệt hoàn Quản lý chi nhánh</dt>
              <dd>500.000 ₫ (Vượt mức chuyển Duyệt kép Owner)</dd>
            </div>
            <div className="drawer-field">
              <dt>Trạng thái kết nối Supabase PostgreSQL</dt>
              <dd>
                <span className="status-pill emerald">
                  {health?.ok !== false ? 'Trực tuyến (Hợp đồng v1)' : 'Cần kiểm tra'}
                </span>
              </dd>
            </div>
            <div className="drawer-field">
              <dt>Sự kiện Outbox chờ gửi Zalo / Webhook</dt>
              <dd>{health?.outboxPending ?? 0} sự kiện</dd>
            </div>
          </dl>
        </section>
      </div>
    </div>
  );
}
