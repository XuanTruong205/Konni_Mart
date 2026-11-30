# KONNI MART — xem bằng Expo Go

Package độc lập bọc Storefront bằng WebView. Không chuyển dự án Zalo sang React Native; không kết nối hoặc sửa Admin. Luồng mua hàng vẫn gọi API qua Vite proxy.

## Chạy lần đầu

Tại thư mục gốc Konni_Mart:

```powershell
cd expo-preview
npm ci
npx expo login
cd ..
node expo-preview/start-preview.mjs
```

Launcher tự khởi động backend 3001, Storefront mở LAN ở 5173 và Expo ở 8081. Nó chỉ tái sử dụng dịch vụ đã chạy nếu kiểm tra được kết nối. Nếu Vite cũ chỉ bind localhost, dừng npm run dev trước khi chạy launcher.

1. Cài hoặc cập nhật Expo Go trên iPhone.
2. Đăng nhập cùng tài khoản Expo với CLI trên máy tính.
3. Máy tính và iPhone cùng Wi-Fi; cho Expo Go quyền Mạng cục bộ khi được hỏi.
4. Quét QR trên terminal hoặc ảnh `.expo/preview-qr.png` bằng Camera, chọn mở Expo Go.
5. Giữ terminal chạy. Ctrl+C dừng các tiến trình do launcher tạo, không dừng dịch vụ đã có từ trước.

Mật khẩu Expo được nhập qua `npx expo login`, không đưa vào .env, source hoặc biến EXPO_PUBLIC_. Các biến EXPO_PUBLIC_ đều công khai; package này chỉ dùng EXPO_PUBLIC_STOREFRONT_URL cho URL cửa hàng.

## Địa chỉ máy tính

Launcher ưu tiên IP Wi-Fi và đặt URL Storefront tự động cho Metro. Có thể chọn card mạng khác:

```powershell
$env:EXPO_PREVIEW_HOST = '192.168.1.20'
node expo-preview/start-preview.mjs
```

Nếu chạy riêng `npx expo start`, ứng dụng lấy host từ cấu hình Expo. Khi không xác định được host, nó hiển thị ô nhập URL. Có màn hình lỗi với Thử lại / Đổi địa chỉ, không cần sửa mã.

Expo tunnel chỉ đưa Metro ra ngoài, không tự đưa Vite/backend lên mạng. Nếu dùng tunnel hoặc khác Wi-Fi, cần URL Storefront HTTPS mà điện thoại truy cập được, rồi cấu hình EXPO_PUBLIC_STOREFRONT_URL trước khi khởi động Metro. Không dùng 127.0.0.1/localhost trong WebView trên iPhone.

## Phạm vi

- Xem giao diện, tìm kiếm, giỏ hàng và checkout bằng WebView thật trên iPhone.
- Safe area ở trên/dưới, có tiến trình tải và xử lý mất kết nối.
- Zalo SDK cần môi trường Zalo thật; bản Expo không giả lập đăng nhập hoặc quyền Zalo.
- App dùng SDK 58 và các thư viện được Expo Go hỗ trợ. Cần Expo Go tương thích SDK; nếu Expo Go trên iPhone báo phiên bản không phù hợp, gửi lại thông báo đó để điều chỉnh SDK theo bản đang có trên App Store.
- Cấu hình ios.infoPlist chỉ có hiệu lực khi build app riêng; trong Expo Go, quyền mạng và cấu hình native do Expo Go cung cấp.

## Kiểm tra

Trong expo-preview:

```powershell
npx tsc --noEmit
npx expo lint
npx expo install --check
npx expo export --platform ios
```

Không commit node_modules, .expo, dist hoặc thông tin đăng nhập. Package có lockfile riêng và không thay đổi dependencies của Storefront.
