# Nghiệm thu Phase 3

| ID | Mã / giao diện | Bằng chứng | Trạng thái |
|---|---|---|---|
| P3-01 | admin/server/discovery.mjs; StoreApi.searchProducts | discovery.test.mjs HTTP; postgres-readonly.json | Đã triển khai; SQL thực đã chạy; ca khớp hàng thật còn chờ vì sellingSkus=0 |
| P3-02 | discovery_search.dart | discovery_test.dart: query race, branch race, error vs empty, retry/pagination/dedupe | Tự động đạt |
| P3-03 | BrowseSearch maintainState/query; ProductSearch; ProductTile key theo SKU | discovery_test.dart: exact SKU + Back scroll, pointer-down refresh; catalog_test.dart filter/scroll | Tự động đạt |
| P3-04 | HomePage CMS snapshot, overlay chủ động, pull refresh | discovery_test.dart: CMS cũ, giá mới và explicit apply | Tự động đạt; iPhone chưa kiểm |
| P3-05 | VariantComparison cùng group, read-only | discovery_test.dart: đúng group, không đổi giỏ ở 3 kích thước | Tự động đạt |
| P3-06 | Search cards + comparison | discovery_layout_test.dart; search-320/390/430-200.png | Widget/ảnh đạt; VoiceOver/iPhone chờ |

Không đánh đồng mock HTTP với bằng chứng khớp search bằng dữ liệu hàng thật trên Supabase. Không có migrate mới, không thay checkout/stock-ledger/Admin UI. Giới hạn phân trang OFFSET khi dữ liệu đổi đã ghi trong hợp đồng API.

## Ca thiết bị/hàng thật còn chờ
1. Admin nhập và mở bán ít nhất 2 SKU cùng nhóm, khác size/giai đoạn và JAN thật; không đưa sản phẩm mẫu trở lại.
2. Tìm bằng brand, quy cách, tên không dấu, SKU/JAN: gợi ý -> tất cả kết quả -> đúng SKU -> Back đúng vị trí.
3. Mất mạng, chậm, sửa từ khóa/chi nhánh liên tiếp; xác minh lỗi rõ và không hiện phản hồi cũ.
4. Trên iPhone/VoiceOver: đọc quy cách/giá/tồn, mở so sánh, zoom ảnh, Back và tăng chữ 200%.
5. Xuất bản CMS lúc khách đang cuộn; không tự đổi đích chạm; áp dụng nội dung mới chủ động. Giá/tồn vẫn kiểm tra lại khi mua.
6. Triển khai candidate backend/App cùng contract trước promote, kiểm tra lại với hàng thật. Chưa phát hành đợt này.
