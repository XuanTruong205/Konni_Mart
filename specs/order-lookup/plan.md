# Plan: Tra cứu đơn hàng (`OrderLookupPage`)

## 1. Thay đổi API / Database
- Không cần migration mới: sử dụng trực tiếp cột `external_carrier`, `external_tracking_code`, `shipper_name`, `shipper_phone`, `status`, `handed_over_at`, `completed_at` đã có trên `public.delivery_shipments`.
- **`loadFormattedOrder(db, orderId)`** (`D:\MyProjects\Konni_Mart_Admin\server\storefront.mjs`):
  - Truy vấn song song dòng mới nhất trong `public.delivery_shipments` theo `ORDER BY shipment_seq DESC LIMIT 1`.
  - Gắn thêm trường `shipment` (`null` nếu chưa bàn giao vận chuyển) vào JSON đơn hàng trả về.
- **`POST /orders/lookup-verify`** (`D:\MyProjects\Konni_Mart_Admin\server\storefront.mjs`):
  - Đọc `lookupCode ?? orderId` (giữ tương thích ngược 100%).
  - Chặn tiền tố `LOCAL-` (`400 INVALID_LOOKUP`).
  - Hỗ trợ khớp `KM\d{6}-\d+` trên `public.orders` hoặc mã vận đơn (`^[A-Z0-9._-]{4,40}$`) qua `public.delivery_shipments JOIN public.orders`.
  - Xác thực `normalizeVnPhone(recipient_phone) === phone`; lệch đều trả `404 ORDER_NOT_FOUND`.

## 2. Thay đổi Giao diện & State
- **File mới:** `D:\MyProjects\Konni_Mart\flutter_app\lib\order_lookup_page.dart` chứa `OrderLookupPage`:
  - Toàn màn hình nền trắng (`Colors.white`), thẻ giới thiệu, thẻ form có segmented toggle (`Mã đơn KM...` / `Mã vận đơn`), nút `Dán`, tự điền SĐT thành viên, validation trước khi gọi API.
  - Khối kết quả trực quan tái sử dụng `OrderStatusBadge`, `OrderTrackingTimeline`, `OrderSupportFooter`, `showOrderSupport` từ `order_history_ui.dart`, `ProductImage` từ `catalog.dart`, và `OrderDetailPage` từ `orders.dart`.
  - Lưu lịch sử tra cứu cục bộ qua `SharedPreferences` (`konni_order_lookup_history_v1`, tối đa 5 mục, chỉ lưu SĐT đã che).
- **Cập nhật:** `D:\MyProjects\Konni_Mart\flutter_app\lib\account_page.dart`:
  - Mở `OrderLookupPage(shop: shop)` bằng `MaterialPageRoute` trong `_lookup(BuildContext context)`.
  - Gỡ bỏ `_OrderLookupSheet` cũ.

## 3. Chiến lược Kiểm thử
- **Backend:** `node --check server/storefront.mjs`, `npm run build` trong `Konni_Mart_Admin`, và kiểm tra trực tiếp endpoint `/api/v1/orders/lookup-verify` sau khi deploy.
- **Flutter Unit & Widget Tests:** `D:\MyProjects\Konni_Mart\flutter_app\test\order_lookup_test.dart` kiểm tra validation `LOCAL-...`, tự điền SĐT, tra cứu theo mã `KM...` & mã vận đơn, hiển thị Timeline/vận chuyển/chi tiết, xử lý lỗi 404.
- **Build & Deploy:** `flutter analyze`, `flutter build web --base-href /storefront/ --release`, `vercel --prod --yes`.

## 4. Rủi ro & Phương án Rollback
- Nếu cột trên `delivery_shipments` khác tên giữa môi trường: đối chiếu trước với `001_konni_mart_schema.sql` (đã xác nhận chính xác tên cột trước khi sửa).
- Rollback nhanh: giữ tương thích ngược trường `orderId` trên API nên các bản client cũ vẫn hoạt động bình thường.
