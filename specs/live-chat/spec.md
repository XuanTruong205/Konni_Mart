# Spec: Hệ thống Live Chat 2 chiều App ↔ Web Admin (`live-chat`)

## 1. Mục tiêu & Phạm vi
- Xây dựng kênh nhắn tin trực tiếp 2 chiều giữa khách hàng trên App **Konni Mart** (`Konni_Mart`) và nhân viên trực trên Web **Konni Mart Admin** (`Konni_Mart_Admin`) dùng chung Backend `/api/v1` và cơ sở dữ liệu PostgreSQL.
- Khách hàng có thể gửi tin nhắn chữ, hình ảnh (chụp bao bì sữa, date lô hàng, tình trạng đơn), thẻ sản phẩm và thẻ đơn hàng ngay trong App mà không cần thoát sang ứng dụng ngoài.
- Nhân viên trả lời tập trung trên Web Admin kèm hồ sơ thành viên, lịch sử đơn gần nhất, mẫu trả lời nhanh (**Quick Replies**) và gửi thẻ sản phẩm để khách bấm **Thêm vào giỏ** ngay trong khung chat.

## 2. Quy tắc Nghiệp vụ & Bảo mật
1. **Đối tượng chat**: Chỉ khách đã đăng nhập SĐT (`customer_id`). Khi khách chưa đăng nhập bấm nút Chat → tự động mở bảng đăng nhập SĐT (`showPhoneAuthSheet`), đăng nhập xong mở thẳng màn hình Chat.
2. **An toàn dữ liệu**:
   - Đính kèm `order_card` trên App bắt buộc kiểm tra đơn hàng thuộc chính `session.customer_id`.
   - `product_card` luôn đọc giá, tồn kho và ảnh từ DB/Catalog (không tin dữ liệu giá do client tự gửi).
   - Ảnh gửi lên chỉ chấp nhận `data:image/(jpeg|jpg|png|webp);base64,...` dung lượng hợp lệ (`≤ 700.000` ký tự) và không ghi log dữ liệu ảnh.
   - Chống trùng tin nhắn bằng `Idempotency-Key` và rate-limit tối đa 12 tin/phút/khách.
3. **Đồng bộ & Tự động hóa**:
   - Smart Polling + Delta Sync (`after_id`): 3 giây khi đang mở khung chat, 15–25 giây cho badge chưa đọc.
   - Tin chào mừng tự động khi khách bắt đầu hội thoại lần đầu; tin nhắn tự động ngoài giờ mở cửa (`07:30 – 21:30`, tối đa 1 lần / 6 giờ) kèm lối tắt gọi Hotline `0906 50 01 04` / Nhắn Zalo dự phòng.
4. **3 điểm vào trên App**: Icon Chat (có chấm đỏ) ở Header chính cạnh chuông Thông báo; nút **Chat tư vấn** ở Chi tiết sản phẩm; nút **Chat với shop** ở Chi tiết đơn hàng.

## 3. Tiêu chí Nghiệm thu (Acceptance Criteria)
- [x] **AC-1**: DB có đủ 3 bảng `chat_conversations`, `chat_messages`, `chat_quick_replies` kèm chỉ mục và 5 mẫu trả lời nhanh ngành Mẹ & Bé Nhật Bản.
- [x] **AC-2**: Backend `/api/v1/member/chat/*` và `/api/v1/admin/chat/*` hỗ trợ delta sync `after_id`, gửi `text`/`image`/`product_card`/`order_card`, chống trùng `Idempotency-Key`, rate-limit và kiểm tra quyền sở hữu đơn hàng.
- [x] **AC-3**: Web Admin có tab **Chat khách hàng** 3 cột (Hội thoại · Khung chat + Quick Replies + Gửi SP/Ảnh · Hồ sơ & Đơn gần nhất), badge tổng tin chưa đọc, chuông báo Web Audio và Browser Notification.
- [x] **AC-4**: App Flutter có `ChatPage` nền trắng tinh, 3 điểm vào (Header, Chi tiết sản phẩm, Chi tiết đơn hàng), yêu cầu đăng nhập SĐT nếu là khách vãng lai, và cho phép bấm **Thêm vào giỏ** ngay từ thẻ sản phẩm của shop.
- [x] **AC-5**: `npm run build`, `node --check`, `flutter analyze` và toàn bộ test suites (`live_chat_test.dart` + các suite hiện có) pass 100%.
- [x] **AC-6**: Build web release & deploy Vercel Production thành công, xác minh API trực tiếp sau deploy.
