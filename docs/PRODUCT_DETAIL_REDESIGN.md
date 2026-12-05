# Thiết kế lại Chi tiết sản phẩm Flutter

Trạng thái: được người dùng chốt triển khai và đã hoàn thiện phần App ngày 05/12/2026. Phạm vi là Chi tiết sản phẩm, theo ý định chính trong yêu cầu; từ “trang chủ” được hiểu là nhầm tên màn hình. Quy trình SDD và frontend-design được áp dụng. Giữ cấu trúc và màu của Home/Danh mục vừa hoàn thiện. Các hạng mục gallery/biến thể/aggregate đánh giá chỉ kích hoạt khi có hợp đồng dữ liệu phù hợp.

## 1. Hiện trạng trước khi triển khai

- Nhánh `codex`, Flutter `ProductPage` trong `flutter_app/lib/catalog.dart`, dữ liệu qua `/api/v1/catalog` và `/api/v1/products/:id/reviews`. Build hiện tại được kiểm tra qua preview localhost, API thật chỉ GET, chặn mọi API ghi. Không tạo đơn thử.
- Đã có ảnh, yêu thích, tên, nguồn gốc/quy cách, giá/giá cũ, tồn, mô tả, đánh giá và thanh Thêm vào giỏ/Mua ngay cố định.
- Ảnh hiện bị crop theo khung ngang 1.35, chưa có phóng to. Các phần đều nằm trong khung viền tương tự nhau, thông tin quan trọng chưa có phân cấp rõ.
- Thêm vào giỏ tăng đúng một đơn vị; Mua ngay lại mở một sheet chọn số lượng. Chưa có lựa chọn số lượng thống nhất trên trang, chưa có nút giỏ và số lượng đã có ngay trên trang.
- `canAdd` chưa kiểm tra `acceptingOrders`; `Shop.setQuantity()` có thể bỏ qua tăng số lượng khi cửa hàng tạm ngưng, nhưng handler vẫn hiện “Đã thêm vào giỏ”. Đây là lỗi phải xử lý khi triển khai, không chỉ đổi giao diện.
- Sheet Mua ngay dùng snapshot giá/tồn lúc mở, chưa nghe thay đổi catalog. Đánh giá có lỗi/rỗng/loading nhưng thiếu hành động tải lại sau lỗi.
- API hiện có 14 sản phẩm. Sản phẩm đã kiểm tra có một `image_url`, `brand` trống, `origin` là “Bếp Konni”, `storage_mode` là `ambient`. Không thể coi trường origin luôn là quốc gia xuất xứ.
- Catalog trả `rating_avg` nhưng API đánh giá sản phẩm đã kiểm tra trả mảng rỗng, chưa có aggregate count/source để giải thích điểm. Chưa đủ căn cứ trình bày một tổng hợp đánh giá đã xác minh.
- Các trường brand/storage hiện có trong JSON nhưng chưa được model Product ánh xạ. Dữ liệu gallery, nhãn biến thể và aggregate đánh giá cần xác nhận thêm.
- `docs/ARCHITECTURE.md` và `docs/STOREFRONT_JOURNEYS.md` đang mô tả bản React/đơn local cũ. Tài liệu này dựa trên mã Flutter đang chạy, không lấy hành vi đơn thử cũ làm yêu cầu.

## 2. Mục tiêu và nguyên tắc

Khách nhanh chóng biết đang mua gì, quy cách nào, giá bao nhiêu và có thể mua bao nhiêu. Khi bấm mua, phải nhận kết quả rõ ràng, giữ giỏ và ngữ cảnh quay lại. Không thêm bước lựa chọn lặp, không thay đổi hợp đồng đặt đơn chống trùng.

- Nền #FFFDFB, bề mặt trắng #FFFFFF, vùng chọn #F8E8EB, nhấn #C8102E, chữ #2D2528 và chữ phụ #76666C.
- Phông hệ thống theo thiết bị. Tên 20–22, giá 24–26, nội dung 14–15, nhãn 12–13. Giá và nút mua dùng màu đỏ; mô tả dùng chữ tối. Hạn chế icon vào quay lại, giỏ, yêu thích và tăng/giảm.
- Căn trái nội dung; lề 16, khoảng phần 16–24, khoảng liên quan 6–10. Ảnh là trọng tâm thị giác. Giảm các khung viền lồng nhau, dùng khoảng trắng và đường phân cách nhẹ.
- Nút thao tác tối thiểu 44 px, dùng mật độ thống nhất. Chữ 200% được cuộn và xuống dòng; thanh mua không bị tràn hoặc che bởi safe area/keyboard.

## 3. Bố cục đề xuất

```text
Quay lại      Chi tiết sản phẩm       Giỏ [3]
Ảnh sản phẩm đầy đủ, chạm để phóng to
Tên sản phẩm                         Yêu thích
Quy cách / nguồn gốc
Giá bán     Giá cũ gạch ngang     Giảm % (nếu có)
Trạng thái còn hàng

Số lượng                              − 1 +
Đã có 2 trong giỏ (nếu có)
Tiền hàng cho lựa chọn hiện tại

Giao đến khu vực đã chọn / Chọn khu vực
Phí và khung giờ xác nhận ở bước đặt hàng

Thông tin sản phẩm / Xem thêm
Nguồn gốc • thương hiệu • bảo quản (có dữ liệu)
Đánh giá thật / rỗng / tải lại
Cùng danh mục (nếu có sản phẩm phù hợp)

Thanh cố định:  Thêm vào giỏ | Mua ngay
```

### Ảnh và thông tin chính

- Khung ảnh ưu tiên 1:1 trên điện thoại, ảnh được hiển thị đầy đủ bằng contain trên bề mặt trung tính; không crop mất bao bì hoặc phần sản phẩm. Màn thấp/ngang giới hạn chiều cao hợp lý để nội dung và hành động tiếp cận được.
- Chạm ảnh mở overlay hỗ trợ kéo/phóng to, đóng được bằng nút và Back. Lỗi ảnh có fallback cùng kích thước, không nhảy layout.
- Một ảnh thì hiển thị một ảnh. Chỉ có carousel/chỉ số ảnh khi API có gallery thật; không tạo chấm trang, ảnh lặp hoặc video giả.
- Tên đầy đủ ở chi tiết, không cắt giống lưới. Quy cách gắn gần tên và giá, không dùng “phần” cho mọi loại hàng khi API đã có đơn vị rõ.
- Giá cũ và phần trăm chỉ hiện nếu giá cũ hợp lệ và lớn hơn giá bán. Tính và làm tròn thống nhất với lưới. Không hiển thị “tổng thanh toán” cho riêng tiền sản phẩm.
- Hiện “Còn hàng”, “Chỉ còn N [đơn vị]” khi số lượng thấp và có căn cứ, “Hết hàng” hoặc “Ngừng bán”. Không dựng khan hiếm hay số người đang xem.

### Số lượng và thanh mua

- Đề xuất chọn số lượng ngay trên trang, khởi đầu 1. Hai hành động dùng cùng lựa chọn, bỏ sheet hỏi số lượng lần thứ hai trong trường hợp SKU không có biến thể.
- Lựa chọn trên trang là nháp. Tăng/giảm nháp chưa sửa giỏ, chưa giữ tồn và chưa tạo đơn.
- Thêm vào giỏ cộng số lượng đã chọn vào lượng hiện có. Hiển thị riêng lượng đã có để khách không nhầm nháp với giỏ. Kiểm tra `existingCartQty + selectedQty <= currentStock`.
- Mua ngay chỉ mua số lượng nháp của SKU này; không cộng dồn theo lượng giỏ, không xóa giỏ, giữ cả dòng cùng SKU đã có. Giới hạn số lượng cho Mua ngay theo tồn hiện tại, vì giỏ chưa phải giữ hàng.
- Nếu số lượng nháp vượt phần còn có thể thêm vào giỏ nhưng vẫn hợp lệ để Mua ngay, giải thích rõ lượng có thể thêm và khóa riêng nút thêm. Không âm thầm giảm lựa chọn.
- Thêm thành công: cập nhật badge giỏ và phản hồi gọn gần thanh mua, có “Xem giỏ”. Phản hồi không đẩy vị trí nút, không che tiêu đề hoặc vùng thao tác. Giữ khách ở trang để tiếp tục xem.
- Mua ngay mở checkout với đúng SKU/số lượng hiện tại. Đây là bước kiểm tra phí và xác nhận, chưa phải đã đặt đơn. API quote/order và cơ chế cùng idempotency key hiện tại được giữ.
- Nút giỏ mở giỏ thật; quay lại giữ số lượng nháp và vị trí trang. Back về Danh mục giữ nhóm, lọc, sắp xếp và cuộn đã có.

### Giao hàng, mô tả và đánh giá

- Dùng khu vực khách đã chọn ở Home/checkout. Không yêu cầu điền lại người nhận tại Chi tiết sản phẩm.
- Khi chưa biết địa chỉ và toàn bộ giỏ, thông báo phí/khung giờ được xác nhận tại checkout. Chỉ hiện mức phí/ngưỡng freeship nếu đúng cấu hình của khu vực, không hứa ngày/giờ hay giá cuối khi chưa có quote.
- Mô tả ngắn đọc được ngay; nội dung dài có Xem thêm/Thu gọn và giữ vị trí hợp lý khi đóng. Bảng thuộc tính chỉ hiện trường có dữ liệu. Bảo quản phải theo enum/hướng dẫn hợp lệ của backend, không tự dựng nhiệt độ, dinh dưỡng, dị ứng hay cam kết nguồn gốc.
- Trạng thái đánh giá gồm đang tải, có dữ liệu, rỗng và lỗi có Thử lại. Không diễn giải lỗi mạng thành chưa có đánh giá. Tổng hợp sao/số lượt cần dữ liệu aggregate nhất quán; chưa có thì hiển thị danh sách thật và trạng thái rỗng đúng.
- Cùng danh mục lấy tối đa 4 SKU khác, cùng chi nhánh, đang bán và có tồn. Tái sử dụng lưới đã căn đều; không đặt tên “Khách cũng mua” hay “Bán chạy” khi chưa có dữ liệu chứng minh. Không có gợi ý thì ẩn cả khối.

## 4. Tình huống và cách xử lý

| Tình huống | Kết quả cần đạt |
|---|---|
| Mở từ Home/Danh mục/Tìm kiếm/Yêu thích | Cùng một giao diện, nguồn dữ liệu và luật mua; Back đúng ngữ cảnh |
| Đổi số lượng rồi quay lại | Không tự thêm giỏ; giữ nháp khi trang còn trong navigation stack |
| Giỏ đã có SKU | Hiện lượng đã có; thêm là cộng thêm, Mua ngay là lựa chọn riêng |
| Bấm Thêm hai lần nhanh | Chặn tái nhập trong một thao tác đang lưu; cập nhật từ lượng hiện tại, không ghi đè theo snapshot cũ |
| Lưu giỏ trên thiết bị lỗi | Giữ lựa chọn, phản hồi đúng trạng thái lưu; không thông báo đã lưu bền vững khi chưa thành công. Không để bấm Thử lại cộng thêm lần nữa |
| Giá đổi khi đang xem | Cập nhật giá và tiền hàng; yêu cầu khách xem lại trước tiếp tục, không giữ giá cũ trong sheet/nháp |
| Tồn giảm dưới nháp | Hiển thị tồn mới và yêu cầu điều chỉnh; không âm thầm đổi số lượng hoặc vượt tồn |
| Sản phẩm hết hàng/ngừng bán | Khóa mua, giải thích, vẫn xem được thông tin đang có; gợi ý cùng nhóm nếu phù hợp |
| Cửa hàng tạm ngưng | Cả hai nút mua khóa cùng lý do, không toast thêm thành công khi giỏ không đổi |
| Có yêu cầu đặt đơn đang kiểm tra | Hiện hành động khôi phục sẵn có, chặn thay đổi giỏ/mua mới; không yêu cầu đặt đơn mới |
| Catalog refresh lỗi | Giữ thông tin đang xem, báo chưa xác nhận cập nhật và cho tải lại. Checkout chỉ tiếp tục khi quote mới hợp lệ |
| Đánh giá lỗi hoặc chậm | Không khóa mua; có tải lại, không gộp với trạng thái rỗng |
| Ảnh lỗi, mô tả/brand trống | Giữ khung ảnh, fallback và bỏ trường rỗng; không bịa nội dung |
| Chuyển chi nhánh khi trang đang mở | Kiểm tra SKU theo chi nhánh mới, đánh giá lại giá/tồn/giỏ; không mua bằng snapshot chi nhánh cũ |
| App background/resume | Nối refresh hiện có và revalidate mua; không xóa nháp hoặc tự mở checkout |
| Mất phản hồi sau khi xác nhận đơn | Checkout giữ trạng thái Đang kiểm tra và khôi phục cùng request key hiện tại; không đổi thuật toán khi thiết kế lại |

## 5. Phân chia dữ liệu và phạm vi

| Làm được bằng app hiện tại | Cần hợp đồng dữ liệu/nguồn bổ sung |
|---|---|
| Bố cục, phóng to ảnh đơn, giá/quy cách, chọn số lượng, phản hồi thêm giỏ | Gallery nhiều ảnh và thứ tự ảnh |
| Badge và điều hướng giỏ, giữ nháp/quay lại | Biến thể và nhãn lựa chọn có dữ liệu đúng |
| Dùng khu vực đã lưu và quote ở checkout | Điểm trung bình + tổng số lượt và quy tắc xuất bản đánh giá nhất quán |
| Gợi ý cùng category, dữ liệu giá/tồn hiện có | Hạn dùng/bảo quản/dinh dưỡng hoặc dị ứng chi tiết nếu chưa có trong catalog |
| Map trường brand/storage hợp lệ đã có trong JSON, bỏ khi trống | Khuyến nghị theo lịch sử mua, số đã bán hoặc khả năng giao theo địa chỉ nếu cần hiển thị |

Không mở rộng luồng nhận/thanh toán tại quầy, thiếu món hoặc thực cân đã được người dùng bỏ khỏi checkout. Không yêu cầu đăng nhập để xem hoặc tự giả lập tài khoản Zalo. Backend là nguồn xác định quote và tạo đơn, không tạo API/dữ liệu mô phỏng để lấp giao diện.

## 6. Thứ tự triển khai đề xuất

1. P0: đặc tả lựa chọn số lượng/giỏ và cổng kiểm tra mua, sửa false-success khi cửa hàng ngưng, luồng nháp/Mua ngay, chống bấm lặp và snapshot cũ. Điều kiện đạt: kiểm thử các ca nghiệp vụ trước đổi UI.
2. P0: tái cấu trúc phần ảnh, thông tin chính, số lượng và thanh mua 44 px/safe area. Điều kiện đạt: thao tác từ cả bốn nguồn vào trang và checkout hiện có.
3. P1: phóng to ảnh, mô tả mở rộng, retry đánh giá, khu vực nhận, gợi ý cùng nhóm. Dùng dữ liệu thật, không hiện khối chưa đủ dữ liệu.
4. P1: kiểm tra 320/390 px, chữ 200%, ảnh lỗi/thiếu trường, paused/stock/pending/refresh/concurrent. Chạy Flutter analyze/test/build, duyệt browser chỉ đọc API và nghiệm thu iPhone.
5. Cập nhật bản Flutter qua entry Expo hiện tại, giữ Metro 8082 và origin khi còn hoạt động; xác minh hash và redirect. Commit/push đúng codex sau kiểm chứng. Gallery/variants/aggregate chờ thống nhất API và Admin.

## 7. Tiêu chí nghiệm thu

- Màn hình đầu cho biết tên, quy cách, giá và trạng thái; thanh mua luôn truy cập được. Nội dung dài có thể cuộn, không tràn ở 320 px/chữ 200%.
- Nút cùng hàng bằng chiều cao, kể cả đổi sang trạng thái số lượng hoặc thông báo. Dùng bài học kiểm thử geometry từ lưới sản phẩm.
- Khách chọn số lượng một lần, Add/Mua ngay dùng đúng quy tắc riêng và không làm mất giỏ/draft. Bấm lặp, paused, thay đổi tồn và snapshot cũ đều có bài test.
- Thêm chỉ thông báo thành công khi thao tác thực sự đạt; lỗi lưu có thông điệp và retry không cộng trùng.
- Zoom đóng/mở và Back giữ vị trí. Giỏ thật mở được, Back quay về đúng ngữ cảnh.
- Giá/ảnh/rating/cam kết giao hàng có nguồn; lỗi đánh giá không chặn mua. Không có số bán, biến thể, gallery hoặc sao tự dựng.
- Giữ toàn bộ kiểm thử đặt đơn chống trùng/khôi phục và các bài đã có. Không tạo đơn thật để kiểm thử giao diện.

## Tham khảo

- [Baymard: ảnh sản phẩm và khả năng phóng to](https://baymard.com/research-articles/ensure-sufficient-image-resolution-and-zoom).
- [Baymard: các nhóm vấn đề của trang sản phẩm](https://baymard.com/research/product-page).

Các quyết định bố cục, luồng và ưu tiên trên là đề xuất cụ thể cho KONNI MART dựa trên mã và dữ liệu đã kiểm tra, không phải toàn bộ ví dụ trong nguồn tham khảo đều trở thành yêu cầu.

## 8. Triển khai và bằng chứng nghiệm thu

| Phạm vi | Mã nguồn | Kiểm chứng |
|---|---|---|
| Ảnh đầy đủ, zoom, tên/giá, quantity nháp, thanh mua an toàn | `flutter_app/lib/product_detail.dart` | Widget test và duyệt browser 390/320 px; zoom/Back, hai nút bằng nhau 48 px |
| Điều hướng giỏ thật và quay lại giữ lựa chọn | `flutter_app/lib/cart.dart`, `main.dart` | CartPage được tách để tái sử dụng; test mở CartRoute và Back; browser cùng giỏ 2 sản phẩm |
| Tái kiểm tra giá/tồn/chi nhánh, mua ngay giữ giỏ | `product_detail.dart`, `shop.dart` | Test nháp/chọn một lần, giá/quy cách đổi cần xác nhận, tồn giảm không tự hạ, nhận diện chi nhánh mới, hết phần có thể thêm vẫn mua ngay được |
| Chống thêm lặp, lưu lỗi và thứ tự ghi giỏ | `shop.dart` | `addToCart` kiểm tra điều kiện và trả kết quả lưu; hàng đợi ghi tuần tự khởi tạo lười; test lỗi false/ghi chậm/thử lưu không cộng thêm/2 lần bấm |
| Đánh giá độc lập với mua, retry và mô tả dài | `product_detail.dart` | Lỗi review được biểu diễn thành trạng thái để Future hoàn tất trước khi phần cuộn dựng cũng được xử lý; test retry, rỗng và mua vẫn khả dụng |
| Dữ liệu thật về thương hiệu/bảo quản, khu vực đã lưu | `api.dart`, `home.dart` | Model map trường có sẵn, nhãn bảo quản theo enum schema; HomeDeliveryArea tái sử dụng với tùy chọn padding, không điền lại người nhận |
| Không ảnh hưởng Home/Danh mục/checkout cũ | Các thành phần dùng chung | Toàn bộ bộ kiểm thử Flutter đạt; các kiểm thử quote, idempotency và khôi phục đơn hiện có giữ nguyên |

Kết quả các lệnh chạy:

- `flutter analyze --no-pub`: đạt, không có lỗi/cảnh báo.
- `flutter test --no-pub --reporter expanded`: **61/61 đạt**, gồm 18 bài mới và 43 bài hồi quy đã có.
- `flutter build web --no-pub --no-wasm-dry-run --base-href /storefront/ --dart-define=KONNI_API_BASE_URL=https://konni-mart-admin.vercel.app`: đạt.
- Browser với API công khai thật: ảnh/zoom, quantity 2, thêm giỏ, giỏ/Back, Mua ngay đến checkout và Back đều đạt. API ghi bị chặn, không có yêu cầu ghi nào phát sinh. Không đặt đơn thật.
- Bố cục 390/320 px không có lỗi RenderFlex/overflow/JS. Widget test chữ 200% ở 320 px đạt, thanh mua bằng chiều cao, quantity thao tác được.
- Manifest iOS của Expo trả 200; bundle dùng đúng HTTPS mới và SHA256 JS đang phục vụ khớp build. Revision nghiệm thu `c9e656805d03`.

Phạm vi chưa kiểm chứng: iPhone vật lý và đặt đơn thực tế trên database thử tách biệt. Không thay đổi giao diện Admin, backend, database hay hợp đồng API đặt đơn trong đợt này.

## 9. Kết nối Expo trong phiên nghiệm thu

Địa chỉ LAN của máy thay đổi từ `192.168.1.8` sang `192.168.1.15`. Hostname quick tunnel cũ trả NXDOMAIN qua DNS công khai, nên không thể giữ nguyên liên kết Expo cũ chỉ bằng Reload.

- Giữ cùng dự án Expo và cổng **8082**, địa chỉ hiện tại `exp://192.168.1.15:8082`.
- WebView trỏ `https://flag-backed-significant-meal.trycloudflare.com/storefront/`. Entry này tự chuyển đến revision mới, lần cập nhật sau cùng IP/tunnel chỉ cần Reload.
- Origin HTTPS thử thay đổi. Bộ nhớ WebView/giỏ/phiên ở origin cũ không tự chuyển sang origin mới; không xóa hay đọc xuất thông tin ở origin cũ. Dữ liệu API cửa hàng tiếp tục dùng cùng backend.
- Phiên thử phụ thuộc IP/tunnel còn hoạt động. Nên dùng hostname HTTPS cố định cho các lần nghiệm thu dài hạn.
