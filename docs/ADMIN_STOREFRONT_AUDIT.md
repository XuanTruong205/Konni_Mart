# Kiểm tra kết nối Admin và Storefront

## Trạng thái sau hợp nhất

Đã khắc phục đường kết nối phát hiện trong lần kiểm tra dưới đây: API 3001 và cổng tương thích 3003 hiện do cùng Express app phục vụ từ database hợp nhất mới. Đối chiếu trực tiếp 5173 và 5174 trả `sameCatalog: true`, cùng 14 sản phẩm, 5 danh mục và CMS. Giữ 5 phiên khách của app cũ; hai nguồn dữ liệu gốc và bản backup không bị ghi đè. Chi tiết chạy/kiểm thử tại `UNIFIED_BACKEND.md`.

Storefront đã đọc CMS, phí và ưu đãi qua API; thêm polling 15 giây khi visible/online cho cập nhật liên thiết bị. Nội dung bên dưới là bằng chứng chẩn đoán trước khi khắc phục, không phải trạng thái hiện tại. Bảy tác vụ còn thiếu trong bản mapping Admin (FEFO, loyalty, yêu cầu đổi trả, ZNS thật...) cần được kiểm thử/triển khai riêng; không coi việc catalogue đồng nhất là mọi phân hệ đã hoàn tất.

Phạm vi: đọc mã và gọi GET API public của hai bản đang chạy trên máy; không thay đổi dữ liệu cửa hàng, cấu hình hoặc nhánh `antigravity`. Không kết luận mọi chức năng Admin đã hoạt động chỉ từ catalogue.

## Kết quả quan sát

| Thành phần đang chạy | Nguồn dữ liệu đã đối chiếu |
| --- | --- |
| Storefront/Expo, Vite cổng 5173 | `/api/catalog` giống backend cổng 3001; 14 sản phẩm, 6 danh mục, chưa có trường `storefront` CMS. |
| Admin, Vite cổng 5174 | `/api/catalog` giống backend cổng 3003; 14 sản phẩm, 5 danh mục, có trường `storefront` CMS. |

Hai HTTP catalogue khác nhau; riêng việc tải lại app không làm backend 3001 tự nhận thay đổi ghi vào backend 3003. Chưa tự đổi proxy hoặc chuyển database vì cần thống nhất bản backend và dữ liệu vận hành trước.

Tái kiểm tra bằng lệnh không ghi dữ liệu:

```powershell
node scripts/check-storefront-sync.mjs --storefront http://127.0.0.1:5173 --admin http://127.0.0.1:5174
```

Lệnh trả 0 nếu catalogue giống nhau, 1 nếu khác, 2 nếu API lỗi. Kết quả hiện tại: `sameCatalog: false`. Script chỉ in tổng số, dấu vân tay và tên nhóm khác biệt, không in thông tin khách/phiên.

## Các điểm chưa nối đầy đủ trong bản Storefront codex

- `src/App.tsx` còn viết trực tiếp tiêu đề/ảnh hero, các banner phụ, nội dung ưu đãi `VUON10` và chính sách. Chưa đọc `catalog.storefront.heroTitle`, `banners`, `blocks`, `featuredProductIds` hoặc các ghi chú chính sách từ backend Admin. Vì vậy nối chung API thôi vẫn chưa đủ để các nội dung này đổi theo CMS.
- `src/CartPage.tsx` còn thông báo ngưỡng miễn phí và mô tả mã cố định. Tổng tiền thanh toán lấy từ quote máy chủ, nhưng lời giới thiệu cần lấy chính sách công khai để tránh khác số tiền thực.
- `src/useShop.ts` tải catalogue lúc mở app, vào giỏ, khi focus/hiện lại trang hoặc kết nối lại. Chưa có polling catalogue khi khách giữ app ở foreground, cũng chưa lắng nghe tín hiệu `km-catalog-updated`/BroadcastChannel của nhánh Admin.
- Tín hiệu localStorage/BroadcastChannel của trình duyệt không truyền từ PC sang iPhone, và khác cổng cũng là khác origin. Cần cơ chế từ server hoặc polling có kiểm soát cho thiết bị khác.
- Backend Admin đang có schema cấu hình giao hàng riêng (`settings/store` với phí/ngưỡng và danh sách slot), còn backend `codex` có hợp đồng giao hàng v1 tại `docs/STOREFRONT_DELIVERY_API.md`. Chưa xác nhận hai mô hình đã được ánh xạ; không nên tự mở cờ v1 trên cấu hình Admin cũ.
- Worktree Admin đang có thay đổi chưa commit ở cả server và một số file Storefront. Không sao chép hoặc merge các thay đổi đang dở vào `codex` trong lần kiểm tra này.

## Thứ tự khắc phục

1. Chốt một bản backend có đủ API Admin lẫn giao hàng v1; xác định database chuẩn và bảo toàn dữ liệu đơn/phiên. Đưa thay đổi Admin thành commit để review/merge, không lấy file đang dở.
2. Cho Admin và Storefront/Expo cùng gọi API đó. Chạy lại script đối chiếu cho đến khi giống nhau. Không chỉ đổi giao diện sang cổng khác rồi kết luận đã đồng bộ.
3. Ánh xạ CMS/chính sách/ưu đãi từ hợp đồng public vào Storefront, giữ mặc định cho backend cũ thiếu trường; không đưa cấu hình quản trị riêng tư vào API public.
4. Thêm cập nhật catalogue liên thiết bị (polling khi đang visible/online hoặc sự kiện server); giữ bản người nhận đang nhập và yêu cầu xác nhận giá mới khi ảnh hưởng thanh toán.
5. Kiểm thử trên DB riêng: sửa sản phẩm/giá/tồn/danh mục/hero/banner/hiển thị khối/chính sách/mã qua Admin; app cập nhật trong thời gian quy định, quote cùng giá/phí, lỗi mạng giữ dữ liệu và không tạo đơn trùng. Sau đó mới xác nhận trên iPhone thật.
