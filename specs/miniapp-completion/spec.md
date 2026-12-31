# Spec: Hoàn thiện Mini App Konni Mart (ZaloPay · Ảnh Đánh giá · Cầu nối Zalo Studio)

## 1. Mục tiêu & Phạm vi
- **Bài toán cần giải quyết**:
  1. Khép kín luồng thanh toán Ví ZaloPay (`zalopay`) từ màn hình Đặt hàng → Trang thanh toán/QR/chuyển nhanh ZaloPay → Webhook xác nhận tự động.
  2. Cho phép khách hàng đính kèm tối đa 4 ảnh thật khi đánh giá sản phẩm đã mua (`POST /orders/:id/reviews`).
  3. Hoàn thiện cầu nối Zalo Mini App (`zmp-sdk` JS bridge chờ sẵn `ZALO_APP_ID` / `ZALO_OA_ID`) hỗ trợ đăng nhập nhanh bằng Zalo, Quan tâm Zalo OA, và đồng bộ cấu hình `app-config.json` / `manifest.json` theo màu thương hiệu `#D92D20`.
- **Không nằm trong phạm vi (Out of scope)**:
  - Không bổ sung màn hình *Hồ sơ Mẹ & Bé* trên Mini App theo xác nhận của chủ cửa hàng.

## 2. Đối tượng & Luồng nghiệp vụ
- **Thanh toán ZaloPay**: Khách chọn *Ví ZaloPay* tại Checkout → sau khi tạo đơn `POST /orders`, chuyển sang `OrderPaymentPage` → app gọi `POST /orders/:id/zalopay-create` → mở `orderUrl` (nếu có cấu hình Gateway v2) hoặc hiển thị SĐT chuyển nhanh + nội dung CK (`zalopay_transfer`) → tự động poll 4 giây kiểm tra trạng thái cho đến khi `paid` (hoặc nhận IPN `POST /webhooks/zalopay-callback`).
- **Đánh giá sản phẩm có ảnh**: Trong Chi tiết đơn đã giao → bấm *Đánh giá* → chọn sao, tag nhanh, nhập nhận xét và bấm *+ Thêm ảnh (tối đa 4)* qua `ImagePicker` → xem trước/xóa từng ảnh → gửi `imageUrls` lên `/orders/:id/reviews`.
- **Cầu nối Zalo Mini App**: Khi mở trong Zalo App, cầu nối `zalo_bridge_web.dart` đọc `window.zmp || window.ZaloMiniApp` để hỗ trợ *Đăng nhập nhanh bằng Zalo* (`/auth/zalo-verify`) và *Quan tâm Zalo OA* (`followOA` → `/member/zalo-follow`). Khi mở trên trình duyệt Web thường, các luồng rơi về OTP SĐT và mở/sao chép Zalo `0906 50 01 04` mượt mà, không văng lỗi JS.

## 3. Trường hợp Ngoại lệ & Ràng buộc
- **Chưa cấu hình App ID / Key1 / Key2 ZaloPay hoặc Sandbox lỗi**: `POST /orders/:id/zalopay-create` fallback an toàn sang `mode: 'zalopay_transfer'` kèm `zalopayPhone`, không chặn khách thanh toán.
- **Sai chữ ký Callback ZaloPay**: `POST /webhooks/zalopay-callback` từ chối với `return_code: -1`, ghi health log lỗi, chống trùng lặp theo `zp_trans_id`.
- **Ảnh đánh giá quá nặng**: Nén bằng `ImagePicker(maxWidth: 960, maxHeight: 960, imageQuality: 70)` và kiểm tra `dataUrl.length <= 390000` (an toàn dưới ngưỡng `400_000` của backend) kèm thông báo tiếng Việt rõ ràng nếu vượt dung lượng.
- **Chưa cấu hình `ZALO_APP_ID` / mở ngoài Zalo**: Nút Zalo hiển thị thông báo rõ ràng hoặc tự ẩn/fallback về OTP SĐT, không hardcode bất kỳ Secret nào trên frontend.

## 4. Tiêu chí Nghiệm thu (Acceptance Criteria)
- [ ] **AC-1**: `POST /api/v1/orders/:id/zalopay-create` và `POST /api/v1/webhooks/zalopay-callback` chạy đúng cả 2 chế độ (`zalopay_api` + `zalopay_transfer`), kiểm tra HMAC-SHA256 hợp lệ và cập nhật đơn + điểm thưởng.
- [ ] **AC-2**: Đặt hàng với `paymentMethod == 'zalopay'` chuyển sang `OrderPaymentPage`, hiển thị `_ZaloPayPaymentCard` với đếm ngược 15 phút và nút kiểm tra trạng thái.
- [ ] **AC-3**: `_ReviewProductDialog` cho phép chọn tối đa 4 ảnh, xem trước thumbnail, xóa từng ảnh và gửi `imageUrls` lên backend.
- [ ] **AC-4**: `GET /api/v1/catalog` trả về `zaloMiniApp`; `POST /auth/zalo-verify` & `POST /member/zalo-follow` đồng bộ trạng thái thành viên; `zalo_bridge` hoạt động an toàn trên cả Web thường lẫn môi trường có `zmp-sdk`.
- [ ] **AC-5**: `app-config.json` & `flutter_app/web/manifest.json` đồng bộ `#D92D20`; `flutter analyze`, `flutter test`, `flutter build web --base-href /storefront/ --release`, `npm run build` và deploy Vercel Production đều pass.
