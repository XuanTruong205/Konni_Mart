# Tasks: Tra cứu đơn hàng (`OrderLookupPage`)

- [x] **T1:** Hoàn tất phỏng vấn làm rõ yêu cầu & lập bộ tài liệu SDD (`spec.md`, `plan.md`, `tasks.md`).
- [x] **T2:** Cập nhật `loadFormattedOrder` và `POST /orders/lookup-verify` trong `Konni_Mart_Admin/server/storefront.mjs` hỗ trợ tra theo mã đơn + mã vận đơn và trả thông tin `shipment`.
- [x] **T3:** Tạo trang `OrderLookupPage` (`flutter_app/lib/order_lookup_page.dart`) đầy đủ chức năng: chế độ tra mã đơn/vận đơn, dán nhanh, tự điền SĐT, kết quả kèm Live Timeline & vận đơn, lịch sử tra cứu cục bộ.
- [x] **T4:** Nối `OrderLookupPage` vào `account_page.dart` và gỡ bỏ `_OrderLookupSheet` cũ.
- [x] **T5:** Viết & chạy kiểm thử tự động (`test/order_lookup_test.dart`), `flutter analyze`, `node --check`, `npm run build`.
- [x] **T6:** Build Flutter Web (`flutter build web --base-href /storefront/ --release`), chép sang `Konni_Mart_Admin/public/storefront/` và deploy Vercel Production.
- [x] **T7:** Xác minh live HTTP endpoints và đối chiếu toàn bộ `AC-1`..`AC-8` trong `spec.md`.
