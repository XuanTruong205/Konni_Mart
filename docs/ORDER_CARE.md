# Hỗ trợ đơn hàng, đổi trả và đổi món khi soạn

Storefront dùng phiên khách sở hữu đơn. Backend dùng chung bảng support_tickets và order_returns với Admin. Nhánh codex bổ sung API cho phần soạn hàng và xác nhận hoàn tất. Giao diện nhân viên thuộc nhánh antigravity.

## Triển khai lần lượt

Biến môi trường phía máy chủ ORDER_CARE_STAGE có giá trị 0 (mặc định), 1, 2 hoặc 3. Khởi động lại backend sau khi đổi. Mức được áp dụng cho cả instance. Chạy pilot trên instance nội bộ, cùng một database thử cho cả Admin và app.

| Mức | Cho tạo mới | Ca nghiệm thu |
|---|---|---|
| 0 | Tạm dừng | Khách vẫn đọc lịch sử và đối soát yêu cầu cũ. Cửa hàng vẫn xử lý hồ sơ đã nhận. |
| 1 | Phiếu hỗ trợ và bổ sung | Từ Expo/Zalo trên iPhone, chọn 1 trong 3 phần, gửi rồi tắt mạng. Mở lại đúng đơn. Admin thấy một phiếu, trả lời, khách đọc và bổ sung. |
| 2 | Thêm đổi trả trên đơn đã giao | Xin giao bù một phần hoặc hoàn một phần của đơn có giảm giá. Duyệt và ghi nhận thực hiện. Yêu cầu vượt lượng đã mua phải bị chặn. |
| 3 | Thêm đề nghị thay món khi soạn | So sánh món và tổng COD trên iPhone. Duyệt qua hai thiết bị dùng cùng phiên, đối chiếu tồn và tiền một lần. Thử từ chối, hết hạn và hết hàng khi đang duyệt. |

Chỉ chuyển mức sau khi cửa hàng và thiết bị thật hoàn thành ca tương ứng. Khi cần dừng tạo mới, hạ mức. Đề nghị đã phát hành vẫn cho phép xử lý để hoàn tất đơn đang soạn. Không có thao tác chuyển tiền tự động.

**Pilot iPhone trên LAN.** Script `scripts/preview-order-care.mjs` dùng database riêng `data/order-care-pilot.sqlite`, giao diện đã build trong dist, cổng 5182 gắn với IPv4 LAN, API cho Admin trên loopback 3004. Đặt EXPO_PREVIEW_HOST và ORDER_CARE_STAGE; lần đầu đặt PILOT_ADMIN_PASSWORD cho tài khoản thử. Chạy `node scripts/preview-order-admin.mjs` để mở toàn bộ giao diện Admin trên loopback 5183, dùng trang danh sách đơn của codex và backend thử 3004. Màn danh sách tự tải lại sau 5 giây khi đang hiển thị. Đơn pilot nằm trong `data/order-care-pilot.sqlite`; database vận hành lấy từ `data/runtime.json`. Trong Expo Go, mở bản preview rồi dùng nút cài đặt để đổi URL cửa hàng sang http://<IPv4-LAN>:5182. Hai giao diện phải thấy cùng đơn thử. Tạo một đơn bằng dữ liệu thử trên điện thoại trước khi mở Đơn hàng → Chi tiết đơn hàng → Báo vấn đề.

## Hợp đồng tích hợp

Các đường dẫn dưới đây bắt đầu sau /api. POST tạo phiếu, hoàn trả và bổ sung yêu cầu header Idempotency-Key là UUID. Retry cùng mã và nội dung trả lại cùng kết quả. Khác nội dung trả 409. Chủ đơn có thể tra receipts ở GET support sau khi mất phản hồi.

| Thao tác | Đường dẫn | Dữ liệu |
|---|---|---|
| Xem, tra kết quả | GET /orders/:id/support | stage, tickets, returns, offers, receipts. Danh sách dùng để làm mới khi khách quay lại app. |
| Báo vấn đề | POST /orders/:id/tickets | category là missing_item, quality, delivery hoặc payment. Hai loại đầu cần productId và quantity. note tùy chọn. |
| Bổ sung | POST /orders/:id/tickets/:ticket/replies | note. Nội dung bổ sung xuất hiện trong mô tả của đúng phiếu đang mở trên Admin. |
| Xin đổi trả | POST /orders/:id/returns | productId, quantity, type là refund hoặc exchange, note. Một yêu cầu cho một dòng; các yêu cầu tiếp theo dùng lượng còn lại. |
| Admin trả lời hoặc duyệt | PATCH /admin/tickets/:id và POST /admin/returns/bulk-review | Dùng hợp đồng sẵn có. Khách xem trạng thái và phản hồi trong đơn. |
| Xác nhận đã thực hiện | POST /admin/returns/:returnId/complete | Nhân viên có quyền approvals.review gửi reference của lần chuyển tiền hoặc giao bù thực tế sau khi phiếu approved. Gửi lại cùng reference cho kết quả cũ. |
| Tạo và xem đề nghị | POST hoặc GET /admin/orders/:id/substitutions | Quyền orders.fulfill. POST gồm sourceId, targetId và minutes tùy chọn (1–120, mặc định 15). GET cho nhân viên lấy mã và trạng thái khi mở lại. |
| Khách quyết định | POST /orders/:id/substitutions/:offer | decision là accepted hoặc declined. Máy chủ kiểm tra phiên bản đơn, thời hạn, giá và tồn trong giao dịch SQLite. |
| Đã tìm đủ món gốc | POST /admin/orders/:id/substitutions/:offer/original-ready | Quyền orders.fulfill. Gửi note xác nhận lý do trước khi tiếp tục đóng gói. |

**Tiền và tồn.** Đơn mới lưu phần tiền hàng sau ưu đãi theo các dòng đủ điều kiện tại thời điểm mua. Đơn cũ thiếu dữ liệu phân bổ dùng tỷ lệ giá trị các dòng tại thời điểm đặt. Tổng các lần yêu cầu cùng món bị giới hạn theo số lượng, tính cả yêu cầu đang chờ và đã duyệt. Phí giao giữ riêng. Khi thay món lúc soạn, khách duyệt thay cả dòng với cùng số phần. Cửa hàng giữ phí giao và số tiền ưu đãi đã cam kết, tối đa bằng tạm tính mới. Món gốc bị báo thiếu không tự cộng vào tồn bán khi khách đồng ý thay. Món thay chỉ trừ sau khi khách duyệt.

**Bàn giao cho Admin.** Danh sách hỗ trợ và duyệt trả dùng màn hình hiện có. Nút phát hành đề nghị thay món, xác nhận tìm đủ món gốc và ghi nhận mã thực hiện hoàn tiền/giao bù cần được nối trên nhánh Admin trước khi mở tương ứng cho khách thực. Từ chối hoặc hết hạn giữ nguyên đơn. Nhân viên có thể đề nghị lại, xác nhận tìm được hàng gốc hoặc xử lý hủy qua quy trình đơn. Chỉ giao sau khi giải quyết món thiếu.

**Đo khi pilot.** Đối chiếu mã phiếu và mã yêu cầu để kiểm tra gửi trùng, lấy thời điểm tạo và phản hồi đầu của nhân viên để đo thời gian chờ, so sánh sổ tồn và tổng COD trước/sau đề nghị. Bộ kiểm thử tự động dùng database riêng. Không dùng đơn khách thật để nghiệm thu.
