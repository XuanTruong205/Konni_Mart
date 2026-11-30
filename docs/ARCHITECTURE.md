# Kiến trúc Mini App

React và Vite tạo bản web và gói Zalo từ cùng giao diện. Trang chủ, danh mục, yêu thích, giỏ, đơn thử và tài khoản chạy ở phía thiết bị.

Danh mục và giá mẫu nằm trong src/catalog.json. src/services/api.ts đọc danh mục, tính tiền và lưu đơn trong localStorage. Tên, số điện thoại và địa chỉ cần được xử lý như dữ liệu cá nhân trên thiết bị dùng chung. Xóa dữ liệu trình duyệt sẽ xóa lịch sử đơn thử.

VITE_ZALO_APP_ID là biến cấu hình tùy chọn cho chức năng điền tên bằng Zalo.
