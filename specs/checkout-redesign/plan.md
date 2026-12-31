# Plan: Thiết kế lại trang Đặt hàng (`checkout-redesign`)

## 1. Thay đổi Giao diện & State
- [growth_widgets.dart](file:///D:/MyProjects/Konni_Mart/flutter_app/lib/growth_widgets.dart): Mở rộng `showVoucherPickerSheet` thêm thanh nhập mã ưu đãi thủ công (`Áp dụng`, `Bỏ mã`) khi được gọi từ `CheckoutPage` với `onSelectCode`.
- [checkout.dart](file:///D:/MyProjects/Konni_Mart/flutter_app/lib/checkout.dart):
  - Nền `Colors.white` toàn trang + ngăn cách bằng hairline `#ECE7E9` / dải `#F5F3F4`.
  - Bổ sung `_hasOutOfStockItem` và cảnh báo hết hàng trực tiếp từng dòng trong `_orderLine(...)`.
  - Cập nhật `_delivery()` / `_recipientSummary()` / `_pickSavedAddress()` liên kết thẳng sang `AddressEditorPage` cho thành viên, giữ form vãng lai cho khách chưa đăng nhập.
  - Thay `ExpansionTile` của Ghi chú và Mã ưu đãi bằng ô nhập 1 dòng & hàng bấm 1 dòng.
  - Thu gọn `_paymentMethods()` thành `_paymentMethodRow()` + `_showPaymentMethodSheet()`.
  - Nâng cấp bảng `Chi tiết thanh toán` & thanh đáy 2 cột `_checkoutBar()`.

## 2. Chiến lược Kiểm thử
- Cập nhật assertion nút `'Đặt hàng'` mới trong [storefront_test.dart](file:///D:/MyProjects/Konni_Mart/flutter_app/test/storefront_test.dart).
- Bổ sung widget test cho bố cục mới, chọn thanh toán 1 dòng, nhập mã voucher thủ công, thanh 2 cột tiết kiệm, cảnh báo hết hàng và responsive `320px` trong [app_flow_fixes_test.dart](file:///D:/MyProjects/Konni_Mart/flutter_app/test/app_flow_fixes_test.dart).
- Build `flutter build web --base-href /storefront/ --release`, đồng bộ sang `Konni_Mart_Admin/public/storefront/` và deploy `npx vercel --prod --yes`.
