# Plan: Thêm / Sửa địa chỉ (`AddressEditorPage`)

## 1. Backend (`Konni_Mart_Admin/server/storefront-member.mjs`)
- Bỏ mặc định `'TP. Cam Ranh'` khi `districtName` rỗng trong `validateAddressInput`.
- Yêu cầu `provinceName` khác rỗng khi tạo mới (`partial === false`).

## 2. Flutter App (`Konni_Mart/flutter_app`)
- `lib/vietnam_address.dart`: thêm `VietnamAddressDirectory.findByNames` và `resolveDeliveryZoneForAddress`.
- `lib/member_screens.dart`: thay `_AddressEditorSheet` bằng `AddressEditorPage` toàn màn hình nền trắng; cập nhật `AddressBookPage._openEditor`.
- `lib/checkout.dart`: bổ sung fallback `resolveDeliveryZoneForAddress` khi chọn địa chỉ đã lưu mà thiếu `deliveryZoneId`.

## 3. Kiểm thử & Deploy
- Cập nhật `test/account_member_test.dart`, viết mới `test/address_editor_test.dart`.
- Chạy `flutter analyze`, `flutter test`, `node --check`, `npm run build`, `flutter build web --base-href /storefront/ --release`, deploy Vercel Production.
