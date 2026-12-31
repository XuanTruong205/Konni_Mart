# Spec: Trang Thông báo riêng kiểu Shopee (`notifications-page`)

## 1. Mục tiêu & Phạm vi
- **Bài toán cần giải quyết**: Hiện app mở thông báo dưới dạng bottom sheet (`showHomeNotificationsSheet`), khiến thông báo đơn hàng, khuyến mãi, điểm thành viên và tin cửa hàng trộn chung một danh sách, khó theo dõi như mô hình Shopee.
- **Giải pháp**: Tạo màn hình **`NotificationsPage`** riêng toàn trang, mở khi bấm vào **icon Chuông** trên thanh tiêu đề chính (giữ nguyên thanh 5 tab dưới gọn gàng), lấy **100% dữ liệu thật từ `/api/v1`**.

## 2. Cấu trúc & Luồng nghiệp vụ
- **Header**: Nền gradient hồng sakura–kem đồng bộ toàn app, tiêu đề `Thông báo` bên trái, icon `Giỏ hàng` kèm badge số sản phẩm bên phải.
- **Khối 1 — `Cập nhật đơn hàng`**:
  - Tiêu đề kèm badge tròn đỏ số thông báo đơn chưa đọc + nút `Xem thêm >` mở tab `Đơn hàng`.
  - Hiển thị 2 thẻ mới nhất (đơn đang hoạt động, phản hồi CSKH, đổi trả/hoàn tiền, đơn hoàn tất chờ đánh giá), kèm ảnh sản phẩm đầu tiên hoặc biểu tượng nổi bật bên phải và thời gian thực tế.
  - Chạm vào thẻ tự đánh dấu đã đọc (`markNotificationRead`) và mở `OrderDetailPage`.
- **Khối 2 — `Cập nhật mới nhất`**:
  - Tiêu đề + nút `Đọc Tất Cả` đánh dấu toàn bộ thông báo là đã đọc.
  - Thanh 4 tab icon ngang: `Nổi bật`, `Khuyến mãi`, `Điểm & Quà`, `Tin Konni` với badge số/chấm đỏ chưa đọc và gạch chân `brand` khi chọn.
  - Chạm thông báo đánh dấu đã đọc và điều hướng sâu (`LoyaltyPage`, `ProductPage`, hoặc lưu mã 1 chạm vào ví/giỏ).

## 3. Tiêu chí Nghiệm thu (Acceptance Criteria)
- [x] **AC-1**: Bấm icon Chuông ở AppBar mở `NotificationsPage` toàn màn hình; giữ nguyên bottom bar 5 mục.
- [x] **AC-2**: Hiển thị đúng 2 khối `Cập nhật đơn hàng` (tối đa 2 thẻ + badge đỏ + `Xem thêm >`) và `Cập nhật mới nhất` (4 tab + `Đọc Tất Cả`) từ dữ liệu thật của `Shop`.
- [x] **AC-3**: Chuyển giữa 4 tab lọc đúng loại tin; chạm `Đọc Tất Cả` đưa `unreadNotificationCount` về `0`; chạm `Lưu mã` lưu voucher 1 chạm.
- [x] **AC-4**: Không tràn khung ở 320px / text 200%, `flutter analyze` sạch (0 lỗi), kiểm thử pass, build web & deploy production thành công.
