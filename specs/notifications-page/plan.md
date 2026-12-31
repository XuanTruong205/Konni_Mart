# Plan: Trang Thông báo riêng kiểu Shopee (`notifications-page`)

## 1. Thay đổi State (`shop.dart`)
- Bổ sung các tập ID và bộ đếm chưa đọc theo từng nhóm:
  - `orderNotificationIds()` / `orderUnreadCount`
  - `promoNotificationIds()` / `promoUnreadCount`
  - `loyaltyNotificationIds()` / `loyaltyUnreadCount`
  - `storeNotificationIds()` / `storeUnreadCount`
  - `featuredUnreadCount`

## 2. Giao diện Mới (`notifications_page.dart`) & Điều hướng (`main.dart`)
- Tạo `NotificationsPage` gồm AppBar gradient sakura–kem (kèm badge Giỏ hàng), `RefreshIndicator` làm mới 4 nguồn (`refresh`, `refreshMember`, `refreshHomeContext`, `refreshSupportNotifications`), khối `Cập nhật đơn hàng`, và khối `Cập nhật mới nhất` 4 tab.
- Cập nhật icon Chuông trong `StoreShell` (`main.dart`) đẩy sang `NotificationsPage` toàn màn hình.
- Giữ lại `showHomeNotificationsSheet` trong `home_sections.dart` để tương thích ngược với toàn bộ test hiện hữu.

## 3. Kiểm thử & Triển khai
- Tạo `flutter_app/test/notifications_page_test.dart` kiểm thử đầy đủ giao diện, chuyển tab, nút `Đọc Tất Cả`, nút `Lưu mã`, và responsive 320px/200%.
- Chạy `flutter analyze`, `flutter test`, build Web release (`--base-href /storefront/ --release`), đồng bộ `public/storefront/`, deploy Vercel Production.
