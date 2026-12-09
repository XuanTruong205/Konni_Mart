# Trang đăng nhập Admin — mẫu Nhật Bản (10/12/2026)

## Phạm vi và thiết kế
Nhân viên đăng nhập qua endpoint hiện tại, không thay đổi API, mật khẩu, quyền hoặc lưu trữ phiên. Dựng UI bằng React theo ảnh người dùng: nền hoa anh đào/Phú Sĩ/mèo may mắn, trái là thương hiệu và thông tin cửa hàng, phải là form trắng mờ có góc bo lớn. Dùng logo thật đang có trong hệ thống, không thay logo thương hiệu bằng logo mèo minh họa. Palette: trắng #fffafa, hồng #fff3f2, hồng viền #eee4eb, đỏ #be0027, đỏ đậm #a10024, chữ #241117. Font Plus Jakarta Sans hiện có, bố cục 58/42 desktop; mobile ưu tiên form, không ép hai cột.

## Tiêu chí nghiệm thu
- Logo/tiêu đề, bốn thẻ phân hệ, thông tin cửa hàng, email/mật khẩu, hiển thị mật khẩu, quên mật khẩu, nhớ phiên và nút đăng nhập bám ảnh mẫu.
- Không tự điền hoặc hardcode mật khẩu. Giữ endpoint /api/v1/admin/auth/login và callback token/remember.
- Không cho gửi lặp khi đang gửi. Hiển thị lỗi 401/lỗi mạng; giữ thông tin đã nhập. Quên mật khẩu hướng dẫn liên hệ quản lý, không giả lập gửi email.
- Catalog chưa tải hoặc lỗi không hiển thị trạng thái mở nhận đơn. Không dùng cửa hàng/SĐT giả Phú Mỹ Hưng. Giờ hệ thống theo Việt Nam.
- Không tràn ngang ở 360/390/768/1440/1800; nhãn input rõ, dùng bàn phím, ẩn/hiện password có accessible name.
- Kiểm tra TypeScript, build Admin và root; Playwright kiểm tra UI/trạng thái HTTP bằng mock, không ghi database thật.

## Kế hoạch
1. Kiểm tra branch codex, form và xác thực hiện có.
2. Tạo background riêng, dựng lại CSS và bổ sung chi tiết JSX.
3. Build, chụp desktop/mobile; kiểm thử success/error/help/remember/gửi lặp/offline.
4. Commit đúng các file thay đổi này; không đưa thay đổi Mini App/backend đang có vào commit.

## Giới hạn
Nền minh họa được tái tạo theo ảnh tham chiếu, không phải bảo đảm khớp mọi pixel của minh họa gốc. Trạng thái đăng nhập thành công kiểm tra với API mock; không đổi mật khẩu hoặc đặt đơn thật.

## Điều chỉnh mật độ desktop
- Giới hạn form 480px và khung nội dung 1440px, không tăng cỡ chữ vô hạn theo viewport.
- Form phải nằm trọn chiều cao khả dụng ở 1280x600, 1366x620, 1536x730, 1920x930; nền tiếp tục phủ toàn màn hình.
- Giữ kích thước nhập liệu và bố cục mobile hiện có.
