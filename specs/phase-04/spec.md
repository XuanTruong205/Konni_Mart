# Phase 4 — Giỏ và checkout

Ngày 08/12/2026, codex. G3 tự động đạt, nhưng gate hàng thật/iPhone/VoiceOver còn chờ: PostgreSQL vẫn sellingSkus=0. Thực hiện các phần Phase 4 độc lập, không tự coi G3 đã nghiệm thu đầy đủ, không phát hành cho khách.

## Phạm vi và tiêu chí
- P4-01 / CART-01..06: lưu baseline SKU/giá/quy cách/metadataVersion/branch khi thêm giỏ; không bịa giá cũ cho giỏ legacy. Khi khác baseline, khách xác nhận thông tin mới trước khi checkout phần được chọn. Tồn giảm không tự cắt lượng; có thao tác giảm rõ ràng. Hàng ngừng bán cho bỏ chọn, không chặn phần hợp lệ. Giữ phần chưa mua.
- P4-02 / ADDR-01..07: người nhận đã lưu là thẻ gọn, sửa có lưu tùy chọn; giữ nháp khi lỗi. Đổi form/branch/cart/catalog vô hiệu quote và phản hồi cũ. Buyer không đổi theo recipient; giữ các guard G1.
- P4-03 / SLOT-01..03: không giữ quote/verification/slot hết hạn; ngày/giờ theo Việt Nam; cutoff/slot đầy/đóng vẫn do server kiểm lại và reserve atomic. Không tự chọn slot thay khách. Báo rõ slot chỉ được giữ khi đơn ghi nhận.
- P4-04 / MONEY-01..03: báo giá phải có các số nguyên VND hợp lệ, tổng khớp subtotal - discount + shipping; lỗi mã giữ người nhận và cho bỏ mã tính lại; hạn mức khuyến mại phải được kiểm tra cùng các điều kiện còn hiệu lực khi redeem.
- P4-05 / ADDR-04..05: phí/ngưỡng/min order không có giá trị mặc định ngầm trong API cấu hình vùng; 0 khác thiếu/số lẻ. Từ khóa vùng phải cụ thể, không dùng tên quận/thành phố làm bằng chứng đủ. Trùng vùng/keyword trong branch bị chặn; xác minh địa chỉ không tin vùng khác branch hoặc keyword rộng.
- P4-06 / UI: cart/checkout 320/390/430 và chữ 200%, bàn phím không che CTA/lỗi; quy cách đầy đủ ở summary; gửi lặp/mất phản hồi giữ idempotency, 'Đang kiểm tra đơn đã gửi', mua ngay không đổi giỏ.

## Giữ nguyên
Admin UI, SKU/giá/tồn/CMS/đơn thật; không bật counter pickup, thiếu món/thực cân hoặc thanh toán mới. Không dùng số điện thoại nhận hàng để nhận diện buyer. Không ghi test mới vào KONNI chung khi chưa có phạm vi fixture được duyệt riêng cho Phase 4.

## Nghiệm thu
Public seams đã chốt: Shop/StoreApi + widget thực, createApp HTTP. Dùng fixture có nhãn trong tests. Supabase chỉ kiểm tra đọc/scheme; ca tích hợp ghi đơn/cạnh tranh slot/promo trên PostgreSQL và iPhone thật ghi riêng là chưa kiểm nếu chưa chạy. G4 không đóng thay bằng mock.
