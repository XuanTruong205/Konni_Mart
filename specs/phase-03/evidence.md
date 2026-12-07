# Bằng chứng Phase 3 — 08/12/2026

Nhánh codex; baseline Phase 2: 25f3cc6. Tài liệu acceptance.md phân tách mã đã triển khai với G3 chưa đóng.

## Kết quả đã chạy
| Lệnh | Kết quả |
|---|---|
| flutter analyze | Exit 0, không có issue |
| flutter test --reporter expanded | Exit 0; 99/99 pass (87 baseline + 12 ca Phase 3) |
| flutter test test/discovery_layout_test.dart với font nghiệm thu | 3/3 pass; tạo ảnh 320/390/430 ở chữ 200% |
| flutter build web | Exit 0, 71.8s; JavaScript web build thành công |
| admin: npm run check | Exit 0 |
| admin: npm test | Exit 0, 22 pass, 0 fail; các suite PG ghi dữ liệu vẫn skip theo guard |
| admin: npm run build | Exit 0 |
| admin: npm run db:migrate -- --schema-only | Exit 0, 001..005 đã áp dụng; 74/74 bảng RLS; không seed/bootstrap owner |
| node admin/scripts/check-discovery-readonly.mjs --evidence | Exit 0; 5 HTTP search/suggest qua PostgreSQL thực, tất cả 200 trong BEGIN READ ONLY |
| root: npm run build | Exit 0; giữ nguyên các thay đổi React cũ ngoài phạm vi |
| git diff --check theo phạm vi | Exit 0 |

## Các ca lỗi đã tái hiện và sửa
- Trước search API mới: GET products/search trả 404.
- Trước search state mới: gợi ý có nhưng full results local không có; không phân biệt lỗi với rỗng.
- Trước CMS snapshot: refresh thay nội dung đang xem ngay.
- Trước giữ route: mở detail rồi Back làm mất ScrollController kết quả.
- Trước key theo SKU: catalog refresh trong lúc pointer down mở nhầm sản phẩm kế tiếp. Ca hồi quy hiện pass.

## Kiểm tra trực quan
Ảnh search-320-200.png và search-390-200.png đã được mở xem; không tràn, tên/quy cách/giá và nút xem tất cả đọc được. search-430-200.png cũng được sinh bởi ca layout pass. Font Segoe UI chỉ dùng làm bằng chứng trên máy Windows, không được thêm vào ứng dụng. Ảnh là fixture có nhãn dữ liệu kiểm thử, không phải hàng thật.

## Giới hạn thực tế
- postgres-readonly.json: sellingSkus=0. SQL chạy thật, nhưng chưa chứng minh ca khớp dương tính bằng sản phẩm mở bán thật; không chèn lại mẫu và không ghi fixture vào database dùng chung.
- Admin UI không sửa. Không sửa stock-ledger, checkout, đơn, tồn, CMS thật hoặc quyền nhân viên.
- Chưa triển khai Phase 2/3 lên domain khách, chưa kiểm trên iPhone hoặc VoiceOver. Backend cần có endpoint search trước App mới; xem admin/docs/PHASE3_DISCOVERY_API.md.
- Flutter build có cảnh báo Wasm dry-run của flutter_secure_storage_web (legacy dart:html/js interop); build JavaScript thành công. Vite giữ cảnh báo chunk và chú thích Zod hiện có.

## Tiếp theo
Chuẩn bị 2 SKU thật cùng nhóm và JAN/size đã xác nhận, nhập qua Admin, nghiệm thu các ca trong acceptance.md trên candidate/iPhone. Sau G3, chuyển Phase 4 giỏ và checkout; không bỏ kiểm tra tổng tiền cuối hoặc cơ chế khôi phục đơn khi mất mạng.
