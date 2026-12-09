# Spec: Trung tâm Thông báo đẩy, ZaloPay & Luật thanh toán, Hot Search & Popup chiến dịch

## 1. Mục tiêu & Phạm vi
- **Bài toán cần giải quyết**:
  1. **Trung tâm Thông báo đẩy (In-App Broadcast)**: App khách hàng đã có hộp thoại chuông Thông báo ở header, nhưng Admin chưa có công cụ soạn, lên lịch, chọn nhóm đối tượng và phát thông báo cửa hàng (hàng mới về, khung giờ Flash Sale, lịch nghỉ lễ).
  2. **Cấu hình ZaloPay & Công tắc phương thức thanh toán**: Admin đã có cấu hình VietQR (SePay/Casso) và MoMo, nhưng thiếu cấu hình ZaloPay và chưa kiểm soát được công tắc bật/tắt từng phương thức hoặc điều kiện hạn chế COD (tắt COD khi giao toàn quốc hoặc khi đơn vượt ngưỡng VND).
  3. **Từ khóa tìm kiếm nổi bật (Hot Search) & Thống kê tìm kiếm**: Ô tìm kiếm trên App khi chưa nhập từ khóa chỉ hiện dòng hướng dẫn tĩnh; Admin chưa cài được từ khóa gợi ý nổi bật và chưa theo dõi được từ khóa khách tìm nhiều nhất hoặc tìm không có hàng.
  4. **Popup chào mừng / chiến dịch**: Admin chưa có trình quản lý Popup nổi khi mở App (tặng mã ưu đãi, thông báo chiến dịch) kèm tần suất hiển thị chống làm phiền.
- **Không nằm trong phạm vi (Out of scope)**:
  - Push Notification hệ điều hành (APNs/FCM) hoặc gửi tin nhắn Zalo ZNS tự động từ Broadcast (đã có phân hệ Zalo ZNS riêng).
  - Giao dịch ZaloPay server-to-server thật nếu cửa hàng chưa điền Merchant App ID/Key thật (chỉ cấu hình, lưu an toàn và đồng bộ trạng thái bật/tắt lên Mini App).

## 2. Đối tượng & Luồng nghiệp vụ
- **Quản trị viên / Nhân viên nội dung (`owner`, `branch_manager`, `content_editor`, `cskh`, `accountant`)**:
  - Vào **Trang chủ & Chính sách → Thông báo · Tìm kiếm · Popup** để thêm/sửa/bật/tắt/xóa thông báo đẩy, từ khóa Hot Search, popup chiến dịch và xem bảng thống kê tìm kiếm 7 ngày qua.
  - Vào **Đối soát COD & Hoàn tiền → Cấu hình VietQR & SePay** (mở rộng thêm thẻ **Công tắc phương thức & ZaloPay**) để bật/tắt `COD`, `VietQR`, `MoMo`, `ZaloPay`, đặt ngưỡng tiền tối đa cho COD, tắt COD với vùng `toan-quoc`, và lưu thông số ZaloPay.
- **Khách hàng trên Mini App / Flutter Web**:
  - Nhận danh sách `broadcastNotifications`, `hotKeywords`, `activePopup` và `paymentConfig` qua `GET /api/v1/catalog` (lọc theo chi nhánh và khung giờ hiệu lực `starts_at`/`expires_at`).
  - Mở chuông Thông báo thấy thông báo đẩy mới nhất kèm chấm chưa đọc; bấm vào thông báo có thể điều hướng tới mục tương ứng (`sale`, `all`, `category:<id>`, `product:<id>`).
  - Khi mở Trang chủ lần đầu (theo tần suất `once_per_day`, `once_per_session`, hoặc `once_forever`), thấy popup chiến dịch nếu có và có thể bấm lưu mã ưu đãi 1 chạm hoặc đóng.
  - Mở thanh tìm kiếm khi chưa nhập chữ sẽ thấy các chip **Tìm kiếm nổi bật** để chạm tìm nhanh; mọi lượt tìm kiếm thực tế (`q >= 2` ký tự, trang đầu) được ghi nhận ẩn danh vào thống kê tìm kiếm.
  - Ở màn hình Thanh toán (`Checkout`), các phương thức thanh toán hiển thị/vô hiệu hóa đúng theo cấu hình từ Admin; COD bị chặn kèm lý do rõ ràng nếu tắt toàn cục, chọn vùng `toan-quoc` khi `codDisableNationwide = true`, hoặc vượt `codMaxOrderVnd`, và backend `POST /orders` kiểm tra lại lần cuối trước khi tạo đơn.

## 3. Trường hợp Ngoại lệ & Ràng buộc
- **Lịch phát thông báo / Popup**: Chỉ bản ghi `active = true` và `starts_at <= now()` (nếu có) và `expires_at > now()` (nếu có) mới trả về cho khách hàng.
- **Khóa bí mật ZaloPay (`key1`, `key2`)**: Không bao giờ trả nguyên văn khóa bí mật ra public `/catalog` hoặc danh sách admin; trên Admin chỉ trả cờ `has_zalopay_keys` và cập nhật khi người dùng nhập giá trị mới.
- **Tương thích ngược**: Nếu chưa cấu hình `paymentConfig` hoặc `hotKeywords` trống, Mini App hoạt động bình thường không lỗi null/crash.
- **Chống ghi log tìm kiếm trùng lặp**: Chỉ ghi `storefront_search_logs` khi `offset === 0` và `q.trim().length >= 2` theo cơ chế fire-and-forget để không làm chậm API tìm kiếm.
- **An toàn thanh toán COD**: Kiểm tra quy tắc COD ở cả UI Mini App (tự chuyển sang phương thức online khả dụng nếu COD bị khóa) và server `POST /orders` (`PAYMENT_METHOD_UNAVAILABLE`).

## 4. Tiêu chí Nghiệm thu (Acceptance Criteria)
- [x] **AC-1**: Migration `015_storefront_broadcast_search_popup_payments.sql` chạy thành công trên PostgreSQL, tạo đủ 4 bảng (`storefront_notifications`, `storefront_hot_keywords`, `storefront_search_logs`, `storefront_popups`) và mở rộng `branch_payment_configs`.
- [x] **AC-2**: `GET /api/v1/catalog` trả về `broadcastNotifications`, `hotKeywords`, `activePopup`, `paymentConfig` đúng theo chi nhánh & lịch hiệu lực, không lộ `zalopay_key1`/`zalopay_key2`.
- [x] **AC-3**: Admin quản lý được CRUD thông báo đẩy, từ khóa Hot Search, popup chiến dịch và xem thống kê từ khóa tìm nhiều / không có kết quả trong 7 ngày qua.
- [x] **AC-4**: Admin bật/tắt được `COD`, `VietQR`, `ZaloPay`, đặt điều kiện tắt COD toàn quốc / vượt ngưỡng VND, lưu thông số ZaloPay (cùng MoMo/VietQR hiện có) có ghi nhật ký kiểm toán (`audit_logs`).
- [x] **AC-5**: Trên Mini App, chuông Thông báo hiển thị `broadcastNotifications` và tính đúng số chưa đọc.
- [x] **AC-6**: Trên Mini App, Trang chủ hiển thị Popup chiến dịch theo đúng tần suất (`once_per_day`, `once_per_session`, `once_forever`) và hỗ trợ lưu nhanh `voucherCode` nếu có.
- [x] **AC-7**: Trên Mini App, ô tìm kiếm khi trống hiển thị chip `hotKeywords` chạm để tìm ngay; API `/api/v1/products/browse` ghi nhận từ khóa phục vụ thống kê.
- [x] **AC-8**: Trên Mini App, màn Thanh toán ẩn/chặn đúng phương thức theo `paymentConfig` và backend `POST /orders` từ chối đơn COD vi phạm quy tắc với mã `PAYMENT_METHOD_UNAVAILABLE`.
