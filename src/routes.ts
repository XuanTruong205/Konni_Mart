export const PAGE_TO_PATH: Record<string, string> = {
  'Tổng quan': '/',
  'Trung tâm SLA & Cảnh báo': '/sla-alerts',
  'Đơn hàng': '/orders',
  'Giao vận': '/shipping/shipments',
  'Vùng giao & Khung giờ': '/shipping/zones-slots',
  'Sản phẩm & kho': '/catalog/products',
  'Ngành hàng & Nhóm SP': '/catalog/categories',
  'Bảng giá & Lịch giá': '/catalog/pricing',
  'Sổ cái tồn kho': '/inventory/ledger',
  'Lô và hạn sử dụng': '/inventory/batches',
  'Đơn mua hàng (PO)': '/inventory/purchase-orders',
  'Phiếu kho': '/inventory/documents',
  'Nhà cung cấp': '/inventory/suppliers',
  'Khách hàng': '/crm/customers',
  'Hỗ trợ & đổi trả': '/crm/support-tickets',
  'Yêu cầu hoàn & Duyệt kép': '/crm/returns',
  'Đánh giá sản phẩm': '/crm/reviews',
  'Khuyến mại': '/marketing/promotions',
  'Hạng thành viên & Điểm': '/marketing/loyalty',
  'Nội dung Mini App': '/miniapp/cms',
  'Chính sách & Thông báo Zalo': '/miniapp/policies',
  'Giao dịch': '/finance/payments',
  'Đối soát COD': '/finance/cod-reconciliation',
  'Phiếu hoàn tiền': '/finance/refunds',
  'Kỳ kế toán & Khóa sổ': '/finance/accounting-periods',
  'Chi nhánh & Ngưỡng SLA': '/system/branches-sla',
  'Nhân viên & quyền': '/system/staff',
  'Ma trận Phân quyền (RBAC)': '/system/rbac',
  'Nhật ký hoạt động': '/system/audit-logs',
};

const PATH_TO_PAGE: Record<string, string> = Object.fromEntries(
  Object.entries(PAGE_TO_PATH).map(([page, path]) => [path, page])
);
PATH_TO_PAGE['/overview'] = 'Tổng quan';

export interface ParsedAdminRoute {
  isLogin: boolean;
  page: string;
  orderId: string | null;
  notFound: boolean;
}

export function normalizePathname(rawPathname: string): string {
  const trimmed = (rawPathname || '/').replace(/\/+$/, '');
  return trimmed || '/';
}

export function getPagePath(page: string): string {
  return PAGE_TO_PATH[page] || '/';
}

export function parseAdminLocation(rawPathname: string): ParsedAdminRoute {
  const pathname = normalizePathname(rawPathname);

  if (pathname === '/login') {
    return { isLogin: true, page: 'Tổng quan', orderId: null, notFound: false };
  }

  if (pathname === '/orders/picking') {
    return { isLogin: false, page: 'Đơn hàng', orderId: null, notFound: false };
  }

  const direct = PATH_TO_PAGE[pathname];
  if (direct) {
    return { isLogin: false, page: direct, orderId: null, notFound: false };
  }

  // Deep-link to a specific KM order dossier: /orders/KM261201-0021
  const orderMatch = /^\/orders\/(KM\d{6}-\d+)$/i.exec(pathname);
  if (orderMatch) {
    return {
      isLogin: false,
      page: 'Đơn hàng',
      orderId: orderMatch[1].toUpperCase(),
      notFound: false,
    };
  }

  return { isLogin: false, page: 'Tổng quan', orderId: null, notFound: true };
}

export function isPlainLeftClick(event: {
  button: number;
  metaKey: boolean;
  ctrlKey: boolean;
  shiftKey: boolean;
  altKey: boolean;
  defaultPrevented?: boolean;
}): boolean {
  return (
    !event.defaultPrevented &&
    event.button === 0 &&
    !event.metaKey &&
    !event.ctrlKey &&
    !event.shiftKey &&
    !event.altKey
  );
}
