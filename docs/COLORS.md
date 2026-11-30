# KONNI MART — bảng màu 60 / 30 / 10

| Tỷ lệ định hướng | Màu | Phạm vi |
|---|---|---|
| 60% | Trắng kem `#FFFDFB`, trắng `#FFFFFF` | Nền trang, header, thẻ sản phẩm, form, modal |
| 30% | Hồng phấn `#F8E8EB`, hồng rất nhạt `#FDF4F5` | Khối danh mục, banner phụ, footer, giỏ tóm tắt, vùng thông tin |
| 10% | Đỏ thương hiệu `#C8102E` | CTA, giá, menu đang chọn, icon, nút thêm giỏ, thông báo thương hiệu |

Màu hỗ trợ: chữ than `#2D2528`, chữ phụ `#76666C`, đường viền `#ECDDE1`. Đỏ hover `#990C23`, đỏ đậm `#650F24` dùng cho tương phản trên banner và toast. Các màu này được chọn theo tông logo người dùng cung cấp, không phải thông số nhận diện thương hiệu đã được xác nhận.

Tỷ lệ áp dụng cho hệ thống bề mặt giao diện, không phải đếm chính xác từng pixel và không tính ảnh sản phẩm. Ảnh thực phẩm giữ nguyên màu tự nhiên. Vàng dùng hạn chế cho đánh giá/cảnh báo; xanh chỉ còn cho trạng thái giao hàng hoàn tất để phân biệt ý nghĩa.

Token và quy tắc áp dụng nằm ở `src/theme.css`, nạp sau CSS bố cục. Không đổi toàn bộ chữ sang đỏ; giữ đỏ cho hành động và thông tin quan trọng. Nút đỏ dùng chữ trắng, nút phụ dùng nền hồng và chữ đỏ đậm. Không chỉ dựa vào màu để báo trạng thái: luôn có nhãn văn bản, lỗi và trạng thái disabled.
