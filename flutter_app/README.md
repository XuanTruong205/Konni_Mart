# KONNI MART Flutter

Ứng dụng mua hàng viết bằng Dart và Flutter. Mã nằm trong `flutter_app/`. Giao diện sử dụng logo, màu thương hiệu và dữ liệu bán hàng KONNI MART qua REST `/api/v1`.

## Chạy ứng dụng

Cài Flutter SDK, sau đó chạy từ thư mục này.

```powershell
flutter pub get
flutter analyze
flutter test
flutter run -d chrome --dart-define=KONNI_API_BASE_URL=http://127.0.0.1:4000
```

Địa chỉ trên dùng cho trình duyệt trên cùng máy với API. Nếu chạy Android emulator, dùng `http://10.0.2.2:4000` trong môi trường debug. Với thiết bị thật hoặc bản phát hành, trỏ `KONNI_API_BASE_URL` tới API HTTPS có thể truy cập từ thiết bị. Đây là URL công khai, dùng biến phía máy chủ cho bí mật.

Backend phát triển nằm trong thư mục `admin/` của kho KONNI MART. Chạy `npm run dev:api` tại thư mục đó để phục vụ các route Storefront đã cài đặt cục bộ. Khi để mặc định, Flutter thử đọc endpoint Vercel hiện có. Backend trong repo Admin cần triển khai các route Storefront tại `/api/v1` để phiên khách, báo giá và đặt đơn dùng cùng nguồn dữ liệu với Admin. Bật `KONNI_SCHEDULED_DELIVERY=1` ở backend thử nghiệm để kiểm tra vùng phục vụ, xác minh địa chỉ theo từ khóa của cửa hàng và sức chứa khung giao trước khi mở cho khách.

```powershell
flutter build web --dart-define=KONNI_API_BASE_URL=https://your-store-api.example
flutter build apk --dart-define=KONNI_API_BASE_URL=https://your-store-api.example
```

Build Android cần Android SDK và JDK. Build iOS cần macOS, Xcode và cấu hình ký của chủ ứng dụng.

## Phạm vi

- Trang chủ theo thứ tự khối CMS, ưu đãi, danh mục, tìm kiếm, chi tiết sản phẩm và yêu thích.
- Giỏ hàng lưu trên thiết bị, số lượng theo tồn khả dụng và đánh dấu món bắt buộc.
- Báo giá, giao tận nơi hoặc nhận tại quầy, COD, thông tin người nhận lưu theo lựa chọn. Khi API công bố hợp đồng giao hàng v1, ứng dụng xác minh địa chỉ và chọn khung giao.
- Lưu yêu cầu đang gửi trong kho bảo mật. Khi mất phản hồi, tra cứu mã yêu cầu trước khi gửi lại bằng cùng khóa và nội dung.
- Lịch sử và chi tiết đơn, hủy, mua lại, xác nhận thực cân hoặc thay món, hỗ trợ, đổi trả cơ bản, đánh giá và xem chính sách qua các endpoint tương ứng.
- Bản Flutter hiện hỗ trợ phiên khách. Luồng định danh Zalo, liên kết lịch sử tài khoản, điểm thành viên và nhập đơn thử từ bộ nhớ trình duyệt còn cần triển khai riêng.

Các bài test dùng HTTP trả về theo hợp đồng để kiểm tra ứng dụng và tránh ghi đơn vào PostgreSQL thật. Kiểm thử ghi đơn với hạ tầng tách biệt cần chạy trước khi phát hành cho khách.
