# Nghiệm thu tối ưu Expo — 13/12/2026

## Đã chứng minh
- Red/green tại test `retained_tabs_test.dart`: cơ chế IndexedStack cũ tiếp tục gọi layout tab ẩn; RetainedTabView giữ state và không lặp layout ẩn khi đổi các tab khác.
- Red/green tại `lazy_product_grid_test.dart`: lưới cũ dựng 48/48 thẻ, bản sliver dựng <16 thẻ ở viewport390x700, giữ chiều cao/căn hàng, cuộn không lỗi.
- Carousel pause/resume theo TickerMode và lifecycle; không bắt kịp hàng loạt autoplay sau khi quay lại.
- 26 ca ở nhóm hiệu năng/trang chủ/layout/giỏ/checkout pass. 18 ca nhóm catalog pass; 1 ca tooltip lỗi sẵn (xem bên dưới).
- Shell TypeScript: pass `tsc --noEmit -p tsconfig.acceptance-check.json`. Lệnh tsc mặc định quét toàn project preview chứa nhiều script đã hết heap; dùng phạm vi entry thật của shell.
- Middleware: test gzip, conditional304, thay nội dung tạo ETag mới, không cache API/không đọc .env/path traversal pass.
- Root npm run build pass. Flutter analyze và release build được chạy lại sau lazy-grid.

## Đo theo giai đoạn
Probe browser Edge headless, 390x844 DPR3, CPU4x, cùng đường dẫn và API. Đây không phải số đo FPS iPhone.

| Chỉ số | Baseline | Sau tab/cache/engine-local (trước lazy-grid) |
|---|---:|---:|
| Main JS truyền lần đầu | 4.036.505B | 1.156.096B |
| Main JS truyền tải lại | 4.036.505B | 300B (304) |
| Tổng byte warm | 4.107.022B | 56.281B |
| Thời gian ready cold | 25.076ms | 13.986ms |
| Thời gian ready warm | 4.656ms | 5.310ms |

Warm readiness chưa cải thiện trong một lượt đo, dù lượng tải giảm rõ. Khựng khi render vẫn xuất hiện trong mô phỏng trước lazy-grid. Không tuyên bố đã hết giật trên iPhone.

Thử ảnh1px không giảm nhất quán chuyển tab; thử cap mật độ2x không cải thiện đủ nhất quán, nên KHÔNG áp dụng hai thử nghiệm này vào app.

## Lỗi có trước thay đổi
Đã chạy đúng test riêng trên mã HEAD và khôi phục mã đang sửa ngay sau đó:
- `homepage_redesign_test.dart`: kỳ vọng nhãn `Còn 12 800g` không còn đúng ở dòng160.
- `catalog_redesign_test.dart`: kỳ vọng tooltip `Mở giỏ hàng` không còn tồn tại ở dòng130.
Không sửa hai kỳ vọng không liên quan này trong thay đổi hiệu năng.

## Triển khai và giới hạn
Giữ gateway4189 và Expo8081 trong LAN; không public tunnel, không deploy Admin/Vercel. Expo manifest đã xác minh dev=false/minify=true, bundle trả200; JS gzip và conditionalGET304 trên gateway thật. Engine CanvasKit nằm trong build local. Không xóa localStorage, không xóa đơn/giỏ/nháp, không ghi đơn hoặc tồn thử trên database.

Nguồn bootstrap: [Flutter web initialization](https://docs.flutter.dev/platform-integration/web/initialization), đối chiếu cờ build với SDK cài tại máy. Expo flag được kiểm tra bằng CLI local.

Gate còn cần: người dùng reload Expo và nghiệm thu cuộn/chuyển tab/chi tiết/giỏ/checkout trên iPhone thật. Expo là lớp WebView cho Flutter Web, không phải Flutter native iOS. Không thay thế nghiệm thu đó bằng một con số CPU-throttled trên Windows.

## Bản cuối có lazy-grid
- Đã copy bản release cuối và đối chiếu SHA256 main.dart.js nguồn/đích khớp.
- Cùng isolation probe (ảnh thật, 390x844 DPR3, CPU4x, gồm 1000ms chờ cố định): danh mục 7130ms -> 3497ms; đơn hàng 3607ms -> 2331ms; về trang chủ 2419ms -> 1872ms. Gap khung lớn nhất theo từng bước: 2878/2011/1133ms -> 1606/1161/718ms. Đây là một lượt đo so sánh, không phải FPS hoặc SLA iPhone; còn jank trong mô phỏng.
- Flutter analyze cuối không có issue; web release cuối pass. Không áp dụng thử giảm pixel ratio.

