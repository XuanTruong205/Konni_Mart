# Thiết kế Cơ sở dữ liệu Konni Mart v3 — Bản Chốt Mở Bán Thật

Bản thiết kế này khóa toàn bộ quy tắc vận hành cho giai đoạn **mở bán thật (1 chi nhánh trước · Zalo Mini App · ưu tiên COD, sẵn sàng mở rộng đa chi nhánh & POS)** trên **PostgreSQL (Supabase)**.

> [!IMPORTANT]
> ** Nguyên lý Bất biến Xuyên suốt Mọi Đơn hàng ("Ba Con Số Độc Lập"):**
> Ngay từ dòng dữ liệu đầu tiên trên cả `orders` lẫn `order_items`, hệ thống luôn lưu tách biệt **3 lớp sự thật**:
> 1. **Khách đã đồng ý mua gì** (`agreed_*`): SKU, quy cách, gram dự kiến, đơn giá lúc đặt, dung sai cân & trần phụ thu khách cho phép, phương án xử lý món thiếu (`is_must_have`, `oos_fallback`), quyền lợi freeship/mã giảm đã đạt.
> 2. **Cửa hàng thực giao gì** (`fulfilled_*`): lượng thực nhặt, gram thực cân, lô hạn dùng xuất kho, món thay đã được duyệt, phần thiếu do cửa hàng.
> 3. **Khách thực trả bao nhiêu** (`settlement_*`): tiền hàng sau thực soạn, tiền đã thu, khoản cần thu thêm, khoản cần hoàn và trạng thái đối soát COD / chứng từ thực chi hoàn.

---

## 1. Cấu hình Ngưỡng Thử nghiệm (Cấu hình Động, Không Hardcode)

Các ngưỡng mặc định giai đoạn đầu được lưu trong bảng `branch_operational_configs` (có phiên bản & lịch sử sửa đổi để Quản lý cửa hàng điều chỉnh sau khi đo thực tế):

| Tham số cấu hình | Giá trị khởi điểm | Ý nghĩa vận hành |
|---|---|---|
| `confirm_sla_minutes` | **`10` phút** | Quá 10 phút chưa có nhân viên nhận đơn COD → bật cảnh báo **Đơn sắp trễ / Cần làm ngay** cho Trưởng ca (**tuyệt đối không tự hủy** đơn đã báo thành công cho khách). |
| `substitution_Wait_minutes` | **`10` phút** *(hoặc sớm hơn nếu chạm giờ bàn giao)* | Thời hạn chờ khách phản hồi món bắt buộc / thay món. **Hết hạn không đồng nghĩa khách đồng ý thay** → chuyển Trưởng ca xử lý theo lựa chọn của khách. |
| `online_payment_hold_minutes` | **`15` phút** | Thời gian giữ tồn cho đơn thanh toán online. Đến hạn phải **tra cứu trạng thái cổng thanh toán trước khi nhả**. |
| `default_underweight_pct` | **`5.00%`** | Mức nhẹ hơn tối đa khách cho phép tự giảm tiền theo gram thực cân (VD đặt `1.000g`, cân `970g` → tự tính tiền `970g`; cân `890g` thiếu `11%` → bắt buộc bù thêm hoặc hỏi khách). |
| `default_overweight_pct` | **`0%`** *(hoặc **`5.00%`** khi khách bật cho phép)* | Mọi khoản thu thêm do cân dư đều phải nằm trong trần khách đã chọn trước (**trần dòng** + **trần toàn đơn**) hoặc có 1 lần xác nhận mới. |
| `preserve_promo_on_store_shortage` | **`true`** | Nếu **cửa hàng giao thiếu / cân hụt** làm tiền hàng tụt dưới ngưỡng miễn phí giao hoặc mã giảm giá → **giữ nguyên quyền lợi freeship / ưu đãi** cho khách. |

---

## 2. Sổ Tồn Kho Trung tâm & Chia Kênh POS (Mục 1 & 2)

### 2.1. Bảng `branch_products` — Một nguồn tồn duy nhất theo `(branch_id, product_id)`
Mỗi quy cách đóng gói (VD cà rốt túi `500g` và túi `1kg`) là **2 mã `product_id` (SKU) riêng biệt**, gom nhóm hiển thị qua `product_group_id`.

```sql
CREATE TABLE branch_products (
  branch_id                 TEXT NOT NULL REFERENCES branches(id) ON DELETE CASCADE,
  product_id                TEXT NOT NULL REFERENCES products(id) ON DELETE CASCADE,

  -- Giá bán tại chi nhánh
  regular_price_vnd         INTEGER CHECK (regular_price_vnd IS NULL OR regular_price_vnd >= 0),
  promo_price_vnd           INTEGER CHECK (promo_price_vnd IS NULL OR promo_price_vnd >= 0),
  price_version             BIGINT NOT NULL DEFAULT 1,

  -- 4 Đại lượng tồn cốt lõi + Dự phòng hao hụt Online
  on_hand_qty               INTEGER NOT NULL DEFAULT 0 CHECK (on_hand_qty >= 0),
  reserved_qty              INTEGER NOT NULL DEFAULT 0 CHECK (reserved_qty >= 0),
  quarantined_qty           INTEGER NOT NULL DEFAULT 0 CHECK (quarantined_qty >= 0),
  online_buffer_qty         INTEGER NOT NULL DEFAULT 0 CHECK (online_buffer_qty >= 0),

  -- Bất biến chống bán âm tuyệt đối ngay tại tầng PostgreSQL:
  CONSTRAINT chk_stock_never_negative
    CHECK (on_hand_qty >= reserved_qty + quarantined_qty),

  -- Tồn khả dụng chung (tại quầy / toàn cửa hàng)
  available_qty             INTEGER GENERATED ALWAYS AS (
    on_hand_qty - reserved_qty - quarantined_qty
  ) STORED,

  -- Tồn khả dụng hứa bán trên Mini App (trừ thêm mức dự phòng hao hụt online)
  online_available_qty      INTEGER GENERATED ALWAYS AS (
    GREATEST(on_hand_qty - reserved_qty - quarantined_qty - online_buffer_qty, 0)
  ) STORED,

  -- Chế độ chia lượng theo kênh khi POS quầy chưa nối realtime
  allocation_mode           TEXT NOT NULL DEFAULT 'shared'
                            CHECK (allocation_mode IN ('shared', 'channel_split')),
  online_pool_cap_qty       INTEGER CHECK (online_pool_cap_qty IS NULL OR online_pool_cap_qty >= 0),
  online_pool_used_qty      INTEGER NOT NULL DEFAULT 0 CHECK (online_pool_used_qty >= 0),
  CONSTRAINT chk_online_pool_cap
    CHECK (allocation_mode = 'shared' OR online_pool_cap_qty IS NULL OR online_pool_used_qty <= online_pool_cap_qty),

  reorder_point             INTEGER NOT NULL DEFAULT 5 CHECK (reorder_point >= 0),
  shelf_location            TEXT NOT NULL DEFAULT '',
  is_selling                BOOLEAN NOT NULL DEFAULT true,
  updated_at                TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (branch_id, product_id)
);
```

### 2.2. Vòng đời Giữ – Xuất – Nhả – Cách ly Tồn kho
| Bước nghiệp vụ | Biến động chính xác trên `branch_products` | Ví dụ (Đầu kỳ: Thực tế `10`, Giữ `0`, Cách ly `0` → Khả dụng `10`) |
|---|---|---|
| **1. Khách xem / bỏ giỏ / báo giá** | Không đổi (`0`). | Thực tế `10`, Giữ `0`, Khả dụng `10`. |
| **2. Đặt đơn COD thành công (`COMMIT`)** | `reserved_qty += 2` *(khóa `FOR UPDATE`)*. | Thực tế `10`, Giữ `2`, **Khả dụng `8`**. |
| **3a. Hủy khi CHƯA bắt đầu soạn** | `reserved_qty -= 2` *(nhả thẳng 1 lần)*. | Thực tế `10`, Giữ `0`, Khả dụng `10`. |
| **3b. Hủy khi ĐÃ soạn / lấy khỏi tủ lạnh** | `reserved_qty -= 2`, `quarantined_qty += 2` *(đưa vào cách ly chờ kiểm tra nhiệt độ/bao bì)*. | Thực tế `10`, Giữ `0`, Cách ly `2`, **Khả dụng vẫn `8`** cho tới khi kho duyệt đạt chuẩn mới giảm `quarantined_qty -= 2` → Khả dụng `10`! |
| **4. Bàn giao chuyến giao (`handover`)** | `on_hand_qty -= 2`, `reserved_qty -= 2`. | **Thực tế `8`, Giữ `0`, Khả dụng `8`** *(khớp chính xác ví dụ Mục 2)*. |
| **5. Khách đặt trên App rồi ghé quầy nhận & trả tiền** | Thu tiền và bàn giao **ngay trên chính đơn `KM...` đó** (`on_hand_qty -= 2, reserved_qty -= 2`), chặn thu ngân bấm tạo hóa đơn bán lẻ mới gây trừ tồn 2 lần. | Thực tế `8`, Giữ `0`, Khả dụng `8`. |

---

## 3. Mô hình Sản phẩm Cân ký & Hàng Hạn chế Thay thế (Mục 3 & 4)

Trên bảng **`products`**, tách bạch rõ hàng đóng gói cố định (`sale_mode = 'unit'`) và hàng bán theo cân (`sale_mode = 'weight'`), đồng thời gắn chính sách an toàn thay món:

- **`sale_mode`**: `'unit'` *(Túi 500g cố định)* hoặc `'weight'` *(Cam sành bán theo cân)*.
- **`price_per_kg_vnd INTEGER`**: Bắt buộc khi `sale_mode = 'weight'` *(VD: `50000` đồng/kg)*.
- **`estimated_weight_grams INTEGER`**: Khối lượng dự kiến cho 1 đơn vị đặt *(VD: `1000` g → tạm tính `50.000` đồng)*.
- **`substitution_policy TEXT NOT NULL DEFAULT 'standard'`**:
  - `'standard'`: Được đề nghị thay hoặc áp dụng lựa chọn của khách.
  - `'explicit_customer_approval_only'`: Dành cho **sữa công thức, thực phẩm có thành phần dễ dị ứng, đồ ăn kiêng** — **chỉ được thay khi khách bấm duyệt đích danh SKU thay thế**, tuyệt đối không tự thay kể cả khi khách chọn gợi ý tương đương hay hết giờ chờ.
  - `'no_substitution'`: Không bao giờ gợi ý món thay (chỉ giao đủ hoặc bỏ/hủy theo lựa chọn khách).

---

## 4. Bảng `orders` & `order_items` — Lưu Trọn "Ba Con Số" & Tách Người Mua / Người Nhận

### 4.1. Tách tuyệt đối Người Mua (`buyer_*`) và Người Nhận (`recipient_*`) (Mục 6)
- **`buyer_customer_id UUID REFERENCES customers(id)`** *(nullable khi mua vãng lai)* + **`buyer_session_id UUID NOT NULL REFERENCES customer_sessions(id)`**: Xác định **ai sở hữu đơn hàng, ai được xem lịch sử đơn và ai được tích/tiêu điểm**.
- **`recipient_name`**, **`recipient_phone`**, **`delivery_address`**: Chỉ là thông tin giao nhận của đơn này (khách đặt biếu mẹ thì SĐT của mẹ **không** có quyền tra cứu lịch sử đơn hay tiêu điểm của người mua).

### 4.2. Cấu trúc Bảng `orders` (Rút gọn các nhóm cột cốt lõi)
```sql
CREATE TABLE orders (
  id                              TEXT PRIMARY KEY, -- Mã thật do server cấp: 'KM261201-0001' (tách biệt hoàn toàn 'LOCAL-...' trên máy)
  order_number                    BIGINT GENERATED ALWAYS AS IDENTITY UNIQUE,
  branch_id                       TEXT NOT NULL REFERENCES branches(id),
  source_channel                  TEXT NOT NULL CHECK (source_channel IN ('zalo_mini_app', 'web', 'counter_pos')),
  fulfillment_method              TEXT NOT NULL DEFAULT 'delivery' CHECK (fulfillment_method IN ('delivery', 'counter_pickup')),

  -- Chủ sở hữu đơn (Người mua) != Người nhận
  buyer_customer_id               UUID REFERENCES customers(id),
  buyer_session_id                UUID NOT NULL REFERENCES customer_sessions(id),
  recipient_name                  TEXT NOT NULL,
  recipient_phone                 TEXT NOT NULL,
  delivery_address                TEXT NOT NULL,
  delivery_note                   TEXT NOT NULL DEFAULT '',
  delivery_zone_id                UUID REFERENCES delivery_zones(id),
  slot_capacity_id                UUID REFERENCES delivery_slot_capacities(id),
  initial_recipient_snapshot      JSONB NOT NULL,
  current_recipient_snapshot      JSONB NOT NULL,

  -- 5 Trục trạng thái độc lập cho Admin
  order_status                    TEXT NOT NULL DEFAULT 'pending'
                                  CHECK (order_status IN ('pending', 'confirmed', 'cancel_requested', 'completed', 'cancelled')),
  fulfillment_status              TEXT NOT NULL DEFAULT 'unassigned'
                                  CHECK (fulfillment_status IN ('unassigned', 'picking', 'awaiting_customer', 'packed', 'out_for_delivery', 'delivered', 'delivery_failed', 'returned_to_branch')),
  payment_status                  TEXT NOT NULL DEFAULT 'unpaid'
                                  CHECK (payment_status IN ('unpaid', 'pending_online', 'paid', 'partially_paid', 'refund_pending', 'partially_refunded', 'refunded')),
  cod_reconciliation_status       TEXT NOT NULL DEFAULT 'not_applicable'
                                  CHECK (cod_reconciliation_status IN ('not_applicable', 'pending_collection', 'collected_unreconciled', 'variance_open', 'reconciled')),
  aftersales_status               TEXT NOT NULL DEFAULT 'none'
                                  CHECK (aftersales_status IN ('none', 'ticket_open', 'return_pending', 'approved_awaiting_payout', 'resolved')),

  -- Quy tắc khách đã đồng ý tại Checkout (Cân ký & Món thiếu)
  default_oos_action              TEXT NOT NULL DEFAULT 'remove_item'
                                  CHECK (default_oos_action IN ('remove_item', 'substitute_preapproved', 'ask_me')),
  allow_underweight_pct           NUMERIC(5,2) NOT NULL DEFAULT 5.00,
  allow_overweight_pct            NUMERIC(5,2) NOT NULL DEFAULT 0.00,
  order_overage_cap_vnd           INTEGER NOT NULL DEFAULT 0 CHECK (order_overage_cap_vnd >= 0),
  freeship_qualified_at_commit    BOOLEAN NOT NULL DEFAULT false, -- Giữ freeship nếu cửa hàng giao thiếu!
  promo_qualified_at_commit       BOOLEAN NOT NULL DEFAULT false, -- Giữ quyền lợi mã giảm nếu cửa hàng giao thiếu!
  agreed_policy_snapshot          JSONB NOT NULL,

  -- CON SỐ 1 (Khách đồng ý mua) vs CON SỐ 2 (Thực giao) vs CON SỐ 3 (Thực trả)
  agreed_subtotal_vnd             INTEGER NOT NULL CHECK (agreed_subtotal_vnd >= 0),
  agreed_discount_vnd             INTEGER NOT NULL DEFAULT 0 CHECK (agreed_discount_vnd >= 0),
  agreed_shipping_vnd             INTEGER NOT NULL DEFAULT 0 CHECK (agreed_shipping_vnd >= 0),
  agreed_payable_vnd              INTEGER NOT NULL CHECK (agreed_payable_vnd >= 0),

  fulfilled_subtotal_vnd          INTEGER NOT NULL CHECK (fulfilled_subtotal_vnd >= 0),
  final_discount_vnd              INTEGER NOT NULL DEFAULT 0 CHECK (final_discount_vnd >= 0),
  final_shipping_vnd              INTEGER NOT NULL DEFAULT 0 CHECK (final_shipping_vnd >= 0),
  final_payable_vnd               INTEGER NOT NULL CHECK (final_payable_vnd >= 0),

  paid_total_vnd                  INTEGER NOT NULL DEFAULT 0 CHECK (paid_total_vnd >= 0),
  refunded_total_vnd              INTEGER NOT NULL DEFAULT 0 CHECK (refunded_total_vnd >= 0),
  collect_more_due_vnd            INTEGER GENERATED ALWAYS AS (
    GREATEST(final_payable_vnd - (paid_total_vnd - refunded_total_vnd), 0)
  ) STORED,
  refund_due_vnd                  INTEGER GENERATED ALWAYS AS (
    GREATEST((paid_total_vnd - refunded_total_vnd) - final_payable_vnd, 0)
  ) STORED,

  -- SLA & Lời hẹn
  confirm_due_at                  TIMESTAMPTZ NOT NULL, -- created_at + 10 phút
  online_payment_expires_at       TIMESTAMPTZ,          -- created_at + 15 phút (nếu trả online)
  pack_due_at                     TIMESTAMPTZ NOT NULL,
  initial_promised_start_at       TIMESTAMPTZ,
  initial_promised_end_at         TIMESTAMPTZ,
  customer_agreed_start_at        TIMESTAMPTZ,
  customer_agreed_end_at          TIMESTAMPTZ,
  actual_delivered_at             TIMESTAMPTZ,

  assigned_picker_id              UUID REFERENCES staff_users(id),
  assigned_shipper_id             UUID REFERENCES staff_users(id),
  issue_flags                     TEXT[] NOT NULL DEFAULT '{}',
  cancel_reason                   TEXT,
  version                         INTEGER NOT NULL DEFAULT 1,
  created_at                      TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at                      TIMESTAMPTZ NOT NULL DEFAULT now()
);
```

### 4.3. Cấu trúc Bảng `order_items` — Ràng buộc Đóng gói & Hoàn tiền theo Dòng
Mỗi dòng đơn ghi rõ:
- **Khách đồng ý**: `ordered_qty`, `ordered_grams` *(VD `1000`g)*, `agreed_unit_price_vnd` *(hoặc `agreed_price_per_kg_vnd = 50000`)*, `agreed_line_total_vnd` *(`50000`)*, `is_must_have BOOLEAN DEFAULT false` *(Món bắt buộc)*, `line_overage_cap_vnd INTEGER DEFAULT 0` *(VD `2500`đ)*, `preapproved_sub_product_id TEXT`, `preapproved_sub_max_price_vnd INTEGER`.
- **Thực soạn / Thực giao**: `fulfilled_qty`, `fulfilled_grams` *(VD `970`g hoặc `890`g)*, `fulfilled_line_total_vnd` *(`48500` hoặc `44500`)*, `shortage_resolution TEXT CHECK (shortage_resolution IN ('none', 'pending_resolution', 'removed', 'substituted_approved', 'weight_adjusted_auto', 'weight_adjusted_approved', 'found_full'))`.
  - **Chốt chặn trước đóng gói**: Đơn **bị chặn chuyển sang `packed`** chừng nào còn bất kỳ dòng nào có `shortage_resolution = 'pending_resolution'`.
- **Thực thu & Trần hoàn**: `allocated_discount_vnd`, `net_customer_paid_line_vnd`, `refunded_qty`, `refunded_grams`, `refunded_amount_vnd CHECK (refunded_amount_vnd <= net_customer_paid_line_vnd)`.

---

## 5. Hủy Đơn theo Giai đoạn & Phê duyệt Kép Khoản Hoàn (Mục 5)

1. **`order_cancel_requests`** — Yêu cầu hủy khi đơn đã bước vào khâu soạn / đóng gói / đang giao:
   - Khách bấm hủy lúc `fulfillment_status = 'unassigned'` → hủy tức thì trong 1 transaction, nhả `reserved_qty` & slot 1 lần.
   - Khách bấm hủy khi `fulfillment_status IN ('picking', 'awaiting_customer', 'packed', 'out_for_delivery')` → sinh bản ghi `order_cancel_requests (status = 'pending_shift_lead')`, chuyển `orders.order_status = 'cancel_requested'`. Trưởng ca xử lý, nhân viên soạn đánh dấu từng dòng đã nhặt là **`restock_sellable`** hay **`move_to_quarantine`** (hàng lạnh/hàng đã cắt cân).
2. **Phê duyệt Kép trên `order_returns` & `refund_payouts`**:
   - Dưới `branches.manager_approval_limit_vnd`: 1 Quản lý duyệt (`first_approver_id`).
   - Vượt hạn mức / hoàn thủ công ngoại lệ: bắt buộc có `second_approver_id <> first_approver_id` trước khi mở khóa cho Kế toán xác nhận chi tiền trong `refund_payouts` (kèm `provider_or_bank_ref` duy nhất).

---

## 6. Liên kết Phiên Vãng lai sang Tài khoản Zalo Đã Xác minh (Mục 6 & 8)

1. **`session_order_claims`** — Nhật ký gộp đơn có bằng chứng phiên:
   - Khi khách mua vãng lai trên thiết bị A (`buyer_session_id = S1`), sau đó đăng nhập Zalo trên chính thiết bị A → Backend kiểm tra chứng thực Zalo token (tạo/lấy `customer_id = C1`) và chỉ gán `buyer_customer_id = C1` cho các đơn có `buyer_session_id = S1` mà khách chủ động xác nhận liên kết. Tuyệt đối **không tự gom đơn** chỉ vì trùng SĐT người nhận!
2. **Cách ly tuyệt đối Đơn thử `LOCAL-...`**:
   - `orders.id` có ràng buộc `CHECK (id ~ '^KM[0-9]{6}-[0-9]+$')` (chỉ nhận mã thật do backend sinh).
   - Bảng `order_requests` kiểm tra `schema_contract_version >= 1` để chặn mọi request thử cũ vô tình gửi lên khi nâng cấp app.

---

## 7. Đối chiếu 5 Ca Nghiệm thu Bắt buộc Trước Mở Bán Thật

| # | Ca nghiệm thu bắt buộc | Cơ chế bảo vệ trực tiếp trong Database & Transaction |
|---|---|---|
| **1** | **Quầy và App cùng bán SKU chỉ còn 1 phần** | Cả hai kênh cùng khóa `SELECT ... FROM branch_products WHERE branch_id=$1 AND product_id=$2 FOR UPDATE` và bị chặn bởi `CHECK (on_hand_qty >= reserved_qty + quarantined_qty)`. Giao dịch đến sau nhận lỗi hết hàng ngay lập tức, không bao giờ âm tồn. |
| **2** | **Khách bấm đặt 2 lần rồi mất mạng** | `UNIQUE (buyer_session_id, idempotency_key)` trên `order_requests`. Lần bấm 2 hoặc khi mở lại app gọi `GET /order-requests/:key` trả đúng cùng 1 mã `KM...`, 1 dòng `stock_movements` giữ hàng và `booked_count` khung giờ chỉ tăng `+1`. |
| **3** | **Đặt 1 kg cam (50k), thực cân 890 g, có mã freeship** | Thiếu `11% > allow_underweight_pct (5%)` → backend chặn tự chốt, tạo `order_customer_confirmations` hỏi khách. Khi khách đồng ý nhận `890g` (`44.500đ`), vì `freeship_qualified_at_commit = true` và nguyên nhân là thiếu từ phía cửa hàng nên `final_shipping_vnd` giữ nguyên `0đ`. |
| **4** | **Khách hủy đúng lúc nhân viên bắt đầu soạn + 2 người cùng xử lý hoàn** | `orders.version` khóa trong transaction chỉ cho 1 chuyển trạng thái thắng; `stock_movements.idempotency_key = 'order:KM...:release'` chặn nhả tồn lần 2; `refund_payouts` khóa theo hạn mức `net_customer_paid_line_vnd` và `idempotency_key` chặn chi hoàn trùng. |
| **5** | **Nâng cấp từ app có đơn `LOCAL-...`, rồi đăng nhập trên máy khác** | Đơn `LOCAL-...` nằm thuần ở `localStorage` của máy cũ dưới danh sách *"Đơn thử trên thiết bị"*, bị từ chối ở API bán thật; máy mới đăng nhập Zalo chỉ truy vấn `SELECT * FROM orders WHERE buyer_customer_id = $verified_customer_id`. |
