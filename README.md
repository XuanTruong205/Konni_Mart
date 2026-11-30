# Vườn Nhà — Zalo Mini App

Ứng dụng bán thực phẩm độc lập, tham khảo cách tổ chức cửa hàng của WoodMart Vegetables. Không sử dụng PHP, plugin, mã nguồn hoặc dữ liệu WordPress trong file ZIP. Tên thương hiệu, nội dung tiếng Việt và dữ liệu sản phẩm là dữ liệu mẫu mới.

## Chạy trên máy

Backend Admin và Storefront đã hợp nhất trên `codex`; xem `docs/UNIFIED_BACKEND.md` về database chuẩn, cổng 3001/alias 3003 và cách giữ phiên khách. Trang chủ đọc CMS từ API; app kiểm tra cập nhật mỗi 15 giây khi đang hiển thị và có mạng. Không chạy backend Admin riêng trùng cổng alias của backend hợp nhất.

Yêu cầu Node.js 24 trở lên (backend dùng `node:sqlite`).

```powershell
npm install
Copy-Item .env.example .env
npm run dev
```

- Giao diện: http://127.0.0.1:5173
- API: http://127.0.0.1:3001/api/health
- SQLite tự tạo ở `data/store.sqlite`. Sản phẩm được seed một lần; restart không ghi đè dữ liệu đã sửa.
- Dừng bằng Ctrl+C.

```powershell
npm test
npm run test:e2e
npm run build
npm start
```

Sau build, `npm start` phục vụ cả giao diện browser và API tại http://127.0.0.1:3001.

Kiểm thử trình duyệt cần `npx playwright install chromium` một lần. Các bài e2e dùng SQLite trong bộ nhớ riêng, không tạo đơn trong cửa hàng đang phát triển. `npm run test:build:zalo` kiểm tra đóng gói bằng cấu hình giả, xuất vào `test-results/zalo-smoke`, không dùng để phát hành.

## Đã triển khai

- Trang chủ: banner, danh mục, ưu đãi, sản phẩm gợi ý, chính sách, footer.
- Danh mục: tìm kiếm tiếng Việt không dấu, lọc nhóm, lọc giảm giá, sắp xếp giá.
- Chi tiết: ảnh, xuất xứ, quy cách, tồn kho, yêu thích, thêm giỏ.
- Giỏ: thêm/bớt/xóa, lưu trên thiết bị, mã VUON10, phí giao hàng tính từ máy chủ.
- Checkout: kiểm tra thông tin nhận hàng, đặt COD, thông báo kết quả.
- Checkout nhanh: ba ô chính, ghi chú mở khi cần; tùy chọn nhớ người nhận trên thiết bị 30 ngày sau đơn thành công. Lần sau hiện thẻ người nhận có sửa/xóa, không dùng lại ghi chú hoặc xác minh giao hàng cũ.
- Đơn hàng: lịch sử theo phiên và trạng thái giao hàng.
- Giao hàng v1 (mặc định tắt): API vùng/phí, danh sách địa chỉ cửa hàng xác nhận, khung giờ có sức chứa và báo giá có hạn. Xem `docs/STOREFRONT_DELIVERY_API.md` để cấu hình bằng API Admin và bật sau kiểm thử; không phải xác minh GPS.
- Tài khoản: lấy tên/ảnh Zalo theo yêu cầu; không giả lập đăng nhập Zalo.
- Backend quản trị qua API: cập nhật/thêm sản phẩm và chuyển trạng thái đơn.
- Responsive: điện thoại có thanh điều hướng dưới; desktop có menu ngang.

Ảnh mẫu lấy từ Unsplash qua URL ngoài; khi mất mạng có ảnh thay thế cục bộ. Cần thay bằng ảnh sản phẩm được cấp phép và lưu trên CDN của cửa hàng trước khi phát hành. Phông chữ Be Vietnam Pro được đóng gói cục bộ qua Fontsource.

## Cấu trúc

```text
src/
  App.tsx               các màn hình và luồng mua hàng
  components.tsx        thẻ sản phẩm, modal, số lượng, ảnh
  styles.css            CSS, token màu, breakpoint, safe area
  types.ts              kiểu dữ liệu
  services/api.ts        HTTP, phiên khách, lưu trên thiết bị
  services/zalo.ts       tích hợp Zalo SDK
server/
  app.mjs               API, kiểm tra dữ liệu, phân quyền, đơn hàng
  db.mjs                schema SQLite và truy cập dữ liệu
  catalog.mjs           danh mục, sản phẩm, ưu đãi mẫu
  app.test.mjs          kiểm thử API và các ranh giới bảo mật
docs/
  ARCHITECTURE.md        sitemap, luồng và thiết kế bảo mật
app-config.json         cấu hình giao diện Zalo
vite.config.ts          browser build và Zalo build
```

## Chạy trên Zalo

1. Tạo Mini App của riêng bạn và cài extension **Zalo Mini App** chính thức trong VS Code.
2. Mở thư mục dự án trong extension, liên kết App ID bằng chức năng Config.
3. Chạy backend sau reverse proxy HTTPS, trỏ `VITE_API_URL` tới API public. Đặt `VITE_ZALO_APP_ID` bằng ID của bạn. Hai biến này là public, không chứa bí mật.
4. Cấu hình `ALLOWED_ORIGINS` theo origin thực tế trong simulator và bản phát hành; không mở `*`. Khai báo domain API/CDN theo yêu cầu trong cổng quản lý Mini App.
5. Chạy `npm run build:zalo`. Plugin chính thức `zmp-vite-plugin` tạo gói `www` và danh sách tài nguyên Mini App. Lệnh sẽ từ chối build nếu thiếu App ID hoặc API HTTPS.
6. Dùng extension để kiểm thử trên thiết bị, cấp quyền profile khi được hỏi và upload bản thử nghiệm. Chưa phát hành tự động và chưa tích hợp thanh toán online.

Plugin Zalo 1.1.6 khai báo peer Vite cũ. Dự án override peer này sang Vite 6.4.6 đã vá để tránh phụ thuộc build có lỗ hổng; cần chạy cả `npm run build` và `npm run test:build:zalo` sau mỗi lần nâng phiên bản. Không dùng `--legacy-peer-deps`.

Tài liệu chính thức tham khảo:
- https://github.com/Zalo-MiniApp/zaui-menu (Vite/plugin và cấu hình ứng dụng)
- https://marketplace.visualstudio.com/items?itemName=zalo-mini-app.zalo-mini-app (extension)
- https://mini.zalo.me/documents/ (tài liệu nền tảng)

## API

| Method | URL | Quyền |
|---|---|---|
| GET | `/api/health` | Public |
| GET | `/api/catalog` | Public |
| POST | `/api/sessions` | Public, giới hạn tần suất |
| POST | `/api/checkout/quote` | Bearer token phiên khách |
| POST | `/api/orders` | Token phiên + `Idempotency-Key` |
| GET | `/api/orders` | Chỉ đơn của phiên hiện tại |
| GET | `/api/orders/:id` | Chỉ đơn của phiên hiện tại |
| POST | `/api/admin/login` | Email/mật khẩu, giới hạn 8 lần sai/15 phút |
| POST | `/api/admin/logout` | Phiên quản trị |
| GET | `/api/admin/orders` | Phiên quản trị |
| PUT | `/api/admin/products/:id` | Phiên quản trị |
| PATCH | `/api/admin/orders/:id/status` | Phiên quản trị |

Trang `/#/admin` có giao diện đăng nhập riêng bằng email/mật khẩu, không có menu mua hàng, banner, giỏ hoặc footer cửa hàng. Backend băm mật khẩu bằng scrypt và cấp phiên 8 giờ; chỉ giữ hash token trong DB. Frontend giữ token trong bộ nhớ, tải lại trang sẽ cần đăng nhập lại. Đăng xuất thu hồi phiên trên máy chủ. API key cũ không còn được chấp nhận.

Tạo/cập nhật quản trị viên trên máy chủ bằng PowerShell (nhập mật khẩu qua prompt, không ghi vào lịch sử lệnh):

```powershell
$adminEmail = Read-Host 'Email quản trị'
$adminPassword = Read-Host 'Mật khẩu' -AsSecureString
$credential = [System.Net.NetworkCredential]::new('', $adminPassword)
@{ email = $adminEmail; password = $credential.Password } | ConvertTo-Json -Compress | node --env-file-if-exists=.env scripts/set-admin.mjs
```

`PUT products/:id` nhận một đối tượng đầy đủ theo shape sản phẩm trong `/api/catalog`. Sau đăng nhập có thể xử lý đơn, thêm/sửa/ngừng bán sản phẩm và xem nhật ký. Mật khẩu/token quản trị không được lưu trong local/session storage hoặc mã frontend.

Script `set-admin.mjs` cập nhật tài khoản theo email và thu hồi các phiên cũ của tài khoản đó. Không ghi mật khẩu ra log hoặc `.env`. File `.env` chỉ còn dùng cho cấu hình máy chủ/domain; không dùng biến tiền tố `VITE_` cho bí mật. Bản cục bộ đã được thiết lập tài khoản theo yêu cầu trong cuộc trò chuyện.

Các API bổ sung: `GET /api/order-requests/:key` tra đơn theo mã yêu cầu của phiên, `POST /api/orders/:id/cancel` hủy đơn đang chờ của chính phiên, `GET /api/admin/audit` xem nhật ký. `DELIVERY_AREAS` trong `.env` nhận danh sách khu vực phân cách bằng `|`; khi có cấu hình, server yêu cầu chọn đúng khu vực. Để trống thì cửa hàng cần xác nhận phạm vi giao trước khi giao hàng. `SUPPORT_PHONE` dùng cho liên kết gọi cửa hàng trong chi tiết đơn.

## Luồng tương tác

- Thêm giỏ: cập nhật số lượng, thông báo có nút Xem giỏ; điện thoại có thanh giỏ nhanh, không ép chuyển trang.
- Chi tiết sản phẩm: sau khi thêm vẫn có nút chính Xem giỏ hàng, ghi rõ số phần đã có và tạm tính toàn bộ giỏ. Tồn kho dùng màu trung tính; có Tiếp tục mua sắm để đóng hộp thoại. Thông báo ở góc trên bên phải trên desktop, phía trên trên điện thoại, giữ nút Hoàn tác và tránh menu dưới.
- Xóa món/yêu thích: có Hoàn tác; xóa toàn bộ giỏ cần xác nhận.
- Tìm kiếm: gõ ở đầu trang rồi xác nhận; trong danh mục lọc sau 300ms. Giữ bộ lọc, từ khóa, vị trí cuộn khi quay lại; chi tiết sản phẩm hỗ trợ nút Back.
- Ô tìm kiếm có dropdown tối đa 5 sản phẩm phù hợp, gồm ảnh/tên/quy cách/giá; tìm không dấu, chọn bằng chuột hoặc phím lên/xuống + Enter, Escape/click ngoài để đóng và Xem tất cả kết quả. Gợi ý dùng catalogue đã tải, không chuyển trang ngay khi gõ ở trang chủ.
- Giỏ: kiểm tra giá/tồn mới, cần chấp nhận giá thay đổi và sửa số lượng vượt tồn trước khi checkout. Mã ưu đãi chỉ hiện áp dụng sau khi server xác nhận.
- Checkout: lỗi ngay dưới ô và focus vào lỗi đầu tiên, giữ bản nháp trong session storage. Có tóm tắt món/phí/ưu đãi, COD, khóa nút khi offline hoặc đang gửi.
- Khi đặt: lưu tạm nội dung yêu cầu và idempotency key trên thiết bị trước khi gửi. Nếu chưa rõ kết quả, không xóa giỏ; kiểm tra hoặc gửi lại cùng mã. Khi mở lại hoặc kết nối lại sẽ tra kết quả cũ. Dữ liệu yêu cầu tạm được xóa sau khi có kết quả chắc chắn; nó có chứa thông tin người nhận nên không dùng thiết bị công cộng để đặt hàng.
- Đơn hàng: chi tiết, tiến trình và thông tin nhận hàng; khách chỉ tự hủy khi chờ xác nhận, hoàn tồn một lần; mua lại theo giá/tồn hiện tại và báo các thay đổi.
- Khi phiên hết hạn, người dùng phải chủ động tạo phiên mới; giữ giỏ và thông báo rõ lịch sử của phiên cũ không còn truy cập được. Nếu có đơn đang chờ kết quả thì không tự đổi phiên.
- Logo đầu/cuối trang, favicon và tên Mini App sử dụng KONNI MART; ảnh gốc được lưu tại `public/konni-mart-logo.jpg`, bản dùng trong component được Vite đóng gói từ `src/assets/konni-mart-logo.jpg`.

## Phạm vi vận hành

Đây là bản nền có luồng đặt hàng thực qua SQLite, phù hợp kiểm thử cửa hàng. Trước khi phục vụ khách thật cần cấu hình App ID/domain/HTTPS, ảnh và tồn kho thật, thông tin pháp nhân/chính sách, khu vực giao hàng, backup DB và quy trình xử lý đơn. Chưa có Zalo identity được xác thực ở server, thanh toán online, gửi OA, tự động vận chuyển, nhiều nhân viên/phân quyền quản trị hoặc đồng bộ đa thiết bị.

Đơn hàng gắn với phiên khách ngẫu nhiên 30 ngày, không gắn với tên/ảnh Zalo. Mất khóa trên thiết bị sẽ không thể lấy lại lịch sử qua giao diện. Với nhiều instance backend cần chuyển SQLite sang DB dùng chung và thay bộ giới hạn tần suất trong RAM bằng kho dùng chung.

## Kết quả kiểm tra bản hiện tại

- 17/17 bài kiểm thử API vượt qua, gồm đăng nhập, mật khẩu băm, hết hạn và thu hồi phiên quản trị.
- 13/13 bài Chromium đã được xác nhận vượt qua: desktop/mobile, trạng thái trước/sau thêm ở chi tiết sản phẩm, gợi ý tìm kiếm/chuột/bàn phím, hoàn tác, bản nháp, offline, khôi phục sau mất phản hồi, hủy/mua lại, thay đổi giá/tồn và thao tác quản trị. Vị trí thông báo và Hoàn tác cũng đã được kiểm tra trực quan ở 1440px và 390px.
- TypeScript và browser production build thành công.
- Zalo packaging smoke test thành công với cấu hình giả, chưa xác nhận runtime trên thiết bị Zalo.
- `npm audit` báo 0 lỗ hổng đã biết tại thời điểm kiểm tra 30/11/2026.
- Ảnh chụp kiểm tra nằm tại `docs/screenshots/`.

Bảng màu 60/30/10 theo logo KONNI MART: trắng kem `#FFFDFB` (60%), hồng phấn `#F8E8EB` (30%) và đỏ `#C8102E` (10%). Xem `docs/COLORS.md`; các token màu nằm trong `src/theme.css`.
