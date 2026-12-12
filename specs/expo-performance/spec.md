# Hiệu năng bản Expo — 13/12/2026

## Bối cảnh và bằng chứng
App đang là Flutter Web trong React Native WebView, không phải bản Flutter native iOS. Probe Playwright local, viewport 390x844 DPR3, CPU4x: cold readiness 25.1s, warm 4.7s; warm tải 4.04MB main.dart.js vì no-store. Khi chuyển tab có khoảng khựng vài giây trong mô phỏng. Thay toàn bộ ảnh bằng ảnh 1px không cải thiện nhất quán. Không suy ra FPS iPhone thật từ số đo trình duyệt Windows.

## Phạm vi
Giảm công việc layout/animation của tab ẩn, cải thiện tải/cache ở gateway xem thử và giảm việc xóa cache/tải mới trong shell Expo. Không đổi giỏ hàng, checkout, buyer, quyền truy cập, API, database, giao diện Admin hoặc các thay đổi quốc gia/địa chỉ chưa hoàn tất.

## Tiêu chí
1. Tab chưa mở chưa mount; khi quay lại giữ state/scroll; tab ẩn không tiếp tục animation; không mất draft giỏ/checkout.
2. Bộ kiểm thử layout chứng minh không lặp lại layout nặng của trang ẩn khi chuyển giữa các tab khác. Carousel ngừng autoplay khi tab ẩn và tiếp tục khi quay lại.
3. JS/WASM phục vụ gzip và conditional GET 304; cập nhật file phải invalidation bằng ETag mới. HTML/bootstrap tiếp tục kiểm tra phiên bản, API không cache.
4. WebView không xóa toàn bộ Cache Storage của cùng origin mỗi lần mở; URL build ổn định, thử lại vẫn được. Metro xem thử chạy non-dev/minified sau khi cấu hình đã kiểm chứng.
5. Đo lại cùng probe và báo cả giới hạn nếu jank giả lập chưa giảm, không tuyên bố iPhone mượt khi chưa nghiệm thu thiết bị.

## Kế hoạch
Đo baseline → test layout/state/autoplay và cache → sửa từng điểm → tests/analyze/build → cập nhật runtime hiện tại, giữ cổng và QR → đo đối chiếu → commit/push codex phần đã nghiệm thu. Không triển khai Vercel vì đây là tối ưu bản Expo.

## Bổ sung đã kiểm chứng
- Danh mục mobile thường dựng lưới theo SliverList thay vì dựng toàn bộ ProductGrid trong một box. Vẫn dùng cùng ProductTile và cùng hàng IntrinsicHeight, giữ alignment/giá/hành vi mua.
- Không áp dụng cap devicePixelRatio vì phép thử không cải thiện đủ nhất quán; giữ chất lượng ảnh/chữ.

