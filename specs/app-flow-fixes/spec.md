# Spec: Sửa toàn bộ lỗi luồng hoạt động App & API (`app-flow-fixes`)

## 1. Mục tiêu & Phạm vi
- **Bài toán cần giải quyết**:
  1. `GET /api/v1/member/me` đang bị lỗi HTTP 500 vì truy vấn `SELECT status FROM public.orders` (bảng thật dùng `order_status` và `fulfillment_status`), khiến toàn bộ đồng bộ hồ sơ thành viên, trạng thái Điểm danh 7 ngày (`checkedInToday`), số đếm badge 4 trạng thái đơn hàng, mã thẻ vạch (`memberCode`), mã giới thiệu (`referralCode`) và số lượng địa chỉ đều hỏng khi mở lại app.
  2. `POST /api/v1/auth/phone/verify-otp` và `PATCH /api/v1/member/profile` chưa trả đầy đủ `memberCode`, `referralCode`, `referredByCustomerId` (và `gamification`), khiến đăng nhập xong hoặc sửa tên xong bị mất/lỗi hiển thị mã thẻ & điểm danh.
  3. Khi khách bấm Điểm danh và gặp lỗi `409 ALREADY_CHECKED_IN` (hôm nay đã điểm danh trên phiên khác hoặc sau lỗi mạng), UI chỉ hiện toast mà vẫn để nút đỏ bấm lại được.
  4. `Shop.initialize()` không nạp lại phiên thành viên (`refreshMember`) khi mở app, dẫn tới nếu đi thẳng sang Giỏ hàng / Thanh toán trước khi mở tab Tài khoản thì không có sẵn điểm tích lũy & sổ địa chỉ mặc định.
  5. Bấm 4 nút trạng thái đơn (`Chờ xác nhận`, `Chuẩn bị`, `Đang giao`, `Hoàn tất`) ở tab Tài khoản chưa mở đúng bộ lọc `OrderGroup` tương ứng trong `OrdersPage`.
  6. Đăng nhập OTP / Đăng xuất hoặc vừa đặt đơn xong (`_finish`) không tự làm mới danh sách ở tab Đơn hàng và badge đếm đơn ở tab Tài khoản.
  7. Mục **"Khu vực giao hàng"** trên tab Tài khoản thừa (vì địa chỉ giao hàng đã tự động nhận diện vùng toàn quốc theo Tỉnh/Huyện/Phường); dòng thưởng giới thiệu vẫn viết cứng `+30K / lượt` và `ReferralPage` vẫn dùng nền xám.
- **Không nằm trong phạm vi**: Không thay đổi cấu trúc bảng PostgreSQL, không thay đổi logic tính phí giao hàng hay quy trình OTP SMS thật.

## 2. Đối tượng & Luồng nghiệp vụ
- **Thành viên đã đăng nhập (Mobile & Web)**:
  - Mở app → `Shop.initialize()` tự khôi phục phiên mua hàng nếu đã lưu token, gọi `GET /member/me` (HTTP 200) lấy đầy đủ `customer` (gồm `memberCode`, `referralCode`), `loyalty`, `gamification`, `ordersSummary`, `addressesCount`, và nạp `memberAddresses`.
  - Mở tab Tài khoản → Khối Điểm danh hiện đúng ngày đã nhận (tích xanh `N1` và nút xám khóa `"Đã điểm danh hôm nay ✓"`). Nếu xảy ra `ALREADY_CHECKED_IN`, app tự gọi `refreshMember()` đồng bộ lại UI ngay lập tức.
  - Sửa tên cá nhân (`PATCH /member/profile`) → Giữ nguyên `memberCode` và `referralCode`.
  - Bấm `Chờ xác nhận` / `Chuẩn bị` / `Đang giao` / `Hoàn tất` trên tab Tài khoản → chuyển sang tab `Đơn hàng` với bộ lọc tương ứng đang được chọn.
  - Đặt hàng thành công hoặc vừa đăng nhập/đăng xuất OTP → tab `Đơn hàng` tự tải lại theo chủ sở hữu mới và tab `Tài khoản` tự cập nhật số lượng đơn & điểm.
- **Khách chưa đăng nhập**: Không gọi `/member/me` khi chưa có token phiên lưu sẵn; xem danh mục bình thường; khi tra đơn trên Tài khoản dùng phân loại `orderGroup(o)` chuẩn xác.

## 3. Trường hợp Ngoại lệ & Ràng buộc
- An toàn đặt hàng: giữ nguyên `Idempotency-Key`, không chạm `LOCAL-...` lên API.
- Tương thích ngược: khách cũ chưa có `member_code` / `referral_code` được tự sinh deterministic `KM...` / `KONNI...` ngay tại lúc `verify-otp` và `member/me`.
- Giao diện giữ nền trắng tinh (`Colors.white`), không tràn khung ở màn hình 320px / text scale 200%.

## 4. Tiêu chí Nghiệm thu (Acceptance Criteria)
- [x] **AC-1**: `GET /api/v1/member/me` trả về HTTP 200 (không 500) trên PostgreSQL thật, tính đúng `ordersSummary` từ `order_status` & `fulfillment_status`, trả đủ `memberCode`, `referralCode`, `gamification`.
- [x] **AC-2**: `POST /auth/phone/verify-otp` và `PATCH /member/profile` trả đủ `memberCode`, `referralCode`, `referredByCustomerId` (và `gamification` cho OTP).
- [x] **AC-3**: Khi `checkedInToday == true` hoặc khi nhận lỗi `ALREADY_CHECKED_IN`, khối Điểm danh tự đồng bộ UI về trạng thái đã điểm danh hôm nay.
- [x] **AC-4**: `Shop.initialize()` khôi phục thành viên và sổ địa chỉ nếu thiết bị đã có token phiên; `_finish(order)` làm mới `refreshMember()`.
- [x] **AC-5**: Bấm từng nút trạng thái đơn trên `AccountPage` mở đúng `OrderGroup` tương ứng trên `OrdersPage`; đăng nhập/đăng xuất làm `OrdersPage` tự tải lại.
- [x] **AC-6**: Mục `"Khu vực giao hàng"` đã được gỡ khỏi `AccountPage`; nhãn thưởng giới thiệu lấy động từ cấu hình `referrerPoints`; `ReferralPage` dùng nền trắng.
- [x] **AC-7**: `flutter analyze` sạch (0 lỗi), bộ kiểm thử trọng tâm pass, `flutter build web --base-href /storefront/ --release` thành công và deploy production hoạt động tốt.
