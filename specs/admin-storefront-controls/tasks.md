# Tasks: Trung tâm Thông báo đẩy, ZaloPay & Luật thanh toán, Hot Search & Popup chiến dịch

- [x] T1: Rà soát Constitution, tạo `spec.md`, `plan.md`, `tasks.md` theo quy trình SDD
- [x] T2: Tạo và chạy migration `015_storefront_broadcast_search_popup_payments.sql` trên PostgreSQL
- [x] T3: Mở rộng `/api/v1/catalog`, search logging trong `/api/v1/products/browse`, và kiểm tra luật thanh toán trong `POST /api/v1/orders`
- [x] T4: Bổ sung Admin APIs `/storefront-controls/*` và `/payments/methods-config/save`
- [x] T5: Xây dựng `StorefrontControlsPanel.tsx`, gắn vào `App.tsx`, và mở rộng `VietQrConfigPanel.tsx` cho ZaloPay + Luật COD
- [x] T6: Đồng bộ Mini App Flutter (`api.dart`, `shop.dart`, `home_sections.dart`, `home.dart`, `discovery_search.dart`, `catalog.dart`, `checkout.dart`)
- [x] T7: Chạy `npm run build` (Admin), `flutter analyze` và `flutter test` (Mini App)
- [x] T8: Build Flutter Web vào `lan-storefront`, khởi động lại gateway `4189` và kiểm tra phản hồi API thực tế
- [x] T9: Đối chiếu tất cả `AC-1`..`AC-8` và cập nhật trạng thái hoàn tất
