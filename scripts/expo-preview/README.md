# Expo preview shell

Đây là shell WebView để xem Flutter Web trong Expo Go, không phải bản Flutter native iOS. Source shell chuẩn đặt trong `scripts/expo-preview/App.tsx`; chép vào project Expo preview hiện có khi cập nhật. Không lưu bí mật trong biến EXPO_PUBLIC.

Thiết lập `EXPO_PUBLIC_STOREFRONT_URL` trỏ tới `/storefront/index.html` của gateway LAN và `REACT_NATIVE_PACKAGER_HOSTNAME` bằng IPv4 Wi-Fi của máy tính. Chạy `expo start --lan --port 8081 --no-dev --minify` cho phiên xem hiệu năng; giữ port/IP sẽ giữ QR. Bỏ `--no-dev --minify` khi cần debug. Đây vẫn là Expo Go, không tương đương bản phát hành native.

Gateway mount middleware sau trước `express.static` và trước middleware no-store cũ:

```js
import { createPreviewAssetsMiddleware } from './scripts/preview-assets.mjs';
app.use('/storefront', createPreviewAssetsMiddleware(buildDirectory));
```

Helper chỉ xử lý HTML/JS/WASM trong build directory, gzip và revalidate bằng ETag. Không mount vào API; không đặt immutable cho CanvasKit không hash tên. File đổi tạo ETag mới, nên không buộc tải 4MB JS không đổi và vẫn nhận build mới khi Reload. API và localStorage/secure-storage không đổi.

Build Flutter: `flutter build web --release --no-web-resources-cdn --base-href /storefront/ --dart-define=KONNI_API_BASE_URL=<gateway-public-base>`. Engine được phục vụ từ build, không cần gstatic cho CanvasKit. Giữ địa chỉ API đã dùng; không tự thay sang môi trường khác.

Kiểm tra cache: `node --test tests/preview-assets.test.mjs`. Kiểm tra Flutter tab và vòng đời: `flutter test test/retained_tabs_test.dart test/carousel_lifecycle_test.dart`. Chạy browser probe riêng để đo bản thực tế; số đo CPU-throttled Windows không phải FPS đo trên iPhone.
