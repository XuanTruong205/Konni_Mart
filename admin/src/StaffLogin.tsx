import React, { useEffect, useState } from 'react';
import './login.css';

interface StoreSnapshot {
  branchName: string;
  supportPhone: string;
  acceptingOrders: boolean;
  confirmSlaMinutes: number;
  online: boolean;
  checked: boolean;
}

const clockFmt = new Intl.DateTimeFormat('vi-VN', {
  timeZone: 'Asia/Ho_Chi_Minh',
  hour: '2-digit',
  minute: '2-digit',
});

const dateFmt = new Intl.DateTimeFormat('vi-VN', {
  timeZone: 'Asia/Ho_Chi_Minh',
  weekday: 'long',
  day: '2-digit',
  month: '2-digit',
  year: 'numeric',
});

export function StaffLogin({
  onLogin,
}: {
  onLogin: (token: string, remember: boolean) => void;
}) {
  const [visible, setVisible] = useState(false);
  const [remember, setRemember] = useState(true);
  const [busy, setBusy] = useState(false);
  const [message, setMessage] = useState('');
  const [help, setHelp] = useState(false);
  const [now, setNow] = useState(() => new Date());
  const [store, setStore] = useState<StoreSnapshot>({
    branchName: 'Konni Mart Cam Ranh',
    supportPhone: '0906 50 01 04',
    acceptingOrders: false,
    confirmSlaMinutes: 10,
    online: false,
    checked: false,
  });

  useEffect(() => {
    const timer = window.setInterval(() => setNow(new Date()), 30000);
    return () => window.clearInterval(timer);
  }, []);

  useEffect(() => {
    const controller = new AbortController();
    fetch('/api/v1/catalog', { signal: controller.signal })
      .then((res) => { if (!res.ok) throw new Error('Catalog unavailable'); return res.json(); })
      .then((data) => {
        if (!data || controller.signal.aborted) return;
        const b = data.branch;
        const cfg = data.thresholds;
        if (!b) throw new Error('Branch unavailable');
        if (b) {
          setStore({
            branchName: String(b.name || 'Konni Mart Cam Ranh'),
            supportPhone: String(b.supportPhone || '0906 50 01 04'),
            acceptingOrders: b.acceptingNewOrders !== false,
            confirmSlaMinutes: Number(cfg?.confirm_sla_minutes || 10),
            online: true,
            checked: true,
          });
        }
      })
      .catch(() => {
        if (!controller.signal.aborted) {
          setStore((prev) => ({ ...prev, online: false, checked: true }));
        }
      });
    return () => controller.abort();
  }, []);

  return (
    <main className="km-login-shell">
      <section className="km-login-editorial" aria-label="Thông tin vận hành cửa hàng">
        <header className="km-login-brand">
          <img src="/konni-mart-logo.jpg" width="44" height="44" alt="Konni Mart" />
          <div className="km-login-brand-text">
            <strong>Konni Mart</strong>
            <span>Cổng điều hành cửa hàng</span>
          </div>
        </header>

        <div className="km-login-statement">
          <h2>Hệ thống Siêu thị Nhật Bản · Quản trị Hàng nội địa Nhật &amp; Mẹ và Bé.</h2>
          <p>
            Mọi thay đổi về sản phẩm, tồn kho theo hạn sử dụng (Date) và tiền thu hộ COD đều cập nhật thẳng về sổ trung tâm Konni Mart Cam Ranh.
          </p>
        </div>

        <div className="km-login-capabilities" aria-label="Phân hệ quản trị">
          {([['bag', 'Hàng nội địa Nhật', 'chính hãng'], ['shield', 'Quản lý tồn kho', 'thông minh'], ['chart', 'Báo cáo', 'thống kê chi tiết'], ['people', 'Quản trị', 'đa cửa hàng']] as const).map(([icon, title, detail]) => (
            <div key={icon}><LoginIcon name={icon} /><span>{title}<br />{detail}</span></div>
          ))}
        </div>

        <div className="km-store-ledger" aria-label="Trạng thái cửa hàng hiện tại">
          <div className="km-ledger-head">
            <strong>{store.branchName}</strong>
            <span className={store.online && store.acceptingOrders ? 'km-ledger-live' : 'km-ledger-paused'}>
              <i aria-hidden="true" />
              {!store.online
                ? (store.checked ? 'Chưa kết nối cửa hàng' : 'Đang kiểm tra kết nối')
                : store.acceptingOrders
                  ? 'Đang mở nhận đơn'
                  : 'Tạm ngưng nhận đơn'}
            </span>
          </div>

          <dl className="km-ledger-rows">
            <div>
              <dt><LoginIcon name="phone" />Điện thoại trực cửa hàng</dt>
              <dd className="km-tabular">{store.supportPhone}</dd>
            </div>
            <div>
              <dt><LoginIcon name="shield" />Tiếp nhận đơn mới</dt>
              <dd>{store.online ? `Trong vòng ${store.confirmSlaMinutes} phút` : 'Chưa có thông tin'}</dd>
            </div>
            <div>
              <dt><LoginIcon name="clock" />Thời gian hệ thống</dt>
              <dd className="km-tabular">
                {clockFmt.format(now)}, {dateFmt.format(now)}
              </dd>
            </div>
          </dl>
        </div>
      </section>

      <section className="km-login-stage">
        <form
          className="km-login-sheet"
          aria-busy={busy}
          onSubmit={async (event) => {
            event.preventDefault();
            if (busy) return;
            setBusy(true);
            setMessage('');
            const fields = new FormData(event.currentTarget);
            try {
              const response = await fetch('/api/v1/admin/auth/login', {
                method: 'POST',
                headers: { 'Content-Type': 'application/json' },
                body: JSON.stringify(Object.fromEntries(fields)),
              });
              if (!response.ok) {
                throw new Error(
                  response.status === 401
                    ? 'Email hoặc mật khẩu không khớp với hồ sơ nhân sự đang hoạt động.'
                    : 'Máy chủ xác thực chưa phản hồi. Vui lòng thử lại sau ít giây.'
                );
              }
              const data = await response.json();
              if (typeof data.token !== 'string') {
                throw new Error('Không khởi tạo được phiên làm việc. Hãy đăng nhập lại.');
              }
              onLogin(data.token, remember);
            } catch (error) {
              setMessage(error instanceof Error ? error.message : 'Không thể đăng nhập lúc này.');
            } finally {
              setBusy(false);
            }
          }}
        >
          <div className="km-mobile-brand">
            <img src="/konni-mart-logo.jpg" width="40" height="40" alt="Konni Mart" />
            <div>
              <strong>Konni Mart</strong>
              </div>
          </div>

          <div className="km-sheet-header">
            <h1>Đăng nhập vào hệ thống</h1>
            <p>Quản trị bán hàng · Tồn kho · Đơn hàng · Báo cáo</p>
          </div>

          <div className="km-field">
            <label htmlFor="account"><LoginIcon name="mail" />Email nhân sự</label>
            <input
              id="account"
              name="email"
              type="email"
              placeholder="ten@konnimart.vn"
              autoComplete="username"
              required
            />
          </div>

          <div className="km-field">
            <div className="km-field-row">
              <label htmlFor="password"><LoginIcon name="lock" />Mật khẩu</label>
              <button
                type="button"
                className="km-text-action"
                aria-expanded={help}
                onClick={() => setHelp((current) => !current)}
              >
                Quên mật khẩu?
              </button>
            </div>
            <div className="km-password-wrap">
              <input
                id="password"
                name="password"
                type={visible ? 'text' : 'password'}
                placeholder="Nhập mật khẩu"
                autoComplete="current-password"
                required
              />
              <button
                type="button"
                className="km-visibility-btn"
                aria-pressed={visible}
                aria-label={visible ? 'Ẩn mật khẩu' : 'Hiện mật khẩu'}
                onClick={() => setVisible((current) => !current)}
              >
                <LoginIcon name={visible ? 'eye' : 'eyeOff'} />
              </button>
            </div>
          </div>

          {help && (
            <div className="km-help-note" role="status">
              Tài khoản nội bộ không tự đặt lại mật khẩu qua email công khai. Nhắn Quản lý chi nhánh hoặc Chủ cửa hàng để cấp mật khẩu mới trong mục Nhân viên &amp; quyền.
            </div>
          )}

          <label className="km-remember">
            <input
              type="checkbox"
              checked={remember}
              onChange={(event) => setRemember(event.target.checked)}
            />
            <span>Duy trì phiên 8 giờ trên thiết bị này</span>
          </label>

          {message && (
            <div className="km-error-box" role="alert">
              {message}
            </div>
          )}

          <button className="km-submit-btn" type="submit" disabled={busy}>
            <LoginIcon name="arrow" />{busy ? 'Đang mở phiên làm việc…' : 'Vào trang quản trị'}
          </button>
        </form>
      </section>
    </main>
  );
}

type LoginIconName = 'bag' | 'shield' | 'chart' | 'people' | 'phone' | 'clock' | 'mail' | 'lock' | 'eye' | 'eyeOff' | 'arrow';
function LoginIcon({ name }: { name: LoginIconName }) {
  const paths: Record<LoginIconName, React.ReactNode> = {
    bag: <><path d="M5 7h14l1 14H4L5 7Z"/><path d="M8 9V6a4 4 0 0 1 8 0v3"/></>,
    shield: <><path d="m12 2 8 3v6c0 5-8 11-8 11S4 16 4 11V5l8-3Z"/><path d="m8 11 3 3 5-6"/></>,
    chart: <><path d="M3 14h4v7H3zM10 9h4v12h-4zM17 3h4v18h-4z"/></>,
    people: <><circle cx="9" cy="7" r="4"/><path d="M2 21v-3a7 7 0 0 1 14 0v3M16 3a4 4 0 0 1 0 8M19 14a6 6 0 0 1 3 5v2"/></>,
    phone: <path d="m5 3 4 4-2 3c2 4 3 5 7 7l3-2 4 4c-1 4-5 3-8 2C7 18 3 14 2 8 1 5 2 3 5 3Z"/>,
    clock: <><circle cx="12" cy="12" r="9"/><path d="M12 6v6l4 2"/></>,
    mail: <><rect x="3" y="5" width="18" height="14" rx="2"/><path d="m3 6 9 7 9-7"/></>,
    lock: <><rect x="5" y="10" width="14" height="11" rx="2"/><path d="M8 10V6a4 4 0 0 1 8 0v4M12 14v3"/></>,
    eye: <><path d="M2 12s4-7 10-7 10 7 10 7-4 7-10 7S2 12 2 12Z"/><circle cx="12" cy="12" r="3"/></>,
    eyeOff: <><path d="m3 3 18 18M9 5a13 13 0 0 1 13 7l-3 4M6 6a20 20 0 0 0-4 6s4 7 10 7c2 0 3 0 5-1M10 10a3 3 0 0 0 4 4"/></>,
    arrow: <path d="M4 12h16m-6-6 6 6-6 6"/>,
  };
  return <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.7" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true">{paths[name]}</svg>;
}
