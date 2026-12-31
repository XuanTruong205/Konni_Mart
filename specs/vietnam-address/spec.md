# Bộ chọn địa chỉ toàn quốc

34 tỉnh/thành và 3321 phường/xã từ Province Open API v2 snapshot 08/12/2026. Không có cấp quận/huyện trong lựa chọn hiện hành. Tìm có/không dấu, đổi tỉnh xóa phường, đóng sheet không đổi lựa chọn. Danh mục đóng gói offline, không gửi địa chỉ hoặc PII tới dịch vụ ngoài. Có chế độ nhập đầy đủ/địa chỉ cũ. Không tự suy diễn chuyển đổi tên cũ.

Payload API giữ chuỗi recipient.address đầy đủ. Mã/tên tỉnh/phường và phần đường chỉ lưu nháp/lưu người nhận trên thiết bị. Khôi phục bằng mã đối chiếu snapshot. Danh mục không hợp lệ có thử lại/manual fallback. Không ảnh hưởng idempotency hoặc khôi phục đặt đơn.

Địa chỉ hành chính khác vùng phục vụ. Chọn tỉnh/phường không mở thêm vùng giao. Ghép địa chỉ mới không nối vùng cửa hàng vào tỉnh khác; giữ kiểm tra API ngoài vùng hiện có. Chưa có bảng ánh xạ vùng giao mã hành chính ở backend nên không dùng tên trùng để khẳng định phục vụ địa chỉ. Cần chặn quote nếu tỉnh hiện hành không xác định phù hợp vùng theo cấu hình, không tự giả miễn phí.

Nghiệm thu danh mục đầy đủ/unique, quan hệ tỉnh-phường, tìm không dấu, đổi tỉnh, lưu/khôi phục, ngoại tuyến, nhập cũ, clear quote, 360–430 và chữ lớn; payload không đổi schema.
