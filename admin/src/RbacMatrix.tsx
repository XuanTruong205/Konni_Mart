import React, { useEffect, useState } from 'react';

export type StaffRoleCode =
  | 'owner'
  | 'branch_manager'
  | 'picker'
  | 'warehouse'
  | 'shipper'
  | 'cskh'
  | 'accountant'
  | 'content_editor';

type PermLevel = 'full' | 'approve_l1' | 'write' | 'read' | 'none';

interface RoleDefinition {
  code: StaffRoleCode;
  name: string;
  shortName: string;
  scope: string;
  approvalLimit: string;
  piiAccess: string;
  summary: string;
}

export const ROLE_DEFINITIONS: RoleDefinition[] = [
  {
    code: 'owner',
    name: 'Quản trị tối cao (Owner)',
    shortName: 'Owner',
    scope: 'Toàn chuỗi chi nhánh',
    approvalLimit: 'Không giới hạn (Duyệt kép lớp 2)',
    piiAccess: 'Được phép (Có ghi vết lý do)',
    summary: 'Toàn quyền cấu hình hệ thống, phê duyệt hoàn tiền vượt hạn mức, mở/ngưng nhận đơn và phân quyền nhân sự.',
  },
  {
    code: 'branch_manager',
    name: 'Quản lý chi nhánh',
    shortName: 'QL Chi nhánh',
    scope: 'Chi nhánh được phân công',
    approvalLimit: 'Tối đa 500.000 ₫ / phiếu',
    piiAccess: 'Được phép khi bật cờ PII',
    summary: 'Điều hành toàn diện hoạt động bán hàng Mini App, kho, giao vận và duyệt đổi trả cấp 1 trong phạm vi chi nhánh.',
  },
  {
    code: 'picker',
    name: 'Nhân viên soạn hàng',
    shortName: 'Soạn hàng',
    scope: 'Khu vực kệ & đóng gói',
    approvalLimit: 'Soạn hàng & đóng gói đúng số lượng',
    piiAccess: 'Ẩn SĐT người mua',
    summary: 'Tiếp nhận đơn mới, nhặt hàng đúng size/số sữa theo lô Date FEFO và gửi xác nhận nếu hết hàng.',
  },
  {
    code: 'warehouse',
    name: 'Thủ kho & Nhập hàng',
    shortName: 'Thủ kho',
    scope: 'Kho hàng & Lô Date FEFO',
    approvalLimit: 'Quản lý lô Date & kiểm hàng hoàn',
    piiAccess: 'Cấm truy cập',
    summary: 'Theo dõi tồn khả dụng, nhập lô hạn dùng FEFO cho Sữa – Ăn dặm – TPCN và đối chiếu sổ cái tồn kho.',
  },
  {
    code: 'shipper',
    name: 'Nhân viên giao nhận',
    shortName: 'Shipper',
    scope: 'Chuyến giao được phân công',
    approvalLimit: 'Thu đúng số COD phải thu',
    piiAccess: 'Chỉ xem SĐT người nhận chuyến đang giao',
    summary: 'Nhận chuyến giao đi/thu hồi đổi trả, cập nhật kết quả giao hàng và nộp tiền mặt theo ca đối soát COD.',
  },
  {
    code: 'cskh',
    name: 'Chăm sóc khách hàng',
    shortName: 'CSKH',
    scope: 'Chi nhánh phụ trách',
    approvalLimit: 'Tạo đề xuất đổi trả (Không tự duyệt tiền)',
    piiAccess: 'Được phép khi bật cờ PII + nhập lý do',
    summary: 'Tư vấn Sữa – Bỉm – Combo đi sinh, xác nhận đổi món với khách, tiếp nhận khiếu nại móp méo/đổi trả và đánh giá.',
  },
  {
    code: 'accountant',
    name: 'Kế toán & Đối soát',
    shortName: 'Kế toán',
    scope: 'Tài chính chi nhánh / chuỗi',
    approvalLimit: 'Thực thi lệnh chi hoàn đã được duyệt',
    piiAccess: 'Cấm tra cứu SĐT tiếp thị',
    summary: 'Đối chiếu giao dịch SePay/ZaloPay/MoMo, chốt biên bản đối soát COD shipper và xác nhận chi hoàn tiền.',
  },
  {
    code: 'content_editor',
    name: 'Biên tập Mini App & Marketing',
    shortName: 'Marketing',
    scope: 'Nội dung & Ưu đãi Mini App',
    approvalLimit: 'Xuất bản CMS / Tạo mã giảm giá',
    piiAccess: 'Cấm truy cập dữ liệu cá nhân',
    summary: 'Quản trị banner Zalo Mini App, cấu hình chương trình khuyến mại, hạng thành viên và phiên bản chính sách.',
  },
];

interface MatrixRow {
  domain: string;
  module: string;
  sensitiveRule: string;
  perms: Record<StaffRoleCode, PermLevel>;
}

const MATRIX_ROWS: MatrixRow[] = [
  // 1. Điều hành & Đơn hàng
  {
    domain: 'Điều hành & Đơn hàng',
    module: 'Tổng quan',
    sensitiveRule: 'Chỉ hiển thị doanh thu thực thu cho cấp Quản lý & Chủ cửa hàng',
    perms: { owner: 'full', branch_manager: 'full', picker: 'none', warehouse: 'none', shipper: 'none', cskh: 'none', accountant: 'read', content_editor: 'none' },
  },
  {
    domain: 'Điều hành & Đơn hàng',
    module: 'Đơn hàng',
    sensitiveRule: 'Tách biệt 3 con số Đặt / Thực giao / Thực thu, kiểm đúng size/số sữa & khóa phiên bản 409',
    perms: { owner: 'full', branch_manager: 'full', picker: 'write', warehouse: 'write', shipper: 'write', cskh: 'write', accountant: 'read', content_editor: 'none' },
  },
  {
    domain: 'Điều hành & Đơn hàng',
    module: 'Vùng giao & Khung giờ',
    sensitiveRule: 'Điều khiển bật/tắt nhận đơn Online, biểu phí giao hàng và trần công suất khung giờ',
    perms: { owner: 'full', branch_manager: 'approve_l1', picker: 'none', warehouse: 'read', shipper: 'read', cskh: 'read', accountant: 'none', content_editor: 'none' },
  },
  // 2. Hàng hóa & Tồn kho
  {
    domain: 'Hàng hóa & Tồn kho',
    module: 'Sản phẩm & Ngành hàng',
    sensitiveRule: 'Quy định rõ giá bán, chế độ bảo quản mát/đông và ngành hàng hiển thị Mini App',
    perms: { owner: 'full', branch_manager: 'write', picker: 'read', warehouse: 'read', shipper: 'none', cskh: 'read', accountant: 'read', content_editor: 'write' },
  },
  {
    domain: 'Hàng hóa & Tồn kho',
    module: 'Lô hạn dùng & Tồn kho',
    sensitiveRule: 'Chuẩn xuất kho FEFO (khóa tự động lô hết hạn) và sổ cái bất biến chống trừ kép',
    perms: { owner: 'full', branch_manager: 'full', picker: 'read', warehouse: 'write', shipper: 'none', cskh: 'none', accountant: 'read', content_editor: 'none' },
  },
  // 3. Mặt tiền Mini App & Ưu đãi
  {
    domain: 'Mặt tiền Mini App & Ưu đãi',
    module: 'Trang chủ & Chính sách',
    sensitiveRule: 'Lưu trữ phiên bản nội dung Mini App và đóng dấu phiên bản chính sách trên từng đơn hàng',
    perms: { owner: 'full', branch_manager: 'approve_l1', picker: 'none', warehouse: 'none', shipper: 'none', cskh: 'read', accountant: 'none', content_editor: 'write' },
  },
  {
    domain: 'Mặt tiền Mini App & Ưu đãi',
    module: 'Khuyến mại',
    sensitiveRule: 'Khóa cứng trần ngân sách chiến dịch và bảo toàn ưu đãi khi thiếu hàng lỗi kho',
    perms: { owner: 'full', branch_manager: 'approve_l1', picker: 'none', warehouse: 'none', shipper: 'none', cskh: 'read', accountant: 'read', content_editor: 'write' },
  },
  // 4. Khách hàng & Hậu mãi
  {
    domain: 'Khách hàng & Hậu mãi',
    module: 'Khách hàng & Hội viên',
    sensitiveRule: 'Tra cứu SĐT bắt buộc cờ can_search_customer_phone + lưu audit_logs; điểm thưởng đồng bộ đơn hoàn trả',
    perms: { owner: 'full', branch_manager: 'read', picker: 'none', warehouse: 'none', shipper: 'none', cskh: 'read', accountant: 'read', content_editor: 'write' },
  },
  {
    domain: 'Khách hàng & Hậu mãi',
    module: 'Khiếu nại & Đổi trả',
    sensitiveRule: 'Hoàn > 500.000 ₫ yêu cầu 2 người duyệt độc lập (Quản lý CN + Owner); tách biệt ghi chú nội bộ',
    perms: { owner: 'full', branch_manager: 'approve_l1', picker: 'none', warehouse: 'read', shipper: 'none', cskh: 'write', accountant: 'read', content_editor: 'none' },
  },
  {
    domain: 'Khách hàng & Hậu mãi',
    module: 'Đánh giá sản phẩm',
    sensitiveRule: 'Chỉ khách mua đơn hoàn tất mới được gửi đánh giá xác thực lên trang chi tiết SP',
    perms: { owner: 'full', branch_manager: 'write', picker: 'none', warehouse: 'none', shipper: 'none', cskh: 'write', accountant: 'none', content_editor: 'read' },
  },
  // 5. Tài chính & Nội bộ
  {
    domain: 'Tài chính & Nội bộ',
    module: 'Đối soát COD & Hoàn tiền',
    sensitiveRule: 'Xác thực chữ ký webhook, tự tính variance_vnd ca COD và thực thi chi hoàn gắn Idempotency-Key',
    perms: { owner: 'full', branch_manager: 'approve_l1', picker: 'none', warehouse: 'none', shipper: 'read', cskh: 'read', accountant: 'write', content_editor: 'none' },
  },
  {
    domain: 'Tài chính & Nội bộ',
    module: 'Nhân viên & Phân quyền',
    sensitiveRule: 'Áp dụng đồng thời API + RLS 62/62 bảng, thu hồi phiên qua session_version và nhật ký Audit bất biến',
    perms: { owner: 'full', branch_manager: 'read', picker: 'none', warehouse: 'none', shipper: 'none', cskh: 'none', accountant: 'read', content_editor: 'none' },
  },
];

const permMeta: Record<PermLevel, { label: string; short: string; tone: string }> = {
  full: { label: 'Toàn quyền & Phê duyệt cuối', short: 'Toàn quyền', tone: 'brand' },
  approve_l1: { label: 'Thao tác & Duyệt hạn mức C1', short: 'Duyệt C1', tone: 'amber' },
  write: { label: 'Xem & Thực thi nghiệp vụ', short: 'Thao tác', tone: 'emerald' },
  read: { label: 'Chỉ xem dữ liệu', short: 'Chỉ xem', tone: 'indigo' },
  none: { label: 'Không có quyền truy cập', short: '—', tone: 'neutral' },
};

export function RbacMatrix({
  token,
  branch,
  onOpenModule,
}: {
  token: string;
  branch: string;
  onOpenModule: (page: string) => void;
}) {
  const [selectedRole, setSelectedRole] = useState<StaffRoleCode>('branch_manager');
  const [viewMode, setViewMode] = useState<'role' | 'matrix'>('role');
  const [domainFilter, setDomainFilter] = useState('all');
  const [staffRows, setStaffRows] = useState<{ role?: string; full_name?: string }[]>([]);

  useEffect(() => {
    const controller = new AbortController();
    fetch('/api/v1/admin/staff?branch_id=' + encodeURIComponent(branch), {
      headers: { Authorization: 'Bearer ' + token },
      signal: controller.signal,
    })
      .then((res) => (res.ok ? res.json() : { items: [] }))
      .then((data) => {
        if (!controller.signal.aborted && Array.isArray(data.items)) {
          setStaffRows(data.items);
        }
      })
      .catch(() => {});
    return () => controller.abort();
  }, [token, branch]);

  const roleCountMap = new Map<string, number>();
  for (const row of staffRows) {
    if (row.role) {
      roleCountMap.set(row.role, (roleCountMap.get(row.role) ?? 0) + 1);
    }
  }

  const activeDef =
    ROLE_DEFINITIONS.find((r) => r.code === selectedRole) ?? ROLE_DEFINITIONS[0];

  const domains = [...new Set(MATRIX_ROWS.map((r) => r.domain))];
  const visibleRows =
    domainFilter === 'all'
      ? MATRIX_ROWS
      : MATRIX_ROWS.filter((r) => r.domain === domainFilter);

  const accessibleCount = MATRIX_ROWS.filter(
    (r) => r.perms[selectedRole] !== 'none'
  ).length;
  const writeOrApproveCount = MATRIX_ROWS.filter((r) =>
    ['full', 'approve_l1', 'write'].includes(r.perms[selectedRole])
  ).length;

  return (
    <div className="rbac-workspace">
      <div className="summary-strip" aria-label="Tổng quan kiến trúc phân quyền">
        <div className="summary-tile">
          <span>Vai trò chuẩn hóa</span>
          <strong>{ROLE_DEFINITIONS.length} vai trò</strong>
        </div>
        <div className="summary-tile emerald">
          <span>Phân hệ nghiệp vụ</span>
          <strong>{MATRIX_ROWS.length} trang</strong>
        </div>
        <div className="summary-tile amber">
          <span>Ngưỡng phê duyệt kép</span>
          <strong>&gt; 500.000 ₫</strong>
        </div>
        <div className="summary-tile">
          <span>Bảo vệ cơ sở dữ liệu</span>
          <strong>62/62 bảng RLS</strong>
        </div>
      </div>

      {/* Role Selector Strip */}
      <section className="card" style={{ marginBottom: 16 }}>
        <div className="panel-heading" style={{ marginBottom: 12 }}>
          <div>
            <h2>Danh mục {ROLE_DEFINITIONS.length} Vai trò Vận hành Cửa hàng &amp; Mini App</h2>
            <p>Chọn một vai trò để kiểm tra phạm vi dữ liệu, hạn mức duyệt tài chính và quyền truy cập trên từng trang</p>
          </div>
          <button
            type="button"
            className="button sm subtle"
            onClick={() => onOpenModule('/system/staff')}
          >
            Quản lý tài khoản nhân sự
          </button>
        </div>

        <div className="rbac-role-grid">
          {ROLE_DEFINITIONS.map((role) => {
            const count = roleCountMap.get(role.code) ?? 0;
            const active = role.code === selectedRole;
            return (
              <button
                type="button"
                key={role.code}
                className={active ? 'rbac-role-card is-active' : 'rbac-role-card'}
                onClick={() => setSelectedRole(role.code)}
              >
                <div className="rbac-role-top">
                  <strong>{role.name}</strong>
                  <span className={active ? 'status-pill brand' : 'status-pill'}>
                    {count} nhân sự
                  </span>
                </div>
                <small>{role.scope}</small>
              </button>
            );
          })}
        </div>

        <div className="rbac-role-spotlight">
          <div className="rbac-spotlight-main">
            <span className="status-pill brand">{activeDef.code}</span>
            <h3>{activeDef.name}</h3>
            <p>{activeDef.summary}</p>
          </div>
          <dl className="rbac-spotlight-specs">
            <div>
              <dt>Phạm vi dữ liệu</dt>
              <dd>{activeDef.scope}</dd>
            </div>
            <div>
              <dt>Thẩm quyền phê duyệt</dt>
              <dd>{activeDef.approvalLimit}</dd>
            </div>
            <div>
              <dt>Tra cứu SĐT khách (PII)</dt>
              <dd>{activeDef.piiAccess}</dd>
            </div>
            <div>
              <dt>Độ phủ phân hệ</dt>
              <dd>
                Được mở {accessibleCount}/{MATRIX_ROWS.length} trang ({writeOrApproveCount} trang thao tác)
              </dd>
            </div>
          </dl>
        </div>
      </section>

      {/* Matrix Table Card */}
      <section className="card">
        <div className="list-toolbar">
          <div className="segmented" role="group" aria-label="Chế độ xem ma trận quyền">
            <button
              type="button"
              className={viewMode === 'role' ? 'is-active' : undefined}
              onClick={() => setViewMode('role')}
            >
              Chi tiết vai trò: {activeDef.shortName}
            </button>
            <button
              type="button"
              className={viewMode === 'matrix' ? 'is-active' : undefined}
              onClick={() => setViewMode('matrix')}
            >
              Ma trận tổng hợp {ROLE_DEFINITIONS.length} vai trò
            </button>
          </div>

          <select
            aria-label="Lọc theo nhóm phân hệ"
            value={domainFilter}
            onChange={(e) => setDomainFilter(e.target.value)}
          >
            <option value="all">Tất cả {domains.length} nhóm nghiệp vụ ({MATRIX_ROWS.length} trang)</option>
            {domains.map((d) => (
              <option key={d} value={d}>
                {d}
              </option>
            ))}
          </select>
        </div>

        {viewMode === 'role' ? (
          <div className="table-scroll">
            <table>
              <thead>
                <tr>
                  <th scope="col">Nhóm nghiệp vụ</th>
                  <th scope="col">Trang quản trị</th>
                  <th scope="col">Cấp quyền của {activeDef.shortName}</th>
                  <th scope="col">Xem</th>
                  <th scope="col">Tạo / Sửa</th>
                  <th scope="col">Phê duyệt</th>
                  <th scope="col">Quy tắc kiểm soát nội bộ &amp; Bảo mật</th>
                </tr>
              </thead>
              <tbody>
                {visibleRows.map((row) => {
                  const level = row.perms[selectedRole];
                  const meta = permMeta[level];
                  const canRead = level !== 'none';
                  const canWrite = ['full', 'approve_l1', 'write'].includes(level);
                  const canApprove = ['full', 'approve_l1'].includes(level);

                  return (
                    <tr
                      key={row.module}
                      className="clickable-row"
                      onClick={() => onOpenModule(row.module)}
                    >
                      <td style={{ color: 'var(--muted)', fontSize: 12 }}>
                        {row.domain}
                      </td>
                      <td>
                        <strong style={{ color: 'var(--ink)' }}>{row.module}</strong>
                      </td>
                      <td>
                        <span className={`status-pill ${meta.tone}`}>
                          {meta.label}
                        </span>
                      </td>
                      <td>
                        <span className={canRead ? 'status-pill emerald' : 'status-pill'}>
                          {canRead ? 'Cho phép' : 'Chặn'}
                        </span>
                      </td>
                      <td>
                        <span className={canWrite ? 'status-pill emerald' : 'status-pill'}>
                          {canWrite ? 'Cho phép' : 'Chặn'}
                        </span>
                      </td>
                      <td>
                        <span
                          className={
                            level === 'full'
                              ? 'status-pill brand'
                              : canApprove
                                ? 'status-pill amber'
                                : 'status-pill'
                          }
                        >
                          {level === 'full'
                            ? 'Duyệt cuối'
                            : canApprove
                              ? 'Hạn mức C1'
                              : 'Không'}
                        </span>
                      </td>
                      <td style={{ color: 'var(--ink-2)', fontSize: 12.5 }}>
                        {row.sensitiveRule}
                      </td>
                    </tr>
                  );
                })}
              </tbody>
            </table>
          </div>
        ) : (
          <div className="table-scroll">
            <table>
              <thead>
                <tr>
                  <th scope="col">Trang quản trị</th>
                  {ROLE_DEFINITIONS.map((r) => (
                    <th key={r.code} scope="col">
                      {r.shortName}
                    </th>
                  ))}
                </tr>
              </thead>
              <tbody>
                {visibleRows.map((row) => (
                  <tr
                    key={row.module}
                    className="clickable-row"
                    onClick={() => onOpenModule(row.module)}
                  >
                    <td>
                      <strong>{row.module}</strong>
                      <div>
                        <small style={{ color: 'var(--muted)' }}>{row.domain}</small>
                      </div>
                    </td>
                    {ROLE_DEFINITIONS.map((r) => {
                      const lv = row.perms[r.code];
                      const m = permMeta[lv];
                      return (
                        <td key={r.code}>
                          {lv === 'none' ? (
                            <span style={{ color: 'var(--subtle)' }}>—</span>
                          ) : (
                            <span className={`status-pill ${m.tone}`}>
                              {m.short}
                            </span>
                          )}
                        </td>
                      );
                    })}
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )}
      </section>
    </div>
  );
}
