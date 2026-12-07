# Phase 2 — SKU mẹ & bé và CMS thống nhất

Ngày 07/12/2026. Nhánh codex; Flutter ở flutter_app/, API/Admin ở admin/. Không sửa các file React đang dở hoặc giao diện Admin do Antigravity phụ trách. Phase 1 PostgreSQL shared đã đạt; gate iPhone/phát hành vẫn mở.

## Hiện trạng

Products đã có product_group_id, barcode, gallery_urls, brand, origin, unit_label và substitution_policy. Catalog/App chưa truyền đủ; chưa có trường thị trường/quy cách biến thể riêng. CMS publish cũ thay cả nội dung bằng ba trường, không có draft/version/rollback API đầy đủ. Catalog thực chưa có SKU đang bán; không tự thêm hàng mẫu.

## Kết quả và tiêu chí

| ID | Hành vi cần đạt |
|---|---|
| P2-01 | SKU có ID riêng, nhóm, nhãn quy cách, thuộc tính size/stage/pack do Admin nhập, barcode, gallery; phân biệt origin/target_market/import_channel, không suy từ tên hoặc tự nhận hàng chính hãng |
| P2-02 | API Admin sửa profile có branch scope, kiểm version, lý do và audit trước/sau; không được sửa hồ sơ toàn cục ảnh hưởng chi nhánh ngoài quyền; không đổi giá/tồn qua profile |
| P2-03 | Catalog/suggestion/quote/order dùng cùng SKU và quy cách; SKU thiếu tên/unit/mã hoặc biến thể nhóm thiếu nhãn bị chặn mua ở App lẫn server. Không giả giá/tồn/ảnh, không tự thay size/số sữa |
| P2-04 | CMS có nháp, sửa nháp theo version, publish và rollback theo expectedPublishedId; khóa branch chống publish đồng thời. Publish revalidate ID category/SKU/banner. Không tự ghi nội dung CMS khi deploy |
| P2-05 | Legacy publish giữ block/banner/featured đang có khi chỉ sửa chữ. Catalog chọn bản published ổn định, lọc link vừa mất hiệu lực; App xử lý category rỗng và profile/gallery thiếu an toàn |
| P2-06 | Flutter map additive, fallback API cũ; xem/đổi đúng SKU cùng nhóm, gallery/nguồn gốc/thị trường; chặn thêm/mua lại/checkout SKU không đủ điều kiện. Kiểm hồi quy và layout nhỏ/chữ lớn |
| P2-07 | Chưa có SKU thật thì chỉ đóng contract/model gate, giữ data readiness và mở bán chưa đạt |

## Quy tắc

- Mỗi lựa chọn là product_id thật; nhóm chỉ tổ chức hiển thị, không là SKU mua được. Không chọn ngầm SKU khác khi SKU cũ thiếu/hết/ngừng bán.
- Dữ liệu size/giai đoạn là thông tin hàng, không thu thập hồ sơ trẻ em. Gallery chỉ hiển thị ảnh đã nhập, không tạo chứng nhận hoặc sao đánh giá.
- Ảnh thiếu dùng placeholder hiện có, không tự thay ảnh của hàng khác. Brand/origin/target market thiếu thì bỏ trống hoặc ghi chưa có, không mặc định Nhật Bản.
- Trường hợp grouped SKU chưa khai báo nhãn: vẫn có thể lưu để hoàn thiện, purchaseEligibility chặn mua. Grouped SKU không được dùng substitution_policy=standard.
- Scope global product/group kiểm mọi chi nhánh đã liên kết nếu staff không phải owner; giá/tồn mỗi branch vẫn đi đường API hiện hữu.
- CMS draft có thể giữ link chưa hợp lệ với warnings; publish/rollback phải từ chối link active sai. SKU bị ngừng bán sau publish không dẫn tới món gần giống; catalog chỉ lọc nội dung đọc, không sửa DB.
- Migration 004 additive: thêm profile fields và CMS/group version, không seed/update danh mục/hàng/giá/tồn hoặc owner. Migration dùng --schema-only để không bootstrap tài khoản.
- Dùng chung Supabase KONNI theo lựa chọn đã duyệt. Test ghi chỉ trong fixture UUID/branch riêng và dọn sau chạy; không mở guard chung cho các suite khác. Không in .env/URI/token.

## Ranh giới kiểm thử và giới hạn

Giữ các ranh giới đã chốt: createApp qua HTTP và Shop/StoreApi/widget qua HTTP/storage. Không test private helper. Ca PostgreSQL chứng minh persistence/concurrency bằng fixture riêng; test trả HTTP/storage không thay thế kiểm DB thật. Gate iPhone tách riêng, không phát hành cho khách chỉ từ kết quả local.

## Thứ tự triển khai

1. Khóa baseline + đặc tả/contract và 004 migration.
2. Một ca HTTP catalog đỏ -> projection/validation/profile -> xanh; nối eligibility vào quote.
3. API profile/group có version/branch/audit; giữ tương thích upsert cũ.
4. CMS draft/version/publish/rollback và legacy-preserving publish, kiểm link còn hiệu lực.
5. Flutter model/guard/gallery/variant UI; kiểm hồi quy.
6. Migration chỉ schema, nghiệm thu fixture PostgreSQL đúng phạm vi, ghi bằng chứng/giới hạn. Build/check/test và commit/push codex. Chưa promote domain khi gate thiết bị chưa đạt.

## Bổ sung đã kiểm chứng ngày 08/12/2026

Migration 005 thêm order_items.product_profile_snapshot để giữ thuộc tính/nhãn/version lúc khách xác nhận. Quote fingerprint gồm metadataVersion và unit; khi đặt đơn khóa product theo ID trước branch_products để không có profile thay giữa kiểm giá và commit. Snapshot dòng đơn được trả ở lines[].profile, không đọc ngược hồ sơ hiện tại để sửa đơn cũ.
Người dùng đã xác nhận rõ ca ghi PostgreSQL Phase 2 vào KONNI theo 2 branch UUID thử riêng và dọn sau chạy. Không kế thừa quyền này cho suite khác. Giá/tồn thật và CMS chi nhánh thật không được chỉnh bởi ca nghiệm thu.
