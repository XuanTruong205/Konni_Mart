import { useCallback, useEffect, useState, type FormEvent } from 'react';
import {
  ArrowClockwise,
  ArrowRight,
  ArrowUpRight,
  Buildings,
  CaretLeft,
  CaretRight,
  ChartLine,
  ChatCircleText,
  ClockCounterClockwise,
  CurrencyCircleDollar,
  EnvelopeSimple,
  Eye,
  EyeSlash,
  FileText,
  Gear,
  GitBranch,
  Key,
  List,
  LockKey,
  MagnifyingGlass,
  Megaphone,
  Package,
  Receipt,
  ShieldCheck,
  ShieldWarning,
  ShoppingCart,
  Star,
  Storefront,
  Tag,
  Ticket,
  Users,
  Warehouse,
  WarningCircle,
  X,
} from '@phosphor-icons/react';
import { Modal } from './components';
import Brand from './Brand';
import { adminApi, can, loginAdminPortal } from './admin/adminApi';
import { CustomersSection } from './admin/CustomersSection';
import { FinanceSystemSection } from './admin/FinanceSystemSection';
import { GrowthCmsSection } from './admin/GrowthCmsSection';
import { InventorySection } from './admin/InventorySection';
import { OrdersSection } from './admin/OrdersSection';
import { OverviewSection } from './admin/OverviewSection';
import { PurchasingSection } from './admin/PurchasingSection';
import type { AdminScreenId, AdminSession, OverviewData, StoreSettingsAll } from './admin/types';
import './admin/admin.css';

interface NavSubItem {
  id: AdminScreenId;
  label: string;
  perm?: string;
  icon: typeof Package;
}

interface NavItem {
  id: AdminScreenId;
  label: string;
  perm?: string;
  icon: typeof Package;
  badgeKey?: 'pending' | 'queue';
  tabs?: NavSubItem[];
}

interface NavGroup {
  name: string;
  items: NavItem[];
}

const NAV_GROUPS: NavGroup[] = [
  {
    name: 'Điều hành & Bán hàng',
    items: [
      { id: 'overview', label: 'Tổng quan', perm: 'overview.read', icon: ChartLine },
      { id: 'tasks', label: 'Cần xử lý', perm: 'overview.read', icon: WarningCircle, badgeKey: 'queue' },
      {
        id: 'orders',
        label: 'Đơn hàng',
        icon: ShoppingCart,
        badgeKey: 'pending',
        tabs: [
          { id: 'orders', label: 'Đơn hàng', perm: 'orders.read', icon: ShoppingCart },
          { id: 'returns', label: 'Đổi trả & Hoàn tiền', perm: 'returns.read', icon: Receipt },
        ],
      },
    ],
  },
  {
    name: 'Hàng hóa & Khách hàng',
    items: [
      {
        id: 'products',
        label: 'Sản phẩm',
        icon: Package,
        tabs: [
          { id: 'products', label: 'Sản phẩm', perm: 'products.read', icon: Package },
          { id: 'categories', label: 'Danh mục', perm: 'products.read', icon: Tag },
        ],
      },
      {
        id: 'inventory',
        label: 'Kho hàng',
        icon: Warehouse,
        tabs: [
          { id: 'inventory', label: 'Sổ cái tồn kho', perm: 'inventory.read', icon: Warehouse },
          { id: 'batches', label: 'Lô & Hạn sử dụng', perm: 'batches.read', icon: ClockCounterClockwise },
          { id: 'stocktakes', label: 'Kiểm kê kho', perm: 'stocktakes.read', icon: FileText },
          { id: 'branches', label: 'Chi nhánh & Điều chuyển', perm: 'branches.read', icon: Buildings },
        ],
      },
      {
        id: 'purchasing',
        label: 'Nhập hàng & NCC',
        icon: Storefront,
        tabs: [
          { id: 'purchasing', label: 'Đơn nhập hàng (PO)', perm: 'purchasing.read', icon: Storefront },
          { id: 'suppliers', label: 'Nhà cung cấp', perm: 'purchasing.read', icon: Users },
        ],
      },
      {
        id: 'customers',
        label: 'Khách hàng',
        icon: Users,
        tabs: [
          { id: 'customers', label: 'Hồ sơ khách hàng', perm: 'customers.read', icon: Users },
          { id: 'tickets', label: 'CSKH & Khiếu nại', perm: 'tickets.read', icon: ChatCircleText },
          { id: 'reviews', label: 'Đánh giá sản phẩm', perm: 'reviews.write', icon: Star },
          { id: 'loyalty', label: 'Thành viên & Điểm', perm: 'customers.read', icon: Ticket },
        ],
      },
      {
        id: 'promotions',
        label: 'Ưu đãi & Mini App',
        icon: Megaphone,
        tabs: [
          { id: 'promotions', label: 'Chương trình ưu đãi', perm: 'promotions.read', icon: Megaphone },
          { id: 'simulator', label: 'Giả lập khuyến mãi', perm: 'promotions.read', icon: CurrencyCircleDollar },
          { id: 'cms', label: 'Nội dung Mini App', perm: 'cms.write', icon: Storefront },
          { id: 'settings', label: 'Giao hàng & Mẫu Zalo', perm: 'overview.read', icon: Gear },
        ],
      },
    ],
  },
  {
    name: 'Tài chính & Hệ thống',
    items: [
      {
        id: 'cod',
        label: 'Tài chính & Báo cáo',
        icon: CurrencyCircleDollar,
        tabs: [
          { id: 'cod', label: 'Đối soát COD', perm: 'cod.read', icon: CurrencyCircleDollar },
          { id: 'reports', label: 'Báo cáo & Xuất CSV', perm: 'reports.read', icon: ChartLine },
        ],
      },
      {
        id: 'approvals',
        label: 'Hệ thống & Duyệt',
        icon: ShieldWarning,
        tabs: [
          { id: 'approvals', label: 'Phê duyệt 2 lớp', perm: 'approvals.read', icon: GitBranch },
          { id: 'users', label: 'Nhân viên & Phiên', perm: 'users.read', icon: Users },
          { id: 'incidents', label: 'Trung tâm sự cố', perm: 'incidents.read', icon: ShieldWarning },
        ],
      },
      { id: 'audit', label: 'Nhật ký thao tác', perm: 'audit.read', icon: FileText },
    ],
  },
];

const ALL_ITEMS = NAV_GROUPS.flatMap(g =>
  g.items.flatMap(item =>
    item.tabs
      ? item.tabs.map(t => ({ ...t, group: item.label }))
      : [{ id: item.id, label: item.label, perm: item.perm, icon: item.icon, group: g.name }],
  ),
);

export default function Admin({ adminOnly = false }: { adminOnly?: boolean }) {
  const [session, setSession] = useState<AdminSession | null>(null);
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [showPassword, setShowPassword] = useState(false);
  const [busy, setBusy] = useState(false);
  const [loginError, setLoginError] = useState('');

  const [screen, setScreen] = useState<AdminScreenId>('overview');
  const [hint, setHint] = useState<string | undefined>(undefined);
  const [days, setDays] = useState(30);
  const [granularity, setGranularity] = useState<'day' | 'week' | 'month'>('day');
  const [overview, setOverview] = useState<OverviewData | null>(null);
  const [settings, setSettings] = useState<StoreSettingsAll | null>(null);
  const [notice, setNotice] = useState('');
  const [error, setError] = useState('');
  const [drawerOpen, setDrawerOpen] = useState(false);
  const [sidebarCollapsed, setSidebarCollapsed] = useState(false);
  const [cmdOpen, setCmdOpen] = useState(false);
  const [cmdQuery, setCmdQuery] = useState('');
  const [refreshTick, setRefreshTick] = useState(0);

  const clearSession = useCallback(() => {
    setSession(null);
    setPassword('');
    setOverview(null);
    setSettings(null);
    setNotice('');
    setError('');
    setDrawerOpen(false);
    setCmdOpen(false);
  }, []);

  const notify = useCallback((msg: string, isErr = false) => {
    if (isErr) {
      setError(msg);
      setNotice('');
    } else {
      setNotice(msg);
      setError('');
    }
  }, []);

  const loadCore = useCallback(async (tok: string, d = days, g = granularity) => {
    try {
      const [ov, st] = await Promise.all([adminApi.overview(tok, d, g), adminApi.settings(tok)]);
      setOverview(ov);
      setSettings(st);
    } catch (e) {
      if ((e as { status?: number }).status === 401) {
        clearSession();
        setLoginError((e as Error).message || 'Phiên quản trị không hợp lệ hoặc đã hết hạn. Vui lòng đăng nhập lại.');
        return;
      }
      notify((e as Error).message, true);
    }
  }, [days, granularity, clearSession, notify]);

  useEffect(() => {
    if (!session) return;
    loadCore(session.token, days, granularity);
  }, [session, days, granularity, loadCore]);

  useEffect(() => {
    if (!session) return;
    const onExpired = (e: Event) => {
      const msg = (e as CustomEvent<string>).detail || 'Phiên quản trị không hợp lệ hoặc đã hết hạn. Vui lòng đăng nhập lại.';
      clearSession();
      setLoginError(msg);
    };
    window.addEventListener('km-admin-session-expired', onExpired);
    return () => window.removeEventListener('km-admin-session-expired', onExpired);
  }, [session, clearSession]);

  useEffect(() => {
    if (!session) return;
    const onKey = (e: KeyboardEvent) => {
      if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === 'k') {
        e.preventDefault();
        setCmdOpen(v => !v);
        setCmdQuery('');
      }
    };
    window.addEventListener('keydown', onKey);
    return () => window.removeEventListener('keydown', onKey);
  }, [session]);

  async function handleLogin(e: FormEvent) {
    e.preventDefault();
    if (busy) return;
    setBusy(true);
    setLoginError('');
    try {
      const s = await loginAdminPortal(email, password);
      setPassword('');
      setSession(s);
      setScreen('overview');
    } catch (err) {
      setLoginError((err as Error).message);
    } finally {
      setBusy(false);
    }
  }

  async function handleLogout() {
    if (!session || busy) return;
    setBusy(true);
    try {
      await adminApi.logout(session.token);
      clearSession();
    } catch (err) {
      if ((err as { status?: number }).status === 401) {
        clearSession();
        return;
      }
      notify((err as Error).message, true);
    } finally {
      setBusy(false);
    }
  }

  function navigate(next: AdminScreenId, nextHint?: string) {
    setScreen(next);
    setHint(nextHint);
    setDrawerOpen(false);
    setCmdOpen(false);
  }

  if (!session) {
    return (
      <section className="ap-auth-page">
        <div className="ap-auth-card">
          <div className="ap-auth-brand">
            <div className="ap-auth-brand-top">
              <span className="ap-auth-pill">
                <Storefront size={14} weight="fill" /> KONNI MART · ADMIN PORTAL
              </span>
              <h2>Vận hành cửa hàng chuẩn Nhật Bản, tinh gọn từng đơn.</h2>
              <p className="ap-auth-brand-sub">
                Trung tâm quản trị hợp nhất cho đơn hàng Mini App, kho lạnh &amp; lô hạn sử dụng, đối soát COD và chăm sóc khách hàng.
              </p>
            </div>

            <div className="ap-auth-features">
              <div className="ap-auth-feat">
                <span className="ap-auth-feat-icon"><ShoppingCart size={18} weight="duotone" /></span>
                <div>
                  <strong>Xử lý đơn &amp; Đối soát COD</strong>
                  <span>Theo dõi trạng thái realtime, lập biên bản thu hộ shipper minh bạch.</span>
                </div>
              </div>
              <div className="ap-auth-feat">
                <span className="ap-auth-feat-icon"><Warehouse size={18} weight="duotone" /></span>
                <div>
                  <strong>Kiểm soát Tồn kho &amp; Lô cận hạn</strong>
                  <span>Sổ cái kho, cảnh báo FEFO, kiểm kê và điều chuyển giữa các chi nhánh.</span>
                </div>
              </div>
              <div className="ap-auth-feat">
                <span className="ap-auth-feat-icon"><ShieldCheck size={18} weight="duotone" /></span>
                <div>
                  <strong>Phân quyền RBAC &amp; Truy vết 2 lớp</strong>
                  <span>Phê duyệt Maker-Checker và nhật ký thao tác chi tiết trước → sau.</span>
                </div>
              </div>
            </div>

            <div className="ap-auth-brand-foot">
              <span>KONNI MART · Thực phẩm &amp; Tiêu dùng</span>
              <span>Phiên bảo mật nội bộ</span>
            </div>
          </div>

          <form className="ap-auth-form" onSubmit={handleLogin}>
            <div className="ap-auth-form-head">
              <span className="ap-auth-mark"><LockKey size={22} weight="duotone" /></span>
              <span className="ap-auth-eyebrow">Cổng quản trị nội bộ</span>
              <h1>Đăng nhập quản trị</h1>
              <p>Chào bạn, đăng nhập bằng tài khoản được cấp để điều hành cửa hàng.</p>
            </div>

            <div className="ap-auth-fields">
              <div className="ap-auth-field">
                <label htmlFor="admin-email">Email quản trị</label>
                <div className="ap-auth-input-wrap">
                  <span className="ap-auth-input-icon" aria-hidden="true"><EnvelopeSimple size={18} /></span>
                  <input
                    id="admin-email"
                    type="email"
                    autoComplete="username"
                    inputMode="email"
                    placeholder="admin@gmail.com"
                    required
                    maxLength={254}
                    value={email}
                    disabled={busy}
                    onChange={e => setEmail(e.target.value)}
                  />
                </div>
              </div>

              <div className="ap-auth-field">
                <label htmlFor="admin-password">Mật khẩu</label>
                <div className="ap-auth-input-wrap">
                  <span className="ap-auth-input-icon" aria-hidden="true"><Key size={18} /></span>
                  <input
                    id="admin-password"
                    className="has-eye"
                    type={showPassword ? 'text' : 'password'}
                    autoComplete="current-password"
                    placeholder="Nhập mật khẩu"
                    minLength={6}
                    maxLength={256}
                    required
                    value={password}
                    disabled={busy}
                    onChange={e => setPassword(e.target.value)}
                  />
                  <button
                    type="button"
                    className="ap-auth-eye"
                    aria-label={showPassword ? 'Ẩn mật khẩu' : 'Hiện mật khẩu'}
                    aria-pressed={showPassword}
                    onClick={() => setShowPassword(v => !v)}
                  >
                    {showPassword ? <EyeSlash size={18} /> : <Eye size={18} />}
                  </button>
                </div>
              </div>

              {loginError && (
                <div className="ap-auth-error" role="alert">
                  <WarningCircle size={17} aria-hidden="true" />
                  <span>{loginError}</span>
                </div>
              )}

              <button type="submit" className="ap-auth-submit" disabled={busy}>
                {busy ? 'Đang đăng nhập…' : <>Đăng nhập <ArrowRight size={18} weight="bold" /></>}
              </button>
            </div>

            <div className="ap-auth-security">
              <div className="ap-auth-security-row">
                <ShieldCheck size={16} weight="fill" />
                <span>Xác thực phiên giới hạn thời gian &amp; ghi nhận nhật ký thao tác</span>
              </div>
              <div className="ap-auth-roles">
                <span>Chủ cửa hàng</span>
                <span>Quản lý</span>
                <span>Xử lý đơn</span>
                <span>Kho hàng</span>
              </div>
            </div>
          </form>
        </div>
      </section>
    );
  }

  const visibleGroups = NAV_GROUPS.map(g => ({
    ...g,
    items: g.items
      .map(item => {
        if (!item.tabs) {
          return !item.perm || can(session.role, item.perm) ? item : null;
        }
        const tabs = item.tabs.filter(t => !t.perm || can(session.role, t.perm));
        return tabs.length > 0 ? { ...item, tabs } : null;
      })
      .filter((item): item is NavItem => item !== null),
  })).filter(g => g.items.length > 0);

  const visibleNavItems = visibleGroups.flatMap(g => g.items);
  const visibleSubItems = ALL_ITEMS.filter(i => !i.perm || can(session.role, i.perm));
  const activeGroupItem = visibleNavItems.find(
    item => item.id === screen || item.tabs?.some(t => t.id === screen),
  );
  const subTabs = activeGroupItem?.tabs || [];
  const currentItem = visibleSubItems.find(i => i.id === screen) || visibleSubItems[0] || ALL_ITEMS[0];
  const pendingCount = overview?.statusCounts.pending || 0;
  const queueCount = overview?.actionQueue.length || 0;

  const renderNav = (allowCollapse = true) => {
    const collapsed = allowCollapse && sidebarCollapsed;
    return visibleGroups.map(group => (
      <div className="ap-nav-group" key={group.name}>
        {!collapsed && <div className="ap-nav-group-label">{group.name}</div>}
        {group.items.map(item => {
          const Icon = item.icon;
          const badge = item.badgeKey === 'pending' ? pendingCount : item.badgeKey === 'queue' ? queueCount : 0;
          const targetId = item.tabs?.[0]?.id || item.id;
          const active = screen === item.id || Boolean(item.tabs?.some(t => t.id === screen));
          return (
            <button
              key={item.id}
              type="button"
              className={`ap-nav-btn ${active ? 'active' : ''}`}
              aria-label={collapsed ? item.label : undefined}
              aria-current={active ? 'page' : undefined}
              title={collapsed ? item.label : undefined}
              onClick={() => navigate(targetId)}
            >
              <span>
                <Icon size={17} weight={active ? 'fill' : 'regular'} aria-hidden="true" />
                {!collapsed && item.label}
              </span>
              {!collapsed && badge > 0 && <span className="ap-nav-badge" aria-hidden="true">{badge}</span>}
              {!collapsed && badge === 0 && item.tabs && item.tabs.length > 1 && (
                <CaretRight size={12} weight="bold" className="ap-nav-chevron" aria-hidden="true" />
              )}
            </button>
          );
        })}
      </div>
    ));
  };

  return (
    <div className={`ap-portal ${sidebarCollapsed ? 'collapsed' : ''}`}>
      <aside className={`ap-sidebar ${sidebarCollapsed ? 'collapsed' : ''}`} aria-label="Menu quản trị">
        <div className="ap-sidebar-head">
          <button
            type="button"
            className="ap-sidebar-brand brand"
            aria-label="KONNI MART — Tổng quan quản trị"
            onClick={() => navigate('overview')}
          >
            <Brand />
          </button>
          <button
            type="button"
            className="ap-sidebar-toggle"
            aria-label={sidebarCollapsed ? 'Mở rộng menu' : 'Thu gọn menu'}
            title={sidebarCollapsed ? 'Mở rộng menu' : 'Thu gọn menu'}
            onClick={() => setSidebarCollapsed(v => !v)}
          >
            {sidebarCollapsed ? <CaretRight size={14} weight="bold" /> : <CaretLeft size={14} weight="bold" />}
          </button>
        </div>
        <nav className="ap-sidebar-nav" aria-label="Danh mục phân hệ">
          {renderNav(true)}
        </nav>
        <div className="ap-sidebar-footer">
          {!sidebarCollapsed ? (
            <button type="button" className="ap-sidebar-status" onClick={() => { setCmdOpen(true); setCmdQuery(''); }}>
              <span className="ap-status-dot" aria-hidden="true" />
              <span className="ap-sidebar-status-text">
                <strong>Tìm nhanh phân hệ</strong>
                <small>Đồng bộ API trực tiếp</small>
              </span>
              <kbd>Ctrl K</kbd>
            </button>
          ) : (
            <button
              type="button"
              className="ap-sidebar-status collapsed"
              aria-label="Tìm nhanh phân hệ (Ctrl + K)"
              title="Tìm nhanh phân hệ (Ctrl + K)"
              onClick={() => { setCmdOpen(true); setCmdQuery(''); }}
            >
              <MagnifyingGlass size={16} aria-hidden="true" />
            </button>
          )}
        </div>
      </aside>

      <div className="ap-main">
        <div className="ap-topbar">
          <div className="ap-topbar-left">
            <button type="button" className="ap-btn sm ap-mobile-only" aria-label="Mở menu quản trị" onClick={() => setDrawerOpen(true)}>
              <List size={18} />
            </button>
            <h1>{currentItem.label}</h1>
          </div>
          <div className="ap-topbar-right">
            <button type="button" className="ap-cmd-trigger" onClick={() => { setCmdOpen(true); setCmdQuery(''); }}>
              <MagnifyingGlass size={14} /> Tìm đơn hàng, sản phẩm, khách hàng… <kbd>Ctrl K</kbd>
            </button>
            <button type="button" className="ap-bell-btn" aria-label="Thông báo cảnh báo" onClick={() => navigate('tasks')}>
              <WarningCircle size={18} />
              {queueCount > 0 && <span className="ap-bell-dot" aria-hidden="true" />}
            </button>
            <span className="ap-user-pill">
              <i className="ap-avatar-dot">{(session.name || 'K')[0].toUpperCase()}</i>
              <span>
                <b>{session.name || 'KONNI MART'}</b>
                <small>{session.email}</small>
              </span>
            </span>
            <button type="button" className="ap-btn sm" onClick={() => { loadCore(session.token, days, granularity); setRefreshTick(t => t + 1); }}>
              <ArrowClockwise size={15} /> Làm mới dữ liệu
            </button>
            {!adminOnly && (
              <a className="ap-btn sm" href="#/home" style={{ textDecoration: 'none' }}>
                Về cửa hàng <ArrowUpRight size={14} />
              </a>
            )}
            <button type="button" className="ap-btn sm danger" disabled={busy} onClick={handleLogout}>
              Đăng xuất
            </button>
          </div>
        </div>

        {/* Mobile horizontal quick-bar ensures key screens (including Nhật ký thao tác) remain visible & accessible on 390px */}
        <div className="ap-mobile-bar" role="navigation" aria-label="Điều hướng nhanh">
          {(['overview', 'orders', 'products', 'cod', 'audit'] as AdminScreenId[])
            .filter(id => {
              const item = ALL_ITEMS.find(i => i.id === id);
              return item && (!item.perm || can(session.role, item.perm));
            })
            .map(id => {
              const item = ALL_ITEMS.find(i => i.id === id)!;
              return (
                <button
                  key={id}
                  type="button"
                  className={`ap-mobile-pill ${screen === id ? 'active' : ''}`}
                  onClick={() => navigate(id)}
                >
                  {item.label}
                </button>
              );
            })}
        </div>

        <div className="ap-content">
          {error && (
            <div className="ap-banner err" role="alert">
              <span>{error}</span>
              <button type="button" className="ap-btn sm" onClick={() => setError('')}>Đóng</button>
            </div>
          )}
          {notice && (
            <div className="ap-banner ok" role="status">
              <span>{notice}</span>
              <button type="button" className="ap-btn sm" onClick={() => setNotice('')}>Đóng</button>
            </div>
          )}

          {subTabs.length > 1 && (
            <div className="ap-module-tabs" role="tablist" aria-label={activeGroupItem?.label}>
              {subTabs.map(tab => {
                const TabIcon = tab.icon;
                const selected = screen === tab.id;
                return (
                  <button
                    key={tab.id}
                    type="button"
                    role="tab"
                    aria-selected={selected}
                    className={`ap-module-tab ${selected ? 'active' : ''}`}
                    onClick={() => navigate(tab.id)}
                  >
                    <TabIcon size={15} aria-hidden="true" />
                    <span>{tab.label}</span>
                  </button>
                );
              })}
            </div>
          )}

          {(screen === 'overview' || screen === 'tasks') && (
            <OverviewSection
              token={session.token}
              data={overview}
              days={days}
              granularity={granularity}
              onDaysChange={setDays}
              onGranularityChange={setGranularity}
              onNavigate={navigate}
              mode={screen}
            />
          )}

          {(screen === 'orders' || screen === 'returns') && (
            <OrdersSection
              key={`ord-${refreshTick}`}
              token={session.token}
              role={session.role}
              mode={screen}
              initialStatus={hint || 'all'}
              areas={settings?.store.deliveryAreas || []}
              slots={settings?.store.deliverySlots || []}
              zaloTemplates={settings?.zalo_templates || []}
              onNotify={notify}
              onRefreshOverview={() => loadCore(session.token, days)}
            />
          )}

          {(screen === 'products' || screen === 'categories' || screen === 'inventory' || screen === 'batches' || screen === 'stocktakes' || screen === 'branches') && (
            <InventorySection
              key={`inv-${refreshTick}`}
              token={session.token}
              role={session.role}
              mode={screen}
              initialHint={hint}
              onNotify={notify}
              onRefreshOverview={() => loadCore(session.token, days)}
            />
          )}

          {(screen === 'purchasing' || screen === 'suppliers') && (
            <PurchasingSection
              token={session.token}
              role={session.role}
              mode={screen}
              onNotify={notify}
              onRefreshOverview={() => loadCore(session.token, days)}
            />
          )}

          {(screen === 'customers' || screen === 'tickets' || screen === 'reviews' || screen === 'loyalty') && (
            <CustomersSection token={session.token} role={session.role} mode={screen} onNotify={notify} />
          )}

          {(screen === 'promotions' || screen === 'simulator' || screen === 'cms' || screen === 'settings') && (
            <GrowthCmsSection
              token={session.token}
              role={session.role}
              mode={screen}
              onNotify={notify}
              onSettingsUpdated={() => loadCore(session.token, days)}
            />
          )}

          {(screen === 'cod' || screen === 'reports' || screen === 'approvals' || screen === 'users' || screen === 'audit' || screen === 'incidents') && (
            <FinanceSystemSection
              key={`fin-${refreshTick}`}
              token={session.token}
              email={session.email}
              role={session.role}
              mode={screen}
              onNotify={notify}
              onRefreshOverview={() => loadCore(session.token, days)}
            />
          )}
        </div>
      </div>

      {drawerOpen && (
        <div className="ap-drawer-backdrop" onClick={() => setDrawerOpen(false)}>
          <div className="ap-drawer" onClick={e => e.stopPropagation()}>
            <div className="ap-toolbar" style={{ justifyContent: 'space-between' }}>
              <strong>KONNI MART ADMIN</strong>
              <button type="button" className="ap-btn sm" aria-label="Đóng menu" onClick={() => setDrawerOpen(false)}><X size={16} /></button>
            </div>
            {renderNav(false)}
          </div>
        </div>
      )}

      {cmdOpen && (
        <Modal title="Đi tới phân hệ (Ctrl + K)" onClose={() => setCmdOpen(false)}>
          <div style={{ display: 'flex', flexDirection: 'column', gap: 10 }}>
            <input
              className="ap-input"
              autoFocus
              placeholder="Gõ tên phân hệ (ví dụ: COD, Lô, Khuyến mãi, Phê duyệt…)"
              value={cmdQuery}
              onChange={e => setCmdQuery(e.target.value)}
            />
            <div className="ap-queue-list" style={{ maxHeight: 320, overflowY: 'auto' }}>
              {visibleSubItems
                .filter(i => `${i.label} ${i.group}`.toLowerCase().includes(cmdQuery.toLowerCase()))
                .map(i => (
                  <button key={i.id} className="ap-queue-item" onClick={() => navigate(i.id)}>
                    <div><strong>{i.label}</strong><small>{i.group}</small></div>
                    <ArrowRight size={15} />
                  </button>
                ))}
            </div>
          </div>
        </Modal>
      )}
    </div>
  );
}
