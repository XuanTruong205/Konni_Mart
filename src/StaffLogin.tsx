import React, { useEffect, useState } from 'react';
import './login.css';

interface StoreSnapshot {
  branchName: string;
  supportPhone: string;
  acceptingOrders: boolean;
  confirmSlaMinutes: number;
  online: boolean;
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
    branchName: 'Konni Mart Phú Mỹ Hưng',
    supportPhone: '0909 123 456',
    acceptingOrders: true,
    confirmSlaMinutes: 10,
    online: true,
  });

  useEffect(() => {
    const timer = window.setInterval(() => setNow(new Date()), 30000);
    return () => window.clearInterval(timer);
  }, []);

  useEffect(() => {
    const controller = new AbortController();
    fetch('/api/v1/catalog', { signal: controller.signal })
      .then((res) => (res.ok ? res.json() : null))
      .then((data) => {
        if (!data || controller.signal.aborted) return;
        const b = data.branch;
        const cfg = data.thresholds;
        if (b) {
          setStore({
            branchName: String(b.name || 'Konni Mart Phú Mỹ Hưng'),
            supportPhone: String(b.supportPhone || '0909 123 456'),
            acceptingOrders: b.acceptingNewOrders !== false,
            confirmSlaMinutes: Number(cfg?.confirm_sla_minutes || 10),
            online: true,
          });
        }
      })
      .catch(() => {
        if (!controller.signal.aborted) {
          setStore((prev) => ({ ...prev, online: false }));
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

        <div className="km-store-ledger" aria-label="Trạng thái cửa hàng hiện tại">
          <div className="km-ledger-head">
            <strong>{store.branchName}</strong>
            <span className={store.online && store.acceptingOrders ? 'km-ledger-live' : 'km-ledger-paused'}>
              <i aria-hidden="true" />
              {!store.online
                ? 'Đang kiểm tra kết nối'
                : store.acceptingOrders
                  ? 'Đang mở nhận đơn'
                  : 'Tạm ngưng nhận đơn'}
            </span>
          </div>

          <dl className="km-ledger-rows">
            <div>
              <dt>Điện thoại trực cửa hàng</dt>
              <dd className="km-tabular">{store.supportPhone}</dd>
            </div>
            <div>
              <dt>Cam kết tiếp nhận đơn mới</dt>
              <dd>Trong vòng {store.confirmSlaMinutes} phút</dd>
            </div>
            <div>
              <dt>Thời gian hệ thống</dt>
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
              <span>Cổng điều hành cửa hàng</span>
            </div>
          </div>

          <div className="km-sheet-header">
            <h1>Vào ca làm việc</h1>
            <p>Đăng nhập bằng email nhân sự đã được phân quyền chi nhánh.</p>
          </div>

          <div className="km-field">
            <label htmlFor="account">Email nhân sự</label>
            <input
              id="account"
              name="email"
              type="email"
              placeholder="ten@konnimart.vn"
              autoComplete="username"
              autoFocus
              required
            />
          </div>

          <div className="km-field">
            <div className="km-field-row">
              <label htmlFor="password">Mật khẩu</label>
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
                onClick={() => setVisible((current) => !current)}
              >
                {visible ? 'Ẩn' : 'Hiện'}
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
            {busy ? 'Đang mở phiên làm việc…' : 'Vào trang quản trị'}
          </button>
        </form>
      </section>
    </main>
  );
}
