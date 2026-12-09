# Plan: Trung tâm Thông báo đẩy, ZaloPay & Luật thanh toán, Hot Search & Popup chiến dịch

## 1. Thay đổi API / Database
- **Database (`D:\MyProjects\Konni_Mart_Admin\migrations\015_storefront_broadcast_search_popup_payments.sql`)**:
  - `public.storefront_notifications`
  - `public.storefront_hot_keywords` (kèm seed 6 từ khóa mặc định cho `cam-ranh-22-8`)
  - `public.storefront_search_logs` (index theo `(branch_id, searched_at DESC)` và `(branch_id, result_count)`)
  - `public.storefront_popups`
  - Mở rộng `public.branch_payment_configs`: `cod_enabled`, `cod_max_order_vnd`, `cod_disable_nationwide`, `vietqr_enabled`, `zalopay_enabled`, `zalopay_app_id`, `zalopay_key1`, `zalopay_key2`, `zalopay_endpoint`, `zalopay_phone`.
- **Public API (`server/app.mjs` & `server/storefront.mjs`)**:
  - `GET /api/v1/catalog`: bổ sung trường `broadcastNotifications`, `hotKeywords`, `activePopup`, `paymentConfig`.
  - `GET /api/v1/products/browse`: ghi log tìm kiếm khi `q.length >= 2 && offset === 0`.
  - `POST /api/v1/orders`: kiểm tra `cod_enabled`, `cod_disable_nationwide`, `cod_max_order_vnd` và trạng thái `vietqr_enabled` / `momo_enabled` / `zalopay_enabled`.
- **Admin API (`server/admin-growth-chain.mjs` & `server/admin-pos.mjs`)**:
  - `/api/v1/admin/storefront-controls/workspace`
  - `/api/v1/admin/storefront-controls/notifications/upsert|delete`
  - `/api/v1/admin/storefront-controls/hot-keywords/upsert|delete`
  - `/api/v1/admin/storefront-controls/popups/upsert|delete`
  - Mở rộng `fetchPaymentConfig` + thêm `POST /api/v1/admin/payments/methods-config/save`.

## 2. Thay đổi Giao diện & State
- **Admin (`D:\MyProjects\Konni_Mart_Admin\src\`)**:
  - Tạo `StorefrontControlsPanel.tsx` (3 tab: Thông báo đẩy, Hot Search & Thống kê tìm kiếm, Popup chiến dịch).
  - Gắn tab `controls` vào phân hệ `Trang chủ & Chính sách` trong `App.tsx`.
  - Mở rộng `VietQrConfigPanel.tsx` + `pos-types.ts` để quản lý Công tắc phương thức thanh toán, Luật COD & Cấu hình ZaloPay.
- **Mini App (`D:\MyProjects\Konni_Mart\flutter_app\lib\`)**:
  - `api.dart`: parse `broadcastNotifications`, `hotKeywords`, `activePopup`, `paymentConfig` trong `Catalog`.
  - `shop.dart`: gộp thông báo broadcast vào đếm chưa đọc & `markAllNotificationsRead`; thêm `shouldShowPopup` / `markPopupDismissed`.
  - `home_sections.dart`: hiển thị thông báo broadcast trong `showHomeNotificationsSheet`.
  - `home.dart`: hiển thị hộp thoại popup chiến dịch 1 lần theo tần suất cấu hình.
  - `discovery_search.dart` & `catalog.dart`: hiển thị `hotKeywords` khi ô tìm kiếm trống, chạm để điền và tìm ngay.
  - `checkout.dart`: áp dụng quy tắc bật/tắt phương thức thanh toán và luật COD, tự chuyển phương thức nếu COD bị vô hiệu.

## 3. Chiến lược Kiểm thử
- `npm run build` tại `D:\MyProjects\Konni_Mart_Admin`.
- `flutter analyze` và `flutter test test/homepage_test.dart test/order_history_test.dart test/account_member_test.dart` tại `D:\MyProjects\Konni_Mart\flutter_app`.
- Kiểm tra API thực tế `/api/v1/catalog` trên cổng `4189` trả về đủ `broadcastNotifications`, `hotKeywords`, `activePopup`, `paymentConfig`.
- Build Flutter Web vào `lan-storefront` và khởi động lại `gateway-lan.mjs`.

## 4. Rủi ro & Phương án Rollback
- **Rủi ro**: Nếu `paymentConfig` mặc định tắt nhầm MoMo/ZaloPay trong test cũ, các test Checkout không có cấu hình từ DB có thể bị ẩn phương thức.
- **Giảm thiểu**: Khi `paymentConfig` chưa thiết lập (`isEmpty`), giữ tương thích ngược; đồng thời giữ giá trị mặc định cột `cod_enabled = true`, `vietqr_enabled = true`.
- **Rollback**: Tất cả cột và bảng mới đều là additive (`IF NOT EXISTS`), có thể tắt nhanh bằng `active = false` hoặc bỏ UI tab mà không ảnh hưởng dữ liệu đơn hàng cũ.
