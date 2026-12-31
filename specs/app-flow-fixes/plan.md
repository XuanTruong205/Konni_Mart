# Plan: Sửa toàn bộ lỗi luồng hoạt động (`app-flow-fixes`)

## 1. Thay đổi API / Database (`Konni_Mart_Admin`)
- File: `D:\MyProjects\Konni_Mart_Admin\server\storefront-member.mjs`
  - `GET /member/me`: Đổi SQL đếm đơn từ `SELECT status ...` sang `SELECT order_status, fulfillment_status, COUNT(*)::int AS cnt FROM public.orders WHERE buyer_customer_id = $1 OR (buyer_session_id = $2 AND buyer_customer_id IS NULL) GROUP BY order_status, fulfillment_status` và tổng hợp thành `pending`, `processing`, `shipping`, `completed`, `cancelled`.
  - `POST /auth/phone/verify-otp`: Bổ sung `member_code, referral_code, referred_by_customer_id` vào `RETURNING`, tự sinh nếu thiếu, nạp `gamification` bằng `loadMemberGamification(db, customer, loyalty)` và trả kèm payload.
  - `PATCH /member/profile`: Bổ sung `member_code, referral_code, referred_by_customer_id` vào `RETURNING` và object `customer` trả về.

## 2. Thay đổi Giao diện & State (`Konni_Mart/flutter_app`)
- `lib/shop.dart`:
  - `initialize()`: gọi thêm `refreshMember(includeAddresses: true)` trong `Future.wait`.
  - `applyMemberAuth()`: cập nhật `memberGamification` ngay nếu có trong payload.
  - `updateMemberProfile()`: merge `{...?memberCustomer, ...object(res['customer'])}`.
  - `_finish()`: gọi `unawaited(refreshMember())` khi đã đăng nhập thành viên.
- `lib/gamification_widgets.dart`:
  - `DailyCheckinSection._checkin()`: tự gọi `unawaited(widget.shop.refreshMember())` khi `err.code == 'ALREADY_CHECKED_IN'`.
  - `ReferralPage`: đổi nền sang `Colors.white` với divider nhẹ.
- `lib/orders.dart` & `lib/main.dart` & `lib/account_page.dart`:
  - Truyền `ValueNotifier<({int seq, OrderGroup group})?>` từ `StoreShell` (`main.dart`) sang `OrdersPage` và nâng cấp `AccountPage.onOpenOrders` thành `void Function([OrderGroup? group])?`.
  - `_OrdersPageState._onShopChange()`: theo dõi `memberCustomer?['id']` để tự reload danh sách đơn khi đăng nhập/đăng xuất.
  - `AccountPage`: xóa mục `"Khu vực giao hàng"` và helper `_chooseDeliveryArea`, cập nhật `_orderCounts()` fallback bằng `orderGroup(o)`, hiển thị thưởng giới thiệu động từ `memberGamification['referral']['referrerPoints']`.

## 3. Chiến lược Kiểm thử & Triển khai
- `node --check server/storefront-member.mjs` + test truy vấn PostgreSQL thật.
- Thêm `flutter_app/test/app_flow_fixes_test.dart` kiểm thử widget + state; chạy `flutter analyze`, `flutter test`.
- Build Flutter Web (`flutter build web --base-href /storefront/ --release`), đồng bộ vào `Konni_Mart_Admin/public/storefront/`, deploy `npx vercel --prod --yes` và xác minh live endpoint.

## 4. Rủi ro & Rollback
- Nếu bất kỳ thay đổi backend gây lỗi truy vấn, giữ sẵn mã HTTP chuẩn qua `wrap(...)` và có thể revert từng commit cục bộ.
- `refreshMember()` trong `Shop.initialize()` sử dụng `sessionFingerprint(create: false)` nên không tự tạo session thừa khi khách vãng lai mở app lần đầu và an toàn tuyệt đối cho các test hiện có.
