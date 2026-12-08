# Nghiệm thu bản 2 theo ảnh giỏ hàng — 08/12/2026

## Thay đổi giao diện

- Giữ cấu trúc ảnh tham chiếu, đo tại 426 CSS px tương đương ảnh rộng 852px.
- Card SKU gồm checkbox tròn, ảnh contain 25% viewport tối đa 106px, brand + nút xóa cùng dòng, tên hàng, chip quy cách có chevron, giá bán/giá gốc/badge Wrap ngang và số lượng pill 29px.
- Voucher nằm một hàng tại cỡ chữ thường; có bố cục xuống hàng cho chữ lớn.
- Thêm nền hồng nhạt và dải cong chéo bằng Canvas, card mềm, summary gọn, CTA pill và gợi ý ba sản phẩm ngang.
- Tab giỏ dùng icon xe đẩy outline, badge thật, nhãn và icon lớn hơn. Các tab khác giữ theme hiện có.
- Thành phần mới CartBackdrop, CartProductCardContent, CartVoucherField, CartRecommendation trong cart_reference_ui.dart. Tái dùng Shop, API, CheckoutPage, ProductImage, Favorites và luồng chọn SKU ở chi tiết.

## Kiểm chứng

- flutter analyze mã 0.
- 26/26 kiểm thử giỏ và chi tiết sản phẩm pass. Log D:/MyProjects/MIni_App/cart-v2-final-tests.log.
- Flutter web build mã 0 với API origin đúng phiên Expo đang chạy.
- Playwright qua HTTPS Expo hiện tại, lần lượt 360/375/390/412/426/430px. Chụp giỏ trống, giỏ có hàng và phần dưới; không pageerror, không tràn ngang theo DOM. Không gửi đơn hoặc gọi API write trong browser.
- cart-v2-expo-live-evidence.json ghi kết quả sáu viewport. Ảnh có prefix cart-v2-expo-filled-, cart-v2-expo-lower- và cart-v2-expo-live- tại D:/MyProjects/MIni_App/konni-expo-runtime/.
- Ví dụ ảnh cart-v2-expo-filled-426.png và cart-v2-expo-lower-426.png dùng dữ liệu API, không thêm hàng giả.
- Preview HTTP 200. SHA256 file JS tải qua URL Expo khớp bản build đã kiểm tra. Metro cũ vẫn trả packager-status:running.
- Đã thay nội dung thư mục static preview cũ, giữ URL và API origin. Không khởi động lại Expo, không xóa lưu trữ giỏ/phiên trên iPhone. Người dùng bấm Reload để nhận bản mới.
- Bản static cũ được lưu tại workspace konni-expo-runtime/cart-before-v2 để khôi phục nếu cần.

## Khác biệt cần biết

- Chưa tuyên bố khớp 100% pixel hoặc đã nghiệm thu iPhone thật. Dùng logo tài sản hiện có và status bar/home indicator do hệ điều hành hiển thị.
- SKU, tên/quy cách, giá và chính sách lấy từ API. API hiện không trùng đúng hai SKU trong ảnh. Không ép giá 628.000đ hoặc ngưỡng 499.000đ.
- Admin đang cấu hình miễn phí từ 299.000đ hoặc 399.000đ tùy vùng. Banner đọc free_ship_threshold_vnd khi đã chọn vùng. Nếu chưa chọn thì thể hiện theo khu vực.
- Phí và tổng là tạm tính cho đến báo giá API hợp lệ. Chưa nghiệm thu áp mã thành công với database thật. Chọn quy cách mở trang chi tiết hiện có, chưa tự đổi SKU trong giỏ.
- Kiểm thử toàn bộ 127 ca là bằng chứng bản 1. Bản 2 chạy lại 26 ca phù hợp phạm vi cùng kiểm tra trình duyệt thực tế.

- npm run build đã chạy lại, mã 0, log D:/MyProjects/MIni_App/cart-v2-root-build.log. Còn cảnh báo Zod annotation và bundle lớn từ bản React hiện có.
