# Đặc tả hoàn thiện giao diện Mini App

Ngày rà soát: 07/12/2026. Phạm vi: Flutter trong `flutter_app/`, API đối chiếu tại `admin/server/`. Đây là rà soát mã nguồn và đặc tả công việc tiếp theo, chưa phải đợt triển khai lại toàn bộ UI hay nghiệm thu iPhone.

## Mục tiêu

Khách của KONNI MART tìm đúng hàng Nhật/mẹ & bé, mua đúng SKU/quy cách, xác nhận đúng tiền và theo dõi được kết quả. Tên hiển thị chỉ KONNI MART; địa chỉ và phí/vùng do Admin cấu hình. Giữ phông hệ thống, màu thương hiệu đã có, ít icon và không tự tạo sản phẩm/đánh giá/ưu đãi.

## Hiện trạng có bằng chứng trong mã

| Màn hình | Đã có | Cần hoàn thiện | Ưu tiên |
|---|---|---|---|
| Trang chủ | CMS, nhóm hàng, vùng giao, đơn đang xử lý, sản phẩm mua lại, refresh định kỳ (`home.dart`, `main.dart`) | Nghiệm thu bố cục khi có hàng thật, tiêu đề dài, banner lỗi; trạng thái cập nhật rõ | P2 |
| Danh mục/bộ lọc | Chọn nhóm, lọc giá/tồn/ưu đãi, sắp xếp, giữ vị trí (`catalog_page.dart`, `catalog_state.dart`) | Bộ lọc thương hiệu, size/giai đoạn phải dựa trường API thật; dọn chữ 'món' còn sót | P2 |
| Tìm kiếm | Gợi ý API có chờ 220ms, tìm không dấu, mở chi tiết (`catalog.dart`) | Local hiện chỉ tìm tên/xuất xứ dù ô tìm mời nhập thương hiệu/quy cách; thiếu phân biệt API lỗi và không tìm thấy; gợi ý và kết quả phải thống nhất | P0 |
| Chi tiết sản phẩm | Ảnh phóng to, giá/quy cách, lượng chọn, thêm giỏ, mua ngay, đánh giá và retry (`product_detail.dart`) | Model chưa map nhóm biến thể/gallery; chưa có bộ chọn size/số sữa. Cần hợp đồng SKU thật trước, không giả chip lựa chọn | P1 |
| Giỏ hàng | Chọn từng SKU, số lượng/tồn, hàng không bán, tổng theo lựa chọn, khóa pending (`cart.dart`) | Thông báo rõ hàng đổi giá/quy cách so với lúc thêm; kiểm tra nhãn dài, sửa/xóa và khôi phục nếu thiết kế thêm | P1 |
| Checkout/người nhận | Thẻ người nhận, sửa/lưu, xác minh địa chỉ, quote, khung giờ, ghi chú/mã thu gọn (`checkout.dart`) | Tinh chỉnh phân cấp và lỗi tại trường, tổng tiền cố định không che bàn phím; phân biệt vùng không phục vụ, hết chỗ, thiếu config, mạng lỗi | P0 |
| Kết quả đặt đơn | Màn `OrderReceiptPage`, mã đơn, theo dõi; `PendingOrderCard` riêng (`orders.dart`) | Làm rõ 'cửa hàng đã nhận yêu cầu' khác 'đã xác nhận nhận soạn'; lỗi/mất mạng không hiện thành công giả; CTA theo dõi/mua tiếp | P0 |
| Danh sách đơn | Lọc trạng thái, thẻ đơn, refresh, rỗng/lỗi (`orders.dart`) | Nghiệm thu ảnh/tên/quy cách, đồng bộ trạng thái/tổng và tìm lại đơn; không trộn phiên/người nhận | P1 |
| Chi tiết/theo dõi đơn | Timeline, giao vận, thông tin nhận, tiền, hủy/mua lại, support (`orders.dart`) | Nhóm trạng thái thành tiến trình dễ hiểu, một CTA chính theo tình huống; làm rõ tiền đã trả/còn phải trả/cần hoàn | P0 |
| Hủy đơn | Form lý do, API, trạng thái chờ xét (`orders.dart`) | Xác nhận hệ quả, giữ lý do khi lỗi, hết quyền hủy khi đơn đổi trạng thái, tránh bấm lặp; chờ duyệt không coi đã hủy | P0 |
| Mua lại | API preview, dòng còn hàng, xác nhận thêm (`orders.dart`) | Thay dialog dài bằng sheet/trang có bảng thay đổi giá, lượng, hàng không bán; đúng SKU và không tự đổi size/số sữa | P1 |
| Hỗ trợ/đổi trả | Gửi phiếu, trả từng dòng qua dialog, xem trạng thái cơ bản (`orders.dart`) | Thiếu giao diện chứng cứ ảnh, chi tiết tiến độ và phản hồi; lý do thiếu trọng lượng cần theo loại hàng. Backend upload/quyền/chứng cứ phải chốt trước | P1 |
| Đánh giá | Xem và gửi sao/bình luận (`product_detail.dart`, `orders.dart`) | Form dễ dùng, lỗi tại trường, pending chống gửi lặp; chỉ hiện khả năng theo API, không rating giả | P2 |
| Yêu thích | Danh sách SKU đã lưu và xem chi tiết (`catalog.dart`) | Hàng đã gỡ, lỗi lưu, rỗng có CTA; card nhất quán với Danh mục | P2 |
| Tài khoản/tra cứu | Khách theo phiên, yêu thích, tra cứu đơn, hỗ trợ, xóa dữ liệu (`main.dart`) | Bố cục rõ, trạng thái tra cứu đang gửi/lỗi; quản lý người nhận ngoài checkout; chưa có UI định danh/điểm | P1 |
| Địa chỉ đã lưu | Một người nhận trong secure storage từ Checkout | Chưa có sổ nhiều địa chỉ CRUD/mặc định. Cần chốt lưu local/account, riêng tư và API trước khi xây | P2 |
| Chính sách/cửa hàng | Địa chỉ/phone từ catalog, policy dạng expansion/text (`main.dart`) | Lỗi chưa có retry; nội dung markdown đang hiển thị text thô; trang đọc dễ quét, ngày hiệu lực, liên hệ thao tác được khi nền tảng hỗ trợ | P1 |

## Ranh giới API và bảo mật trước khi bật UI mới

- `admin/server/storefront.mjs` tại route `/auth/zalo-verify` hiện lấy `zaloUserId`/`zaloAccessToken` hoặc chuỗi dự phòng từ request rồi gắn customer, chưa có xác minh server với Zalo. Không đưa nút liên kết tài khoản/điểm ra bán thật trước khi sửa và test quyền sở hữu. Đây là nhận xét mã local, không khẳng định đã kiểm thử tấn công bản triển khai.
- `Product` Flutter trong `api.dart` chưa chứa biến thể/gallery đầy đủ. Không tự suy size/giai đoạn từ tên hay cho thay SKU không tồn tại.
- Ảnh chứng cứ, lịch sử hội thoại, nhiều địa chỉ, thông báo tài khoản chưa được xác minh hợp đồng end-to-end. Ghi backlog có phụ thuộc, không dựng nút không hoạt động.
- Không đưa lại Thanh toán/nhận tại quầy hoặc tùy chọn thiếu món/thực cân vào checkout. Đơn lịch sử nếu có dữ liệu loại cũ vẫn phải đọc được.
- Rà soát an toàn tra cứu/claim/phiên trước khi mở lịch sử giữa các thiết bị; số điện thoại người nhận không tự trở thành chủ tài khoản.

## Tiêu chí nghiệm thu dùng chung

1. Mọi màn hình có loading, dữ liệu, rỗng, lỗi và retry phù hợp; mất mạng không tự coi hàng đã hết hoặc thao tác đã thành công.
2. 320/390/430px, chữ 200%, safe area, bàn phím, Back; vùng chạm tối thiểu 44px, CTA không che nội dung, nhãn truy cập đọc được.
3. Một hành động chính theo trạng thái; phản hồi tại nơi thao tác, thông báo không đè nút đóng/đặt hàng.
4. Dữ liệu lấy cùng API/Admin; đổi branch/giá/tồn/vùng/slot hoặc hết phiên phải tái kiểm tra. Không xóa nháp khi lỗi; không lộ token/PII.
5. Gửi đơn lặp/mất phản hồi khôi phục cùng key và mã đơn; không phát sinh giữ tồn hai lần. Chờ khách hay chờ duyệt không được coi là đồng ý.
6. Quy cách/size/giai đoạn giữ nhất quán từ tìm kiếm đến đơn và mua lại; chỉ hiện biến thể được backend công bố.
7. Test tích hợp mô phỏng trạng thái lỗi/đổi đồng thời; browser đọc API thật chỉ GET; ghi đơn trên staging được xác minh tách biệt. Không dùng đơn bán thật cho QA.

## Nghiệm thu riêng đợt đầu

SEARCH-01: tìm tên, thương hiệu, quy cách không dấu cùng kết quả giữa gợi ý/kết quả. SEARCH-02: chậm, lỗi, nhập nhanh và response cũ không làm sai truy vấn. SEARCH-03: từ chi tiết Back giữ tìm kiếm; chọn hàng mở đúng SKU. CHECKOUT-01: lỗi địa chỉ/vùng/slot rõ và giữ form. RECEIPT-01: phản hồi chắc chắn mới hiện mã đơn; chưa chắc phải hiện đang kiểm tra. ORDER-01: trạng thái đổi giữa lúc mở và hủy/nhận được cập nhật, có hành động tiếp theo.

## Bổ sung v2: đặc tả theo hành vi và trạng thái

[Luồng xuyên suốt và ma trận tình huống](journeys-v2.md) mở rộng bản rà màn hình này. Thứ tự P0 mới ưu tiên tính đúng của kết quả đặt đơn, bảo toàn intent/ownership và lỗi lưu máy trước thay đổi hình thức. Các mục trong ma trận là yêu cầu đề xuất, không phải bằng chứng đã triển khai.
