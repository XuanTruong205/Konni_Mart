# Phase 3 — Khám phá và chọn đúng SKU

Người dùng: khách mua hàng Nhật, mẹ và gia đình trẻ. Phạm vi: App Flutter, API khám phá; giữ nguyên Admin UI, tồn kho và checkout.

## Tiêu chí nghiệm thu
- P3-01: Gợi ý và kết quả dùng cùng API tìm tên, tên nhập khẩu, thương hiệu, xuất xứ, quy cách, SKU/JAN, thuộc tính và từ đồng nghĩa đã khai báo. Tìm tiếng Việt không dấu, nhiều từ; ký tự %/_ là ký tự thường; giới hạn truy vấn/phân trang; chi nhánh hợp lệ.
- P3-02: Debounce, bỏ phản hồi cũ khi đổi query/chi nhánh, xóa query và retry; 200 rỗng khác lỗi mạng. Không dùng fallback ngầm. Phân trang không lặp SKU.
- P3-03: Từ kết quả mở đúng SKU; Back giữ query và vị trí; quy cách xuất hiện trước quyết định mua. Không tự đổi SKU, không suy đoán độ tuổi/phù hợp y tế.
- P3-04: CMS mới được thông báo, chỉ áp dụng khi khách chọn cập nhật hoặc kéo refresh; giá/tồn vẫn theo catalog mới. Đổi chi nhánh thay nội dung ngay. Link hết hiệu lực có đường quay lại.
- P3-05: So sánh quy cách chỉ trong cùng nhóm, hiển thị dữ liệu đã khai báo và thiếu dữ liệu rõ ràng; không đổi giỏ khi xem.
- P3-06: Widget không overflow ở 320/390/430 và chữ 200%; ảnh lỗi không mất điều hướng. Kiểm tra tự động không thay thế VoiceOver/iPhone thật.

## Ranh giới kiểm chứng
Giữ seams đã chốt: HTTP createApp, StoreApi/Shop và widget thực. Không ghi fixture vào KONNI dùng chung trong phase này. PostgreSQL chỉ đọc để kiểm tra truy vấn; dữ liệu thật hiện chưa có SKU mở bán. G3 chỉ đóng sau nghiệm thu hàng thật/iPhone; chưa phát hành cho khách.
