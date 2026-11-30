# Kiến trúc độc lập

## Sitemap

```text
Trang chủ /#/home
├── Danh mục /#/catalog
│   ├── Rau củ
│   ├── Trái cây
│   ├── Hải sản
│   ├── Sữa & trứng
│   ├── Bánh mì
│   ├── Đồ uống
│   ├── Tìm kiếm / Lọc / Sắp xếp
│   └── Chi tiết sản phẩm (dialog)
├── Yêu thích /#/favorites
├── Giỏ hàng /#/cart
│   └── Thông tin nhận hàng (dialog)
│       └── Xác nhận đơn (dialog)
├── Đơn hàng /#/orders
└── Tài khoản /#/account
    ├── Lấy tên/ảnh từ Zalo
    ├── Giao hàng & thanh toán (dialog)
    └── Quyền riêng tư (dialog)

Quản trị /#/admin (đăng nhập email/mật khẩu)
├── Xử lý đơn và xác nhận chuyển trạng thái
├── Thêm/sửa/ngừng bán sản phẩm
└── Nhật ký thao tác
```

Sitemap là thiết kế mới cho Mini App, tham khảo các nhóm nội dung công khai của mẫu Vegetables. Không tuyên bố sao chép hoặc biết cấu trúc backend/bảo mật nội bộ của website mẫu.

## Luồng dữ liệu

React + CSS → API Express → SQLite. Zalo SDK là lớp lấy profile tùy chọn ở frontend. Không gửi profile tự khai lên server để dùng làm danh tính.

1. Frontend tải catalogue public.
2. Khi cần quote/đơn hàng, client tạo phiên khách và lưu token ngẫu nhiên trên thiết bị.
3. Backend lưu SHA-256 của token, kiểm tra thời hạn 30 ngày.
4. Client gửi mã sản phẩm/số lượng; backend tra giá/tồn, tính ưu đãi/phí giao.
5. Tạo đơn trong transaction `BEGIN IMMEDIATE`: kiểm tra chống trùng, tính lại tổng, trừ tồn, ghi snapshot đơn, commit.
6. Client tra lịch sử bằng token phiên. ID đơn không đủ để truy cập đơn.

## Mô hình bảo mật

| Rủi ro | Biện pháp hiện có |
|---|---|
| Sửa giá ở client | Zod strict loại trường thừa; máy chủ tự tính giá, giảm giá, phí giao |
| Mua quá tồn | Tổng hợp SKU trùng, kiểm tra tồn trong transaction, stock có CHECK >= 0 |
| Bấm/gửi lại đặt đơn | Khóa idempotency duy nhất theo phiên và yêu cầu; retry trả về đơn cũ |
| Đọc đơn người khác | Tra đơn theo cả ID và hash token phiên |
| SQL injection | Prepared statements cho mọi dữ liệu đầu vào |
| Lộ token trong DB | Chỉ lưu hash token khách; không lưu khóa quản trị trong DB/frontend |
| Lạm dụng API | 120 request/phút/IP; tạo phiên tối đa 30/giờ/IP |
| Dữ liệu quá lớn/sai | JSON tối đa 64KB cho API quản trị hợp nhất; schema độ dài/kiểu/số lượng/điện thoại và cấu hình CMS/phí |
| Quyền quản trị | Mật khẩu băm scrypt có salt; phiên ngẫu nhiên 8 giờ chỉ lưu hash ở DB; giới hạn login, logout thu hồi token |
| Chuyển trạng thái tùy ý | Chỉ pending→confirmed→shipping→completed; hủy từ pending/confirmed, hoàn tồn đúng một lần |
| XSS | React escape text, không dùng dangerouslySetInnerHTML; Helmet/CSP cho browser do backend phục vụ |
| Origin tùy ý | CORS danh sách cấu hình; không cho wildcard |
| Rò rỉ thông tin lỗi | Không trả stack trace/SQL; trả lỗi 500 chung |
| Cache dữ liệu cá nhân | API đặt Cache-Control: no-store |

Token khách là bearer capability, không phải tài khoản người dùng. Ai có token sẽ có quyền phiên; cần HTTPS, giữ bí mật token và tránh mã bên thứ ba không tin cậy. Local storage không chống được XSS thành công. CORS không thay thế xác thực và không chặn client ngoài trình duyệt.

CSP chỉ có hiệu lực cho trang browser do backend này phục vụ; bản Zalo do nền tảng host cần kiểm tra policy của nền tảng. Ảnh Zalo được nền tảng tải trong Mini App, còn bản browser mặc định không kích hoạt profile Zalo.

## Triển khai và giới hạn

- Express chỉ bind loopback; đặt reverse proxy trên cùng máy, TLS và giới hạn request tại edge. Nếu deploy container, điều chỉnh bind theo cấu hình mạng riêng của hạ tầng.
- Không bật trust proxy tùy tiện. Khi dùng reverse proxy cần cấu hình số hop/proxy tin cậy và kiểm tra rate limit theo IP thật.
- Không public file SQLite/.env. Chỉ `dist` được static serve. Backup SQLite bằng công cụ backup phù hợp với WAL.
- Production yêu cầu origin. Tài khoản quản trị được thiết lập riêng bằng script set-admin; không có mật khẩu mặc định trong runtime, không nhận API key cũ.
- Nhật ký ghi email quản trị thực hiện thao tác; token chỉ giữ trong bộ nhớ frontend và thu hồi khi đăng xuất hoặc cập nhật mật khẩu. Backend quản trị hợp nhất có RBAC owner/manager/staff_orders/staff_warehouse; chưa có quy trình xóa dữ liệu khách hoàn chỉnh, MFA hoặc xác thực Zalo server.
- Admin API chỉ trả tối đa 200 đơn mới nhất; cần phân trang khi mở rộng.
- Product seed không tự cập nhật giá khi sửa file catalog sau lần tạo DB đầu tiên. Cập nhật qua API quản trị.
- Tồn kho trừ khi tạo đơn, hoàn khi admin hủy hoặc khách hủy đơn đang chờ xác nhận. Hủy của khách là idempotent, kiểm tra trạng thái trong transaction. Chưa có thời hạn tự hủy đơn chờ.

## Khôi phục giao dịch và xác nhận thay đổi

Quote có fingerprint SHA-256 của dòng hàng/giá/phí/giảm giá. Client gửi fingerprint đã xem; nếu có thay đổi, server trả 409 QUOTE_CHANGED kèm quote mới, không tạo đơn. Giao diện yêu cầu kiểm tra và xác nhận lại. Giá trị đơn luôn do server tính.

Client lưu tạm request key và payload trước khi gửi đơn. Khi mất phản hồi hoặc tải lại, tra `order-requests/:key` theo đúng token phiên. Nếu đơn tồn tại thì khôi phục kết quả; nếu chưa thấy thì cho gửi lại cùng key. Không tạo token mới hoặc xóa giỏ khi kết quả chưa rõ. Payload tạm chứa thông tin người nhận, được giữ đến khi xác định kết quả; bản nháp checkout thường chỉ nằm trong session storage. Nếu mất/hết hạn token trong lúc chưa rõ kết quả, cần cửa hàng đối soát qua mã yêu cầu; không tự tạo đơn mới.

Ngừng bán là cờ `active=false`, không xóa sản phẩm hay dữ liệu snapshot trong đơn. Nhật ký trạng thái nằm trong snapshot đơn và bảng audit. Mua lại kiểm tra catalogue hiện tại, báo món hết/ngừng bán hoặc giá khác, không dùng giá đơn cũ.

Người mua có thể chủ động chọn lưu người nhận cho lần sau. Chỉ sau khi đặt thành công, tên/điện thoại/địa chỉ và tên vùng được lưu cục bộ tối đa 30 ngày; không lưu ghi chú, mã xác minh hoặc khung giờ. Khi đọc lại, client kiểm tra hạn/kiểu dữ liệu và bỏ bản ghi không hợp lệ/hết hạn. Thông tin này không dùng làm danh tính hoặc quyền truy cập đơn. Có thể sửa/xóa ở checkout, bỏ chọn lưu cũng xóa bản ghi đã nhớ. Bản nháp 2 giờ vẫn tách riêng; đơn thành công xóa bản nháp, kể cả khi người nhận đã được nhớ. Khi mở lại checkout, ưu tiên bản nháp đang nhập rồi mới dùng người nhận đã lưu. Địa chỉ v1 vẫn cần xác minh và chọn khung giờ mới; không dùng lại kết quả xác minh cũ.
- Chưa có dịch vụ gửi thông báo, tích hợp đơn vị vận chuyển hoặc cổng thanh toán; chỉ COD.

## Kiểm thử

`npm test` kiểm tra ranh giới: phiên, quyền truy cập đơn, tính tiền, mã giảm, dữ liệu giả mạo, tổng số lượng, stock, rollback, idempotency, quyền admin, hoàn tồn và chuỗi trạng thái. `npm run build` kiểm tra TypeScript và đóng gói browser. `build:zalo` yêu cầu cấu hình thật; phải kiểm thử thêm bằng extension và thiết bị Zalo trước phát hành.
