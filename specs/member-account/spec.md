# Đặc tả Tính năng: Tài khoản Thành viên Konni Mart (Member Account)

## 1. Mục tiêu & Phạm vi
Nâng cấp toàn diện tab **Tài khoản** trên ứng dụng khách hàng (`flutter_app`) đồng bộ phong cách Japanese Premium và hoàn thiện nghiệp vụ thành viên end-to-end với Backend `/api/v1` + PostgreSQL (`Konni_Mart_Admin`):
1. **Đăng nhập / Liên kết SĐT (OTP)**: Xác thực SĐT 10 số Việt Nam qua mã OTP 6 chữ số có thời hạn 5 phút, gắn `customer_id` vào phiên `customer_sessions` hiện tại và tự động nhận đơn khách vãng lai (nếu người dùng đồng ý). Tách biệt hoàn toàn phiên người mua (`buyer`) khỏi SĐT người nhận (`recipient`) trên đơn hàng.
2. **Sổ địa chỉ giao hàng**: Thêm, sửa, xóa và đặt địa chỉ giao hàng mặc định gắn với khu vực giao (`delivery_zones`) trong bảng `public.customer_addresses`.
3. **Hạng thành viên & Tích điểm (`Konni Member`)**: Hiển thị hạng (`Thành viên`, `Hạng Bạc`, `Hạng Vàng`, `Kim Cương`), tiến độ lên hạng, số dư điểm (`points_balance`), quy đổi VND (`pointValueVnd`), thưởng `+50 điểm` chào mừng 1 lần duy nhất (`idempotency_key = welcome:<customer_id>`), và lịch sử biến động điểm từ `public.loyalty_ledger`.
4. **Redesign Trang Tài khoản (Japanese Premium)**:
   - Header thương hiệu KONNI MART + thẻ thành viên (hiển thị tên, SĐT, hạng, điểm hoặc nút Đăng nhập/Liên kết SĐT cho khách).
   - Thanh trạng thái đơn hàng nhanh (Chờ xác nhận · Đang xử lý · Đang giao · Hoàn tất) dẫn thẳng sang tab Đơn hàng.
   - Khu vực giao hàng đang chọn (đổi nhanh), Sổ địa chỉ giao hàng, Kho ưu đãi/Voucher (`/api/v1/catalog`), Sản phẩm yêu thích có badge số đếm, Tra cứu đơn hàng, Chính sách cửa hàng, Thông tin cửa hàng Cam Ranh + Hotline/Zalo nhanh, và vùng Quản lý phiên / Xóa dữ liệu thiết bị an toàn.

## 2. Trường hợp ngoại lệ & Ràng buộc an toàn
- **Sai SĐT / OTP hết hạn / nhập sai quá 5 lần**: Trả lỗi rõ ràng tiếng Việt (`400`/`429`), không cấp phiên.
- **Chưa đăng nhập**: Vẫn dùng đầy đủ yêu thích, giỏ hàng, tra cứu đơn, chọn khu vực giao, xem ưu đãi và chính sách; khi vào Sổ địa chỉ hoặc Tích điểm có lời mời đăng nhập rõ ràng.
- **Mất mạng / lỗi API**: Giữ giao diện ổn định, hiển thị thông báo lỗi có nút thử lại, không làm mất giỏ hàng cục bộ.
- **Phân quyền sở hữu**: Mọi thao tác đọc/sửa/xóa địa chỉ đều kiểm tra `customer_id = session.customer_id`.

## 3. Tiêu chí nghiệm thu (Acceptance Criteria)
- [ ] Migration `009_member_account_otp_and_addresses.sql` áp dụng sạch lên Supabase PostgreSQL, bật RLS 100%.
- [ ] API `POST /auth/phone/request-otp`, `POST /auth/phone/verify-otp`, `POST /auth/logout`, `GET /member/me`, `PATCH /member/profile`, `GET/POST/PATCH/DELETE /member/addresses` chạy đúng và được allowlist trên Vercel `api/storefront.mjs`.
- [ ] Bộ test tự động Backend (`npm test`) và Flutter (`flutter test`) đạt 100% pass, không có overflow trên màn hình `320px`–`430px` và cỡ chữ `200%`.
- [ ] Bản build Expo Web cập nhật và triển khai thành công lên production Vercel (`konni-mart-admin.vercel.app`).
