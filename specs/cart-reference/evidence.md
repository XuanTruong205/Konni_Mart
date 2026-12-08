# Bằng chứng bản 1; bản hiện tại xem evidence-v2.md

# Nghiệm thu giỏ hàng theo ảnh tham chiếu — 08/12/2026

## Phạm vi đã triển khai

- CartPage và CartRoute tái tạo bố cục từ ảnh, dùng bảng màu hiện có, ảnh contain, checkbox tròn, giá bán/giá gốc/giảm giá, bộ số lượng pill và nút xóa.
- Voucher dùng checkout/quote hiện có khi đã có khu vực. Khi thiếu khu vực, lưu mã cho checkout và thông báo chưa xác nhận ưu đãi. Không tính giảm giá giả.
- Summary và CTA nằm trong nội dung cuộn như mẫu. Navigation hiện có do StoreShell quản lý. Ảnh sản phẩm mở chi tiết hiện có để xem/chọn quy cách.
- Gợi ý dùng ProductTile với SKU còn hàng từ Catalog. Không seed dữ liệu hoặc thay đổi schema.
- Giữ an toàn Phase 4 cho giỏ cũ, thay đổi giá/quy cách/chi nhánh, tồn không đủ, chọn/bỏ chọn và yêu cầu đặt hàng đang chờ.

## Bằng chứng

- Toàn bộ Flutter suite 127/127 pass trước tinh chỉnh cuối header/căn lề. Sau tinh chỉnh chạy lại 26/26 ca giỏ và chi tiết sản phẩm.
- flutter analyze không có lỗi.
- npm run build mã 0. Cảnh báo Zod annotation và chunk >500kB vẫn có trong build web React hiện có.
- flutter build web mã 0. Bản cuối dùng --no-wasm-dry-run để tránh lặp kiểm tra Wasm không cần cho bản JS preview.
- API catalog hiện tại trả 18 sản phẩm. Thực tế khác lần đọc Phase 3 cũ có 0 SKU. Các ảnh browser dùng sản phẩm API đang trả về và thao tác thêm giỏ qua UI.
- Playwright thực tế năm viewport 360/375/390/412/430. Mỗi viewport chụp giỏ trống, giỏ có hai sản phẩm Pigeon và phần dưới chứa summary/CTA/gợi ý. Không pageerror, không tràn ngang theo DOM.
- Không gửi đơn, không chạy test ghi PostgreSQL. Browser chặn mọi API write. Hai sản phẩm chỉ thêm vào local cart của browser kiểm thử.

Ảnh và log tại D:/MyProjects/MIni_App/konni-expo-runtime/:
- cart-filled-390.png và cart-lower-390.png — browser dùng dữ liệu API.
- cart-live-390.png — browser giỏ trống.
- cart-live-evidence.json — kết quả 5 viewport.
- cart-widget-fixture-390.png — widget test, có nhãn dữ liệu kiểm thử, không phải dữ liệu ứng dụng.
- Các kích thước khác dùng hậu tố 360/375/412/430.

## Giới hạn và khác biệt có chủ đích

- Chưa khẳng định khớp 100% pixel. Dùng logo tài sản hiện có, font hệ điều hành; không vẽ status bar hoặc home indicator giả trong nội dung.
- Sản phẩm, quy cách, giá và ngưỡng phí theo API, không ép hai SKU và giá trong ảnh mẫu. Chưa có khu vực thì không tự cho miễn phí vận chuyển, tổng là tạm tính.
- Voucher wrap label/input phù hợp điện thoại hẹp. Chọn biến thể vẫn qua chi tiết sản phẩm, chưa đổi SKU ngay trong giỏ.
- Chưa nghiệm thu iPhone thật hoặc ưu đãi hợp lệ/phí giao bằng POST trên database chung. Giữ cổng nghiệm thu nghiệp vụ Phase 4 riêng.
- Preview mới ở http://127.0.0.1:4192/storefront/. Chưa chuyển phiên Expo cũ sang bản preview này.
