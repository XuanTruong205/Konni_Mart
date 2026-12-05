# Đồng bộ KONNI MART Cam Ranh — 05/12/2026

Người dùng yêu cầu áp dụng định vị vào danh mục, trang chủ và giao hàng; cho phép gỡ toàn bộ hàng mẫu. Địa chỉ, vùng giao, phí và ngưỡng miễn phí do nhân viên chỉnh trong Admin. Không có danh sách SKU thật để nhập trong đợt này.

## Hiện trạng đã kiểm tra

- App hiện dùng Flutter; API/PostgreSQL dùng chung với Admin. Phần React đang có thay đổi của công việc khác, không chỉnh hoặc commit các file đó.
- PostgreSQL trực tiếp ngày 05/12 đã có địa chỉ Cam Ranh và ba vùng Cam Ranh; không ghi đè các vùng này, không tự đặt thêm phí. Tọa độ và mã chi nhánh còn giá trị Q7 từ seed, không sử dụng chúng để hứa vùng phục vụ.
- 19 SKU trong database khớp hai migration mẫu, 14 SKU đang bán online. Giữ nguyên đơn, lô và số tồn; ngừng bán/lưu trữ SKU mẫu có tham chiếu, không xóa lịch sử.
- CMS đang là bản global, có featured ID mẫu, tuyên bố chính hãng chưa có chứng cứ, chưa có banner thực tế.

## Phạm vi

1. Tạo bộ danh mục mẹ & bé/hàng Nhật tại database, không tạo sản phẩm, giá, tồn hay thương hiệu giả.
2. Xuất bản revision CMS riêng konni-main với nội dung thương hiệu đã chốt và ảnh cửa hàng người dùng cung cấp. Giữ revision trước để rollback.
3. App đọc tên/địa chỉ/liên hệ/CMS/vùng giao từ API; bỏ từ ngữ đi chợ/món quen trong các phần liên quan. Hỗ trợ danh mục chưa có hàng, banner all/catalog và dữ liệu vừa thay đổi.
4. Không tự chọn vùng đầu tiên hoặc phí 25.000đ khi chưa có vùng hợp lệ. Thu đúng phí/điều kiện Admin đang cấu hình; giá trị 0 là cấu hình hợp lệ, khác với thiếu cấu hình.
5. Dùng cấu hình Admin hiện có; không chỉnh giao diện Admin. Đối chiếu nơi chỉnh sản phẩm, CMS, vùng giao và thông tin điểm bán trong hướng dẫn bàn giao.

## Tiêu chí nghiệm thu

| Mã | Kết quả cần đạt |
|---|---|
| SYNC-01 | API sản phẩm/suggest không trả 19 SKU mẫu của konni-main; stock/lô/đơn trước-sau không thay đổi |
| SYNC-02 | 8 danh mục định hướng được lưu; nhóm tươi cũ ngừng hiển thị khi không còn sản phẩm thật, không ảnh hưởng chi nhánh khác |
| SYNC-03 | CMS Cam Ranh có nội dung đã chốt, banner ảnh thực, không featured ID mẫu; có audit và revision trước |
| SYNC-04 | App hiển thị CMS và địa chỉ/liên hệ API, danh mục rỗng rõ ràng, banner đúng đích; không bịa hàng |
| SYNC-05 | Vùng/phí/ngưỡng hiện hành được giữ nguyên, đọc cùng Admin; thiếu/không hợp lệ vùng trả lỗi, không fallback phí; nhận đúng phí 0 |
| SYNC-06 | Pull-to-refresh, quay lại app và cập nhật định kỳ nhận bản CMS/config mới; không gửi đơn hay tạo phiên để duyệt công khai |
| SYNC-07 | Giữ nháp/người nhận; vùng cũ bị gỡ phải chọn lại; mất mạng giữ dữ liệu cũ và có thông báo tải lại |
| SYNC-08 | Flutter analyze/test/build web, npm build các repo liên quan và kiểm tra 390/320px; không tạo đơn thật để QA |

## Giới hạn

Chưa thể nhập hàng thật hoặc nghiệm thu đơn bán thật vì người dùng chưa cung cấp SKU/giá/tồn/ảnh. Không biến các nhóm danh mục thành sản phẩm giả. Phạm vi địa lý ngoài các vùng Admin công bố không suy ra từ ảnh hay khoảng cách bản đồ.

## Kết quả áp dụng

Đã áp dữ liệu và code theo [bàn giao](../../docs/CAM_RANH_SYNC.md). Phản hồi cuối: tên hiển thị chỉ KONNI MART, giữ địa chỉ Cam Ranh và dòng chọn vùng. SKU thật chưa được nhập; nghiệm thu iPhone vật lý/đơn thật còn chờ.
