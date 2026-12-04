# Thiết kế lại trang chủ Flutter

## Phạm vi đã chốt

Trang chủ phục vụ khách xem hàng, tìm kiếm, chọn khu vực giao, thêm giỏ, tiếp tục đơn và mua lại. Nguồn dữ liệu là REST `/api/v1` hiện có. Bảng màu theo `COLORS.md`, logo cửa hàng và kiểu chữ hệ thống. Phát triển trên `codex`.

## Yêu cầu và tiêu chí nghiệm thu

| Mã | Yêu cầu | Bằng chứng cần có |
|---|---|---|
| HOME-01 | Header gọn, tìm kiếm cố định, ảnh danh mục và hàng sản phẩm đầu xuất hiện sớm | Ảnh màn hình 390 × 844, kiểm tra 320 px và chữ phóng lớn |
| HOME-02 | Danh mục chỉ dẫn đến dữ liệu thật, giới hạn lối tắt, hỗ trợ xem tất cả | Widget test điều hướng và danh mục rỗng |
| HOME-03 | Thêm/giảm hàng tại thẻ, đồng bộ số lượng giỏ, giới hạn tồn và trạng thái khóa | Widget test thêm hàng, hết hàng, tạm ngưng và đơn đang kiểm tra |
| HOME-04 | Chọn khu vực từ API, lưu theo backend/chi nhánh và dùng lại ở checkout | Test khôi phục, đổi vùng, vùng bị gỡ và địa chỉ không khớp |
| HOME-05 | Hiện đơn đang hoạt động và mua lại từ phiên khách hiện có | Test không tự tạo phiên khi xem trang chủ, lỗi lịch sử và không lộ dữ liệu sau xóa phiên |
| HOME-06 | Ưu đãi có điều kiện, CMS đã xuất bản, đích banner được kiểm tra | Test lưu mã và đích không còn khả dụng |
| HOME-07 | Giữ vị trí cuộn, từ khóa tìm kiếm, nội dung đã tải khi lỗi cập nhật | Widget test và kiểm tra bản web |
| HOME-08 | Nhận diện lỗi, đơn chưa rõ kết quả, tạm ngưng nhận đơn và ảnh lỗi | Test các trạng thái và fallback |

## Quy tắc nghiệp vụ

- Khu vực chọn ở trang chủ là lựa chọn phục vụ. Checkout vẫn xác minh địa chỉ và báo giá, thông tin người nhận đã lưu có ưu tiên khi hợp lệ.
- Giá, tồn và điều kiện thanh toán cuối cùng được backend xác nhận. Giá trị giỏ trên trang chủ là tạm tính.
- Chỉ đọc lịch sử khi thiết bị có phiên mua hàng. Phản hồi lịch sử đến sau khi xóa hoặc đổi phiên phải bị bỏ qua.
- Đơn chưa rõ kết quả dùng `PendingOrderCard` và cùng khóa khôi phục hiện có.
- Danh mục lấy đúng ID từ API. Chưa xác định quan hệ cha–con thì giữ điều hướng theo dữ liệu cửa hàng, mọi danh mục vẫn có trong trang danh mục đầy đủ.
- CMS điều khiển các khối có sẵn. Bố cục mặc định ưu tiên danh mục và sản phẩm. Banner quảng bá cần nội dung đã cấu hình và đích còn hợp lệ.
- Ưu đãi được lưu vào giỏ, kết quả áp dụng được xác nhận tại báo giá.

## Kế hoạch

1. Tách trang chủ thành module riêng và hoàn thiện các thành phần mua hàng dùng chung.
2. Nối lựa chọn khu vực, lịch sử và trạng thái vận hành, cập nhật khôi phục checkout.
3. Bổ sung các kiểm thử trong bảng, chạy `flutter analyze`, `flutter test`, build web.
4. Kiểm tra giao diện di động bằng trình duyệt, cập nhật bản preview Expo.

## Kiểm chứng

Đã kiểm chứng ngày 05/12/2026.

- `flutter analyze --no-pub` đạt, không có vấn đề.
- `flutter test --no-pub` đạt 23 bài kiểm thử, bao gồm các ca checkout và khôi phục đơn cũ.
- `flutter build web --no-pub --no-wasm-dry-run --base-href /storefront/` đạt với API HTTPS hiện tại.
- HOME-01 được kiểm tra với 8 lối tắt, khung 390 × 766 tương ứng phần nội dung Expo. Toàn bộ nút thêm đầu tiên nằm phía trên thanh điều hướng.
- HOME-02/03/04 được kiểm tra bằng widget test điều hướng, giới hạn tồn, tạm ngưng nhận đơn, lưu/khôi phục vùng và checkout với địa chỉ đúng/sai vùng.
- HOME-05 được kiểm tra bằng phiên khách mô phỏng có xác thực, bỏ phản hồi lịch sử đến muộn sau khi xóa phiên, đơn đang giao và món mua lại. Lượt xem công khai không tự tạo phiên khách.
- HOME-06 được kiểm tra với lưu mã và banner trỏ đến sản phẩm đã bị gỡ. Khi CMS chỉ cung cấp tiêu đề, banner được thu gọn và đặt sau sản phẩm.
- HOME-07/08 được kiểm tra với lỗi tải lại giữ danh mục, mất danh mục vẫn hiển thị yêu cầu đang chờ, và khung 320 điểm với chữ phóng 200%.
- Kiểm tra trình duyệt với dữ liệu thật trên khung 320/390 và 390 × 766 đạt. Nút mua đầu tiên kết thúc ở tọa độ y=635 trên khung 390 × 766. Đã thao tác thêm giỏ, chọn vùng, đổi tab và kiểm tra bằng ảnh vị trí cuộn được giữ, tìm kiếm cố định.
- Vỏ Expo đạt kiểm tra TypeScript theo cấu hình giới hạn `App.tsx`/`index.ts`. Manifest iOS và bundle đều trả HTTP 200.

Quyết định thiết kế sau kiểm tra màn hình thực tế: đặt các lối tắt danh mục ngay dưới tìm kiếm, đặt thẻ mã ưu đãi sau nhóm sản phẩm để nút mua xuất hiện sớm hơn. Nhãn và ID danh mục tiếp tục theo API của cửa hàng. Quan hệ cha–con cần được công bố từ dữ liệu Admin trước khi gộp danh mục.

Một số URL ảnh từ backend trả HTTP 404 trong lúc kiểm tra. Giao diện sử dụng ảnh thay thế khi tải ảnh thất bại. Cần cập nhật các tệp ảnh tương ứng qua hệ thống quản lý nội dung. Nghiệm thu trực tiếp trên iPhone thật còn cần người dùng xác nhận.

Dữ liệu vận hành trên Supabase chỉ được đọc trong đợt thiết kế này. Các thao tác kiểm tra thêm giỏ và chọn vùng được thực hiện trong bộ nhớ trình duyệt thử nghiệm, không gửi đơn thực.
