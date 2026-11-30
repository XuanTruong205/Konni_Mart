# Nghiệm thu một đơn trên Storefront, PostgreSQL và Admin

Bản thử phục vụ Storefront và Admin của codex bằng cùng API từ commit `cca5784` của backend PostgreSQL. Cụm PostgreSQL 17 chạy trên loopback 55432, độc lập với database SQLite và Supabase Production. Giữ trình chạy ở thư mục gốc repo.

## Chuẩn bị trên Windows

Dùng Node.js 24, cài dependencies theo lockfile và trình duyệt Chromium của Playwright. Đóng gói Storefront bằng Vite và lấy bản backend đã commit vào thư mục thử được Git bỏ qua.

```powershell
npx vite build
$pilot = Join-Path (Get-Location) 'data/pg-acceptance'
New-Item -ItemType Directory -Path $pilot -Force | Out-Null
npm install --prefix $pilot --no-fund --no-audit embedded-postgres@17.12.0-beta.19
git archive --format=zip --output=data/pg-acceptance/backend.zip cca5784 -- server
Expand-Archive -LiteralPath data/pg-acceptance/backend.zip -DestinationPath data/pg-acceptance/upstream -Force
```

Đặt `PILOT_ADMIN_PASSWORD` trong môi trường cho tài khoản nội bộ `admin@gmail.com`. Cụm DB lưu trong `data/pg-acceptance/cluster-utf8`; lần khởi động sau dùng lại dữ liệu và mật khẩu đã thiết lập. Để mở trên điện thoại, đặt `EXPO_PREVIEW_HOST` thành IPv4 Wi-Fi của máy. Nếu bỏ trống, Storefront lắng nghe trên loopback.

```powershell
node scripts/preview-postgres-orders.mjs
```

Admin nội bộ ở `http://127.0.0.1:3015/#/admin`. Storefront ở cổng 5185 của địa chỉ đã chọn. Với Expo Go, mở bản preview trỏ tới địa chỉ LAN đó. Máy chủ trả 404 cho đường dẫn quản trị trên listener LAN.

## Nghiệm thu

Trong cửa sổ khác, dùng cùng hai biến môi trường rồi chạy:

```powershell
node scripts/verify-postgres-checkout.mjs
```

Mỗi lần chạy tạo một đơn COD thử và sử dụng một phần cà chua trong kho thử. Ca kiểm tra mở Admin trước, đặt hàng từ Storefront qua trình duyệt kích thước điện thoại, tải lại biên nhận, rồi gửi lại cùng khóa yêu cầu. Truy vấn SQL độc lập đối chiếu mã đơn, số dòng, tổng tiền, trạng thái và bút toán xuất kho. Sau đó đối chiếu mã với dòng đơn đang hiển thị trên Admin. Chỉ in kết quả khi tất cả kiểm tra đạt.

Lần nghiệm thu ngày 01/12/2026 cho mã `VN-C9670B46` ở cả ba nơi, một dòng trong orders, tổng 53.000 đồng, trạng thái pending, một bút toán sale với delta -1. Gửi lại trả HTTP 200 cho đơn cũ. Đây là kết quả của cụm PostgreSQL thử nội bộ. Để xác minh trên một dự án Supabase cụ thể, cần kết nối staging của chính dự án đó.
