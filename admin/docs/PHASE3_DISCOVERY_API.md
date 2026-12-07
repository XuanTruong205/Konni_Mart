# Phase 3 — Tìm kiếm và khám phá SKU

API additive, giữ /api/v1 và catalogSchemaVersion 2. Admin UI không đổi.

## Endpoint công khai
- GET /api/v1/products/suggest?q=Meiji%2064&branch_id=konni-main: tối đa 5 gợi ý.
- GET /api/v1/products/search?q=Meiji%2064&branch_id=konni-main&limit=20&offset=0: kết quả đầy đủ, phân trang.
- branch_id bỏ trống dùng chi nhánh mặc định đang hoạt động; không hardcode chi nhánh. Sai/không hoạt động: 404 BRANCH_NOT_FOUND.
- q: chuỗi tối đa 120 ký tự, trim và gộp khoảng trắng. Rỗng trả items rỗng. Sai kiểu/quá dài: 400 INVALID_SEARCH.
- limit: số nguyên 1..30 (mặc định 20). offset: số nguyên không âm, tối đa Number.MAX_SAFE_INTEGER - 30. Sai giá trị: 400 INVALID_SEARCH.

Response: {items: Product[], branchId: string, hasMore: boolean, nextOffset: number|null}. Product có cùng profile và purchaseEligibility như catalog; không giả tổng kết quả. suggest chỉ cho xem trước; hasMore/nextOffset của phân trang được App dùng ở search.

## Tiêu chí khớp
Mỗi từ phải xuất hiện trong văn bản tổng hợp: tên, tên nhập khẩu, brand, origin, unit_label, sku_code, barcode/JAN, variant_label, variant_attributes đã khai báo, search_synonyms. Không phân biệt hoa thường/dấu tiếng Việt. Giữ ký tự Nhật. % và _ là ký tự literal, không phải wildcard SQL. Không tìm theo mô tả quảng cáo hoặc suy đoán độ tuổi phù hợp.

Chỉ trả sản phẩm active và branch_products.is_selling. Hết tồn vẫn có thể tra cứu, xếp sau còn hàng. Thứ tự ổn định: còn hàng trước, name, id. OFFSET không bảo đảm snapshot xuyên nhiều trang khi Admin sửa đồng thời; App loại trùng id và kiểm tra lại SKU khi mở chi tiết, checkout vẫn xác minh báo giá.

## Admin cần chuẩn bị dữ liệu
Dùng API metadata/groups của Phase 2 và catalog upsert hiện có. Không có hàng thật mở bán: App hiển thị rỗng, không chèn SKU mẫu. Xem PHASE2_API_HANDOFF.md cho các trường quy cách và CMS.

## Phát hành và vận hành
Triển khai backend có search trước App mới. Backend cũ không có endpoint: App hiện lỗi và thử lại, không âm thầm thay bằng kết quả local thiếu trường. Chưa promote domain khách trong đợt này. Giá/tồn ở kết quả là lần tìm vừa nhận; mở detail kiểm tra lại, gửi đơn luôn qua quote và idempotency hiện có.

Kiểm tra PostgreSQL không ghi: node scripts/check-discovery-readonly.mjs --evidence. PostgreSQL thực thi BEGIN READ ONLY cho toàn bộ probe; không tạo fixture, không động tới tồn/đơn/CMS.
