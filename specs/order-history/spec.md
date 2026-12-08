# Lịch sử đơn hàng KONNI MART

Thiết kế theo brief ngày 08/12/2026, chưa có ảnh tham chiếu đính kèm. Màu đỏ thương hiệu hiện có, nền FF FC FC, card trắng radius18/padding14/gap12, font hệ thống. Header24 + subtitle + hỗ trợ; sáu pill trạng thái cuộn ngang; tìm mã cục bộ debounce180ms; thẻ snapshot ảnh76, quy cách/qty/giá/tổng và actions phù hợp. Giữ toàn bộ chi tiết/hủy/khôi phục/mua lại/hỗ trợ/đánh giá hiện có.

Không tạo đơn hay trạng thái giả. Chỉ API của buyer hiện tại, không tra theo SĐT người nhận. Đổi phiên phải ẩn dữ liệu cũ, response cũ không được ghi đè phiên mới. Không nhận LOCAL- qua id hoặc orderId.

Chờ xác nhận có Chi tiết/Hủy nếu trạng thái cho phép; xử lý có Chi tiết; giao có Chi tiết/Theo dõi; giao xong có Chi tiết/Mua lại/Đánh giá; hủy có Chi tiết/Mua lại. Action danh sách điều hướng tới chi tiết rồi tải lại từ API trước khi mở biểu mẫu. Không tự hủy hoặc tự gửi mutation khi mở form.

Lịch sử hiện dùng API trả danh sách, render20 rồi Xem thêm theo dữ liệu đã tải. Tìm kiếm chỉ trong dữ liệu API trả về. Skeleton không giả số liệu; lỗi có thử lại; empty thật khác lọc/tìm rỗng. Hỗ trợ dùng số API và phiếu của chi tiết. Timeline năm mốc lấy state/history thật, không bịa giờ. Tổng đơn chờ dùng agreed, tránh fulfilled0 khi chưa soạn.

Nghiệm thu 360/375/390/412/430; trạng thái/mapping/bộ lọc/search; cancel/rebuy/review/tracking với test HTTP; thay phiên và gửi lặp; kiểm tra ảnh trình duyệt/Expo thật, không tạo đơn thử trên DB chung.

## Ảnh tham chiếu đã bổ sung

Dùng ảnh e529190b ngày 08/12 làm chuẩn chính. Header wordmark đỏ và túi hàng/hoa anh đào, card có tiền sản phẩm căn phải, mã có nhãn Đơn hàng #, nút Hủy trước Chi tiết, đơn hoàn tất Chi tiết/Đánh giá/Mua lại, thêm disclosure cho sản phẩm còn lại. Họa tiết header vẽ bằng Canvas native, không hardcode đơn/giá/giờ.
