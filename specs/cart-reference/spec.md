# Giỏ hàng theo ảnh tham chiếu

Tái tạo thứ tự header thương hiệu, tiêu đề + số SKU, banner vận chuyển, thẻ SKU, voucher, tổng kết, CTA, gợi ý và navigation 5 tab. Màu đỏ thương hiệu, nền trắng hồng, card bo 18 và ảnh contain. Dùng font hệ điều hành. Không giả status bar iPhone trong nội dung.

Dữ liệu hàng, giá, so sánh giá, biến thể, tồn lấy Catalog hiện tại. Không seed hàng mẫu. Giữ giỏ offline, cảnh báo thay đổi giá/quy cách, giảm tồn chủ động và khóa đơn đang gửi. Qty tối thiểu 1, xóa bằng nút xóa. Voucher gọi quote thật khi có khu vực, giữ mã cho checkout khi thiếu địa chỉ. Tổng chưa có báo giá hợp lệ phải ghi tổng tạm tính và phí tính khi thanh toán. Checkout vẫn xác nhận tiền cuối và khôi phục request chống trùng.

Nghiệm thu 360/375/390/412/430 CSS px, empty/cart/error, toggle/quantity/remove/voucher/checkout. Chạy kiểm thử, analyze, web build và kiểm tra ảnh thực tế. Không có hàng thật trong API thì không được tuyên bố đã nghiệm thu thẻ sản phẩm thật.

## Điều chỉnh theo phản hồi lần hai

Ưu tiên độ chi tiết tại 426 CSS px, quy đổi từ ảnh 852px. Card khoảng 155–180px khi tên/biến thể vừa hai dòng, ảnh 25% viewport (tối đa106), bỏ cột dành riêng cho nút xóa bằng cách đặt nó cùng dòng brand. Giá bán/giá gốc/badge dùng Wrap ngang. Chip quy cách một dòng và mở chi tiết hiện có. Voucher một hàng ở text 100%, wrap ở chữ lớn. Gợi ý ba cột ngang. Bổ sung nền hồng chuyển trắng và đường cong chéo native Canvas. Dùng logo thật hiện có. Giữ API và các trạng thái lỗi/giá thay đổi.
