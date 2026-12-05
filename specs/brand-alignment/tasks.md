# Công việc và bằng chứng — 05/12/2026

- [x] Kiểm tra repo codex, nguồn API/CMS/DB, dữ liệu công khai và quy tắc liên quan.
- [x] Chốt gỡ hàng mẫu; địa chỉ/phí/ngưỡng quản lý trong Admin; không có SKU thật để nhập.
- [x] Bổ sung metadata public và chặn phí giao tự suy ra; kiểm thử thiếu vùng, dữ liệu không hợp lệ và phí 0.
- [x] Chuyển dữ liệu có transaction/dry-run/audit; PostgreSQL rollback chứng minh bất biến trước apply.
- [x] Cập nhật Flutter từ CMS/branch, trạng thái danh mục trống và đồng bộ định kỳ.
- [x] Kiểm thử/build đạt; API đã triển khai, 19 SKU mẫu lưu trữ; cấu hình phí/vùng hiện có được giữ.
- [x] Preview cập nhật cùng Expo/tunnel; Flutter revision 63aa74ff9ef5. Xem bằng chứng UI mobile tại bàn giao.
- [x] Rút tên hiển thị thành KONNI MART theo phản hồi; giữ dòng chọn khu vực và địa chỉ thực tế.
- [ ] Nhập và duyệt SKU/giá/tồn/ảnh thật: chờ dữ liệu cửa hàng, không tự tạo.
- [ ] Nghiệm thu trên iPhone vật lý và đặt đơn bằng SKU thật trên môi trường phù hợp.

Chi tiết lệnh kiểm tra, migration chỉ đọc, đường dẫn Admin và giới hạn: [CAM_RANH_SYNC.md](../../docs/CAM_RANH_SYNC.md).

- [x] Đối chiếu 76 file, sao lưu 44 file admin cũ và hợp nhất mã Admin/backend vào admin/; giữ lịch sử hai checkout.
- [x] Backend tại admin/: npm ci, check và build đạt; npm test đạt 10/10 (suite checkout staging chưa chạy). Chuẩn bị commit hợp nhất và xác nhận remote sau push.
