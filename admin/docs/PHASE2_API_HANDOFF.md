# Phase 2 — Bàn giao SKU/biến thể và CMS cho Admin

Cập nhật 08/12/2026. Backend `/api/v1`, mã tại `admin/server/catalog-admin.mjs`. Admin web giữ nguyên thiết kế; tài liệu này mô tả API và phần UI còn cần nối, không khẳng định form Admin đã có các trường mới.

## 1. Nguyên tắc dữ liệu

- `product_id` là một SKU mua được; `product_group_id` chỉ gom các SKU. Size/số sữa/quy cách khác nhau có ID và tồn riêng. Không suy từ tên, không chọn ngầm món gần giống.
- `origin` là thông tin xuất xứ cửa hàng nhập; `target_market` là thị trường phân phối; `import_channel` là nguồn/kênh nhập công khai. Không dùng một trường để tự khẳng định các trường khác hoặc chứng nhận chính hãng.
- `variant_label` là nhãn lựa chọn (ví dụ fixture `M`); `variant_attributes` là map tối đa 8 thuộc tính chữ, như `size`, `stage`, `pack`. Không thu thập thông tin riêng của trẻ em.
- `unit_label` vẫn là quy cách đóng gói. Nhãn hiển thị kết hợp `variant_label` với `unit_label`, tránh lặp đoạn giống nhau; quote/order lưu `unit_label_snapshot` này, không đọc lại nhãn mới để sửa đơn cũ.
- Giá/tồn không đổi qua profile API. Không đưa sản phẩm fixture vào chi nhánh bán thật. 19 SKU cũ đang archive, 0 SKU đang bán tại thời điểm kiểm kê; cần nhập dữ liệu thật trước khi mở bán.

## 2. Catalog và workspace

`GET /catalog?branch_id=...` thêm `catalogSchemaVersion: 2`; contract đặt đơn vẫn v1. Product có thêm:

```json
{
  "id": "<sku-id>",
  "product_group_id": "<group-id>",
  "sku_code": "<ma-sku>",
  "barcode": null,
  "variant_label": "M",
  "variant_attributes": {"size": "M", "pack": "64 miếng"},
  "unit_label": "64 miếng",
  "display_unit": "M · 64 miếng",
  "target_market": "",
  "import_channel": "",
  "gallery_urls": [],
  "metadataVersion": "1",
  "purchaseEligibility": {"allowed": true, "reasons": []}
}
```

Ví dụ trên chỉ minh họa shape, không phải dữ liệu hàng thật. `gallery_urls` là ảnh chính và gallery đã nhập, loại trùng; không có ảnh thì client dùng placeholder. `rating_avg=null` nếu chưa có đánh giá (`rating_count=0`), không hiển thị 5 sao giả.

`purchaseEligibility` kiểm độ đầy đủ của profile, không bảo đảm tồn hoặc quyền nhận đơn. Client phải kiểm stock và `branch.acceptingNewOrders`. Các mã gồm ID_REQUIRED, SKU_REQUIRED, NAME_REQUIRED, CATEGORY_REQUIRED, UNIT_REQUIRED, INVALID_PRICE, VARIANT_LABEL_REQUIRED, SUBSTITUTION_REVIEW_REQUIRED. Backend quote/order trả `409 PRODUCT_PROFILE_INCOMPLETE` nếu thiếu; không được bỏ qua chỉ bằng cách bật nút trên UI.

`GET /admin/catalog/workspace?branch_id=...` thêm `groups` với id/category_id/name/brand/description/version; product có profile fields và price_version. Giữ version dạng chuỗi/số nguyên chính xác, không ép qua số thực.

## 3. Nhóm sản phẩm

`POST /admin/catalog/groups/upsert`

Body: `branch_id`, `reason` bắt buộc; `name`, `categoryId`; `brand`, `description`; `id` tùy chọn khi tạo, bắt buộc khi sửa; `expectedVersion` bắt buộc khi sửa. Trả group và `version` mới.

Mỗi nhóm phải cùng danh mục với các SKU thành viên. Trùng ID khi tạo đồng thời hoặc version cũ trả 409, không cập nhật ngầm. UI tải lại rồi để nhân viên quyết định, không tự gửi lại dữ liệu cũ.

## 4. Hồ sơ SKU

`POST /admin/catalog/products/:id/metadata`

Body:

```json
{
  "branch_id": "<branch-id>",
  "reason": "Hoàn thiện thông tin trên nhãn",
  "expectedVersion": "1",
  "productGroupId": "<group-id>",
  "variantLabel": "M",
  "variantAttributes": {"size": "M", "pack": "64 miếng"},
  "unit": "64 miếng",
  "brand": "",
  "origin": "",
  "targetMarket": "",
  "importChannel": "",
  "barcode": "",
  "image": "",
  "gallery": [],
  "substitutionPolicy": "explicit_customer_approval_only"
}
```

Chỉ gửi trường cần thay đổi; trường không gửi giữ nguyên, gallery/attributes gửi mới thay danh sách/map đó. Giá trị rỗng không được tự chuyển thành thông tin Nhật Bản. Ảnh: HTTPS/HTTP, đường dẫn bắt đầu `/` (không `//`), hoặc data:image PNG/JPEG/WebP/GIF; tối đa 8 ảnh gallery, mỗi URI tối đa 400.000 ký tự. Không SVG/javascript URL.

Nhóm SKU phải dùng `explicit_customer_approval_only` hoặc `no_substitution`. SKU grouped chưa có nhãn được lưu để hoàn thiện nhưng bị chặn mua. Trùng nhãn active trong một nhóm hoặc barcode trả 409 DUPLICATE_VARIANT_OR_BARCODE. Version cũ: 409 VERSION_CONFLICT.

Trả product với metadataVersion mới. Đường này không cập nhật tiền/tồn; các trường giá/tồn gửi nhầm bị từ chối. Đường upsert cũ vẫn tương thích và cũng kiểm quyền mọi chi nhánh đang dùng SKU; nên chuyển form profile mới sang API metadata để bắt buộc version/reason.

## 5. Quyền và audit

- Owner qua `staff.is_owner`: được thao tác trong chi nhánh chọn; không dùng `branch_id=all` cho ghi.
- Branch manager, warehouse, content editor: profile/group; CMS chỉ branch manager/content editor.
- Picker, shipper, CSKH, accountant: không sửa profile/CMS qua nhóm API mới.
- Nếu SKU dùng ở nhiều chi nhánh, staff không phải owner cần quyền tương ứng ở **mọi chi nhánh**; thiếu trả 403 GLOBAL_PRODUCT_PERMISSION_REQUIRED. Không được ghi profile toàn cục chỉ vì có quyền giá tại một chi nhánh.
- Mỗi cập nhật profile/group/CMS có audit before/after/reason. API không trả token phiên trong profile.

## 6. CMS lifecycle

| API | Body chính | Kết quả |
|---|---|---|
| POST `/admin/cms/drafts` | branch_id, reason, titleNote, contentJson | 201 draft, version, issues, basePublishedId; chưa đổi App |
| GET `/admin/cms/revisions/:id?branch_id=...` | — | Bản thuộc đúng chi nhánh |
| POST `/admin/cms/revisions/:id/save` | branch_id, reason, expectedVersion, contentJson | Sửa draft, tăng version; không sửa published |
| POST `/admin/cms/revisions/:id/publish` | branch_id, reason, expectedVersion, expectedPublishedId | Tạo bản published mới từ draft; archive bản cũ và draft |
| POST `/admin/cms/revisions/:id/rollback` | branch_id, reason, expectedVersion, expectedPublishedId | Tạo bản published mới từ bản archived; giữ lịch sử |

`expectedPublishedId` phải có trong body; dùng null khi chi nhánh chưa có bản riêng. API serialize publish bằng khóa branch. Khi người khác đã publish, trả 409 VERSION_CONFLICT; tải lại và yêu cầu nhân viên xem thay đổi, không ghi đè tự động.

Draft có thể có `issues` khi link chưa hoàn thiện. Publish/rollback revalidate: featured chỉ dùng SKU active/đang bán tại branch, đủ profile; category target phải tồn tại/active; banner target `all`, `catalog`, `sale`, `<category-id>` hoặc `product:<sku-id>`. Block ID hỗ trợ: hero, categories, featured, sale, benefits; order là số nguyên, visible là boolean. Link sai trả 400 INVALID_CMS_REFERENCES, giữ nguyên bản đang dùng.

Nếu Admin ngừng SKU sau publish, catalog lọc link không còn hiệu lực ở lớp đọc, không tự sửa nội dung CMS trong DB và không mở SKU gần giống.

`POST /admin/cms/publish` cũ vẫn chạy: titleNote bắt buộc, announcement/heroTitle chỉ sửa khi gửi; merge với nội dung đang dùng, giữ các block/banner/featured. Không còn tự thay bằng nội dung thực phẩm tươi. Form mới nên dùng lifecycle có expectedPublishedId để chống ghi đè.

## 7. Những việc UI Admin cần nối

1. Product editor: nhóm SKU, nhãn quy cách, attributes, barcode, thị trường/kênh nhập, gallery, policy; readiness và nút lưu dùng metadataVersion/reason.
2. Group editor: chọn category, quản lý ID riêng, version conflict; không gộp tồn các SKU thành một dòng.
3. CMS: danh sách/drawer draft/published/archived, lỗi liên kết theo field, preview App, xác nhận publish/rollback và hiện version đang dùng.
4. Khi nhận 403/409: giữ nội dung đang gõ, giải thích thiếu quyền/dữ liệu vừa đổi, cho tải bản mới; không báo đã lưu khi API chưa thành công.
5. Nhập SKU/giá/tồn/ảnh thật theo cửa hàng; không bật lại 19 sản phẩm thực phẩm mẫu.

## 8. Nghiệm thu

Các ranh giới: createApp HTTP và Flutter Shop/widget HTTP-storage. Mặc định test PostgreSQL skip; bộ Phase 2 cần opt-in riêng và quyền ghi shared KONNI theo phạm vi fixture, không kế thừa tự động quyền Phase 1. Ảnh widget/font kiểm geometry không thay iPhone thật. Không promote domain hoặc đánh dấu data readiness chỉ bằng build thành công.

## Snapshot và thay đổi báo giá

Migration 005: order_items.product_profile_snapshot; phản hồi đơn có lines[].profile (group/variant/attributes/metadataVersion/brand/origin/market/importChannel tại thời điểm mua). Quote items[].profile dùng cùng shape. Fingerprint chứa metadataVersion nên đổi profile cũng yêu cầu khách xem lại, kể cả giá không đổi. QUOTE_CHANGED xảy ra trước commit; client giữ giỏ/form và kiểm lại thông tin mới. Hồ sơ cũ của đơn không bị thay bằng dữ liệu hiện tại. Rebuy preview vẫn tra SKU hiện tại và chặn profile thiếu, không dùng snapshot cũ làm hàng đang bán.
