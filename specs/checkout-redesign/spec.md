# Spec: Thiết kế lại trang Đặt hàng (`checkout-redesign`)

## 1. Mục tiêu & Phạm vi
- **Bài toán cần giải quyết**: Màn hình **Đặt hàng** (`CheckoutPage`) hiện tại rời rạc, dùng nền xám, có nhiều `ExpansionTile` cồng kềnh cho Ghi chú & Mã ưu đãi, danh sách Phương thức thanh toán chiếm quá nhiều chiều cao, thanh nút Đặt hàng chỉ có 1 nút toàn chiều rộng không hiện trực quan tổng tiền & khoản tiết kiệm, và chưa hiển thị cảnh báo hết hàng trực tiếp ngay tại dòng sản phẩm để chặn đặt ngay từ giao diện.
- **Phạm vi**: `flutter_app/lib/checkout.dart`, `flutter_app/lib/growth_widgets.dart`, kiểm thử tự động trong `storefront_test.dart` & `app_flow_fixes_test.dart`.

## 2. Luồng & Cấu trúc mới
1. **Nền trắng tinh (`Colors.white`)** chia khối bằng hairline mảnh `#ECE7E9` / dải phân cách mảnh `#F5F3F4`.
2. **Khối Nhận hàng (`Nhận hàng`)**:
   - Khách đã đăng nhập: thẻ địa chỉ kiểu Shopee có icon ghim đỏ rượu, `Tên · SĐT`, chip `Mặc định`, địa chỉ đầy đủ, pill thời gian giao dự kiến tự động theo khu vực (tuyệt đối không hiển thị dòng `"Khu vực giao · ..."` hay nút `"Đổi khu vực"`). Chạm vào thẻ hoặc `"Sổ địa chỉ"` mở Bottom Sheet chọn địa chỉ (kèm nút `"Sửa"` và `"+ Thêm địa chỉ mới"` dẫn sang `AddressEditorPage` full-screen). Nếu chưa có địa chỉ lưu, mở thẳng `AddressEditorPage`.
   - Khách chưa đăng nhập: giữ nguyên form nhập trực tiếp & thẻ tóm tắt có nút `"Sửa"`.
3. **Khối Món trong đơn + Chặn hết hàng trực tiếp**:
   - Hiển thị ảnh 56×56, tên, quy cách · số lượng, thành tiền.
   - Nếu SKU ngừng bán hoặc `stock <= 0` hoặc `qty > stock`, hiển thị nhãn đỏ `"Hết hàng"` / `"Chỉ còn X sản phẩm"` ngay trên dòng món hàng và khóa nút **`Đặt hàng`** với gợi ý rõ ràng `"Có sản phẩm hết hàng, vui lòng điều chỉnh giỏ hàng."`.
   - Ô **Ghi chú 1 dòng** đặt ngay dưới danh sách món (`"Lời nhắn cho Konni Mart (không bắt buộc)..."`), không dùng `ExpansionTile`.
4. **Ưu đãi & Điểm thành viên**:
   - 1 dòng **`Mã ưu đãi`** bấm vào mở `showVoucherPickerSheet` (trong đó có thêm ô nhập mã thủ công + nút `Áp dụng` / `Bỏ mã`).
   - Dòng bật/tắt **`Dùng X điểm thành viên`** gọn ngay bên dưới.
5. **Phương thức thanh toán 1 dòng + Bottom Sheet**:
   - Trên màn hình chính chỉ chiếm 1 dòng: icon + `Phương thức thanh toán` + tên phương thức đang chọn (`COD`, `VietQR 1 chạm`, `MoMo`, `ZaloPay`) + `Đổi ›`.
   - Bấm vào mở Bottom Sheet chọn phương thức (tôn trọng `paymentConfig` & `_codDisabledReason`, gắn nhãn `"Nhanh nhất"` cho VietQR 1 chạm).
6. **Chi tiết thanh toán & Thanh Đặt hàng cố định 2 cột**:
   - Bảng `Chi tiết thanh toán`: `Tổng tiền hàng`, `Phí vận chuyển` (`Miễn phí` xanh nếu 0đ), `Giảm giá Voucher`, `Đổi X điểm thành viên`, `Dự kiến trả khi nhận` / `Tổng thanh toán`.
   - Thanh đáy 2 cột: bên trái hiện `Tổng thanh toán` (hoặc `Tạm tính`) + giá trị đỏ rượu + nhãn xanh `Tiết kiệm X ₫` (khi có giảm giá); bên phải là nút `Đặt hàng` gọn sắc nét.

## 3. Tiêu chí Nghiệm thu (Acceptance Criteria)
- [x] **AC-1**: Giao diện `CheckoutPage` nền trắng tinh, sạch, không tràn khung ở `320px`.
- [x] **AC-2**: Chạm thẻ địa chỉ thành viên mở Bottom Sheet chọn/sửa/thêm bằng `AddressEditorPage` và tự cập nhật báo giá ngay sau khi chọn/lưu; khách vãng lai vẫn điền/sửa form trực tiếp.
- [x] **AC-3**: Sản phẩm hết hàng hoặc vượt tồn hiện badge đỏ trực tiếp tại dòng sản phẩm và khóa nút `Đặt hàng`.
- [x] **AC-4**: Ghi chú 1 dòng gõ trực tiếp; Voucher 1 dòng mở Bottom Sheet hỗ trợ cả chọn voucher và nhập/xóa mã thủ công.
- [x] **AC-5**: Phương thức thanh toán hiển thị 1 dòng `... Đổi ›`, bấm mở Bottom Sheet đầy đủ COD / VietQR / MoMo / ZaloPay theo cấu hình cửa hàng.
- [x] **AC-6**: Thanh đáy 2 cột hiển thị đúng tổng tiền, khoản tiết kiệm, nút `Đặt hàng`; `flutter analyze` sạch và toàn bộ kiểm thử trọng tâm pass.
