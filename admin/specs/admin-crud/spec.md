# Spec: Hoàn thiện CRUD Admin (Nhóm 1: Xóa an toàn · Nhóm 2: Lô Date & Khách hàng)

## 1. Mục tiêu & Phạm vi
- **Nhóm 1 — Nút Xóa (Delete) an toàn** trên 5 phân hệ cấu hình/danh mục:
  1. **Sản phẩm** (`/catalog/products`)
  2. **Ngành hàng** (`/catalog/products?tab=categories`)
  3. **Vùng giao hàng** (`/shipping/zones-slots?tab=delivery`)
  4. **Khung giờ giao hàng** (`/shipping/zones-slots?tab=delivery`)
  5. **Mã khuyến mại** (`/marketing/promotions`)
- **Nhóm 2 — Đầy đủ CRUD (Thêm / Xem / Sửa / Hủy / Điều chỉnh)** cho 2 phân hệ đang chỉ xem:
  6. **Lô hạn dùng Date FEFO** (`/inventory/batches-expiry?tab=batches`): Thêm lô Date mới (Sữa, Ăn dặm, TPCN), sửa số lượng/hạn dùng/giá vốn/trạng thái, xuất hủy lô hết hạn (`disposed`), xóa lô tạo nhầm chưa phát sinh xuất nhặt (`order_item_picks`), đồng bộ tồn kho vào `stock_movements`.
  7. **Khách hàng & Hội viên** (`/customers?tab=customers`): Tạo hồ sơ khách mới (khách mua tại quầy/Zalo), sửa tên, phân loại rủi ro (`normal` / `watch` / `cod_blocked`), gắn thẻ nội bộ (`internal_tags` như `Mẹ bầu`, `Bé 0-6m`, `Khách VIP`), ghi chú nội bộ, **tra cứu SĐT có Audit Log** (nối sẵn với `POST /customers/search-by-phone`), và **cộng/trừ điểm thưởng thủ công** ghi vào `loyalty_ledger` (`entry_type = 'manual_adjust'`).
- **Ngoài phạm vi (Out of scope)**: Không cho phép xóa cứng Đơn hàng, Biên bản COD, Phiếu hoàn tiền, Nhật ký kiểm toán (bắt buộc giữ toàn vẹn kế toán); không sửa mã nguồn Mini App (`D:\MyProjects\Konni_Mart\src`).

## 2. Phân quyền RBAC & Quy tắc An toàn Xóa
- **Sản phẩm & Ngành hàng**: `owner`, `branch_manager`, `warehouse`, `content_editor`.
  - Xóa sản phẩm: Chặn (`409 IN_USE`) nếu đã phát sinh dòng đơn (`order_items`) hoặc lô hàng (`inventory_batches`) hoặc biến động tồn (`stock_movements` ngoài khởi tạo nếu còn đơn); gợi ý tắt bán (`is_selling = false`). Nếu chưa có đơn/lô, xóa sạch `branch_products` và `products`.
  - Xóa ngành hàng: Chặn (`409 IN_USE`) nếu còn sản phẩm thuộc ngành hàng (`products.category_id`).
- **Vùng giao & Khung giờ**: `owner`, `branch_manager`.
  - Xóa vùng giao: Chặn (`409 IN_USE`) nếu có đơn hàng (`orders.delivery_zone_id`) đang tham chiếu; gợi ý tắt vùng.
  - Xóa khung giờ: Chặn (`409 IN_USE`) nếu có `delivery_slot_capacities` đang giữ đơn; ngược lại xóa sạch.
- **Mã khuyến mại**: `owner`, `branch_manager`, `content_editor`.
  - Xóa mã khuyến mại: Chặn (`409 IN_USE`) nếu `used_count > 0` hoặc đã được gắn trong `orders.promo_code` / `promotion_redemptions`.
- **Lô hạn dùng (Date)**: `owner`, `branch_manager`, `warehouse`.
  - Thêm lô mới: Tự động cộng `initial_qty` vào tồn khả dụng `branch_products` (nếu bật đồng bộ tồn) và ghi `stock_movements`.
  - Xuất hủy lô (`disposed`): Đưa `remaining_qty = 0`, `status = 'disposed'`, trừ phần tồn còn lại khỏi `branch_products` (không để âm) và ghi `stock_movements`.
  - Xóa lô tạo nhầm: Chỉ cho xóa nếu chưa có `order_item_picks` tham chiếu; tự trừ lại phần `remaining_qty` đã cộng vào tồn.
- **Khách hàng & Hội viên**: `owner`, `branch_manager`, `cskh`.
  - SĐT hiển thị mặc định che (`0906***104`); tra cứu SĐT đầy đủ yêu cầu cờ `can_search_customer_phone` + nhập lý do lưu `audit_logs`.
  - Điều chỉnh điểm (`manual_adjust`): Không cho phép số dư điểm âm (`balance_after >= 0`), bắt buộc nhập lý do và ghi `loyalty_ledger` + `audit_logs`.

## 3. Tiêu chí Nghiệm thu (Acceptance Criteria)
- [ ] **AC-1**: Xóa được Sản phẩm, Ngành hàng, Vùng giao, Khung giờ, Mã khuyến mại mới tạo (chưa có đơn) trực tiếp từ giao diện Admin kèm hộp thoại xác nhận; đồng bộ mất khỏi `/api/v1/catalog` và ghi `audit_logs`.
- [ ] **AC-2**: Chặn xóa (`409`) và báo lỗi tiếng Việt rõ ràng khi thử xóa bản ghi đang có liên kết (ví dụ ngành hàng đang có sản phẩm hoặc mã đã sử dụng).
- [ ] **AC-3**: Tại `/inventory/batches-expiry`, tạo được lô Date mới (hạn dùng tháng/năm, SL, giá vốn), sửa thông tin lô, xuất hủy lô hết hạn và xóa lô tạo nhầm; tồn kho đồng bộ đúng.
- [ ] **AC-4**: Tại `/customers`, tạo được hồ sơ khách mới, sửa ghi chú/thẻ/mức rủi ro, cộng/trừ điểm thưởng ghi vào `loyalty_ledger`, và tra cứu SĐT có ghi `audit_logs`.
- [ ] **AC-5**: `npm run build` thoát mã `0`, Playwright E2E pass 100% không có lỗi API ngoài luồng, dữ liệu test trong DB được dọn sạch hoàn toàn, deploy production `HTTP 200`.
