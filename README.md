# KONNI MART Cam Ranh

Hàng nội địa Nhật Bản, tập trung đồ dùng mẹ và bé cho mẹ có con nhỏ và gia đình trẻ.

- [Định vị thương hiệu và bộ nội dung](docs/BRAND_POSITIONING.md).
- [Đặc tả đồng bộ thương hiệu trên App/CMS](specs/brand-alignment/spec.md).
- [Ứng dụng Flutter và hướng dẫn chạy](flutter_app/README.md).

Ứng dụng Flutter hiện đọc danh mục, báo giá và đặt đơn qua REST `/api/v1` theo môi trường API được cấu hình. Cần xác minh môi trường dữ liệu trước các ca ghi đơn hoặc trừ tồn; không coi mọi đơn là đơn lưu riêng trên thiết bị.

Mã React/TypeScript/Vite hiện có nằm trong `src/`. Các lệnh `npm run dev`, `npm run build`, `npm run build:zalo` và `npm run test:e2e` áp dụng cho phần mã đó. Các bài kiểm thử và lệnh build Flutter nằm trong `flutter_app/`.

Đợt định vị ngày 05/12/2026 hoàn thiện tài liệu và nội dung chuẩn; dữ liệu hàng hóa, cấu hình giao hàng và giao diện đang chạy sẽ được đồng bộ theo đặc tả sau khi thông tin kinh doanh đã được xác nhận.
