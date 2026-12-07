# Nghiệm thu Phase 2 — 08/12/2026

**Trạng thái: phần API/model/Flutter đã triển khai và nghiệm thu kỹ thuật; G2 dữ liệu thật chưa đóng.** Chưa có SKU đang bán, chưa nghiệm thu iPhone thật hoặc các form Admin mới. Không gọi kết quả fixture là đã mở bán hoàn chỉnh.

## Kết quả theo đặc tả

| Tiêu chí | Thực hiện và bằng chứng | Trạng thái |
|---|---|---|
| P2-01 — hồ sơ hàng | Migration 004; catalog-profile.mjs; catalogSchemaVersion=2; nhóm, barcode, gallery, variant label/attributes, market/import channel | Đạt kỹ thuật |
| P2-02 — quyền/version/audit | catalog-admin.mjs; kiểm mọi branch liên kết SKU, khóa/version và audit; PG kiểm 8 vai trò, SKU trùng nhãn, quyền branch khác, giá/tồn không bị profile đổi | Đạt API; UI Admin cần nối |
| P2-03 — SKU nhất quán | Catalog/quote/order/rebuy; profile thiếu bị chặn; fingerprint gồm version/quy cách; migration 005 snapshot; khóa product trước branch stock | Đạt HTTP + PostgreSQL |
| P2-04 — CMS lifecycle | Nháp/save/publish/rollback, expectedVersion/expectedPublishedId, khóa branch, reference validation và audit | Đạt API + PostgreSQL |
| P2-05 — không mất nội dung | Legacy publish merge hiệu lực branch/global, giữ block/banner; stale/invalid reference bị từ chối; catalog lọc link đã ngừng | Đạt HTTP + PostgreSQL |
| P2-06 — App | Model additive, fallback API cũ; chọn đúng SKU trong nhóm, đổi ảnh, nhãn/market riêng; chặn tăng giỏ/mua lại/checkout thiếu profile | Đạt unit/widget; chưa iPhone |
| P2-07 — hàng thật | Kiểm kê chỉ đọc: 19 SKU liên kết cũ, 0 SKU đang bán; không bật lại hàng mẫu | Chưa đạt dữ liệu |

## Những lỗi đã tái hiện trước khi sửa

1. HTTP catalog chưa có schema/profile eligibility v2.
2. Legacy CMS publish thay nội dung và làm mất blocks/banners/storeName.
3. Shop/model chưa có group/gallery/purchasable; SKU thiếu quy cách vẫn tăng giỏ được.
4. Trang chi tiết chưa có lựa chọn quy cách/gallery.
5. Sửa version profile nhưng giữ nguyên giá và unit vẫn cho fingerprint cũ; đã thêm version vào fingerprint và snapshot bất biến vào order_items.

## PostgreSQL thật trên KONNI

Người dùng đã xác nhận riêng phạm vi Phase 2: 2 branch UUID, 2 SKU, group, staff/session, CMS và một đơn thử rồi hủy; không sửa branch thật, chấp nhận sequence mã đơn tăng. Cờ KONNI_PHASE2_PROFILE_TEST chỉ đặt trong tiến trình kiểm thử, không lưu vào .env. Các suite khác vẫn có guard riêng và không được mở ghi ngầm.

Ca integration đã pass, 1/1, không skip: profile cùng branch/toàn bộ branch quyền; role owner/manager/warehouse/editor cho sửa, picker/shipper/CSKH/accountant bị 403; version/trùng nhãn; CMS draft/publish/rollback/legacy-preserve, stale publish, invalid links; workspace đọc groups; quote stale sau đổi profile; snapshot đơn không đổi sau cập nhật Admin; hủy và dọn fixture.

Bằng chứng lần cuối ở [postgres-evidence.json](postgres-evidence.json). Đọc kiểm chứng sau cleanup: 0 test branch/SKU/group/category/order còn lại; 1 branch mặc định. Đơn thử đã xóa sau nghiệm thu, không nằm trong vận hành khách thật.

Đã chạy hồi quy Phase 1 trên cùng cơ chế fixture được duyệt: gửi lặp/mất phản hồi/nhận/hủy tiếp tục pass sau thay đổi fingerprint và snapshot. Không sửa stock-ledger.mjs.

Migration 004/005 chạy bằng npm run db:migrate -- --schema-only, bỏ bootstrap owner/seed. Còn 74/74 bảng bật RLS. Migration không đổi SKU/giá/tồn/CMS thực; các cột snapshot cũ nhận object rỗng, không bịa quy cách của đơn cũ.

## Kiểm tra App và hình học

Flutter có 87 bài test (84 cũ + 3 mới). Ca mới kiểm model gallery/market/variant, chặn profile thiếu và gallery/đổi SKU tại 320px/chữ 200% giữ nguyên SKU cũ trong giỏ. Các kiểm tra cuối/build được bổ sung trong evidence.md sau khi tiến trình hoàn tất.

[Ảnh kiểm layout 320px/chữ 200%](detail-320-200.png): trang chi tiết thực trong widget fixture, phông Segoe UI để tránh Ahem của bộ test, màu thương hiệu và Material icons. Ảnh sản phẩm trong fixture cố ý không tải mạng, nên hiển thị placeholder. Không phải ảnh chụp iPhone hoặc bằng chứng SKU/ảnh hàng thật.

## Bàn giao và phần còn thiếu

- [Hợp đồng cho Antigravity/Admin](../../admin/docs/PHASE2_API_HANDOFF.md): UI editor group/profile/gallery/CMS lifecycle và xử lý 403/409. Chưa sửa admin/src trong Phase 2 này.
- Cửa hàng cần nhập/duyệt ít nhất SKU thật, ID/quy cách/brand/origin/market khi có, giá/tồn/ảnh; không dùng fixture test để hoàn thành data readiness.
- Nghiệm thu giao diện Admin đã nối, App trên iPhone, dữ liệu thật và backend/App cùng phiên bản trước promote domain.
- Phase 1 iPhone/phát hành vẫn mở. Phase 3 có thể bắt đầu phần khám phá bằng contract đã có; G2 dữ liệu không tự chuyển thành đạt.
