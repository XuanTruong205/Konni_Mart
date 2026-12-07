# Hợp đồng API v2 (`/api/v1`) — Bản Chốt Mở Bán Thật Konni Mart

Tài liệu này khóa hợp đồng giao tiếp giữa **Zalo Mini App Storefront**, **Admin Konni Mart** (8 nhóm menu) và **POS/Quầy thu ngân** trên cùng một sổ tồn trung tâm **Supabase PostgreSQL**.

---

## 1. Cấu trúc Payload Đơn hàng Chuẩn ("Ba Con Số Độc Lập")

Mọi API trả chi tiết đơn (`POST /orders`, `GET /orders/:id`, `GET /admin/orders/:id`) đều trả thống nhất cấu trúc tách bạch **Người mua / Người nhận**, **5 trục trạng thái** và **3 con số tiền/lượng**:

```json
{
  "id": "KM261201-0001",
  "version": 3,
  "branchId": "konni-main",
  "sourceChannel": "zalo_mini_app",
  "fulfillmentMethod": "delivery",
  "statuses": {
    "order": "confirmed",
    "fulfillment": "picking",
    "payment": "unpaid",
    "codReconciliation": "pending_collection",
    "aftersales": "none"
  },
  "ownership": {
    "buyerCustomerId": null,
    "isAuthenticatedAccount": false
  },
  "recipient": {
    "name": "Nguyễn Thị Mai",
    "phone": "0901234567",
    "address": "12 Nguyễn Lương Bằng, P. Tân Phú, Q.7",
    "note": "Gọi khi tới sảnh"
  },
  "customerAgreements": {
    "defaultOosAction": "remove_item",
    "allowUnderweightPct": 5.0,
    "allowOverweightPct": 5.0,
    "orderOverageCapVnd": 5000,
    "freeshipLocked": true,
    "promoLocked": true
  },
  "amounts": {
    "agreed": { "subtotalVnd": 310000, "discountVnd": 20000, "shippingVnd": 0, "payableVnd": 290000 },
    "fulfilled": { "subtotalVnd": 298500, "discountVnd": 20000, "shippingVnd": 0, "payableVnd": 278500 },
    "settlement": { "paidVnd": 0, "refundedVnd": 0, "collectMoreDueVnd": 278500, "refundDueVnd": 0 }
  },
  "lines": [
    {
      "lineId": "9b2f...",
      "productId": "sku-cam-sanh-kg",
      "saleMode": "weight",
      "substitutionPolicy": "standard",
      "isMustHave": false,
      "agreed": { "qty": 1, "estimatedGrams": 1000, "pricePerKgVnd": 50000, "lineTotalVnd": 50000, "lineOverageCapVnd": 2500 },
      "fulfilled": { "qty": 1, "actualGrams": 970, "lineTotalVnd": 48500, "resolution": "weight_adjusted_auto" },
      "refund": { "netPaidCapVnd": 45370, "refundedQty": 0, "refundedAmountVnd": 0 }
    }
  ]
}
```

---

## 2. API Cho Zalo Mini App — Tách Rõ Bán Thật & Đơn Thử Trên Thiết Bị

### 2.1. Quy tắc Client Mini App khi Nâng cấp lên Bản Bán Thật (Mục 8)
- **Hai danh sách độc lập ở tab Đơn hàng**:
  1. **“Đơn mua tại cửa hàng”**: gọi `GET /api/v1/orders` (mã `KM...`).
  2. **“Đơn thử trên thiết bị”**: đọc riêng từ `localStorage` (`konni-device-orders`, mã `LOCAL-...`), cho phép **Xem**, **Xóa khỏi máy**, hoặc **“Thêm lại vào giỏ”** (tải lại giá, tồn, vùng giao và khung giờ hiện hành rồi tạo báo giá mới).
- **Chặn phát lại yêu cầu thử cũ**: Mọi bản nháp đặt hàng lưu cục bộ thiếu `contractVersion: 1` hoặc mang cờ `trial: true` bị loại khỏi hàng đợi khôi phục mạng, tuyệt đối không bắn lên `POST /api/v1/orders`.
- **Đăng xuất trên máy dùng chung (Mục 6)**: Khi khách bấm Đăng xuất Zalo, xóa tức thì token phiên gắn tài khoản, bộ nhớ đệm lịch sử đơn tài khoản và số dư điểm trên máy.

### 2.2. Nhóm API Định danh & Liên kết Đơn Vãng lai (Mục 6)
- `POST /api/v1/sessions/bootstrap` — Cấp/duy trì `buyer_session_id` cho khách mua vãng lai.
- `POST /api/v1/auth/zalo-verify` — Backend xác thực token do Zalo cấp (không tin tên/SĐT gửi thô từ client), ánh xạ sang `buyer_customer_id`.
- `POST /api/v1/sessions/claim-guest-orders` — Khách chủ động xác nhận gắn các đơn thuộc `buyer_session_id` hiện tại vào `buyer_customer_id` vừa đăng nhập (không tự gom theo SĐT người nhận).
- `POST /api/v1/orders/lookup-verify` — Luồng tra cứu hỗ trợ khi khách mất máy/mất phiên bằng `orderId` + bước xác minh quyền sở hữu (chỉ trả đúng đơn đó, không lộ toàn bộ lịch sử).

### 2.3. Nhóm API Báo giá, Đặt đơn, Cân ký & Thay món (Mục 2, 3, 4)
- `POST /api/v1/checkout/quote`
  - Nhận danh sách dòng hàng kèm `isMustHave`, `preapprovedSubProductId` (tùy chọn), `defaultOosAction` (`remove_item` mặc định), `allowUnderweightPct` (`5%` mặc định), `allowOverweightPct`, `orderOverageCapVnd`.
  - Trả báo giá + `quoteFingerprint`. Nếu khách chủ động sửa giỏ làm tụt ngưỡng freeship/mã giảm, trả tổng mới để khách đồng ý trước khi đặt.
- `POST /api/v1/orders` *(Header bắt buộc: `Idempotency-Key`, `X-Contract-Version: 1`)*
  - Khóa `branch_products` (`online_available_qty` + `online_pool_cap_qty` nếu đang chia kênh POS), khóa khung giờ, ghi đơn `KM...`, đặt `confirm_due_at = now() + 10m` và trả biên nhận **“Cửa hàng đã nhận đơn”** sau khi `COMMIT`.
- `GET /api/v1/order-requests/:idempotencyKey` — Tra cứu kết quả đặt đơn khi rớt mạng trước khi gửi lại.
- `POST /api/v1/orders/:id/confirmations/:cid/respond` *(Header: `Idempotency-Key`)*
  - Khách phản hồi đề nghị từ cửa hàng: `accept_substitution`, `accept_weight`, `remove_item`, hoặc `reject`.
- `POST /api/v1/orders/:id/cancel`
  - Nếu `fulfillment_status == 'unassigned'`: hủy ngay, nhả `reserved_qty` & slot 1 lần (`200 OK`).
  - Nếu cửa hàng đã bắt đầu soạn/đóng gói/đang giao: tạo **Yêu cầu hủy (`202 Accepted`, `order_status = 'cancel_requested'`)** chuyển sang hàng đợi Trưởng ca xử lý, không tự nhả tồn bừa bãi.

---

## 3. API Nghiệp vụ Trọng tâm Phía Admin & Quầy

### 3.1. Sổ Tồn Trung tâm, Chia Kênh POS & Thu tiền Đơn App tại Quầy (Mục 1 & 7)
- `PATCH /api/v1/admin/inventory/:productId/channel-allocation` — Chuyển đổi chế độ `shared` ↔ `channel_split` (cấp phát đầu ca VD `15` cho quầy / `5` cho app, hoặc ghi phiếu điều chuyển thêm từ quầy sang app).
- `POST /api/v1/admin/counter/quick-sale` *(khi cửa hàng bán thủ công chưa có POS riêng)* — Phiếu bán tại quầy tối giản trừ trực tiếp cùng nguồn `branch_products` (`Idempotency-Key` duy nhất).
- `POST /api/v1/admin/orders/:id/settle-at-counter` *(Header: `Idempotency-Key`)* — Khách đặt trên Mini App rồi ghé quầy nhận & trả tiền: thu tiền và xuất kho (`on_hand -= qty, reserved -= qty`) **ngay trên chính đơn `KM...`**, ngăn thu ngân tạo hóa đơn mới gây trừ kho và tính doanh thu 2 lần!

### 3.2. Máy Trạng thái Soạn hàng, Thực cân & Xử lý Món thiếu (Mục 3 & 4)
- `PATCH /api/v1/admin/orders/:id/items/:lineId/record-pick`
  - Nhân viên nhập `actualQty` / `actualGrams` và `batchId` (lô gợi ý FEFO):
    1. **Đủ hàng / Đúng quy cách**: đánh dấu `shortage_resolution = 'none'`.
    2. **Hàng cân ký nhẹ hơn trong ngưỡng `≤ allowUnderweightPct` (VD `970g / 1000g`)**: tự tính lại `fulfilled_line_total_vnd` (`48.500đ`), giữ nguyên freeship/mã giảm (`freeship_qualified_at_commit = true`), đánh dấu `weight_adjusted_auto`.
    3. **Hàng cân ký nặng hơn trong trần dòng & trần toàn đơn khách đã cho phép (VD `1040g`, tăng `2.000đ ≤ 2.500đ`)**: tự tính tiền thực cân và đánh dấu `weight_adjusted_auto`.
    4. **Thiếu vượt dung sai (VD `890g`, thiếu `11%`), tăng vượt trần, hoặc hết hàng trên kệ**:
       - Ghi nhận `picking_shortage_events` (cảnh báo kiểm kê).
       - Nếu sản phẩm thuộc diện `explicit_customer_approval_only` (sữa công thức / dị ứng / ăn kiêng) **hoặc** dòng có `is_must_have = true` **hoặc** `default_oos_action = 'ask_me'` → chuyển dòng sang `pending_resolution`, tạo `order_customer_confirmations` (hạn **10 phút**).
       - Nếu không phải món bắt buộc và khách đã chọn mặc định **`remove_item`** (cho phép bỏ phần thiếu): cho phép bỏ dòng/lượng thiếu, giảm tiền tương ứng, giữ freeship đã đạt và báo khách kết quả.
- `POST /api/v1/admin/orders/:id/confirmations/:cid/escalate-expired`
  - Khi hết **10 phút** khách không trả lời (**tuyệt đối không tự coi là đồng ý thay!**): đẩy vào hàng đợi **Cần làm ngay** của Trưởng ca để gọi khách hoặc áp dụng phương án dự phòng đã thỏa thuận (bỏ món / hẹn lại / hủy đơn hết hàng).
- `POST /api/v1/admin/orders/:id/pack`
  - Kiểm tra điều kiện cứng: mọi dòng trong đơn đều đã có kết quả rõ ràng (**đủ / đã bỏ / đã duyệt thay / đã chốt cân**). Còn bất kỳ dòng `pending_resolution` nào → trả `409 UNRESOLVED_SHORTAGE_LINES`.
- `POST /api/v1/admin/orders/:id/handover` *(Header: `Idempotency-Key`)*
  - Bàn giao túi hàng cho người giao → chuyển tồn từ **Đã giữ** sang **Đã xuất** (`on_hand_qty -= fulfilled_qty`, `reserved_qty -= reserved_for_line`).

### 3.3. Hủy Đơn Đang Soạn, Phê duyệt Kép & Thực chi Hoàn tiền (Mục 5)
- `POST /api/v1/admin/orders/:id/resolve-cancel-request` — Trưởng ca duyệt hủy đơn đang soạn/đóng gói; bắt buộc truyền danh sách từng dòng đã soạn thuộc `restock_sellable` (nhập lại kệ) hay `quarantine` (đưa vào `quarantined_qty` chờ kiểm điều kiện lạnh).
- `POST /api/v1/admin/returns/:id/approve`
  - Kiểm tra tổng tiền hoàn của mọi phiếu trên dòng đó `<= net_customer_paid_line_vnd`.
  - Nếu `approved_amount_vnd <= manager_approval_limit_vnd`: chuyển sang `approved` (**Mini App hiện: "Đã duyệt hoàn"**).
  - Nếu vượt hạn mức hoặc hoàn ngoại lệ: chuyển sang `awaiting_second_approver` chờ Chủ cửa hàng / người duyệt thứ 2.
- `POST /api/v1/admin/finance/refund-payouts` *(Header: `Idempotency-Key`)*
  - Kế toán nhập mã giao dịch / chứng từ ngân hàng → đánh dấu hoàn tất (**Mini App hiện: "Đã hoàn tiền"**).

---

## 4. Lộ trình Triển khai Kỹ thuật Theo Đúng 3 Ưu tiên Cốt lõi

Để lên sóng an toàn cho cửa hàng đầu tiên và vượt qua đủ **5 ca nghiệm thu bắt buộc**, thứ tự code sẽ đi từng lớp khóa chặt từ dưới lên:

1. **Bước 1 — Sổ Tồn Trung tâm & Cơ chế Giữ / Xuất / Nhả / Cách ly**:
   - Tạo schema PostgreSQL trên Supabase + bộ hàm giao dịch tồn kho (`reserve`, `handover_deduct`, `release_unpicked`, `cancel_to_quarantine`, `channel_split`) + test tự động **Ca nghiệm thu #1** (Quầy và App tranh 1 hộp sữa cuối cùng → đúng 1 bên thắng, không bao giờ âm tồn).
2. **Bước 2 — Đặt đơn, Khôi phục Mất mạng, Nhận đơn & Hủy đơn COD**:
   - Xây dựng API phiên khách/Zalo, báo giá, `POST /orders` + `GET /order-requests/:key`, cảnh báo SLA `10 phút`, hủy trước/trong khi soạn, tách riêng đơn thử `LOCAL-...` + test tự động **Ca nghiệm thu #2, #4, #5** + dựng **Tổng quan ca bán, Danh sách đơn, Chi tiết đơn & Đối soát COD** trên Admin.
3. **Bước 3 — Thực cân, Thay món & Bảo toàn Quyền lợi Khách**:
   - Xây dựng API & màn hình **Soạn – cân gram – báo thiếu** trên Admin nối với màn **Khách duyệt trên Mini App** (dung sai `5%`, trần tăng dòng/toàn đơn, giữ freeship khi cửa hàng giao thiếu, khóa hàng sữa công thức/dị ứng, hạn chờ `10 phút`) + test tự động **Ca nghiệm thu #3** (`1kg` cam cân `890g` có mã freeship).

## Phase 0–1 — kết quả gửi đơn và giới hạn danh tính (07/12/2026)

`GET /catalog` bổ sung `orderRequestContractVersion: 1`, `identity.accountLinkingEnabled: false`. Không đổi contract version request đang là 1. Client cũ có thể bỏ qua trường mới.

`POST /orders` trả order theo schema hiện có, thêm:

```json
{"requestContext":{"version":1,"idempotencyKey":"<same-key>","branchId":"konni-main"}}
```

`GET /order-requests/:key` chỉ đọc request của bearer buyer_session_id:

- Không có record: `{status:"not_found",order:null}`. Không phải bằng chứng request đầu không còn chạy; gửi lại chỉ cùng key và body.
- Có record nhưng order_id chưa có: `{status:"processing",order:null}`; tiếp tục kiểm tra, không tạo purchase intent mới.
- Có order: `{status:"completed",order:{...existingOrder,requestContext}}`.

Context do server gắn theo request đã tra; không chứa session token/hash. Client capability v1 lưu phiên bản contract và branch trong intent, kiểm ID định dạng, context/key/branch, version order, status và tiền agreed hợp lệ trước success. Legacy pending giữ chế độ tương thích, context có mặt vẫn phải khớp. Server kiểm bearer/ownership là ranh giới bảo mật, không dựa vào validation client.

Sau commit, lỗi local cleanup không đảo thành thất bại đặt đơn. Client giữ pending và khóa intent mới đến khi tra cứu/cleanup xong. Retry chỉ tra request hoặc gửi lại cùng key khi not_found và kết quả chưa rõ; không retry tạo đơn vì lưu giỏ thất bại.

Các lỗi nghiệp vụ rollback trước commit (recipient/cart/product/promo/quote/stock/branch/delivery validation, gồm DELIVERY_CONFIG_UNAVAILABLE) cho phép trở về sửa form sau khi xóa pending được lưu. Timeout/5xx/401/IDEMPOTENCY_CONFLICT/unknown hoặc response không khớp giữ pending. Không bỏ pending chỉ dựa HTTP 4xx bất kỳ.

### Danh tính chưa xác minh

- `/auth/zalo-verify` và `/sessions/claim-guest-orders` trả 503 `IDENTITY_VERIFICATION_UNAVAILABLE`, không ghi account theo ID/token client. Triển khai verifier thật là công việc sau, không thể bật bằng flag giả.
- Các customer_id từng được gắn theo cơ chế cũ không còn mở rộng quyền của phiên. Đơn vẫn truy cập được bằng buyer_session_id gốc; account/điểm/cross-device chưa được bật.
- `/orders/lookup-verify` yêu cầu bearer phiên gốc, mã đơn và SĐT người nhận. SĐT không cấp quyền vào đơn của phiên khác. Nếu mất phiên, app hướng dẫn liên hệ hỗ trợ, không công bố thông tin đơn qua phone alone.
- Không đổi ownership trong database, không xóa customer/đơn. Khi có verifier đáng tin phải có kế hoạch liên kết/migrate quyền riêng biệt.

### Chạy test PostgreSQL

Tất cả test có ghi database chỉ dùng `KONNI_CHECKOUT_TEST_DATABASE_URL`, cần `KONNI_TEST_DATABASE_ISOLATED=1`. Bộ kiểm tra đích yêu cầu ref Supabase khác ref của DATABASE_URL, nhận diện cả direct/pooler; không đủ bằng chứng thì skip hoặc dừng lỗi an toàn, không fallback Production. Test profile cần thêm `KONNI_PROFILE_DB_TEST=1`.

Không có schema migration cho đợt này. Không chạy `db:migrate` Production; nghiệm thu PG cách ly, iPhone và rollout runtime ghi riêng trong `specs/phase-01/evidence.md`.

Phase 2 catalog/profile/CMS additive: xem [PHASE2_API_HANDOFF.md](PHASE2_API_HANDOFF.md).


## Bổ sung khám phá Phase 3

[Xem hợp đồng tìm kiếm và triển khai App](PHASE3_DISCOVERY_API.md).
