import React, { useState } from 'react';
import './login.css';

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

  return (
    <main className="signin-layout">
      <section className="signin-showcase" aria-label="Giới thiệu hệ thống quản trị Konni Mart">
        <div className="signin-brand-header">
          <img src="/konni-mart-logo.jpg" width="44" height="44" alt="" />
          <div>
            <strong>KONNI MART</strong>
            <span>Hệ thống điều hành bán lẻ</span>
          </div>
        </div>

        <div className="signin-hero-copy">
          <span className="signin-kicker">NỀN TẢNG VẬN HÀNH TẬP TRUNG</span>
          <h2>Quản trị đơn hàng, kho lô hạn dùng và đối soát thực thu trên một màn hình duy nhất.</h2>
          <p>
            Đồng bộ trực tiếp với Zalo Mini App và sổ tồn trung tâm theo thời gian thực cho từng chi nhánh.
          </p>
        </div>

        <dl className="signin-pillars">
          <div>
            <dt>01 · Điều phối đơn hàng</dt>
            <dd>Theo dõi SLA 10 phút với đơn COD, luồng soạn hàng cân ký và lịch hẹn giao trong ngày.</dd>
          </div>
          <div>
            <dt>02 · Kiểm soát tồn &amp; FEFO</dt>
            <dd>Quản lý hạn sử dụng theo lô, cảnh báo chạm ngưỡng tồn và đối chiếu chứng từ xuất nhập.</dd>
          </div>
          <div>
            <dt>03 · Minh bạch tài chính</dt>
            <dd>Tách bạch giá trị đặt, giá trị thực giao và thực thu theo từng ca bàn giao COD.</dd>
          </div>
        </dl>
      </section>

      <section className="signin-form-panel">
        <form
          className="signin-card"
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
                    ? 'Email hoặc mật khẩu chưa chính xác.'
                    : 'Không thể kết nối máy chủ xác thực.'
                );
              }
              const data = await response.json();
              if (typeof data.token !== 'string') {
                throw new Error('Phiên đăng nhập không hợp lệ.');
              }
              onLogin(data.token, remember);
            } catch (error) {
              setMessage(error instanceof Error ? error.message : 'Đăng nhập thất bại.');
            } finally {
              setBusy(false);
            }
          }}
        >
          <div className="signin-mobile-brand">
            <img src="/konni-mart-logo.jpg" width="38" height="38" alt="" />
            <div>
              <strong>KONNI MART</strong>
              <span>Quản trị cửa hàng</span>
            </div>
          </div>

          <div className="signin-card-head">
            <h1>Đăng nhập hệ thống</h1>
            <p>Sử dụng tài khoản nhân sự được cấp quyền theo chi nhánh.</p>
          </div>

          <div className="signin-field">
            <label htmlFor="account">Email đăng nhập</label>
            <input
              id="account"
              name="email"
              type="email"
              placeholder="ten.nhanvien@konnimart.vn"
              autoComplete="username"
              required
            />
          </div>

          <div className="signin-field">
            <label htmlFor="password">Mật khẩu</label>
            <div className="password-box">
              <input
                id="password"
                name="password"
                type={visible ? 'text' : 'password'}
                placeholder="Nhập mật khẩu của bạn"
                autoComplete="current-password"
                required
              />
              <button
                type="button"
                className="password-toggle"
                aria-pressed={visible}
                onClick={() => setVisible((current) => !current)}
              >
                {visible ? 'Ẩn' : 'Hiện'}
              </button>
            </div>
          </div>

          <div className="signin-options">
            <label className="signin-remember">
              <input
                type="checkbox"
                checked={remember}
                onChange={(event) => setRemember(event.target.checked)}
              />
              <span>Duy trì đăng nhập</span>
            </label>
            <button
              type="button"
              className="signin-help-trigger"
              aria-expanded={help}
              onClick={() => setHelp((current) => !current)}
            >
              Quên mật khẩu?
            </button>
          </div>

          {help && (
            <p className="signin-notice" role="status">
              Vui lòng liên hệ Chủ cửa hàng hoặc Quản trị viên hệ thống để cấp lại mật khẩu nhân viên.
            </p>
          )}

          {message && (
            <p className="signin-error" role="alert">
              {message}
            </p>
          )}

          <button className="signin-submit" type="submit" disabled={busy}>
            {busy ? 'Đang xác thực phiên…' : 'Đăng nhập vào trang quản trị'}
          </button>
        </form>
      </section>
    </main>
  );
}
