import React, { useEffect, useState } from 'react';

export type StaffRoleCode =
  | 'owner'
  | 'branch_manager'
  | 'cashier'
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
    summary: 'Toàn quyền cấu hình hệ thống, phê duyệt hoàn tiền vượt hạn mức, khóa kỳ kế toán và phân quyền nhân sự.',
  },
  {
    code: 'branch_manager',
    name: 'Quản lý chi nhánh',
    shortName: 'QL Chi nhánh',
    scope: 'Chi nhánh được phân công',
    approvalLimit: 'Tối đa 500.000 ₫ / phiếu',
    piiAccess: 'Được phép khi bật cờ PII',
    summary: 'Điều hành toàn diện hoạt động bán hàng, kho, giao vận và duyệt đổi trả cấp 1 trong phạm vi chi nhánh.',
  },
  {
    code: 'cashier',
    name: 'Thu ngân tại quầy (POS)',
    shortName: 'Thu ngân',
    scope: 'Quầy POS chi nhánh',
    approvalLimit: 'Không có quyền duyệt hoàn',
    piiAccess: 'Bị chặn tra cứu toàn cục',
    summary: 'Tạo đơn bán trực tiếp tại quầy, thu tiền mặt/VietQR tại quầy và trừ trực tiếp sổ tồn trung tâm.',
  },
  {
    code: 'picker',
    name: 'Nhân viên soạn hàng',
    shortName: 'Soạn hàng',
    scope: 'Khu vực kệ & đóng gói',
    approvalLimit: 'Trong dung sai cân ký -5%',
    piiAccess: 'Ẩn SĐT người mua',
    summary: 'Tiếp nhận đơn mới, nhặt hàng theo lô FEFO, nhập gram cân ký thực tế và gửi yêu cầu xác nhận khi thiếu món.',
  },
  {
    code: 'warehouse',
    name: 'Thủ kho & Nhập hàng',
    shortName: 'Thủ kho',
    scope: 'Kho hàng & Lô FEFO',
    approvalLimit: 'Tạo phiếu kiểm kê / hủy chờ duyệt',
    piiAccess: 'Cấm truy cập',
    summary: 'Quản lý đơn mua PO, nhập lô hạn dùng, cách ly hàng lạnh hoàn về, kiểm kê tồn kho và bàn giao shipper.',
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
    summary: 'Xử lý phiếu hỗ trợ, xác nhận thay món/đổi giờ giao với khách, tiếp nhận khiếu nại hàng tươi sống và đánh giá.',
  },
  {
    code: 'accountant',
    name: 'Kế toán & Đối soát',
    shortName: 'Kế toán',
    scope: 'Tài chính chi nhánh / chuỗi',
    approvalLimit: 'Thực thi lệnh chi hoàn đã được duyệt',
    piiAccess: 'Cấm tra cứu SĐT tiếp thị',
    summary: 'Đối chiếu giao dịch SePay/ZaloPay/MoMo, chốt biên bản đối soát COD shipper, chi hoàn tiền và khóa kỳ kế toán.',
  },
  {
    code: 'content_editor',
    name: 'Biên tập Mini App & Marketing',
    shortName: 'Marketing',
    scope: 'Nội dung & Ưu đãi Mini App',
    approvalLimit: 'Xuất bản CMS / Tạo nháp mã giảm giá',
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
  // 1. Điều hành
  {
    domain: 'Điều hành trung tâm',
    module: 'Tổng quan',
    sensitiveRule: 'Chỉ hiển thị doanh thu thực thu cho cấp Quản lý & Chủ cửa hàng',
    perms: { owner: 'full', branch_manager: 'full', cashier: 'none', picker: 'none', warehouse: 'none', shipper: 'none', cskh: 'none', accountant: 'read', content_editor: 'none' },
  },
  {
    domain: 'Điều hành trung tâm',
    module: 'Trung tâm SLA & Cảnh báo',
    sensitiveRule: 'Theo dõi đơn COD > 10 phút, không tự động hủy đơn khách',
    perms: { owner: 'full', branch_manager: 'full', cashier: 'none', picker: 'write', warehouse: 'read', shipper: 'none', cskh: 'write', accountant: 'none', content_editor: 'none' },
  },
  {
    domain: 'Điều hành trung tâm',
    module: 'Bán hàng tại quầy (POS)',
    sensitiveRule: 'Khóa dòng sổ tồn trung tâm chống âm kho khi trùng đơn Online',
    perms: { owner: 'full', branch_manager: 'full', cashier: 'write', picker: 'none', warehouse: 'none', shipper: 'none', cskh: 'read', accountant: 'read', content_editor: 'none' },
  },
  // 2. Đơn hàng & Giao vận
  {
    domain: 'Đơn hàng & Giao vận',
    module: 'Đơn hàng',
    sensitiveRule: 'Tách biệt 3 con số Đặt / Thực giao / Thực thu & khóa phiên bản 409',
    perms: { owner: 'full', branch_manager: 'full', cashier: 'read', picker: 'read', warehouse: 'read', shipper: 'none', cskh: 'write', accountant: 'read', content_editor: 'none' },
  },
  {
    domain: 'Đơn hàng & Giao vận',
    module: 'Soạn hàng & Cân ký',
    sensitiveRule: 'Chặn đóng gói khi vượt dung sai cân ký hoặc dòng must_have thiếu hàng',
    perms: { owner: 'full', branch_manager: 'full', cashier: 'none', picker: 'write', warehouse: 'write', shipper: 'none', cskh: 'read', accountant: 'none', content_editor: 'none' },
  },
  {
    domain: 'Đơn hàng & Giao vận',
    module: 'Giao vận',
    sensitiveRule: 'Ghi nhận từng lần giao thất bại và hoàn hàng lạnh vào ngăn cách ly',
    perms: { owner: 'full', branch_manager: 'full', cashier: 'none', picker: 'none', warehouse: 'write', shipper: 'write', cskh: 'read', accountant: 'read', content_editor: 'none' },
  },
  {
    domain: 'Đơn hàng & Giao vận',
    module: 'Vùng giao & Khung giờ',
    sensitiveRule: 'Giới hạn trần công suất đơn theo từng khung giờ giao trong ngày',
    perms: { owner: 'full', branch_manager: 'approve_l1', cashier: 'none', picker: 'none', warehouse: 'read', shipper: 'read', cskh: 'read', accountant: 'none', content_editor: 'none' },
  },
  // 3. Hàng hóa & Định giá
  {
    domain: 'Hàng hóa & Giá bán',
    module: 'Sản phẩm & kho',
    sensitiveRule: 'Quy định rõ chế độ bảo quản mát/đông và quy tắc thay thế nhạy cảm',
    perms: { owner: 'full', branch_manager: 'write', cashier: 'read', picker: 'read', warehouse: 'read', shipper: 'none', cskh: 'read', accountant: 'read', content_editor: 'write' },
  },
  {
    domain: 'Hàng hóa & Giá bán',
    module: 'Ngành hàng & Nhóm SP',
    sensitiveRule: 'Thiết lập khung giờ khiếu nại độ tươi sống theo từng ngành hàng',
    perms: { owner: 'full', branch_manager: 'read', cashier: 'none', picker: 'none', warehouse: 'read', shipper: 'none', cskh: 'read', accountant: 'none', content_editor: 'write' },
  },
  {
    domain: 'Hàng hóa & Giá bán',
    module: 'Bảng giá & Lịch giá',
    sensitiveRule: 'Tăng price_version tự động để phát hiện lệch giá giỏ hàng lúc thanh toán',
    perms: { owner: 'full', branch_manager: 'approve_l1', cashier: 'read', picker: 'none', warehouse: 'read', shipper: 'none', cskh: 'read', accountant: 'read', content_editor: 'write' },
  },
  // 4. Kho vận & Mua hàng
  {
    domain: 'Kho, Lô FEFO & Thu mua',
    module: 'Sổ cái tồn kho',
    sensitiveRule: 'Mọi biến động tồn đều bất biến và gắn Idempotency-Key chống trừ kép',
    perms: { owner: 'full', branch_manager: 'read', cashier: 'none', picker: 'read', warehouse: 'read', shipper: 'none', cskh: 'none', accountant: 'read', content_editor: 'none' },
  },
  {
    domain: 'Kho, Lô FEFO & Thu mua',
    module: 'Lô và hạn sử dụng',
    sensitiveRule: 'Tự động khóa xuất bán lô hết hạn hoặc đang trong diện cách ly kiểm định',
    perms: { owner: 'full', branch_manager: 'full', cashier: 'none', picker: 'read', warehouse: 'write', shipper: 'none', cskh: 'none', accountant: 'read', content_editor: 'none' },
  },
  {
    domain: 'Kho, Lô FEFO & Thu mua',
    module: 'Đơn mua hàng (PO)',
    sensitiveRule: 'Đối chiếu số lượng đặt NCC, thực nhận và hàng từ chối lúc nhập kho',
    perms: { owner: 'full', branch_manager: 'approve_l1', cashier: 'none', picker: 'none', warehouse: 'write', shipper: 'none', cskh: 'none', accountant: 'read', content_editor: 'none' },
  },
  {
    domain: 'Kho, Lô FEFO & Thu mua',
    module: 'Phiếu kho',
    sensitiveRule: 'Phiếu kiểm kê lệch tồn hoặc hủy hàng bắt buộc cấp Quản lý phê duyệt',
    perms: { owner: 'full', branch_manager: 'approve_l1', cashier: 'none', picker: 'none', warehouse: 'write', shipper: 'none', cskh: 'none', accountant: 'read', content_editor: 'none' },
  },
  {
    domain: 'Kho, Lô FEFO & Thu mua',
    module: 'Nhà cung cấp',
    sensitiveRule: 'Quản lý điều khoản công nợ và danh mục mặt hàng cung ứng',
    perms: { owner: 'full', branch_manager: 'write', cashier: 'none', picker: 'none', warehouse: 'read', shipper: 'none', cskh: 'none', accountant: 'read', content_editor: 'none' },
  },
  // 5. CRM & Hậu mãi
  {
    domain: 'CRM & Hậu mãi',
    module: 'Khách hàng',
    sensitiveRule: 'Tra cứu SĐT bắt buộc cờ can_search_customer_phone + lưu audit_logs',
    perms: { owner: 'full', branch_manager: 'read', cashier: 'none', picker: 'none', warehouse: 'none', shipper: 'none', cskh: 'read', accountant: 'none', content_editor: 'none' },
  },
  {
    domain: 'CRM & Hậu mãi',
    module: 'Hỗ trợ & đổi trả',
    sensitiveRule: 'Ghi nhận nội dung trao đổi nội bộ tách biệt phản hồi gửi khách',
    perms: { owner: 'full', branch_manager: 'full', cashier: 'none', picker: 'none', warehouse: 'none', shipper: 'none', cskh: 'write', accountant: 'none', content_editor: 'none' },
  },
  {
    domain: 'CRM & Hậu mãi',
    module: 'Yêu cầu hoàn & Duyệt kép',
    sensitiveRule: 'Hoàn > 500.000 ₫ yêu cầu 2 người duyệt độc lập (Quản lý CN + Owner)',
    perms: { owner: 'full', branch_manager: 'approve_l1', cashier: 'none', picker: 'none', warehouse: 'read', shipper: 'none', cskh: 'write', accountant: 'read', content_editor: 'none' },
  },
  {
    domain: 'CRM & Hậu mãi',
    module: 'Đánh giá sản phẩm',
    sensitiveRule: 'Chỉ khách mua đơn hoàn tất mới được gửi đánh giá xác thực',
    perms: { owner: 'full', branch_manager: 'write', cashier: 'none', picker: 'none', warehouse: 'none', shipper: 'none', cskh: 'write', accountant: 'none', content_editor: 'read' },
  },
  // 6. Tiếp thị & Mini App
  {
    domain: 'Tiếp thị & Mini App',
    module: 'Khuyến mại',
    sensitiveRule: 'Khóa cứng trần ngân sách chiến dịch và bảo toàn ưu đãi khi thiếu hàng lỗi kho',
    perms: { owner: 'full', branch_manager: 'approve_l1', cashier: 'read', picker: 'none', warehouse: 'none', shipper: 'none', cskh: 'read', accountant: 'read', content_editor: 'write' },
  },
  {
    domain: 'Tiếp thị & Mini App',
    module: 'Hạng thành viên & Điểm',
    sensitiveRule: 'Hoàn trả điểm tự động theo tỷ lệ khi phát sinh trả hàng một phần',
    perms: { owner: 'full', branch_manager: 'read', cashier: 'none', picker: 'none', warehouse: 'none', shipper: 'none', cskh: 'read', accountant: 'read', content_editor: 'write' },
  },
  {
    domain: 'Tiếp thị & Mini App',
    module: 'Nội dung Mini App',
    sensitiveRule: 'Lưu trữ lịch sử phiên bản JSON, cho phép khôi phục (rollback) tức thì',
    perms: { owner: 'full', branch_manager: 'approve_l1', cashier: 'none', picker: 'none', warehouse: 'none', shipper: 'none', cskh: 'none', accountant: 'none', content_editor: 'write' },
  },
  {
    domain: 'Tiếp thị & Mini App',
    module: 'Chính sách & Thông báo Zalo',
    sensitiveRule: 'Đóng dấu phiên bản chính sách hiệu lực ngay trên từng đơn đặt hàng',
    perms: { owner: 'full', branch_manager: 'read', cashier: 'none', picker: 'none', warehouse: 'none', shipper: 'none', cskh: 'read', accountant: 'none', content_editor: 'write' },
  },
  // 7. Tài chính & Kế toán
  {
    domain: 'Tài chính & Kế toán',
    module: 'Giao dịch',
    sensitiveRule: 'Xác thực chữ ký webhook SePay/ZaloPay và cảnh báo tiền về muộn sau hủy',
    perms: { owner: 'full', branch_manager: 'read', cashier: 'none', picker: 'none', warehouse: 'none', shipper: 'none', cskh: 'none', accountant: 'write', content_editor: 'none' },
  },
  {
    domain: 'Tài chính & Kế toán',
    module: 'Đối soát COD',
    sensitiveRule: 'Tự tính variance_vnd, khóa đóng ca khi chưa phân công xử lý chênh lệch',
    perms: { owner: 'full', branch_manager: 'approve_l1', cashier: 'none', picker: 'none', warehouse: 'none', shipper: 'read', cskh: 'none', accountant: 'write', content_editor: 'none' },
  },
  {
    domain: 'Tài chính & Kế toán',
    module: 'Phiếu hoàn tiền',
    sensitiveRule: 'Chỉ thực thi chi hoàn sau khi yêu cầu đổi trả đã qua phê duyệt hợp lệ',
    perms: { owner: 'full', branch_manager: 'read', cashier: 'none', picker: 'none', warehouse: 'none', shipper: 'none', cskh: 'read', accountant: 'write', content_editor: 'none' },
  },
  {
    domain: 'Tài chính & Kế toán',
    module: 'Kỳ kế toán & Khóa sổ',
    sensitiveRule: 'Chặn sửa đổi chứng từ tài chính thuộc kỳ kế toán đã khóa sổ',
    perms: { owner: 'full', branch_manager: 'read', cashier: 'none', picker: 'none', warehouse: 'none', shipper: 'none', cskh: 'none', accountant: 'write', content_editor: 'none' },
  },
  // 8. Hệ thống & Bảo mật
  {
    domain: 'Hệ thống & Bảo mật',
    module: 'Chi nhánh & Ngưỡng SLA',
    sensitiveRule: 'Thay đổi SLA / dung sai cân ký chỉ dành cho Quản trị tối cao',
    perms: { owner: 'full', branch_manager: 'read', cashier: 'none', picker: 'none', warehouse: 'none', shipper: 'none', cskh: 'none', accountant: 'none', content_editor: 'none' },
  },
  {
    domain: 'Hệ thống & Bảo mật',
    module: 'Nhân viên & quyền',
    sensitiveRule: 'Tăng session_version để thu hồi ngay lập tức mọi phiên đang đăng nhập',
    perms: { owner: 'full', branch_manager: 'read', cashier: 'none', picker: 'none', warehouse: 'none', shipper: 'none', cskh: 'none', accountant: 'none', content_editor: 'none' },
  },
  {
    domain: 'Hệ thống & Bảo mật',
    module: 'Ma trận Phân quyền (RBAC)',
    sensitiveRule: 'Áp dụng đồng thời ở tầng Middleware API và Row-Level Security (62/62 bảng)',
    perms: { owner: 'full', branch_manager: 'read', cashier: 'none', picker: 'none', warehouse: 'none', shipper: 'none', cskh: 'none', accountant: 'none', content_editor: 'none' },
  },
  {
    domain: 'Hệ thống & Bảo mật',
    module: 'Nhật ký hoạt động',
    sensitiveRule: 'Bảng kiểm toán chỉ thêm mới (append-only), không cho phép xóa sửa lịch sử',
    perms: { owner: 'full', branch_manager: 'read', cashier: 'none', picker: 'none', warehouse: 'none', shipper: 'none', cskh: 'none', accountant: 'read', content_editor: 'none' },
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
          <strong>9 vai trò</strong>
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
            <h2>Danh mục 9 Vai trò Vận hành Chuỗi &amp; Chi nhánh</h2>
            <p>Chọn một vai trò để kiểm tra phạm vi dữ liệu, hạn mức duyệt tài chính và quyền truy cập trên từng trang</p>
          </div>
          <button
            type="button"
            className="button sm subtle"
            onClick={() => onOpenModule('Nhân viên & quyền')}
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
              Ma trận tổng hợp 9 vai trò
            </button>
          </div>

          <select
            aria-label="Lọc theo nhóm phân hệ"
            value={domainFilter}
            onChange={(e) => setDomainFilter(e.target.value)}
          >
            <option value="all">Tất cả 8 nhóm nghiệp vụ ({MATRIX_ROWS.length} trang)</option>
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
