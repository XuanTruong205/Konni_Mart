# Nghiệm thu trang đăng nhập — 10/12/2026

- Branch: codex. Chỉ thay trang login, CSS, background và tài liệu/kiểm tra liên quan.
- Admin `npm run check`: PASS.
- Admin `npm run build`: PASS (cảnh báo kích thước bundle đã có).
- Root `npm run build`: PASS (cảnh báo annotation Zod và kích thước bundle).
- Admin `npm test`: 25 pass, 0 fail, 3 skipped; các ca PostgreSQL không chạy trong lần sửa UI này.
- Playwright với Edge local: PASS 5 viewport 1800×874, 1440×900, 768×1024, 390×844, 360×800, không tràn ngang. Kiểm tra ẩn/hiện mật khẩu, quên mật khẩu ở mọi viewport.
- Kiểm tra bằng API mock: catalog lỗi không báo mở cửa; catalog tạm ngưng; 401 giữ input; busy vô hiệu hóa nút và chống submit lặp; thành công chuyển callback; nhớ phiên vào localStorage, bỏ nhớ vào sessionStorage.
- Chụp và xem ảnh desktop/mobile; ảnh tại workspace MIni_App/login-{width}.png. Không tạo đơn, không đổi mật khẩu, không ghi database thật.
- Chạy smoke khi Vite local đang mở: `KONNI_LOGIN_TEST_URL=http://127.0.0.1:5194 node admin/scripts/check-login-reference.cjs` (cú pháp biến môi trường tùy shell).
- Không chạy migration vì không thay schema/backend. Chưa triển khai Vercel trong phạm vi yêu cầu này.

## Thu gọn bố cục sau phản hồi người dùng
- Form desktop giới hạn 480px; logo, heading, input và nút giảm kích thước, có breakpoint theo chiều cao laptop.
- Build Admin PASS. Smoke kiểm tra thêm 1920x930, 1536x730, 1366x620, 1280x600 và giữ các viewport mobile; kiểm tra form ban đầu nằm trọn viewport desktop.
- Không thay xác thực/API/backend, không chạy migration hoặc ghi database.

