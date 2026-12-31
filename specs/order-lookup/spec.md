# Spec: Tra cứu đơn hàng (`OrderLookupPage`)

## 1. Mục tiêu & Phạm vi
- **Bài toán cần giải quyết:** Giao diện tra cứu đơn hàng cũ (`_OrderLookupSheet`) chỉ là một hộp thoại nhỏ đặt trên nền xám mờ, chỉ hỗ trợ nhập thủ công mã `KM...` + SĐT rồi nhảy thẳng trang, chưa hỗ trợ tra theo mã vận đơn đối tác (GHTK/GHN/Viettel Post), chưa tự điền SĐT thành viên, chưa có dán nhanh, chưa lưu lịch sử tra cứu trên thiết bị và không xem được ngay hành trình giao hàng.
- **Phạm vi thực hiện:**
  - Nâng cấp API `POST /api/v1/orders/lookup-verify` và payload `loadFormattedOrder` tại `D:\MyProjects\Konni_Mart_Admin\server\storefront.mjs`.
  - Xây dựng trang riêng toàn màn hình nền trắng `OrderLookupPage` (`D:\MyProjects\Konni_Mart\flutter_app\lib\order_lookup_page.dart`) và nối trực tiếp từ màn Tài khoản (`D:\MyProjects\Konni_Mart\flutter_app\lib\account_page.dart`).
- **Ngoài phạm vi (Out of scope):** Không cho phép tra đơn chỉ bằng SĐT mà thiếu mã đối chiếu (nhằm bảo vệ thông tin riêng tư khách hàng); không chỉnh sửa Web React tại `src/`.

## 2. Đối tượng & Luồng nghiệp vụ
- **Đối tượng sử dụng:** Khách vãng lai (đặt đơn không đăng nhập hoặc mất phiên trình duyệt) và thành viên Konni Mart muốn kiểm tra nhanh trạng thái đơn hoặc mã vận đơn toàn quốc.
- **Luồng chính (Happy path):**
  1. Khách mở `Tra cứu đơn hàng` từ tab Tài khoản → mở trang `OrderLookupPage` nền trắng.
  2. Nếu đã đăng nhập thành viên, SĐT được điền sẵn vào ô `Số điện thoại người nhận` (khách vẫn sửa được khi tra cho người thân).
  3. Khách chọn chế độ `Mã đơn KM...` hoặc `Mã vận đơn`, nhập tay hoặc bấm `Dán` (hoặc chọn nhanh từ `Đơn gần đây` / `Lịch sử tra cứu`).
  4. Bấm `Tra cứu đơn hàng` → App gửi `POST /api/v1/orders/lookup-verify` kèm `{ lookupCode, orderId, recipientPhone }`.
  5. Hệ thống xác minh khớp mã + SĐT người nhận, trả về đơn đầy đủ kèm thông tin vận chuyển (`shipment`).
  6. App hiển thị ngay thẻ kết quả trực quan: trạng thái đơn, Live Timeline 4–5 bước, đơn vị vận chuyển & mã vận đơn (nếu có), danh sách sản phẩm (số đặt vs thực giao), tổng tiền đặt vs thực giao, phương thức thanh toán, nút `Xem chi tiết đầy đủ` và nút `Hỗ trợ 1 chạm`.
  7. App lưu mục vừa tra cứu thành công vào lịch sử cục bộ (`SharedPreferences`, tối đa 5 mục, đã che giữa SĐT).
- **Trạng thái giao diện:** `idle`, `loading`, `found` (kèm thẻ kết quả), `error` (banner lỗi nội tuyến).

## 3. Trường hợp Ngoại lệ & Ràng buộc
- **Đơn thử cục bộ (`LOCAL-...`):** Bị chặn cả phía client lẫn backend (`400 INVALID_LOOKUP`), không gửi hoặc ghi nhận như đơn thật.
- **Sai mã hoặc không khớp SĐT:** Backend luôn trả thống nhất `404 ORDER_NOT_FOUND` (`Không tìm thấy đơn khớp thông tin xác minh.`), không để lộ đơn hàng có tồn tại hay không.
- **Đơn đã hủy:** Hiển thị rõ badge `Đã hủy` cùng thông báo trạng thái thay vì timeline đang giao.
- **Mất mạng / Lỗi máy chủ:** Giữ nguyên dữ liệu khách đang nhập trong form, hiển thị thông báo rõ ràng để bấm thử lại.
- **Bảo mật & Riêng tư:** Lịch sử tra cứu lưu trên máy chỉ lưu SĐT đã ẩn số giữa (`090***0104`), không lưu token hay SĐT thô.

## 4. Tiêu chí Nghiệm thu (Acceptance Criteria)
- [ ] **AC-1:** Mở `Tra cứu đơn hàng` từ Tài khoản mở trang `OrderLookupPage` toàn màn hình nền trắng (`Colors.white`), AppBar sạch và thẻ giới thiệu theo Design System Konni Mart.
- [ ] **AC-2:** Hỗ trợ chuyển đổi chế độ `Mã đơn KM...` và `Mã vận đơn`, có nút `Dán` lấy từ Clipboard, nút xóa nhanh và tự điền SĐT nếu khách đang đăng nhập.
- [ ] **AC-3:** Chặn ngay phía client nếu nhập `LOCAL-...`, sai định dạng mã, hoặc SĐT không đủ 10 số hợp lệ (`0[35789]\d{8}`).
- [ ] **AC-4:** API `POST /api/v1/orders/lookup-verify` nhận cả `lookupCode` và `orderId` (tương thích ngược), tra được theo `orders.id` hoặc `delivery_shipments.external_tracking_code`, chặn `LOCAL-...` với `400` và trả đồng nhất `404` khi không khớp SĐT.
- [ ] **AC-5:** Khi tra cứu thành công, hiển thị ngay thẻ kết quả gồm: mã đơn, badge trạng thái, Live Timeline, khối đơn vị vận chuyển/mã vận đơn (khi có), sản phẩm (đặt vs thực giao), tiền đặt vs thực giao, nút `Xem chi tiết đầy đủ` và `Hỗ trợ 1 chạm`.
- [ ] **AC-6:** Hiển thị `Đơn gần đây` (nếu có) và `Lịch sử tra cứu` lưu cục bộ tối đa 5 mục (che SĐT), cho phép chọn lại nhanh hoặc `Xóa lịch sử`.
- [ ] **AC-7:** `flutter analyze` đạt 0 lỗi, `flutter test test/order_lookup_test.dart` pass toàn bộ, `node --check` & `npm run build` trong `Konni_Mart_Admin` pass.
- [ ] **AC-8:** `flutter build web --base-href /storefront/ --release` thành công và deploy live lên `https://konni-mart-admin.vercel.app` đạt HTTP `200 OK` cho `/storefront/index.html` + kiểm tra thực tế endpoint `/api/v1/orders/lookup-verify`.
