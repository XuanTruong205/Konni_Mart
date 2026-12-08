# Nhập địa chỉ dễ hơn

Giữ API/đơn/quote/idempotency. Form người nhận autofill tên/phone, bàn phím next/done, validation từng ô khi tương tác hoặc Xong. Khu vực được chọn sớm từ cấu hình Admin; không bịa dữ liệu hành chính. Nhập số nhà/đường riêng, ghép vùng chỉ khi người dùng chủ động chọn; nếu địa chỉ chứa vùng khác đã biết giữ nguyên để backend từ chối, không tự sửa. Hiện địa chỉ đầy đủ cho khách kiểm tra. Tương thích địa chỉ lưu cũ và sửa/xóa chọn vùng phải xóa báo giá. Không tự coi chọn vùng là xác minh giao hàng. Giữ nháp và mất mạng/khôi phục đơn.

Nghiệm thu form mới không lỗi đỏ, tên/phone/address invalid độc lập, chọn vùng+nhập chi tiết, giữ vùng lúc nhập, quote dùng địa chỉ ghép, địa chỉ cũ không lặp suffix, backend ngoài vùng vẫn chặn, layout mobile.
