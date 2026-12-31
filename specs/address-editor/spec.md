# Spec: Thêm / Sửa địa chỉ (`AddressEditorPage`)

## 1. Mục tiêu & Phạm vi
- **Bài toán cần giải quyết:** Giao diện cũ (`_AddressEditorSheet`) bị cắt mất tiêu đề trên tai thỏ iPhone, bắt khách chọn tay dropdown **Khu vực giao hàng** rồi ghi đè tên tuyến vào ô `Phường / Xã`, tự động gán cứng `Khánh Hòa` / `TP. Cam Ranh` khiến khách tỉnh khác bị lưu sai địa chỉ.
- **Phạm vi thực hiện:**
  - Sửa `validateAddressInput` tại `D:\MyProjects\Konni_Mart_Admin\server\storefront-member.mjs` để không tự ép `'TP. Cam Ranh'` vào địa chỉ tỉnh khác.
  - Thêm bộ khớp danh mục hành chính & tự động chọn `deliveryZoneId` ngầm trong `D:\MyProjects\Konni_Mart\flutter_app\lib\vietnam_address.dart`.
  - Thay `_AddressEditorSheet` bằng trang toàn màn hình nền trắng `AddressEditorPage` trong `D:\MyProjects\Konni_Mart\flutter_app\lib\member_screens.dart` (trống sẵn Tỉnh/Phường khi thêm mới, tối giản kiểu Shopee, ẩn thẻ ước tính tuyến/phí ship).
  - Đồng bộ tự khớp `deliveryZoneId` khi chọn địa chỉ đã lưu tại `D:\MyProjects\Konni_Mart\flutter_app\lib\checkout.dart`.

## 2. Luồng nghiệp vụ
1. **Thêm địa chỉ mới:**
   - Mở `AddressEditorPage` nền trắng toàn màn hình (`AppBar`: `Thêm địa chỉ mới`).
   - Tên & SĐT người nhận điền sẵn từ tài khoản nếu có (có thể sửa/xóa nhanh).
   - **Tỉnh / Thành phố** và **Phường / Xã** để trống hoàn toàn; chạm để mở bảng tìm kiếm không dấu từ `vietnam-divisions-v2.json`.
   - Nhập **Số nhà, tên đường**, xem trước dòng địa chỉ đầy đủ, chọn loại địa chỉ (`Nhà riêng`, `Công ty`, `Khác`), ghi chú (kèm chip gợi ý 1 chạm) và công tắc mặc định.
   - Bấm **Lưu địa chỉ** → Validate đầy đủ trên client, tự động gán `deliveryZoneId` ngầm (Cam Ranh nếu khớp phường nội thành Khánh Hòa; Toàn quốc nếu tỉnh/phường khác) rồi gửi `/member/addresses`.
2. **Sửa địa chỉ cũ:**
   - Tự động đối chiếu `provinceName` + `wardName` vào `VietnamAddressDirectory`.
   - Nếu không khớp (dữ liệu địa chỉ cũ): hiển thị thẻ tham chiếu `"Địa chỉ cũ đã lưu: ..."` và yêu cầu chọn lại Tỉnh / Thành phố & Phường / Xã chuẩn hóa.
   - Hỗ trợ nút **Xóa địa chỉ này** ngay trong trang Sửa.

## 3. Ngoại lệ & Ràng buộc
- Không hiển thị dropdown **Khu vực giao hàng** hoặc thẻ phí ship trong trang Thêm/Sửa địa chỉ.
- Không ép `'TP. Cam Ranh'` hay `'Khánh Hòa'` cho địa chỉ tỉnh khác.
- Chặn gửi API khi thiếu họ tên, sai SĐT 10 số, thiếu Tỉnh/Phường hoặc thiếu số nhà/tên đường.

## 4. Tiêu chí Nghiệm thu (Acceptance Criteria)
- [ ] **AC-1:** Mở Thêm/Sửa địa chỉ hiển thị trang `AddressEditorPage` toàn màn hình nền trắng, tiêu đề không bị cắt, không có dropdown `Khu vực giao hàng` và không có thẻ phí ship.
- [ ] **AC-2:** Khi mở Thêm địa chỉ mới, ô `Tỉnh / Thành phố` và `Phường / Xã` trống hoàn toàn.
- [ ] **AC-3:** Chọn tỉnh/thành khác (VD: Hà Nội) lưu đúng `provinceName`, `wardName`, `districtName: ''`, tự gắn zone Toàn quốc, không dính `TP. Cam Ranh` / `Khánh Hòa`.
- [ ] **AC-4:** Chọn Khánh Hòa + phường giao nội thành (VD: Phường Cam Linh) tự gắn `deliveryZoneId` Cam Ranh.
- [ ] **AC-5:** Khi sửa địa chỉ cũ không khớp danh mục mới, hiện banner `Địa chỉ cũ đã lưu:` và yêu cầu chọn lại Tỉnh/Phường chuẩn hóa.
- [ ] **AC-6:** Checkout chọn địa chỉ đã lưu tự suy ra `deliveryZoneId` nếu địa chỉ cũ chưa có.
- [ ] **AC-7:** Toàn bộ kiểm thử Backend & Flutter pass, build web thành công và deploy live `200 OK`.
