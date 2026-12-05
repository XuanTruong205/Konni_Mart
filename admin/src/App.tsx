import React, { useCallback, useEffect, useRef, useState } from 'react';
import { Overview, type SidebarCounts } from './Overview';
import { AdminList } from './AdminList';
import { StaffLogin } from './StaffLogin';
import { CatalogPanel } from './CatalogPanel';
import { RbacMatrix } from './RbacMatrix';
import { OperationsConfig } from './OperationsConfig';
import { StorefrontCmsPanel } from './StorefrontCmsPanel';
import { StaffPanel } from './StaffPanel';
import { CodReconciliationPanel } from './CodReconciliationPanel';
import { PromotionsPanel } from './PromotionsPanel';
import { InventoryBatchesPanel } from './InventoryBatchesPanel';
import { CustomersPanel } from './CustomersPanel';
import { OrdersWorkspace } from './OrdersWorkspace';
import { formatRoleLabel } from './admin-format';
import { getLegacyRedirect, getPagePath, isPlainLeftClick, parseAdminLocation } from './routes';
import './admin.css';

type NavIconName =
  | 'grid'
  | 'orders'
  | 'branch'
  | 'tag'
  | 'box'
  | 'storefront'
  | 'voucher'
  | 'users'
  | 'returns'
  | 'star'
  | 'wallet'
  | 'shield';

interface NavNode {
  id: string;
  label: string;
  icon: NavIconName;
  page: string;
}

interface NavSection {
  heading: string;
  items: NavNode[];
}

const navSections: NavSection[] = [
  {
    heading: 'ĐIỀU HÀNH & ĐƠN HÀNG',
    items: [
      { id: 'overview', label: 'Tổng quan', icon: 'grid', page: 'Tổng quan' },
      { id: 'orders', label: 'Đơn hàng', icon: 'orders', page: 'Đơn hàng' },
      { id: 'zones-slots', label: 'Vùng giao & Khung giờ', icon: 'branch', page: 'Vùng giao & Khung giờ' },
    ],
  },
  {
    heading: 'HÀNG HÓA & TỒN KHO',
    items: [
      { id: 'catalog', label: 'Sản phẩm & Ngành hàng', icon: 'tag', page: 'Sản phẩm & Ngành hàng' },
      { id: 'batches', label: 'Lô hạn dùng & Tồn kho', icon: 'box', page: 'Lô hạn dùng & Tồn kho' },
    ],
  },
  {
    heading: 'MẶT TIỀN MINI APP & ƯU ĐÃI',
    items: [
      { id: 'miniapp-cms', label: 'Trang chủ & Chính sách', icon: 'storefront', page: 'Trang chủ & Chính sách' },
      { id: 'promotions', label: 'Khuyến mại', icon: 'voucher', page: 'Khuyến mại' },
    ],
  },
  {
    heading: 'KHÁCH HÀNG & HẬU MÃI',
    items: [
      { id: 'customers', label: 'Khách hàng & Hội viên', icon: 'users', page: 'Khách hàng & Hội viên' },
      { id: 'returns', label: 'Khiếu nại & Đổi trả', icon: 'returns', page: 'Khiếu nại & Đổi trả' },
      { id: 'reviews', label: 'Đánh giá sản phẩm', icon: 'star', page: 'Đánh giá sản phẩm' },
    ],
  },
  {
    heading: 'TÀI CHÍNH & NỘI BỘ',
    items: [
      { id: 'finance-cod', label: 'Đối soát COD & Hoàn tiền', icon: 'wallet', page: 'Đối soát COD & Hoàn tiền' },
      { id: 'staff-rbac', label: 'Nhân viên & Phân quyền', icon: 'shield', page: 'Nhân viên & Phân quyền' },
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
    case 'storefront':
      return (
        <svg className="nav-icon" viewBox="0 0 24 24" aria-hidden="true">
          <rect x="3.5" y="4" width="17" height="16" rx="2.2" />
          <line x1="3.5" y1="9" x2="20.5" y2="9" />
          <line x1="9" y1="9" x2="9" y2="20" />
        </svg>
      );
    case 'voucher':
      return (
        <svg className="nav-icon" viewBox="0 0 24 24" aria-hidden="true">
          <path d="M3.5 7.5a2 2 0 0 1 2-2h13a2 2 0 0 1 2 2v2.3a2.2 2.2 0 0 0 0 4.4v2.3a2 2 0 0 1-2 2h-13a2 2 0 0 1-2-2v-2.3a2.2 2.2 0 0 0 0-4.4V7.5Z" />
          <line x1="10" y1="8.5" x2="10" y2="15.5" strokeDasharray="2 2" />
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
    case 'returns':
      return (
        <svg className="nav-icon" viewBox="0 0 24 24" aria-hidden="true">
          <path d="M9 14 4 9l5-5" />
          <path d="M4 9h10.5a5.5 5.5 0 0 1 0 11H11" />
        </svg>
      );
    case 'star':
      return (
        <svg className="nav-icon" viewBox="0 0 24 24" aria-hidden="true">
          <path d="m12 3.8 2.5 5.1 5.6.8-4 3.9.9 5.6-5-2.6-5 2.6.9-5.6-4-3.9 5.6-.8L12 3.8Z" />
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

const pageDescriptions: Record<string, string> = {
  'Vùng giao & Khung giờ': 'Thiết lập khu vực giao hàng, phí ship, ngưỡng Freeship, trần khung giờ và trạng thái mở bán chi nhánh.',
  'Sản phẩm & Ngành hàng': 'Quản lý danh mục sản phẩm, giá bán, tồn khả dụng và cơ cấu ngành hàng hiển thị trên Zalo Mini App.',
  'Lô hạn dùng & Tồn kho': 'Kiểm soát lô hàng theo chuẩn xuất trước FEFO, hạn sử dụng và sổ cái biến động tồn kho.',
  'Trang chủ & Chính sách': 'Quản trị nội dung trang chủ, thông báo đầu trang và chính sách giao nhận/đổi trả trên Zalo Mini App.',
  'Khuyến mại': 'Quản lý mã giảm giá, chương trình Freeship và điều kiện áp dụng tại bước thanh toán Mini App.',
  'Khách hàng & Hội viên': 'Hồ sơ người mua hàng, tần suất đặt đơn, hạng thành viên và lịch sử điểm thưởng.',
  'Khiếu nại & Đổi trả': 'Xử lý yêu cầu hoàn tiền (duyệt kép > 500.000 ₫) và phiếu hỗ trợ chăm sóc khách hàng.',
  'Đánh giá sản phẩm': 'Kiểm duyệt nhận xét chất lượng sản phẩm từ đơn hoàn tất và phản hồi chính thức của cửa hàng.',
  'Đối soát COD & Hoàn tiền': 'Theo dõi ca thu tiền mặt COD shipper, chứng từ chi hoàn tiền và sổ giao dịch thanh toán.',
  'Nhân viên & Phân quyền': 'Quản lý tài khoản nhân sự, ma trận phân quyền vai trò và nhật ký kiểm toán hoạt động.',
};

interface WorkspaceTabDef {
  id: string;
  label: string;
  listPage?: string;
}

const WORKSPACE_TABS: Record<string, WorkspaceTabDef[]> = {
  'Vùng giao & Khung giờ': [
    { id: 'delivery', label: 'Vùng giao & Khung giờ' },
    { id: 'branch', label: 'Mở bán & Ngưỡng SLA' },
  ],
  'Sản phẩm & Ngành hàng': [
    { id: 'products', label: 'Sản phẩm & Giá bán' },
    { id: 'categories', label: 'Ngành hàng Mini App' },
  ],
  'Lô hạn dùng & Tồn kho': [
    { id: 'batches', label: 'Lô hàng & Hạn dùng' },
    { id: 'ledger', label: 'Sổ cái tồn kho', listPage: 'Sổ cái tồn kho' },
  ],
  'Trang chủ & Chính sách': [
    { id: 'cms', label: 'Nội dung Trang chủ' },
    { id: 'policies', label: 'Chính sách Cửa hàng' },
  ],
  'Khách hàng & Hội viên': [
    { id: 'customers', label: 'Danh sách Khách hàng' },
    { id: 'loyalty', label: 'Hạng thành viên & Điểm', listPage: 'Hạng thành viên & Điểm' },
  ],
  'Khiếu nại & Đổi trả': [
    { id: 'returns', label: 'Yêu cầu hoàn & Duyệt kép', listPage: 'Yêu cầu hoàn & Duyệt kép' },
    { id: 'tickets', label: 'Phiếu hỗ trợ CSKH', listPage: 'Hỗ trợ & đổi trả' },
  ],
  'Đối soát COD & Hoàn tiền': [
    { id: 'cod', label: 'Đối soát COD' },
    { id: 'refunds', label: 'Phiếu hoàn tiền', listPage: 'Phiếu hoàn tiền' },
    { id: 'payments', label: 'Sổ giao dịch', listPage: 'Giao dịch' },
  ],
  'Nhân viên & Phân quyền': [
    { id: 'staff', label: 'Tài khoản Nhân sự' },
    { id: 'rbac', label: 'Ma trận Phân quyền RBAC' },
    { id: 'audit', label: 'Nhật ký hoạt động', listPage: 'Nhật ký hoạt động' },
  ],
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

export const branchLabel = (id: string) => (id === defaultBranch ? 'Konni Mart Cam Ranh' : id);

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
  const [routeState, setRouteState] = useState(() => ({
    ...parseAdminLocation(window.location.pathname),
    search: window.location.search,
  }));
  const page = routeState.page;
  const routeOrderId = routeState.orderId;

  const setBranch = useCallback((next: string | ((prev: string) => string)) => {
    setBranchState((prev) => {
      const resolved = typeof next === 'function' ? next(prev) : next;
      localStorage.setItem(branchStorageKey, resolved);
      return resolved;
    });
  }, []);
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
    setRouteState({
      ...parseAdminLocation(urlObj.pathname),
      search: urlObj.search,
    });
  }, []);

  // Listen to Browser Back / Forward buttons
  useEffect(() => {
    function onPopState() {
      setRouteState({
        ...parseAdminLocation(window.location.pathname),
        search: window.location.search,
      });
    }
    window.addEventListener('popstate', onPopState);
    return () => window.removeEventListener('popstate', onPopState);
  }, []);

  // Enforce /login URL when unauthenticated, and redirect legacy / unknown URLs when authenticated
  useEffect(() => {
    if (!token) {
      if (window.location.pathname !== '/login') {
        const returnTo = window.location.pathname + window.location.search;
        const loginUrl =
          returnTo && returnTo !== '/'
            ? `/login?redirect=${encodeURIComponent(returnTo)}`
            : '/login';
        window.history.replaceState(null, '', loginUrl);
        setRouteState({
          ...parseAdminLocation('/login'),
          search: window.location.search,
        });
      }
      document.title = 'Đăng nhập — Konni Mart Admin';
      return;
    }

    const legacyTarget = getLegacyRedirect(window.location.pathname);
    if (legacyTarget) {
      navigateToPath(legacyTarget, true);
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
    'ĐIỀU HÀNH & ĐƠN HÀNG': 'Điều hành & Đơn hàng',
    'HÀNG HÓA & TỒN KHO': 'Hàng hóa & Tồn kho',
    'MẶT TIỀN MINI APP & ƯU ĐÃI': 'Mặt tiền Mini App & Ưu đãi',
    'KHÁCH HÀNG & HẬU MÃI': 'Khách hàng & Hậu mãi',
    'TÀI CHÍNH & NỘI BỘ': 'Tài chính & Nội bộ',
  };

  const allPages = navSections.flatMap((section) =>
    section.items.map((node) => ({
      item: node.page,
      groupName: sectionTitleCase[section.heading] ?? section.heading,
    }))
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
    'Đơn hàng': counts.orders,
    'Sản phẩm & Ngành hàng': counts.lowStock,
    'Khiếu nại & Đổi trả': counts.approvals,
  };

  const pageTabs = WORKSPACE_TABS[page];
  const requestedTab = new URLSearchParams(routeState.search).get('tab');
  const activeTab = pageTabs
    ? pageTabs.find((tab) => tab.id === requestedTab) ?? pageTabs[0]
    : undefined;
  const activeTabId = activeTab?.id ?? '';
  const canClaimOrders = Boolean(
    profile.is_owner ||
      profile.roles?.some(
        (r) =>
          r.branch_id === branch &&
          ['owner', 'branch_manager', 'picker'].includes(r.role)
      )
  );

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
                  const targetPage = node.page;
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
                        <button type="button" onClick={() => { setNotifOpen(false); open('/orders?oms_tab=pending'); }}>
                          <span>Đơn hàng cần xử lý</span>
                          <b>{counts.orders}</b>
                        </button>
                      )}
                      {(counts.approvals ?? 0) > 0 && (
                        <button type="button" onClick={() => { setNotifOpen(false); open('/crm/returns'); }}>
                          <span>Đổi trả chờ duyệt</span>
                          <b>{counts.approvals}</b>
                        </button>
                      )}
                      {(counts.lowStock ?? 0) > 0 && (
                        <button type="button" onClick={() => { setNotifOpen(false); open('/catalog/products'); }}>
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

              {pageTabs && (
                <nav className="workspace-tabs" aria-label={'Phân mục ' + page}>
                  {pageTabs.map((tab, idx) => {
                    const basePath = getPagePath(page);
                    const href = idx === 0 ? basePath : `${basePath}?tab=${tab.id}`;
                    const isTabActive = activeTabId === tab.id;
                    return (
                      <a
                        key={tab.id}
                        href={href}
                        className={isTabActive ? 'workspace-tab is-active' : 'workspace-tab'}
                        aria-current={isTabActive ? 'page' : undefined}
                        onClick={(e) => {
                          if (isPlainLeftClick(e)) {
                            e.preventDefault();
                            navigateToPath(href);
                          }
                        }}
                      >
                        {tab.label}
                      </a>
                    );
                  })}
                </nav>
              )}

              {page === 'Sản phẩm & Ngành hàng' ? (
                <CatalogPanel
                  key={branch}
                  branch={branch}
                  token={token}
                  activeTab={activeTabId === 'categories' ? 'categories' : 'products'}
                  onExpired={expired}
                />
              ) : page === 'Vùng giao & Khung giờ' ? (
                <OperationsConfig
                  key={branch}
                  branch={branch}
                  token={token}
                  mode={activeTabId === 'branch' ? 'branch' : 'delivery'}
                  onExpired={expired}
                />
              ) : page === 'Trang chủ & Chính sách' ? (
                <StorefrontCmsPanel
                  key={branch}
                  branch={branch}
                  token={token}
                  activeTab={activeTabId === 'policies' ? 'policies' : 'cms'}
                  onExpired={expired}
                />
              ) : page === 'Khuyến mại' ? (
                <PromotionsPanel key={branch} branch={branch} token={token} onExpired={expired} />
              ) : page === 'Lô hạn dùng & Tồn kho' && activeTabId === 'batches' ? (
                <InventoryBatchesPanel
                  key={branch}
                  branch={branch}
                  token={token}
                  onExpired={expired}
                />
              ) : page === 'Khách hàng & Hội viên' && activeTabId === 'customers' ? (
                <CustomersPanel
                  key={branch}
                  branch={branch}
                  token={token}
                  onExpired={expired}
                />
              ) : page === 'Đối soát COD & Hoàn tiền' && activeTabId === 'cod' ? (
                <CodReconciliationPanel
                  key={branch}
                  branch={branch}
                  token={token}
                  onExpired={expired}
                />
              ) : page === 'Nhân viên & Phân quyền' && activeTabId === 'staff' ? (
                <StaffPanel
                  key={branch}
                  branch={branch}
                  token={token}
                  isOwner={Boolean(profile.is_owner)}
                  currentEmail={profile.email}
                  onExpired={expired}
                />
              ) : page === 'Nhân viên & Phân quyền' && activeTabId === 'rbac' ? (
                <RbacMatrix
                  key={branch}
                  token={token}
                  branch={branch}
                  onOpenModule={open}
                />
              ) : (
                <AdminList
                  key={(activeTab?.listPage ?? page) + ':' + branch}
                  page={activeTab?.listPage ?? page}
                  token={token}
                  branch={branch}
                  onExpired={expired}
                  canClaimOrders={canClaimOrders}
                />
              )}
            </>
          )}
        </main>
      </div>
    </div>
  );
}
