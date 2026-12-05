# Đặc tả đồng bộ thương hiệu KONNI MART Cam Ranh

Trạng thái 05/12/2026: định vị đã được xây dựng từ thông tin người dùng; đặc tả áp dụng App/CMS dưới đây là công việc tiếp theo, chưa triển khai.

## Căn cứ

Nguồn thương hiệu: [BRAND_POSITIONING.md](../../docs/BRAND_POSITIONING.md). Người dùng xác nhận hàng nội địa Nhật, mẹ & bé, khách là mẹ có con nhỏ và gia đình trẻ; ảnh xác định cửa hàng tại Cam Ranh.

Những thuật ngữ đi chợ/thực phẩm tươi trong mẫu giao diện hoặc dự thảo tài liệu kỹ thuật cũ không thay thế thông tin kinh doanh mới. Không thay đổi hoặc ghi đè các tài liệu của công việc khác đang diễn ra để thực hiện đợt định vị này.

## Phạm vi và điều kiện đầu vào

- Đồng bộ nhãn hiệu, nội dung App, CMS, danh mục hiển thị, thông tin điểm bán và vùng phục vụ của đúng chi nhánh.
- Tái sử dụng nền tảng Flutter hiện tại và các hợp đồng API, cấu trúc danh mục CMS hiện có. Phần web/React nếu tiếp tục sử dụng cần cùng định vị và quy tắc nghiệp vụ, không đưa kiến trúc cũ thành lý do đổi định vị.
- Giá/tồn, xác nhận tiền, idempotency, session ownership, đơn pending và API/Admin dùng chung giữ nguyên các ranh giới an toàn.
- Có dữ liệu hàng thật và quyền sử dụng ảnh/logo; cấu hình địa chỉ, giờ mở cửa, hỗ trợ, vùng giao, phí/khung giờ phải được cửa hàng xác nhận. Không giả dữ liệu để hoàn thành bố cục.
- Các thay đổi bên Admin, hợp đồng dữ liệu mới hoặc ghi lên môi trường đang vận hành cần được xác định thành nhiệm vụ riêng, có kiểm chứng trước khi bật khách.

## Yêu cầu và nghiệm thu

| Mã | Yêu cầu | Bằng chứng |
|---|---|---|
| BRAND-01 | Home nhận diện KONNI MART Cam Ranh, hàng nội địa Nhật và mẹ & bé, dùng bộ nội dung thống nhất | Snapshot 390/320 px; rà copy và tìm các câu cũ trong phần đang sử dụng |
| BRAND-02 | Danh mục mẹ & bé là trọng tâm, trỏ đúng SKU có thật | Kiểm tra category ID, danh mục rỗng, SKU chưa gán và ảnh lỗi |
| BRAND-03 | Tên/ảnh/size/giai đoạn/quy cách đồng nhất từ danh mục đến đơn | Test chọn hàng, xem chi tiết, thêm giỏ, mua ngay, mua lại; không tự đổi biến thể |
| BRAND-04 | Nguồn gốc, thị trường và thương hiệu có ý nghĩa rõ, cam kết có chứng cứ | Kiểm tra dữ liệu nhãn và trường thiếu; không mặc định mọi hàng đều sản xuất tại Nhật |
| BRAND-05 | Điểm bán và vùng giao đúng Cam Ranh | API/Admin/App cùng branch; trong/ngoài vùng, phí/khung giờ và hỗ trợ đúng cấu hình |
| BRAND-06 | CMS nháp/xuất bản/rollback và dữ liệu sản phẩm có tham chiếu nhất quán | Kiểm tra đích banner/category/product còn tồn tại, đang bán; thử rollback trên staging |
| BRAND-07 | Sản phẩm/đơn thử được xử lý theo kế hoạch dữ liệu, lịch sử được bảo toàn | Kiểm tra tham chiếu SKU và các trạng thái không bán, không xóa đơn thật để làm sạch UI |
| BRAND-08 | Logo/copy phù hợp và đọc được trên iPhone | Logo gốc, chữ 200%, safe area, ảnh thực và ít icon; phiên bản Noel là chiến dịch |
| BRAND-09 | Luồng mua an toàn tiếp tục đạt | Hồi quy quote, giá/tồn đổi, bấm lặp, pending/khôi phục cùng key; không gửi đơn trên production để QA |

## Công việc theo thứ tự

1. **Dữ liệu và nội dung**: lập danh sách SKU/danh mục đang bán, thông tin điểm bán và gói CMS mới. Điều kiện đạt: nguồn và người xác nhận rõ cho từng nhóm dữ liệu.
2. **Đối chiếu Admin/API**: map các trường brand, nguồn gốc, thị trường, biến thể/quy cách và thông tin giao. Trường chưa có cần hợp đồng bổ sung cụ thể; có fallback cho client cũ và dữ liệu thiếu.
3. **Giao diện App**: áp bộ copy và logo được duyệt, thứ tự danh mục/nhóm Home, từ ngữ sản phẩm, mua lại và cửa hàng. Dùng một nguồn cấu hình phù hợp kiến trúc; không hardcode SKU/danh mục mẫu thay backend.
4. **Nghiệm thu**: chạy kiểm tra Flutter/UI tương ứng mã thay đổi, browser chỉ đọc API thật, dữ liệu ghi chỉ trên staging tách biệt. Kiểm tra CMS tự cập nhật và iPhone vật lý.
5. **Xuất bản**: chỉ bật khi branch, sản phẩm, CMS, giao hàng và kênh hỗ trợ đều khớp. Có phiên bản khôi phục; commit/push trên codex theo quy tắc dự án.

## Trạng thái hiện tại

Đã hoàn thành bản định vị, bộ câu chữ và đặc tả. Chưa sửa logo/asset, code giao diện, sản phẩm, tồn, đơn hoặc cấu hình giao hàng. Các nguồn dữ liệu kinh doanh còn cần được chuẩn bị trước khi áp dụng giao diện lên môi trường phục vụ khách.
