# Căn đều thẻ sản phẩm Flutter

## Kết quả cần đạt

Phạm vi gồm lưới dùng chung ở Trang chủ, Danh mục và Yêu thích. Trong mỗi hàng, ảnh có cùng tỷ lệ, tên dành hai dòng theo cỡ chữ thực tế, đơn vị một dòng, giá bán cùng vị trí và cụm thêm/tăng giảm nằm cùng đáy. Hàng chưa đủ số lượng cột giữ chiều rộng thẻ. Không thay đổi dữ liệu, giá hay nghiệp vụ giỏ/đặt đơn.

Tên dài được rút gọn sau hai dòng, chi tiết giữ tên đầy đủ. Không có giá cũ thì giữ khoảng trống tương ứng. Không có đơn vị vẫn giữ vị trí giá. Cảnh báo tồn nằm trên ảnh, không làm thay đổi chiều cao thẻ hoặc đẩy nút người dùng đang thao tác. Một hàng được đo theo nội dung cao nhất để không cắt tên hoặc cỡ chữ lớn. Hai cột trên điện thoại, ba/bốn trên màn lớn, một cột khi điện thoại dùng chữ 200%.

## Tái hiện và nguyên nhân

`flutter test --no-pub test/product_grid_test.dart --reporter expanded` trước sửa thất bại với hai thẻ cao **261 và 297 px**, lệch **36 px**. Lưới Wrap cho từng thẻ tự quyết định chiều cao. Tên một/hai dòng, giá cũ có/không và kích thước control tạo ra các độ lệch độc lập.

Browser thực còn đo được nút thêm giỏ **36 px** cạnh nút tăng giảm **44 px** do mật độ mặc định trên desktop. Bài `Desktop density` đã tái hiện chính xác chênh lệch 8 px trước khi sửa. Nút thêm giỏ dùng `VisualDensity.standard` để giữ 44 px trên các nền tảng.

## Triển khai và nghiệm thu

1. Đổi lưới sang từng hàng đo theo nội dung và kéo thẻ bằng nhau. Dành khoảng tên/đơn vị/giá cũ, căn cụm thao tác cuối thẻ.
2. Đặt cảnh báo tồn trong vùng ảnh, thống nhất nút tăng/giảm 44 px. Giữ khóa mua hàng và giới hạn tồn.
3. Kiểm thử hình học, thiếu đơn vị, hết hàng, giá khuyến mại, đổi quantity/đạt tồn, màn 320/390/720/1000 và chữ 200%. Chạy toàn bộ hồi quy Flutter.
4. Build, xem lại trên preview API chỉ đọc và cập nhật server Flutter. Giữ Metro/tunnel/địa chỉ Expo hiện tại, người dùng Reload.

## Kết quả kiểm chứng ngày 05/12/2026

- `flutter test --no-pub --reporter expanded` đạt **43/43**, gồm 8 bài đo hình học mới và 35 bài hồi quy. Các bài cũ vẫn giữ nguyên tiêu chí, gồm nút mua trên màn hình đầu và tăng/giảm sau khi đạt tồn.
- `flutter analyze --no-pub` đạt, không có lỗi.
- Các kiểm thử hình học sai lệch cho phép 0,5 px, bao gồm giá/nút cùng hàng, tất cả thẻ ban đầu, khoảng cách hàng 10 px, thêm giỏ/số lượng/đạt tồn, đơn vị trống, hết hàng, 320/390/720/1000 px và chữ 200%.

- `flutter build web --no-pub --no-wasm-dry-run --base-href /storefront/ --dart-define=KONNI_API_BASE_URL=https://konni-mart-admin.vercel.app` đạt.
- Preview thật 390/320 px đạt. Hai nút thêm giỏ ở Danh mục cùng y=465 px; sau khi thêm, nút tăng và nút thêm còn lại đều y=465 px, cao **44 px**. Nút mua đầu tiên trên Home kết thúc tại y=648 px, phía trên thanh điều hướng.
- SHA256 JS đang phục vụ khớp build mới, entry cũ chuyển đúng revision `3454b7ddc4b7`, Expo giữ `exp://192.168.1.8:8082`. Metro và tunnel giữ nguyên. API ghi bị chặn trong browser QA, không phát sinh đơn thử.
- Đã xem ảnh thực tế sau build và kiểm tra không có RenderFlex overflow. Chưa nghiệm thu iPhone vật lý.
