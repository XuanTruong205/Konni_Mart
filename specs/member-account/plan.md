# Kế hoạch Triển khai: Tài khoản Thành viên Konni Mart

## 1. Database (`Konni_Mart_Admin/migrations/009_member_account_otp_and_addresses.sql`)
- Bảng `public.customer_phone_otps` (RLS enabled) lưu `phone_e164`, `code_hash`, `attempts`, `expires_at`, `consumed_at`.
- Chỉ mục duy nhất cục bộ `ux_customer_addresses_default` trên `public.customer_addresses (customer_id) WHERE is_default = true`.
- Mặc định `province_name = 'Khánh Hòa'` cho bảng `customer_addresses`.

## 2. Backend API (`Konni_Mart_Admin/server/storefront.mjs` & `api/storefront.mjs`)
- Bổ sung nhóm route thành viên:
  - `POST /api/v1/auth/phone/request-otp`
  - `POST /api/v1/auth/phone/verify-otp`
  - `POST /api/v1/auth/logout`
  - `GET /api/v1/member/me`
  - `PATCH /api/v1/member/profile`
  - `GET /api/v1/member/addresses`
  - `POST /api/v1/member/addresses`
  - `PATCH /api/v1/member/addresses/:addressId`
  - `DELETE /api/v1/member/addresses/:addressId`
- Mở allowlist các route + hỗ trợ method `PATCH`, `DELETE` trong `api/storefront.mjs`.
- Viết suite test `tests/member-account.test.mjs` kiểm thử end-to-end OTP, hồ sơ, tích điểm chào mừng, CRUD địa chỉ, phân quyền sở hữu và đăng xuất.

## 3. Flutter Storefront (`Konni_Mart/flutter_app/lib/`)
- `api.dart`: Thêm hàm gọi các endpoint thành viên & sổ địa chỉ.
- `shop.dart`: Quản lý `memberProfile`, `memberLoyalty`, `memberAddresses`, tự đồng bộ khi khởi tạo/đăng nhập/đăng xuất/xóa thiết bị.
- `account_page.dart` + `member_screens.dart`:
  - Màn hình chính `AccountPage` theo phong cách Japanese Premium (Card thành viên, Thanh trạng thái đơn hàng, Sổ địa chỉ, Điểm thành viên, Kho ưu đãi, Yêu thích có badge, Đổi khu vực giao hàng, Tra cứu đơn, Chính sách, Cửa hàng & Hotline/Zalo, Cài đặt/Xóa dữ liệu thiết bị).
  - Các màn hình con thực tế: `PhoneAuthSheet` (nhập SĐT -> nhận OTP -> xác thực -> nhập tên), `MemberProfileSheet` (chỉnh tên & thỏa thuận hết hàng `default_oos_action`), `AddressBookPage` (thêm/sửa/xóa/chọn mặc định), `LoyaltyPage` (thẻ hạng, thanh tiến độ lên hạng, lịch sử điểm `loyalty_ledger`), `PromotionsPage` (xem mã ưu đãi thật từ catalog và sao chép/áp dụng).
- `main.dart`: Gắn `AccountPage` mới vào `StoreShell` và cho phép chuyển nhanh sang tab Đơn hàng / Danh mục / Giỏ hàng.
- Viết test widget `test/account_member_test.dart` xác minh đầy đủ UI + tương tác + responsive `320px`/`200%`.
