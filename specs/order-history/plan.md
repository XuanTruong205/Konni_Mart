# Kế hoạch

1. Tách order_history_ui.dart cho card/status/empty/skeleton/support/timeline.
2. OrdersPage giữ fetch/session, tìm và lọc cục bộ; nối action với chi tiết hiện có.
3. StoreApi chỉ bổ sung fingerprint không lộ token và chặn LOCAL alias. Giữ API/schema.
4. Test fixture tách production, xác minh thao tác qua MockClient, chụp widget; preview thật kiểm tra empty/error/skeleton không tạo đơn giả.
5. Build và cập nhật static Expo cũ, giữ origin và phiên. Commit riêng codex.
