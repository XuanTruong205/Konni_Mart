export const PAGE_TO_PATH: Record<string, string> = {
  'Tổng quan': '/',
  'Đơn hàng': '/orders',
  'Vùng giao & Khung giờ': '/shipping/zones-slots',
  'Sản phẩm & Ngành hàng': '/catalog/products',
  'Lô hạn dùng & Tồn kho': '/inventory/batches',
  'Trang chủ & Chính sách': '/miniapp/cms',
  'Khuyến mại': '/marketing/promotions',
  'Khách hàng & Hội viên': '/crm/customers',
  'Khiếu nại & Đổi trả': '/crm/returns',
  'Đánh giá sản phẩm': '/crm/reviews',
  'Đối soát COD & Hoàn tiền': '/finance/cod-reconciliation',
  'Nhân viên & Phân quyền': '/system/staff',
};

export const LEGACY_PATH_REDIRECTS: Record<string, string> = {
  '/sla-alerts': '/orders?oms_ef=sla_overdue',
  '/orders/picking': '/orders?oms_tab=picking',
  '/shipping/shipments': '/orders?oms_tab=delivering',
  '/catalog/categories': '/catalog/products?tab=categories',
  '/catalog/pricing': '/catalog/products',
  '/inventory/ledger': '/inventory/batches?tab=ledger',
  '/inventory/purchase-orders': '/inventory/batches',
  '/inventory/documents': '/inventory/batches',
  '/inventory/suppliers': '/inventory/batches',
  '/crm/support-tickets': '/crm/returns?tab=tickets',
  '/marketing/loyalty': '/crm/customers?tab=loyalty',
  '/miniapp/policies': '/miniapp/cms?tab=policies',
  '/finance/payments': '/finance/cod-reconciliation?tab=payments',
  '/finance/refunds': '/finance/cod-reconciliation?tab=refunds',
  '/finance/accounting-periods': '/finance/cod-reconciliation',
  '/system/branches-sla': '/shipping/zones-slots?tab=branch',
  '/system/rbac': '/system/staff?tab=rbac',
  '/system/audit-logs': '/system/staff?tab=audit',
};

export const LEGACY_PAGE_TO_TARGET: Record<string, string> = {
  'Trung tâm SLA & Cảnh báo': '/orders?oms_ef=sla_overdue',
  'Giao vận': '/orders?oms_tab=delivering',
  'Sản phẩm & kho': '/catalog/products',
  'Ngành hàng & Nhóm SP': '/catalog/products?tab=categories',
  'Bảng giá & Lịch giá': '/catalog/products',
  'Sổ cái tồn kho': '/inventory/batches?tab=ledger',
  'Lô và hạn sử dụng': '/inventory/batches',
  'Đơn mua hàng (PO)': '/inventory/batches',
  'Phiếu kho': '/inventory/batches',
  'Nhà cung cấp': '/inventory/batches',
  'Khách hàng': '/crm/customers',
  'Hạng thành viên & Điểm': '/crm/customers?tab=loyalty',
  'Hỗ trợ & đổi trả': '/crm/returns?tab=tickets',
  'Yêu cầu hoàn & Duyệt kép': '/crm/returns',
  'Nội dung Mini App': '/miniapp/cms',
  'Chính sách & Thông báo Zalo': '/miniapp/cms?tab=policies',
  'Giao dịch': '/finance/cod-reconciliation?tab=payments',
  'Đối soát COD': '/finance/cod-reconciliation',
  'Phiếu hoàn tiền': '/finance/cod-reconciliation?tab=refunds',
  'Kỳ kế toán & Khóa sổ': '/finance/cod-reconciliation',
  'Chi nhánh & Ngưỡng SLA': '/shipping/zones-slots?tab=branch',
  'Nhân viên & quyền': '/system/staff',
  'Ma trận Phân quyền (RBAC)': '/system/staff?tab=rbac',
  'Nhật ký hoạt động': '/system/staff?tab=audit',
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

export function getLegacyRedirect(rawPathname: string): string | null {
  const pathname = normalizePathname(rawPathname);
  return LEGACY_PATH_REDIRECTS[pathname] ?? null;
}

export function getPagePath(nameOrPath: string): string {
  if (nameOrPath.startsWith('/')) return nameOrPath;
  return PAGE_TO_PATH[nameOrPath] ?? LEGACY_PAGE_TO_TARGET[nameOrPath] ?? '/';
}

export function parseAdminLocation(rawPathname: string): ParsedAdminRoute {
  const pathname = normalizePathname(rawPathname);

  if (pathname === '/login') {
    return { isLogin: true, page: 'Tổng quan', orderId: null, notFound: false };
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
