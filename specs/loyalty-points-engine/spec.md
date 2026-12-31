# Spec: Cơ chế Tính & Đổi điểm Toàn diện (`loyalty-points-engine`)

## 1. Mục tiêu & Phạm vi
- **Bài toán cần giải quyết**:
  1. Tỷ lệ quy đổi điểm hiện tại đang viết cứng `1 điểm = 1.000 ₫` trong code (`LOYALTY_POINT_VALUE_VND`) và không có giới hạn đổi điểm (tối thiểu điểm, % tiền hàng tối đa, trừ phí ship hay không, đơn tối thiểu), khiến Admin không thể tùy chỉnh cơ chế tích/đổi điểm và điểm danh miễn phí có thể trừ gần hết tiền đơn hàng.
  2. Chưa có kho gói **"Đổi điểm lấy Voucher"** (Admin tạo gói đổi điểm → khách đổi điểm lấy mã giảm giá cá nhân `KMPTS-...` dùng 1 lần).
  3. Trên trang **Đặt hàng**, chưa hiển thị số điểm dự kiến nhận được sau khi hoàn tất đơn, và công tắc đổi điểm kiểu Shopee Xu cần tự động áp đúng mức tối đa hợp lệ theo quy tắc Admin.
  4. Trên trang **Điểm thành viên**, chưa hiển thị minh bạch quy tắc tích/đổi điểm hiện hành từ Admin và kho đổi Voucher.

## 2. Cấu hình mặc định ban đầu (Admin tùy chỉnh được)
- `point_value_vnd = 100` (`1 điểm = 100 ₫`)
- `online_earn_vnd_per_point = 10000` (`10.000 ₫ = 1 điểm` × hệ số hạng thành viên)
- `in_store_earn_vnd_per_point = 10000`
- `redeem_enabled = true`
- `min_redeem_points = 1`
- `max_redeem_pct_of_subtotal = 50` (giảm tối đa `50%` tiền hàng sau giảm giá voucher)
- `max_redeem_vnd_per_order = 0` (`0` = không giới hạn cứng thêm)
- `min_order_vnd_to_redeem = 0`
- `apply_points_to_shipping = false` (không trừ vào phí vận chuyển)

## 3. Luồng & Chức năng
- **Admin (`GamificationPanel`)**:
  - Chỉnh toàn bộ tỷ lệ tích/đổi điểm và giới hạn đơn hàng kèm khung xem trước công thức hoàn tiền (%).
  - Quét thẻ tại quầy sử dụng động `point_value_vnd`.
  - Tạo/sửa/xóa gói đổi Voucher (`loyalty_reward_vouchers`).
- **Backend API**:
  - `loadLoyaltyPolicy` + `computeRedeemablePoints` dùng chung cho `/checkout/quote`, `POST /orders`, `/member/me`, `/member/loyalty`.
  - `awardOrderLoyaltyPoints` dùng động `online_earn_vnd_per_point`.
  - `POST /member/loyalty/redeem-voucher` giao dịch nguyên tử (có `Idempotency-Key`), trừ điểm + sinh mã cá nhân `KMPTS-XXXXXX` trong `public.promotions` gắn `rule_config_json.ownerCustomerId`.
  - `/catalog` lọc bỏ voucher cá nhân; `checkPromotionEligibility` chặn tài khoản khác sử dụng mã cá nhân.
- **Flutter App**:
  - `CheckoutPage`: 1 công tắc Shopee Xu tự áp dụng số điểm tối đa hợp lệ, hiện lý do rõ nếu chưa đủ điều kiện, và hiện dòng xanh **`Hoàn tất đơn nhận +X điểm thành viên`**.
  - `LoyaltyPage`: Hiện quy đổi đúng theo `pointValueVnd`, thẻ **"Cách tích & đổi điểm"**, mục **"Đổi điểm lấy Voucher"** và **"Voucher đổi điểm của bạn"**.
  - `showVoucherPickerSheet`: Hiện nhóm **"Voucher đổi từ điểm của bạn"** ở đầu danh sách.

## 4. Tiêu chí Nghiệm thu (Acceptance Criteria)
- [x] **AC-1**: DB có đủ 8 cột cấu hình mới trên `gamification_settings`, bảng `loyalty_reward_vouchers`, 1 dòng settings mặc định và 2 gói mẫu đổi Voucher.
- [x] **AC-2**: `computeRedeemablePoints` tính đúng `1 điểm = 100 ₫`, trần `50%` tiền hàng, không trừ vào phí giao hàng, tôn trọng đơn tối thiểu & điểm tối thiểu; `checkPromotionEligibility` chặn tài khoản khác dùng mã cá nhân.
- [x] **AC-3**: `POST /member/loyalty/redeem-voucher` trừ điểm an toàn, chống trùng với `Idempotency-Key`, sinh mã `KMPTS-...` dùng được trên `/checkout/quote`.
- [x] **AC-4**: Admin `GamificationPanel.tsx` cấu hình & lưu được đầy đủ cơ chế tích/đổi điểm và CRUD gói đổi Voucher; `npm run build` thoát mã `0`.
- [x] **AC-5**: App Flutter hiển thị đúng công tắc Shopee Xu, `+X điểm dự kiến`, `Cách tích & đổi điểm`, và luồng Đổi điểm lấy Voucher; `flutter analyze` sạch và toàn bộ test pass.
- [x] **AC-6**: Deploy Vercel Production thành công và xác minh API trực tiếp sau deploy.
