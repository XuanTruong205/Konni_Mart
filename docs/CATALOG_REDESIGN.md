# Danh mục Flutter và cập nhật Expo

## Phạm vi đã chốt ngày 05/12/2026

Khách mua hàng tìm nhóm và sản phẩm, lọc, sắp xếp, thêm giỏ và quay lại vị trí đang xem. Dùng danh mục/sản phẩm từ API hiện có, không tạo cây nhóm hoặc số bán giả. Admin/backend giữ nguyên. Expo giữ `exp://192.168.1.8:8082`, cùng phiên và origin HTTPS.

## Thiết kế và quy tắc

- Nền #FFFDFB, bề mặt trắng, nền chọn #F8E8EB, nhấn #C8102E. Chữ hệ thống theo thiết bị, nhãn 13–15, tiêu đề 20, giá 17. Icon chỉ cho tìm, lọc, trạng thái chọn và thao tác.
- Tìm toàn bộ sản phẩm, nhóm hiện tại và số kết quả, nút sắp xếp + lọc luôn nhìn thấy. Hai cột sản phẩm, một cột khi chữ lớn. Dùng thẻ sản phẩm/giỏ hiện có.
- Chọn nhóm bằng ảnh và số sản phẩm trong sheet. Ẩn nhóm rỗng, giữ nhóm có hàng hết tồn. Không suy diễn quan hệ cha/con chưa có trong API.
- Bộ lọc còn hàng, giảm giá thật, giá min/max theo VND. AND giữa các điều kiện. Thay đổi trong sheet chỉ áp dụng khi bấm Xem N sản phẩm. Đóng sheet bỏ nháp. Giá 0–1 tỷ, min <= max, chặn sai trước áp dụng.
- Sắp xếp theo thứ tự cửa hàng, giá tăng/giảm, tên A–Z bỏ dấu. Bằng nhau giữ thứ tự nguồn. Không dùng nhãn bán chạy/mới nhất khi chưa có dữ liệu.
- Chip bỏ từng bộ lọc. Xóa bộ lọc giữ nhóm và sắp xếp. Đổi nhóm giữ lọc chung và đưa kết quả về đầu. Tab và chi tiết sản phẩm giữ nhóm/lọc/sắp xếp/cuộn. Đi từ nhóm ở Home mở đúng nhóm.
- Nhóm bị gỡ hiển thị yêu cầu chọn nhóm khác. Refresh lỗi giữ dữ liệu cũ và báo rõ. Loading ban đầu, nhóm hết tồn, bộ lọc không kết quả và tạm ngưng bán có nội dung/hành động rõ.
- Mua hàng tái sử dụng khóa đơn đang gửi/chưa xác định, kiểm tồn, ưu đãi và checkout hiện có. Không tạo đơn hoặc đụng dữ liệu vận hành khi nghiệm thu giao diện.
- Expo giữ Metro 8082 và tunnel đang chạy. Entry cũ chuyển đến build mới, no-store, bootstrap không service worker. Reload Expo Go tải UI mới mà không quét QR. Không xóa cache lưu phiên mua hàng. Địa chỉ LAN/tunnel chỉ ổn định trong khi máy và tiến trình còn hoạt động.

## Nhiệm vụ và bằng chứng nghiệm thu

1. Tách trạng thái truy vấn/lọc khỏi UI và lưu ở StoreShell. Kiểm thử sort/filter và quay lại tab.
2. Hoàn thiện sheet nhóm/lọc, trạng thái lỗi và dữ liệu thật. Kiểm thử nháp, invalid, nhóm bị gỡ và responsive.
3. Flutter analyze, toàn bộ Flutter test và web build. Duyệt UI 390/320 và chữ 200%, chỉ GET API thật.
4. Cập nhật static server hiện tại, giữ Expo 8082, kiểm hash bundle và đường dẫn cũ sau Reload. Nghiệm thu iPhone thật cần người dùng thực hiện.

## Kết quả nghiệm thu ngày 05/12/2026

| Yêu cầu | Mã nguồn | Bằng chứng |
|---|---|---|
| Nhóm ảnh, số lượng đúng, ẩn nhóm rỗng, nhóm bị gỡ/hết hàng | `flutter_app/lib/catalog_page.dart` | Widget tests nhóm, nhóm bị gỡ, thử API thật 14 sản phẩm / 6 nhóm có hàng |
| Lọc nháp, khoảng giá hợp lệ, chip xóa riêng, sort ổn định | `flutter_app/lib/catalog_state.dart`, `catalog_page.dart` | Unit + widget tests AND/min-max/giá bằng nhau/hủy nháp/xóa lọc; thao tác browser nhóm Trái cây |
| Giữ lọc/nhóm/sort/cuộn qua tab và chi tiết | `flutter_app/lib/main.dart`, `catalog_state.dart` | Test đi qua StoreShell thật, cuộn >100 px và phục hồi đúng; test quay lại từ ProductPage |
| Khóa đơn chưa xác định, tạm ngưng bán, tồn giới hạn, refresh lỗi | `catalog_page.dart` và thành phần dùng chung | Widget tests khóa nút, thẻ khôi phục, giới hạn tồn và giữ dữ liệu cũ |
| Màn nhỏ, chữ lớn | `catalog_page.dart` | Widget test 320 px / 200% chữ, cả hai sheet; ảnh browser 390 và 320 px không báo RenderFlex overflow |
| Reload đúng phiên Expo cũ, bảo toàn origin | `scripts/serve-flutter-preview.mjs` | Node integration test + manifest/bundle Expo thật + SHA256 JS khớp build; URL cũ 307 đến build mới; localStorage sentinel được giữ |

- `flutter analyze --no-pub` đạt, không có lỗi.
- `flutter test --no-pub --reporter expanded` đạt **35/35**, gồm 12 bài mới cho Danh mục và 23 bài hồi quy.
- `flutter build web --no-pub --no-wasm-dry-run --base-href /storefront/ --dart-define=KONNI_API_BASE_URL=https://konni-mart-admin.vercel.app` đạt.
- `node --test tests/flutter-preview-server.test.mjs` đạt **1/1**.
- TypeScript của shell Expo hiện tại đạt với `tsconfig.acceptance-check.json`.
- Kiểm tra browser dùng API công khai thật chỉ GET/HEAD/OPTIONS, chặn toàn bộ API ghi. Giỏ thử chỉ nằm trong context kiểm thử. Không tạo đơn hoặc sửa tồn thật.
- Chữ 200% dùng bố cục cuộn chung để phần điều khiển không chiếm hết chiều cao. Cỡ chữ thông thường giữ điều khiển ở trên khi cuộn sản phẩm.
- Chưa nghiệm thu trên iPhone vật lý. Expo hiện là Flutter web trong WebView, chưa phải bản Flutter iOS native.

## Cập nhật lần sau mà không đổi Expo

Giữ nguyên tiến trình Metro cổng **8082** và tunnel đến **4189**. Build vào thư mục output cục bộ rồi chỉ khởi động lại server preview với build mới.

```powershell
$env:KONNI_PREVIEW_BUILD = 'D:/MyProjects/MIni_App/konni-expo-runtime/category-build'
node scripts/serve-flutter-preview.mjs
```

Chạy một server tại một thời điểm. Server tính revision từ nội dung `main.dart.js`. `/storefront/` và entry `/preview/<revision-cũ>/` đều chuyển đến revision hiện tại. Có thể tra build mới qua `/preview.json`. Expo Go đã quét trước đó chỉ cần Reload, không đổi biến URL hoặc cổng Metro theo mỗi build. Header no-store và bootstrap không đăng ký service worker ngăn dùng JS cũ. Không xóa dữ liệu WebView, localStorage hoặc phiên người mua.

Phiên đang chạy khi nghiệm thu vẫn là `exp://192.168.1.8:8082`. Giới hạn này áp dụng trong khi máy, địa chỉ LAN và tunnel hiện tại còn hoạt động. Nếu đổi mạng hoặc tắt tunnel thì cần khôi phục kết nối trước.
