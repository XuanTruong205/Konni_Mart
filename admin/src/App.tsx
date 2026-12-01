import React, { useEffect, useRef, useState } from 'react';
import { Overview } from './Overview';
import { AdminList } from './AdminList';
import { StaffLogin } from './StaffLogin';
import { CatalogPanel } from './CatalogPanel';
import './admin.css';

const groups = [
  ['Điều hành', 'Tổng quan', 'Đơn hàng', 'Giao vận'],
  ['Hàng hóa', 'Sản phẩm & kho', 'Lô và hạn sử dụng', 'Phiếu kho', 'Nhà cung cấp'],
  ['Khách hàng & marketing', 'Khách hàng', 'Đánh giá sản phẩm', 'Hỗ trợ & đổi trả', 'Khuyến mại'],
  ['Tài chính', 'Giao dịch', 'Đối soát COD', 'Phiếu hoàn tiền'],
  ['Quản trị Mini App', 'Nội dung Mini App'],
  ['Hệ thống', 'Nhân viên & quyền', 'Nhật ký hoạt động'],
];
const sessionKey = 'konni.staff.session';
const defaultBranch = 'konni-main';
const normalize = (value: string) => value.toLocaleLowerCase('vi').normalize('NFD').replace(/\p{M}/gu, '').replace(/đ/g, 'd');
const branchLabel = (id: string) => id === defaultBranch ? 'Konni Main' : id;

interface Profile {
  full_name?: string;
  email?: string;
  is_owner?: boolean;
  roles?: { branch_id: string; role: string }[];
}

export function App() {
  const [token, setToken] = useState(() => sessionStorage.getItem(sessionKey) || localStorage.getItem(sessionKey) || '');
  const [profile, setProfile] = useState<Profile>();
  const [retry, setRetry] = useState(0);
  const [error, setError] = useState('');
  const [branch, setBranch] = useState(defaultBranch);
  const [page, setPage] = useState('Tổng quan');
  const [mobile, setMobile] = useState(false);
  const [query, setQuery] = useState('');
  const search = useRef<HTMLInputElement>(null);
  const menu = useRef<HTMLButtonElement>(null);

  const expired = React.useCallback(() => {
    sessionStorage.removeItem(sessionKey);
    localStorage.removeItem(sessionKey);
    setToken('');
    setProfile(undefined);
    setError('');
  }, []);

  useEffect(() => {
    if (!token) return;
    const controller = new AbortController();
    setError('');
    fetch('/api/v1/admin/me', { headers: { Authorization: 'Bearer ' + token }, signal: controller.signal })
      .then(async response => {
        if (controller.signal.aborted) return;
        if (response.status === 401) { expired(); return; }
        if (!response.ok) throw new Error();
        const identity: Profile = await response.json();
        if (controller.signal.aborted) return;
        setProfile(identity);
        const branches = identity.roles?.map(role => role.branch_id) ?? [];
        setBranch(current => branches.length && !branches.includes(current) ? branches[0] : current);
      })
      .catch(() => { if (!controller.signal.aborted) setError('Chưa kết nối được máy chủ.'); });
    return () => controller.abort();
  }, [token, retry, expired]);

  useEffect(() => {
    function handleKeys(event: KeyboardEvent) {
      if ((event.ctrlKey || event.metaKey) && event.key.toLowerCase() === 'k' && search.current) {
        event.preventDefault();
        search.current.focus();
      }
      if (event.key === 'Escape') {
        setQuery('');
        if (mobile) { setMobile(false); menu.current?.focus(); }
      }
    }
    window.addEventListener('keydown', handleKeys);
    return () => window.removeEventListener('keydown', handleKeys);
  }, [mobile]);

  function open(name: string) {
    setPage(name);
    setMobile(false);
    setQuery('');
    window.scrollTo(0, 0);
  }

  if (!token) return <StaffLogin onLogin={(value, remember) => {
    (remember ? localStorage : sessionStorage).setItem(sessionKey, value);
    setToken(value);
  }} />;

  if (!profile) return <main className="session-state">
    <div className="card"><p role="status">{error || 'Đang khôi phục phiên đăng nhập…'}</p>
      {error && <button className="button" onClick={() => setRetry(value => value + 1)}>Thử lại</button>}
    </div>
  </main>;

  const branches = [...new Set([branch, ...(profile.roles?.map(role => role.branch_id) ?? [])])];
  const matches = query.trim() ? groups.flatMap(([, ...pages]) => pages).filter(name => normalize(name).includes(normalize(query.trim()))) : [];
  const name = profile.full_name || profile.email || 'Nhân viên';
  const overview = page === 'Tổng quan';
  const branchPicker = <label className="branch-picker">
    <span>Chi nhánh</span>
    <select value={branch} onChange={event => setBranch(event.target.value)}>
      {branches.map(id => <option key={id} value={id}>{branchLabel(id)}</option>)}
    </select>
  </label>;

  return <div className="admin-shell">
    {mobile && <button className="nav-scrim" aria-label="Đóng menu" onClick={() => { setMobile(false); menu.current?.focus(); }} />}
    <aside id="admin-navigation" className={mobile ? 'admin-sidebar is-open' : 'admin-sidebar'}>
      <button className="admin-brand" onClick={() => open('Tổng quan')}>
        <img src="/konni-mart-logo.jpg" width="44" height="44" alt="" />
        <span><strong>KONNI MART</strong><small>Quản trị cửa hàng</small></span>
      </button>
      <nav aria-label="Các phân hệ quản trị">
        {groups.map(([label, ...pages]) => <details key={label} open>
          <summary>{label}</summary>
          {pages.map(item => <button key={item} aria-current={page === item ? 'page' : undefined} onClick={() => open(item)}>{item}</button>)}
        </details>)}
      </nav>
    </aside>
    <div className="admin-workspace">
      <header className="admin-topbar">
        <button ref={menu} className="button mobile-menu" aria-expanded={mobile} aria-controls="admin-navigation" onClick={() => setMobile(active => !active)}>Menu</button>
        <div className="breadcrumb"><span>Quản trị</span><span aria-hidden="true">/</span><strong>{page}</strong></div>
        <form className="module-search" role="search" onSubmit={event => { event.preventDefault(); if (matches.length) open(matches[0]); }}>
          <input ref={search} type="search" aria-label="Tìm phân hệ" placeholder="Tìm phân hệ…" value={query} onChange={event => setQuery(event.target.value)} />
          {!query && <kbd>Ctrl K</kbd>}
          {query.trim() && <div className="search-results">
            {matches.length ? matches.map(item => <button type="button" key={item} onClick={() => open(item)}>{item}</button>) : <p>Không tìm thấy phân hệ.</p>}
          </div>}
        </form>
        <div className="account">
          <span className="avatar" aria-hidden="true">{name.trim().split(/\s+/).slice(-2).map(part => part[0]).join('').toUpperCase()}</span>
          <strong>{name}</strong>
          <button className="button" onClick={async () => {
            try { await fetch('/api/v1/admin/auth/logout', { method: 'POST', headers: { Authorization: 'Bearer ' + token } }); }
            finally { expired(); }
          }}>Đăng xuất</button>
        </div>
      </header>
      <main className="admin-content">
        {overview
          ? <Overview key={branch} token={token} branch={branch} branchPicker={branchPicker} open={open} onExpired={expired} />
          : <>
              <div className="page-heading">
                <h1>{page}</h1>
                {branchPicker}
              </div>
              {page === 'Sản phẩm & kho'
                ? <CatalogPanel key={branch} branch={branch} />
                : <AdminList key={page + ':' + branch} page={page} token={token} branch={branch} onExpired={expired}
                    canClaimOrders={profile.is_owner || profile.roles?.some(role =>
                      role.branch_id === branch && ['owner', 'branch_manager', 'picker'].includes(role.role))} />}
            </>}
      </main>
    </div>
  </div>;
}
