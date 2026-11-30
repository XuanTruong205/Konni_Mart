# Backend dùng chung cho Admin và Storefront

Backend trên `codex` hợp nhất API quản trị đã commit ở `antigravity` (nền `aef19a8`) và giao hàng v1. Không lấy file đang chỉnh dở hoặc thay giao diện Admin. Hợp nhất ba chiều giữ RBAC, nhật ký kho, quote, idempotency và giữ/hoàn suất giao trong transaction.

## Dữ liệu và tiến trình

- Một Express app và một kết nối SQLite phục vụ API chính cổng 3001; cổng 3003 là alias tương thích cho Admin đang chạy ở 5174. Hai cổng dùng cùng instance, không phải hai database.
- Storefront/Expo ở 5173 tiếp tục proxy tới 3001; Admin ở 5174 tiếp tục proxy tới 3003. Không cần đổi URL của iPhone hoặc xóa khóa phiên.
- `data/runtime.json` (không commit) chọn database hợp nhất bằng `databasePath` tuyệt đối và alias `compatPort`. `KONNI_DATABASE_PATH` có thể override đường dẫn này; nếu không có manifest thì giữ `DATABASE_PATH` cũ.
- Migration tạo file đích mới, giữ nguyên nguồn Admin và Storefront. CMS, danh mục, giá/tồn, tài khoản và cấu hình lấy từ nguồn Admin; phiên khách từ app cũ được nhập để token trên iPhone vẫn có hiệu lực.
- `scripts/unify-store.mjs` từ chối ghi đè file đích và từ chối tự hợp nhất nếu nguồn phụ có đơn, vì cần đối soát tồn kho/trạng thái trước. Backup SQLite qua API backup bao gồm dữ liệu WAL; không dùng copy file đang có transaction làm bản sao lưu.
- Chạy một backend hợp nhất; không khởi động lại backend riêng trong worktree Admin trên cổng 3003. Mã Admin mới cần được commit/review và hợp nhất vào backend chuẩn trước khi chạy.

## Tra đơn từ iPhone trên Admin

| Môi trường | Storefront trên Wi-Fi | Admin trên máy tính | Dữ liệu |
|---|---|---|---|
| Cửa hàng chính trên máy | 5173 | 5174 | File SQLite được chỉ định trong `data/runtime.json` |
| Nghiệm thu qua Expo Go | 5182 | 5183 | `data/order-care-pilot.sqlite` |

Trên máy tính, mở `/#/admin` đúng cổng rồi chọn **Đơn hàng**. Cả hai đầu phải cùng môi trường. Với portal ở worktree bên cạnh, chạy `node scripts/preview-order-admin.mjs` cho pilot hoặc thêm `--primary` cho cửa hàng chính. Launcher dùng giao diện portal hiện có và trang danh sách đơn của codex. Máy chủ API tương ứng cần đang chạy.

Khi backend chấp nhận đơn, một giao dịch SQLite ghi đơn vào `orders`, trừ tồn, ghi sổ kho và đặt chỗ giao nếu áp dụng. Khóa duy nhất `(session_hash, request_key)` cho phép gửi lại cùng yêu cầu an toàn. Khách thấy mã đơn và tổng COD sau xác nhận của máy chủ. Khi tải lại trang Đơn hàng trong cùng phiên, biên nhận chưa đóng sẽ hiện lại. Danh sách Admin đang mở kiểm tra đơn mỗi 5 giây và khi quay lại cửa sổ, theo bộ lọc hiện tại. Xác nhận đơn chuyển bước soạn từ chờ xác nhận sang lấy hàng; các bước tiếp theo là giao, hoàn tất hoặc hủy theo trạng thái được phép.

## CMS và cập nhật app

`GET /api/catalog` công bố danh mục, sản phẩm, ưu đãi còn trong thời gian áp dụng, phí/ngưỡng giao và các trường CMS public. Không công bố toàn bộ cấu hình Admin, template Zalo, loyalty hoặc trường CMS không được cho phép.

Đầu vào CMS và phí/ngưỡng được kiểm tra kiểu/giới hạn trước khi lưu; giá trị sai trả 400 và giữ nguyên cấu hình. Đọc/sửa cấu hình giao hàng v1 yêu cầu vai trò có quyền `cms.write`; nhân viên kho không được đọc danh sách địa chỉ cấu hình. Đây là phần backend người dùng đã cho phép mở rộng rõ ràng, không thay giao diện Admin.

Trang chủ đọc hero, banner đang bật, thứ tự/ẩn hiện các khối, ID sản phẩm nổi bật. Banner đi tới danh mục hoặc sản phẩm trong app; không chạy URL tùy ý. Giỏ/chính sách đọc phí và mã từ API. Tổng tiền vẫn do quote máy chủ quyết định, không lấy từ văn bản CMS.

App kiểm tra catalogue mỗi 15 giây khi trang hiển thị và có mạng; dừng polling khi đang ở Admin, offline hoặc ẩn. Focus/kết nối lại/tín hiệu cùng origin qua BroadcastChannel hoặc storage giúp cập nhật sớm hơn. Polling là đường cập nhật liên thiết bị PC → iPhone, không phụ thuộc BroadcastChannel. Lỗi tải lại giữ catalogue cũ và bản nháp người nhận. Giá/tồn/quote được kiểm tra lại trước đặt hàng.

Khung giao hàng v1 vẫn mặc định tắt và dùng hợp đồng riêng tại `STOREFRONT_DELIVERY_API.md`; danh sách slot nhãn sáng/chiều cũ của cấu hình Admin không được coi là xác minh địa chỉ hoặc suất giao v1.

## Xác minh

```powershell
node scripts/check-storefront-sync.mjs
npm test
npm run test:e2e
```

`tests/cms-sync.spec.ts` gọi PUT Admin thật rồi quan sát app đang mở tự đổi qua polling, gồm hero/thứ tự khối, phí/thông báo, sản phẩm và ẩn danh mục. Không sửa dữ liệu vận hành để chứng minh đồng bộ. `server/unified-data.test.mjs` kiểm tra giữ phiên khách, giữ CMS nguồn chính, không tạo lại mục đã xóa và không thay nguồn.

Để chạy lại từ máy khác, cấu hình API và database chuẩn theo môi trường; không commit `.env`, `data/`, token, file SQLite hoặc runtime manifest. Bản địa phương dùng hai cổng chỉ là cầu tương thích phát triển, không phải hướng dẫn public cả hai ra Internet.

Kết quả kiểm tra lần hợp nhất: 38 bài API và 45 bài E2E đạt; đối chiếu hai catalogue đang chạy đạt; browser Vite build, TypeScript Storefront riêng và Zalo packaging smoke test đạt. `npm run check`/`npm run build` toàn repo vẫn bị lỗi cú pháp có sẵn ở file prototype Admin chưa commit (`src/admin-prototype/AdminPrototype.tsx:48`), giữ nguyên theo phạm vi giao diện Admin. Chưa xác nhận runtime trực tiếp trên thiết bị Zalo thật.


## Kiểm tra database Supabase từ backend

Dùng URI PostgreSQL trong mục **Connect** của dự án Supabase cần kiểm tra. Với mạng IPv4, dùng **Session pooler**. Đặt URI trong biến môi trường backend `SUPABASE_DB_URL` hoặc file `.env` local đã được Git bỏ qua. Công cụ cũng nhận `POSTGRES_URL` hoặc `DATABASE_URL` nếu đó là tên biến do hosting cấp. Schema mặc định là `public`; có thể đặt `SUPABASE_DB_SCHEMA`. Dùng tài khoản có quyền đọc schema và cột orders.id. Nếu dự án dùng CA riêng, cung cấp đường dẫn PEM qua `NODE_EXTRA_CA_CERTS` trong môi trường khi khởi động Node.

Chạy `npm run check:supabase` để xác minh kết nối TLS và quyền đọc bảng. Sau khi có đơn thử từ app, chạy `npm run check:supabase -- VN-1234ABCD` với mã thực tế. Công cụ chỉ truy vấn trong giao dịch chỉ đọc và trả mã thoát 1 nếu thiếu cấu hình, thiếu quyền hoặc mã đơn không khớp đúng một bản ghi. Nó không xuất chi tiết người nhận hay chuỗi kết nối. Kết quả chỉ xác minh database và quyền của tài khoản được cấu hình. Backend đặt hàng hiện sử dụng SQLite; để nghiệm thu chuyển đổi phải đối chiếu cùng mã giữa phản hồi checkout, database đích và Admin trên cùng môi trường.
