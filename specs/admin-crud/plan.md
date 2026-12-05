# Plan: Hoàn thiện CRUD Admin (Nhóm 1 & Nhóm 2)

## 1. Backend API (`server/admin-ops.mjs`)
Không cần migration DB mới. Bổ sung 11 endpoint chuẩn `/api/v1/admin/*` (đều khớp sẵn regex `validAdminRoute` trong `api/admin.mjs`):
- **Nhóm 1 (Delete an toàn trong transaction + `audit_logs`)**:
  1. `POST /catalog/products/delete` (`{ id }`)
  2. `POST /catalog/categories/delete` (`{ id }`)
  3. `POST /operations/zones/delete` (`{ id }`)
  4. `POST /operations/slots/delete` (`{ id }`)
  5. `POST /promotions/delete` (`{ code }`)
- **Nhóm 2 (Lô Date & Khách hàng/Hội viên)**:
  6. `GET /inventory/batches/workspace` (trả `batches`, `products` để chọn sản phẩm khi nhập lô, và thống kê cận Date / hết hạn)
  7. `POST /inventory/batches/upsert` (tạo/sửa lô Date; tùy chọn `syncStock` cộng tồn vào `branch_products` + `stock_movements`)
  8. `POST /inventory/batches/dispose` (xuất hủy lô về `status = 'disposed'`, `remaining_qty = 0`, trừ tồn nếu còn)
  9. `POST /inventory/batches/delete` (xóa lô tạo nhầm chưa có `order_item_picks`)
  10. `GET /customers/workspace` (trả danh sách khách kèm `phone_masked`, `order_count`, `lifetime_spent_vnd`, `points_balance`, `tier_name`, `risk_level`, `internal_tags`, `internal_note`)
  11. `POST /customers/upsert` (tạo/sửa hồ sơ khách: `fullName`, `phone`, `riskLevel`, `internalTags`, `internalNote`, tự khởi tạo `loyalty_accounts` khi tạo mới)
  12. `POST /customers/adjust-points` (cộng/trừ điểm `manual_adjust` trong transaction `FOR UPDATE`, kiểm tra `balance_after >= 0`, ghi `loyalty_ledger` + `audit_logs`)

## 2. Frontend Admin (`src/`)
- **Nhóm 1 — Thêm nút Xóa (với confirm an toàn)** vào:
  - `CatalogPanel.tsx` (nút `Xóa` trên dòng Sản phẩm & dòng Ngành hàng)
  - `OperationsConfig.tsx` (nút `Xóa` trên dòng Vùng giao & dòng Khung giờ)
  - `PromotionsPanel.tsx` (nút `Xóa` trên dòng Mã khuyến mại)
- **Nhóm 2 — Tạo 2 Panel chuyên biệt thay thế `AdminList` read-only**:
  - `InventoryBatchesPanel.tsx`: 4 KPI (Tổng lô, Đủ chuẩn bán, Cận Date <= 60 ngày, Hết hạn/Đã hủy), lọc theo trạng thái/tìm mã lô/tên SP, Drawer `+ Nhập lô Date mới` & `Sửa lô`, nút `Xuất hủy` và `Xóa`.
  - `CustomersPanel.tsx`: 4 KPI (Tổng khách hàng, Khách mua lặp lại, Tổng điểm lưu hành, Khách cần lưu ý/chặn COD), thanh **Tra cứu SĐT có Audit Log** (gọi `POST /api/v1/admin/customers/search-by-phone`), Drawer `+ Thêm khách hàng` / `Sửa hồ sơ` (gắn thẻ `Mẹ bầu`, `Bé 0-6m`, `Khách VIP`...) và Drawer `Cộng / Trừ điểm`.
- **Routing (`App.tsx` & `AdminList.tsx`)**:
  - Gắn `InventoryBatchesPanel` cho tab `batches` của `Lô hạn dùng & Tồn kho` và `CustomersPanel` cho tab `customers` của `Khách hàng & Hội viên`.

## 3. Kế hoạch Kiểm thử
- `npm run build` (`tsc --noEmit && vite build`).
- Playwright E2E `verify_crud_all.mjs` kiểm thử đầy đủ:
  - Tạo → Xóa Sản phẩm, Ngành hàng, Vùng giao, Khung giờ, Mã khuyến mại (và test chặn xóa ngành hàng đang có SP).
  - Tạo lô Date → Sửa lô → Xuất hủy lô → Xóa lô tạo nhầm.
  - Tạo khách hàng → Sửa ghi chú/tag → Cộng điểm thưởng (+50) → Kiểm tra `loyalty_ledger` → Tra cứu SĐT có Audit Log.
  - Chụp ảnh giao diện `crud_batches.png`, `crud_customers.png` và dọn sạch 100% dữ liệu test trong DB.
