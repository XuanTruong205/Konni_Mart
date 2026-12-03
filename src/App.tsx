import React, { useCallback, useEffect, useRef, useState } from 'react';
import { Overview, type SidebarCounts } from './Overview';
import { AdminList } from './AdminList';
import { StaffLogin } from './StaffLogin';
import { CatalogPanel } from './CatalogPanel';
import { RbacMatrix } from './RbacMatrix';
import { OperationsConfig } from './OperationsConfig';
import { OrdersWorkspace } from './OrdersWorkspace';
import { formatRoleLabel } from './admin-format';
import { getPagePath, isPlainLeftClick, parseAdminLocation } from './routes';
import './admin.css';

type NavIconName =
  | 'grid'
  | 'sla'
  | 'orders'
  | 'tag'
  | 'box'
  | 'users'
  | 'voucher'
  | 'wallet'
  | 'storefront'
  | 'shield'
  | 'branch';

interface NavNode {
  id: string;
  label: string;
  icon: NavIconName;
  page?: string;
  children?: string[];
}

interface NavSection {
  heading: string;
  items: NavNode[];
}

const navSections: NavSection[] = [
  {
    heading: 'ĐIỀU HÀNH TRUNG TÂM',
    items: [
      { id: 'overview', label: 'Tổng quan', icon: 'grid', page: 'Tổng quan' },
      {
        id: 'sla-command',
        label: 'Trung tâm SLA & Cảnh báo',
        icon: 'sla',
        page: 'Trung tâm SLA & Cảnh báo',
      },
    ],
  },
  {
    heading: 'ĐƠN HÀNG & GIAO VẬN',
    items: [
      {
        id: 'orders',
        label: 'Đơn hàng',
        icon: 'orders',
        page: 'Đơn hàng',
      },
      {
        id: 'shipping-ops',
        label: 'Giao vận & Khung giờ',
        icon: 'branch',
        children: ['Giao vận', 'Vùng giao & Khung giờ'],
      },
    ],
  },
  {
    heading: 'HÀNG HÓA & KHO VẬN',
    items: [
      {
        id: 'merchandising',
        label: 'Sản phẩm & Định giá',
        icon: 'tag',
        children: ['Sản phẩm & kho', 'Ngành hàng & Nhóm SP', 'Bảng giá & Lịch giá'],
      },
      {
        id: 'warehouse-fefo',
        label: 'Kho, Lô FEFO & Mua hàng',
        icon: 'box',
        children: [
          'Sổ cái tồn kho',
          'Lô và hạn sử dụng',
          'Đơn mua hàng (PO)',
          'Phiếu kho',
          'Nhà cung cấp',
        ],
      },
    ],
  },
  {
    heading: 'KHÁCH HÀNG & TIẾP THỊ',
    items: [
      {
        id: 'crm-support',
        label: 'Khách hàng & Hậu mãi',
        icon: 'users',
        children: [
          'Khách hàng',
          'Hỗ trợ & đổi trả',
          'Yêu cầu hoàn & Duyệt kép',
          'Đánh giá sản phẩm',
        ],
      },
      {
        id: 'growth-loyalty',
        label: 'Khuyến mại & Hội viên',
        icon: 'voucher',
        children: ['Khuyến mại', 'Hạng thành viên & Điểm'],
      },
      {
        id: 'miniapp-cms',
        label: 'Quản trị Zalo Mini App',
        icon: 'storefront',
        children: ['Nội dung Mini App', 'Chính sách & Thông báo Zalo'],
      },
    ],
  },
  {
    heading: 'TÀI CHÍNH & KẾ TOÁN',
    items: [
      {
        id: 'finance-cod',
        label: 'Thu ngân, COD & Khóa sổ',
        icon: 'wallet',
        children: [
          'Giao dịch',
          'Đối soát COD',
          'Phiếu hoàn tiền',
          'Kỳ kế toán & Khóa sổ',
        ],
      },
    ],
  },
  {
    heading: 'HỆ THỐNG & PHÂN QUYỀN',
    items: [
      {
        id: 'system-rbac',
        label: 'Chi nhánh, Nhân sự & RBAC',
        icon: 'shield',
        children: [
          'Chi nhánh & Ngưỡng SLA',
          'Nhân viên & quyền',
          'Ma trận Phân quyền (RBAC)',
          'Nhật ký hoạt động',
        ],
      },
    ],
  },
];

function NavIcon({ name }: { name: NavIconName }) {
  switch (name) {
    case 'grid':
      return (
        <svg className="nav-icon" viewBox="0 0 24 24" aria-hidden="true">
          <rect x="3.5" y="3.5" width="7" height="7" rx="1.8" />
          <rect x="13.5" y="3.5" width="7" height="7" rx="1.8" />
          <rect x="3.5" y="13.5" width="7" height="7" rx="1.8" />
          <rect x="13.5" y="13.5" width="7" height="7" rx="1.8" />
        </svg>
      );
    case 'sla':
      return (
        <svg className="nav-icon" viewBox="0 0 24 24" aria-hidden="true">
          <circle cx="12" cy="12.5" r="8" />
          <polyline points="12 8 12 12.5 15 14.5" />
          <line x1="9" y1="2.5" x2="15" y2="2.5" />
        </svg>
      );
    case 'orders':
      return (
        <svg className="nav-icon" viewBox="0 0 24 24" aria-hidden="true">
          <rect x="4.5" y="3.5" width="15" height="17" rx="2.2" />
          <line x1="8" y1="8.5" x2="16" y2="8.5" />
          <line x1="8" y1="12.5" x2="16" y2="12.5" />
          <line x1="8" y1="16.5" x2="12.5" y2="16.5" />
        </svg>
      );
    case 'branch':
      return (
        <svg className="nav-icon" viewBox="0 0 24 24" aria-hidden="true">
          <rect x="2.8" y="6" width="11.5" height="10" rx="1.6" />
          <path d="M14.3 9h3.6l2.8 3.2V16h-6.4V9Z" />
          <circle cx="7" cy="17.5" r="1.8" />
          <circle cx="17.5" cy="17.5" r="1.8" />
        </svg>
      );
    case 'tag':
      return (
        <svg className="nav-icon" viewBox="0 0 24 24" aria-hidden="true">
          <path d="M20.2 12.8 12.8 20.2a2 2 0 0 1-2.8 0L3.8 14V4h10l6.4 6a2 2 0 0 1 0 2.8Z" />
          <circle cx="8.5" cy="8.5" r="1.3" />
        </svg>
      );
    case 'box':
      return (
        <svg className="nav-icon" viewBox="0 0 24 24" aria-hidden="true">
          <path d="M3.5 9.5 5.2 4.8A1.8 1.8 0 0 1 6.9 3.6h10.2a1.8 1.8 0 0 1 1.7 1.2l1.7 4.7" />
          <path d="M3.5 9.5h17v9.2a1.8 1.8 0 0 1-1.8 1.8H5.3a1.8 1.8 0 0 1-1.8-1.8V9.5Z" />
          <path d="M9.5 14h5" />
        </svg>
      );
    case 'users':
      return (
        <svg className="nav-icon" viewBox="0 0 24 24" aria-hidden="true">
          <circle cx="9" cy="8" r="3.2" />
          <path d="M3.5 19.2c0-2.9 2.5-5.2 5.5-5.2s5.5 2.3 5.5 5.2" />
          <path d="M15.5 5.2a3 3 0 0 1 0 5.6" />
          <path d="M17.5 14.3c1.8.6 3 2.2 3 4.2" />
        </svg>
      );
    case 'voucher':
      return (
        <svg className="nav-icon" viewBox="0 0 24 24" aria-hidden="true">
          <path d="M3.5 7.5a2 2 0 0 1 2-2h13a2 2 0 0 1 2 2v2.3a2.2 2.2 0 0 0 0 4.4v2.3a2 2 0 0 1-2 2h-13a2 2 0 0 1-2-2v-2.3a2.2 2.2 0 0 0 0-4.4V7.5Z" />
          <line x1="10" y1="8.5" x2="10" y2="15.5" strokeDasharray="2 2" />
        </svg>
      );
    case 'wallet':
      return (
        <svg className="nav-icon" viewBox="0 0 24 24" aria-hidden="true">
          <path d="M4 6.5A2.5 2.5 0 0 1 6.5 4h11A2.5 2.5 0 0 1 20 6.5v11a2.5 2.5 0 0 1-2.5 2.5h-11A2.5 2.5 0 0 1 4 17.5v-11Z" />
          <path d="M15.5 12h4.5" />
          <circle cx="15.5" cy="12" r="1" />
          <line x1="7.5" y1="8.5" x2="12.5" y2="8.5" />
        </svg>
      );
    case 'storefront':
      return (
        <svg className="nav-icon" viewBox="0 0 24 24" aria-hidden="true">
          <rect x="3.5" y="4" width="17" height="16" rx="2.2" />
          <line x1="3.5" y1="9" x2="20.5" y2="9" />
          <line x1="9" y1="9" x2="9" y2="20" />
        </svg>
      );
    case 'shield':
      return (
        <svg className="nav-icon" viewBox="0 0 24 24" aria-hidden="true">
          <path d="M12 3.5 4.5 6.8v5.4c0 4.6 3.2 7.6 7.5 8.8 4.3-1.2 7.5-4.2 7.5-8.8V6.8L12 3.5Z" />
          <circle cx="12" cy="11" r="2" />
          <path d="M8.8 16c.8-1.4 1.9-2 3.2-2s2.4.6 3.2 2" />
        </svg>
      );
  }
}

function ChevronIcon({ open }: { open: boolean }) {
  return (
    <svg
      className={open ? 'nav-chevron is-open' : 'nav-chevron'}
      viewBox="0 0 24 24"
      aria-hidden="true"
    >
      <polyline points="6 9 12 15 18 9" />
    </svg>
  );
}

const pageDescriptions: Record<string, string> = {
  'Trung tâm SLA & Cảnh báo': 'Giám sát tập trung đơn COD sát hạn 10 phút, đơn chờ khách xác nhận lệch cân ký và yêu cầu hủy khẩn.',
  'Đơn hàng': 'Theo dõi đơn hàng đa kênh theo 5 trục trạng thái độc lập và đối chiếu 3 giá trị Đặt / Thực giao / Thực thu.',
  'Giao vận': 'Quản lý các chuyến giao đi, giao lại, thu hồi hàng hoàn và hạn mức tiền mặt COD shipper đang giữ.',
  'Vùng giao & Khung giờ': 'Thiết lập phạm vi phường/quận phục vụ, biểu phí giao hàng, ngưỡng Freeship và trần đơn mỗi khung giờ.',
  'Sản phẩm & kho': 'Hồ sơ chi tiết SKU, chế độ bảo quản mát/đông lạnh, quy tắc thay thế mặt hàng nhạy cảm và tồn khả dụng.',
  'Ngành hàng & Nhóm SP': 'Cấu trúc danh mục ngành hàng trên Mini App, nhóm biến thể quy cách và thời hạn cam kết độ tươi sống.',
  'Bảng giá & Lịch giá': 'Quản lý giá bán thường, giá khuyến mại theo từng chi nhánh và lịch hẹn giờ áp dụng bảng giá mới.',
  'Sổ cái tồn kho': 'Lịch sử biến động bất biến của 5 ngăn tồn kho (Vật lý, Đang giữ Online, Cách ly hàng lạnh, Hư hỏng, Quỹ Online).',
  'Lô và hạn sử dụng': 'Kiểm soát tồn kho theo từng lô nhập, cảnh báo cận hạn dùng và khóa tự động lô hết hạn.',
  'Đơn mua hàng (PO)': 'Quản lý đơn đặt hàng nhà cung cấp, tiến độ nhập kho từng phần và theo dõi công nợ mua hàng.',
  'Phiếu kho': 'Quản lý chứng từ nhập kho, điều chuyển liên chi nhánh, kiểm kê định kỳ và phiếu xuất hủy hao hụt.',
  'Nhà cung cấp': 'Danh bạ đối tác cung ứng thực phẩm/tiêu dùng, mã số thuế và điều khoản thanh toán công nợ.',
  'Khách hàng': 'Hồ sơ người mua hàng, tần suất chi tiêu và cơ chế tra cứu SĐT có kiểm soát quyền riêng tư (PII Audit).',
  'Hỗ trợ & đổi trả': 'Tiếp nhận và phân luồng xử lý phiếu hỗ trợ khách hàng theo mức độ ưu tiên và SLA phản hồi.',
  'Yêu cầu hoàn & Duyệt kép': 'Xử lý hoàn tiền/đổi trả với cơ chế phê duyệt 2 lớp độc lập (Quản lý CN + Owner) cho khoản trên 500.000 ₫.',
  'Đánh giá sản phẩm': 'Kiểm duyệt nhận xét chất lượng sản phẩm từ đơn hoàn tất và phản hồi chính thức của cửa hàng.',
  'Khuyến mại': 'Quản lý mã giảm giá, chương trình Freeship, trần ngân sách chiến dịch và quy tắc cộng gộp ưu đãi.',
  'Hạng thành viên & Điểm': 'Cấu hình bậc hạng hội viên, ngưỡng chi tiêu tích lũy và hệ số nhân điểm thưởng.',
  'Nội dung Mini App': 'Quản trị phiên bản nội dung trang chủ, banner chiến dịch trên Zalo Mini App và khôi phục tức thì.',
  'Chính sách & Thông báo Zalo': 'Quản lý phiên bản chính sách giao nhận, đổi trả, cân ký và mẫu tin thông báo gửi khách.',
  'Giao dịch': 'Đối chiếu dòng tiền thu qua VietQR SePay, ZaloPay, MoMo, tiền mặt và rà soát giao dịch webhook trễ.',
  'Đối soát COD': 'Chốt ca bàn giao tiền mặt của Shipper, đối chiếu số phải nộp và theo dõi xử lý khoản chênh lệch.',
  'Phiếu hoàn tiền': 'Thực thi và lưu vết chứng từ chi hoàn tiền qua chuyển khoản ngân hàng, cổng thanh toán hoặc tiền mặt.',
  'Kỳ kế toán & Khóa sổ': 'Quản lý đóng/mở kỳ kế toán chi nhánh nhằm bảo vệ toàn vẹn số liệu doanh thu sau chốt sổ.',
  'Chi nhánh & Ngưỡng SLA': 'Cấu hình thông tin cửa hàng, trạng thái mở nhận đơn Online và các ngưỡng SLA / dung sai vận hành.',
  'Nhân viên & quyền': 'Quản lý tài khoản nhân sự, phân quyền vai trò theo từng chi nhánh và thu hồi phiên đăng nhập từ xa.',
  'Ma trận Phân quyền (RBAC)': 'Bảng phân quyền chi tiết các vai trò vận hành trên toàn bộ 29 phân hệ, hạn mức phê duyệt và quyền dữ liệu nhạy cảm.',
  'Nhật ký hoạt động': 'Nhật ký kiểm toán hệ thống (Audit Logs) lưu vết toàn bộ thao tác nhạy cảm của nhân sự theo thời gian thực.',
};

const sessionKey = 'konni.staff.session';
const branchStorageKey = 'konni.staff.branch';
const defaultBranch = 'konni-main';

const normalize = (value: string) =>
  value
    .toLocaleLowerCase('vi')
    .normalize('NFD')
    .replace(/\p{M}/gu, '')
    .replace(/đ/g, 'd');

export const branchLabel = (id: string) => (id === defaultBranch ? 'Konni Main' : id);

interface Profile {
  full_name?: string;
  email?: string;
  is_owner?: boolean;
  roles?: { branch_id: string; role: string }[];
}

export function App() {
  const [token, setToken] = useState(
    () => sessionStorage.getItem(sessionKey) || localStorage.getItem(sessionKey) || ''
  );
  const [profile, setProfile] = useState<Profile>();
  const [retry, setRetry] = useState(0);
  const [error, setError] = useState('');
  const [branch, setBranchState] = useState(
    () => localStorage.getItem(branchStorageKey) || defaultBranch
  );
  const [routeState, setRouteState] = useState(() =>
    parseAdminLocation(window.location.pathname)
  );
  const page = routeState.page;
  const routeOrderId = routeState.orderId;

  const setBranch = useCallback((next: string | ((prev: string) => string)) => {
    setBranchState((prev) => {
      const resolved = typeof next === 'function' ? next(prev) : next;
      localStorage.setItem(branchStorageKey, resolved);
      return resolved;
    });
  }, []);
  const [expanded, setExpanded] = useState<Record<string, boolean>>({});
  const [mobile, setMobile] = useState(false);
  const [query, setQuery] = useState('');
  const [notifOpen, setNotifOpen] = useState(false);
  const [counts, setCounts] = useState<SidebarCounts>({});

  const search = useRef<HTMLInputElement>(null);
  const menu = useRef<HTMLButtonElement>(null);
  const notifRef = useRef<HTMLDivElement>(null);

  const expired = useCallback(() => {
    sessionStorage.removeItem(sessionKey);
    localStorage.removeItem(sessionKey);
    setToken('');
    setProfile(undefined);
    setError('');
    setCounts({});
  }, []);

  useEffect(() => {
    if (!token) return;
    const controller = new AbortController();
    setError('');
    fetch('/api/v1/admin/me', {
      headers: { Authorization: 'Bearer ' + token },
      signal: controller.signal,
    })
      .then(async (response) => {
        if (controller.signal.aborted) return;
        if (response.status === 401) {
          expired();
          return;
        }
        if (!response.ok) throw new Error();
        const identity: Profile = await response.json();
        if (controller.signal.aborted) return;
        setProfile(identity);
        const branches = identity.roles?.map((role) => role.branch_id) ?? [];
        setBranch((current) =>
          branches.length && !branches.includes(current) ? branches[0] : current
        );
      })
      .catch(() => {
        if (!controller.signal.aborted) setError('Chưa kết nối được máy chủ quản trị.');
      });
    return () => controller.abort();
  }, [token, retry, expired]);

  const navigateToPath = useCallback((targetPath: string, replace = false) => {
    const currentFull = window.location.pathname + window.location.search;
    if (currentFull !== targetPath) {
      if (replace) {
        window.history.replaceState(null, '', targetPath);
      } else {
        window.history.pushState(null, '', targetPath);
      }
    }
    const urlObj = new URL(targetPath, window.location.origin);
    setRouteState(parseAdminLocation(urlObj.pathname));
  }, []);

  // Listen to Browser Back / Forward buttons
  useEffect(() => {
    function onPopState() {
      setRouteState(parseAdminLocation(window.location.pathname));
    }
    window.addEventListener('popstate', onPopState);
    return () => window.removeEventListener('popstate', onPopState);
  }, []);

  // Enforce /login URL when unauthenticated, and normalize unknown / /login URLs when authenticated
  useEffect(() => {
    if (!token) {
      if (window.location.pathname !== '/login') {
        const returnTo = window.location.pathname + window.location.search;
        const loginUrl =
          returnTo && returnTo !== '/'
            ? `/login?redirect=${encodeURIComponent(returnTo)}`
            : '/login';
        window.history.replaceState(null, '', loginUrl);
        setRouteState(parseAdminLocation('/login'));
      }
      document.title = 'Đăng nhập — Konni Mart Admin';
      return;
    }

    if (window.location.pathname.replace(/\/+$/, '') === '/orders/picking') {
      navigateToPath('/orders?oms_tab=picking', true);
      return;
    }

    const parsed = parseAdminLocation(window.location.pathname);
    if (parsed.isLogin || parsed.notFound) {
      navigateToPath('/', true);
      return;
    }
    document.title = parsed.orderId
      ? `${parsed.orderId} · Đơn hàng — Konni Mart Admin`
      : `${parsed.page} — Konni Mart Admin`;
  }, [token, routeState.page, routeState.orderId, routeState.isLogin, routeState.notFound, navigateToPath]);

  useEffect(() => {
    for (const section of navSections) {
      for (const node of section.items) {
        if (node.children?.includes(page)) {
          setExpanded((prev) => (prev[node.id] ? prev : { ...prev, [node.id]: true }));
          return;
        }
      }
    }
  }, [page]);

  useEffect(() => {
    function handleKeys(event: KeyboardEvent) {
      if ((event.ctrlKey || event.metaKey) && event.key.toLowerCase() === 'k' && search.current) {
        event.preventDefault();
        search.current.focus();
      }
      if (event.key === 'Escape') {
        setQuery('');
        setNotifOpen(false);
        if (mobile) {
          setMobile(false);
          menu.current?.focus();
        }
      }
    }
    function handleOutside(event: MouseEvent) {
      if (notifRef.current && !notifRef.current.contains(event.target as Node)) {
        setNotifOpen(false);
      }
    }
    window.addEventListener('keydown', handleKeys);
    document.addEventListener('mousedown', handleOutside);
    return () => {
      window.removeEventListener('keydown', handleKeys);
      document.removeEventListener('mousedown', handleOutside);
    };
  }, [mobile]);

  function open(name: string) {
    const targetPath = getPagePath(name);
    navigateToPath(targetPath);
    setMobile(false);
    setQuery('');
    window.scrollTo(0, 0);
  }

  function toggleGroup(id: string) {
    setExpanded((prev) => ({ ...prev, [id]: !prev[id] }));
  }

  if (!token) {
    return (
      <StaffLogin
        onLogin={(value, remember) => {
          (remember ? localStorage : sessionStorage).setItem(sessionKey, value);
          const params = new URLSearchParams(window.location.search);
          const redirectRaw = params.get('redirect') || '/';
          const safeRedirect =
            redirectRaw.startsWith('/') && !redirectRaw.startsWith('//') && !redirectRaw.startsWith('/login')
              ? redirectRaw
              : '/';
          setToken(value);
          navigateToPath(safeRedirect, true);
        }}
      />
    );
  }

  if (!profile) {
    return (
      <main className="session-state">
        <div className="card session-card">
          <p role="status">{error || 'Đang khôi phục phiên làm việc…'}</p>
          {error && (
            <button className="button primary" onClick={() => setRetry((value) => value + 1)}>
              Kết nối lại
            </button>
          )}
        </div>
      </main>
    );
  }

  const branches = [
    ...new Set([branch, ...(profile.roles?.map((role) => role.branch_id) ?? [])]),
  ];

  const sectionTitleCase: Record<string, string> = {
    'ĐIỀU HÀNH TRUNG TÂM': 'Điều hành trung tâm',
    'ĐƠN HÀNG & GIAO VẬN': 'Đơn hàng & Giao vận',
    'HÀNG HÓA & KHO VẬN': 'Hàng hóa & Kho vận',
    'KHÁCH HÀNG & TIẾP THỊ': 'Khách hàng & Tiếp thị',
    'TÀI CHÍNH & KẾ TOÁN': 'Tài chính & Kế toán',
    'HỆ THỐNG & PHÂN QUYỀN': 'Hệ thống & Phân quyền',
  };

  const allPages = navSections.flatMap((section) =>
    section.items.flatMap((node) =>
      node.children
        ? node.children.map((child) => ({ item: child, groupName: node.label }))
        : node.page
          ? [{ item: node.page, groupName: sectionTitleCase[section.heading] ?? section.heading }]
          : []
    )
  );

  const matches = query.trim()
    ? allPages.filter(
        ({ item, groupName }) =>
          normalize(item).includes(normalize(query.trim())) ||
          normalize(groupName).includes(normalize(query.trim()))
      )
    : [];

  const currentBreadcrumbGroup =
    allPages.find((entry) => entry.item === page)?.groupName ?? 'Quản trị';

  const name = profile.full_name || profile.email || 'Nhân sự';
  const activeRole =
    profile.roles?.find((r) => r.branch_id === branch)?.role ??
    (profile.is_owner ? 'owner' : profile.roles?.[0]?.role);
  const overview = page === 'Tổng quan';

  const badgeByPage: Record<string, number | undefined> = {
    'Trung tâm SLA & Cảnh báo': counts.orders,
    'Đơn hàng': counts.orders,
    'Sản phẩm & kho': counts.lowStock,
    'Hỗ trợ & đổi trả': counts.approvals,
    'Yêu cầu hoàn & Duyệt kép': counts.approvals,
  };

  return (
    <div className="admin-shell">
      {mobile && (
        <button
          className="nav-scrim"
          aria-label="Đóng danh mục điều hướng"
          onClick={() => {
            setMobile(false);
            menu.current?.focus();
          }}
        />
      )}

      <aside
        id="admin-navigation"
        className={mobile ? 'admin-sidebar is-open' : 'admin-sidebar'}
      >
        <a
          href="/"
          className="mld-brand-card"
          onClick={(e) => {
            if (isPlainLeftClick(e)) {
              e.preventDefault();
              open('Tổng quan');
            }
          }}
        >
          <img src="/konni-mart-logo.jpg" width="40" height="40" alt="" />
          <span className="mld-brand-wordmark">
            <strong>KONNI</strong>
            <small>MART ADMIN</small>
          </span>
        </a>

        <div className="sidebar-workspace-label">
          KHÔNG GIAN QUẢN TRỊ
        </div>

        <nav className="mld-nav" aria-label="Các phân hệ quản trị">
          {navSections.map((section) => (
            <div className="mld-section" key={section.heading}>
              <div className="mld-section-heading">{section.heading}</div>

              <div className="mld-section-items">
                {section.items.map((node) => {
                  if (!node.children) {
                    const targetPage = node.page!;
                    const href = getPagePath(targetPage);
                    const isActive = page === targetPage;
                    const badge = badgeByPage[targetPage];
                    return (
                      <a
                        key={node.id}
                        href={href}
                        className={
                          isActive
                            ? 'mld-parent-item is-standalone-active'
                            : 'mld-parent-item'
                        }
                        aria-current={isActive ? 'page' : undefined}
                        onClick={(e) => {
                          if (isPlainLeftClick(e)) {
                            e.preventDefault();
                            open(targetPage);
                          }
                        }}
                      >
                        <NavIcon name={node.icon} />
                        <span className="mld-item-text">{node.label}</span>
                        {badge != null && badge > 0 && (
                          <span className="nav-badge">{badge}</span>
                        )}
                      </a>
                    );
                  }

                  const isOpen = Boolean(expanded[node.id]);
                  const hasActiveChild = node.children.includes(page);
                  const groupBadge = node.children.reduce(
                    (sum, child) => sum + (badgeByPage[child] ?? 0),
                    0
                  );

                  return (
                    <div className="mld-group" key={node.id}>
                      <button
                        type="button"
                        className={
                          hasActiveChild
                            ? 'mld-parent-item is-parent-active'
                            : 'mld-parent-item'
                        }
                        aria-expanded={isOpen}
                        onClick={() => toggleGroup(node.id)}
                      >
                        <NavIcon name={node.icon} />
                        <span className="mld-item-text">{node.label}</span>
                        {!isOpen && groupBadge > 0 && (
                          <span className="nav-badge">{groupBadge}</span>
                        )}
                        <ChevronIcon open={isOpen} />
                      </button>

                      {isOpen && (
                        <div className="mld-submenu">
                          {node.children.map((child) => {
                            const href = getPagePath(child);
                            const isChildActive = page === child;
                            const childBadge = badgeByPage[child];
                            return (
                              <a
                                key={child}
                                href={href}
                                className={
                                  isChildActive
                                    ? 'mld-subitem is-active'
                                    : 'mld-subitem'
                                }
                                aria-current={isChildActive ? 'page' : undefined}
                                onClick={(e) => {
                                  if (isPlainLeftClick(e)) {
                                    e.preventDefault();
                                    open(child);
                                  }
                                }}
                              >
                                <span className="mld-subdot" aria-hidden="true" />
                                <span className="mld-item-text">{child}</span>
                                {childBadge != null && childBadge > 0 && (
                                  <span className="nav-badge">{childBadge}</span>
                                )}
                              </a>
                            );
                          })}
                        </div>
                      )}
                    </div>
                  );
                })}
              </div>
            </div>
          ))}
        </nav>
      </aside>

      <div className="admin-workspace">
        <header className="admin-topbar">
          <button
            ref={menu}
            className="button sm mobile-menu"
            aria-expanded={mobile}
            aria-controls="admin-navigation"
            onClick={() => setMobile((active) => !active)}
          >
            Danh mục
          </button>

          <div className="mld-topbar-left">
            <div className="breadcrumb">
              <span>{overview ? 'Quản trị' : currentBreadcrumbGroup}</span>
              <span className="breadcrumb-sep" aria-hidden="true">
                /
              </span>
              <strong>{overview ? 'Tổng quan vận hành' : page}</strong>
            </div>
            <span className="mld-online-pill">
              <span className="mld-online-dot" aria-hidden="true" />
              Hệ thống trực tuyến
            </span>
          </div>

          <div className="mld-topbar-right">
            <label className="mld-top-branch">
              <select
                aria-label="Chọn chi nhánh vận hành"
                value={branch}
                onChange={(event) => setBranch(event.target.value)}
              >
                {branches.map((id) => (
                  <option key={id} value={id}>
                    {branchLabel(id)}
                  </option>
                ))}
              </select>
              <svg className="mld-top-chevron" viewBox="0 0 24 24" aria-hidden="true">
                <polyline points="6 9 12 15 18 9" />
              </svg>
            </label>

            <form
              className="module-search"
              role="search"
              onBlur={(event) => {
                if (!event.currentTarget.contains(event.relatedTarget)) setQuery('');
              }}
              onSubmit={(event) => {
                event.preventDefault();
                if (matches.length) open(matches[0].item);
              }}
            >
              <svg className="mld-top-search-icon" viewBox="0 0 24 24" aria-hidden="true">
                <circle cx="11" cy="11" r="6.8" />
                <line x1="16.2" y1="16.2" x2="20.5" y2="20.5" />
              </svg>
              <input
                ref={search}
                type="search"
                aria-label="Tìm nhanh phân hệ quản trị"
                placeholder="Tìm nhanh..."
                value={query}
                onChange={(event) => setQuery(event.target.value)}
              />
              {!query && <kbd>Ctrl+K</kbd>}
              {query.trim() && (
                <div className="search-results">
                  {matches.length ? (
                    matches.map(({ item, groupName }) => (
                      <button type="button" key={item} onClick={() => open(item)}>
                        <span>{item}</span>
                        <small>{groupName}</small>
                      </button>
                    ))
                  ) : (
                    <p>Không tìm thấy phân hệ phù hợp.</p>
                  )}
                </div>
              )}
            </form>

            <div className="mld-notif-wrap" ref={notifRef}>
              <button
                type="button"
                className="mld-top-icon-btn"
                aria-label="Thông báo vận hành"
                aria-expanded={notifOpen}
                onClick={() => setNotifOpen((v) => !v)}
              >
                <svg viewBox="0 0 24 24" aria-hidden="true">
                  <path d="M6 9.5a6 6 0 0 1 12 0c0 5.2 2.2 6.8 2.2 6.8H3.8S6 14.7 6 9.5Z" />
                  <path d="M10 19.2a2.2 2.2 0 0 0 4 0" />
                </svg>
                {((counts.orders ?? 0) + (counts.lowStock ?? 0) + (counts.approvals ?? 0)) > 0 && (
                  <span className="mld-notif-dot" aria-hidden="true" />
                )}
              </button>

              {notifOpen && (
                <div className="mld-notif-popover" role="dialog" aria-label="Thông báo hệ thống">
                  <strong>Thông báo vận hành</strong>
                  {((counts.orders ?? 0) + (counts.lowStock ?? 0) + (counts.approvals ?? 0)) > 0 ? (
                    <div className="mld-notif-items">
                      {(counts.orders ?? 0) > 0 && (
                        <button type="button" onClick={() => { setNotifOpen(false); open('Trung tâm SLA & Cảnh báo'); }}>
                          <span>Đơn hàng cần xử lý</span>
                          <b>{counts.orders}</b>
                        </button>
                      )}
                      {(counts.approvals ?? 0) > 0 && (
                        <button type="button" onClick={() => { setNotifOpen(false); open('Yêu cầu hoàn & Duyệt kép'); }}>
                          <span>Đổi trả chờ duyệt</span>
                          <b>{counts.approvals}</b>
                        </button>
                      )}
                      {(counts.lowStock ?? 0) > 0 && (
                        <button type="button" onClick={() => { setNotifOpen(false); open('Sản phẩm & kho'); }}>
                          <span>Sản phẩm sắp hết tồn</span>
                          <b>{counts.lowStock}</b>
                        </button>
                      )}
                    </div>
                  ) : (
                    <p>Hiện không có cảnh báo tồn đọng mới.</p>
                  )}
                </div>
              )}
            </div>

            <span className="topbar-divider" aria-hidden="true" />

            <div className="account">
              <span className="avatar" aria-hidden="true">
                {name
                  .trim()
                  .split(/\s+/)
                  .slice(-2)
                  .map((part) => part[0])
                  .join('')
                  .toUpperCase()}
              </span>
              <span className="account-meta">
                <strong>{name}</strong>
                <small>
                  {activeRole === 'owner'
                    ? 'Quản trị tối cao'
                    : formatRoleLabel(activeRole)}
                </small>
              </span>
              <button
                type="button"
                className="mld-top-icon-btn mld-logout-btn"
                aria-label="Đăng xuất"
                title="Đăng xuất"
                onClick={async () => {
                  try {
                    await fetch('/api/v1/admin/auth/logout', {
                      method: 'POST',
                      headers: { Authorization: 'Bearer ' + token },
                    });
                  } finally {
                    expired();
                  }
                }}
              >
                <svg viewBox="0 0 24 24" aria-hidden="true">
                  <path d="M10 19H6a2 2 0 0 1-2-2V7a2 2 0 0 1 2-2h4" />
                  <polyline points="15 16 19 12 15 8" />
                  <line x1="19" y1="12" x2="9" y2="12" />
                </svg>
              </button>
            </div>
          </div>
        </header>

        <main className="admin-content">
          {overview ? (
            <Overview
              key={branch}
              token={token}
              branch={branch}
              branches={branches}
              onBranchChange={setBranch}
              open={open}
              onExpired={expired}
              onCounts={setCounts}
            />
          ) : page === 'Đơn hàng' ? (
            <OrdersWorkspace
              key={'oms:' + branch}
              branch={branch}
              token={token}
              routeOrderId={routeOrderId}
              onSelectOrder={(nextId) => {
                const searchStr = window.location.search;
                const nextPath = nextId
                  ? `/orders/${encodeURIComponent(nextId)}${searchStr}`
                  : `/orders${searchStr}`;
                navigateToPath(nextPath);
              }}
              onExpired={expired}
              onOpenModule={open}
            />
          ) : (
            <>
              <div className="page-heading">
                <div className="page-heading-copy">
                  <h1>{page}</h1>
                  {pageDescriptions[page] && <p>{pageDescriptions[page]}</p>}
                </div>
                <div className="page-heading-meta">
                  <span className="status-pill emerald">Chi nhánh {branchLabel(branch)}</span>
                </div>
              </div>

              {page === 'Sản phẩm & kho' ? (
                <CatalogPanel key={branch} branch={branch} token={token} />
              ) : page === 'Ma trận Phân quyền (RBAC)' ? (
                <RbacMatrix
                  key={branch}
                  token={token}
                  branch={branch}
                  onOpenModule={open}
                />
              ) : page === 'Vùng giao & Khung giờ' ? (
                <OperationsConfig key={branch + ':delivery'} branch={branch} mode="delivery" />
              ) : page === 'Chi nhánh & Ngưỡng SLA' ? (
                <OperationsConfig key={branch + ':branch'} branch={branch} mode="branch" />
              ) : (
                <AdminList
                  key={page + ':' + branch}
                  page={page}
                  token={token}
                  branch={branch}
                  onExpired={expired}
                  onOpenRbac={() => open('Ma trận Phân quyền (RBAC)')}
                  canClaimOrders={Boolean(
                    profile.is_owner ||
                      profile.roles?.some(
                        (r) =>
                          r.branch_id === branch &&
                          ['owner', 'branch_manager', 'picker'].includes(r.role)
                      )
                  )}
                />
              )}
            </>
          )}
        </main>
      </div>
    </div>
  );
}
