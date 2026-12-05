# AGENTS.md — Quy ước Phát triển cho Codex tại `Konni_Mart_Admin`

## 1. Bối cảnh & Phân vai
- Kho này (`D:\MyProjects\Konni_Mart_Admin`) chứa **Backend API (`/api/v1`)** và **Admin Konni Mart** (tách riêng hoàn toàn khỏi Zalo Mini App tại `D:\MyProjects\Konni_Mart`).
- **Codex phụ trách**: Toàn bộ tầng Backend API (`server/`) và kiểm thử tích hợp/nghiệm thu (`tests/`) trên **Supabase PostgreSQL**.
- **Antigravity phụ trách**: Giao diện vận hành Admin (`src/`) bám đúng hợp đồng `/api/v1`.

## 2. Nguồn Sự thật Bắt buộc Đọc Trước Khi Code
1. `docs/DATABASE_DESIGN.md` — Thiết kế PostgreSQL v3 đã chốt (ba con số độc lập `agreed` / `fulfilled` / `settlement`, 5 trục trạng thái trên `orders`, sổ tồn trung tâm, ngưỡng `10 phút / 15 phút / ±5%`, tách `buyer` khỏi `recipient`).
2. `docs/API_CONTRACT.md` — Hợp đồng REST + SSE `/api/v1` cho cả Mini App và 8 nhóm menu Admin + 5 ca nghiệm thu bắt buộc.
3. `migrations/001_konni_mart_schema.sql` & `migrations/002_seed_pilot.sql` — **62 bảng PostgreSQL đã được migrate và bật RLS 100% trên Supabase**.
4. `server/stock-ledger.mjs` — Lõi sổ tồn trung tâm (giữ, xuất bàn giao, nhả, cách ly hàng lạnh, bán lẻ tại quầy) đã pass kiểm thử đồng thời.

## 3. Các Quy tắc Cứng (Tuyệt đối Tuân thủ)
- **KHÔNG** quay lại SQLite hay lưu cục JSON thô kiểu cũ (`data TEXT`). Chỉ dùng PostgreSQL (`pg`) bất đồng bộ qua `server/db.mjs`. If cần bổ sung cột/index, tạo file mới `migrations/003_*.sql` (idempotent) và chạy `npm run db:migrate`, không sửa lịch sử migration đã chạy.
- **Tiền tệ & Khối lượng**: 100% số nguyên `VND` và `gram`. Không dùng số thực cho tiền.
- **Ba con số trên mọi đơn & dòng hàng**: Luôn trả đủ `amounts.agreed`, `amounts.fulfilled`, `amounts.settlement` (kèm `collectMoreDueVnd` và `refundDueVnd`).
- **An toàn giao dịch & Đồng thời**:
  - Khóa `branch_products` theo thứ tự `ORDER BY product_id ASC FOR UPDATE` (dùng lại hoặc mở rộng `server/stock-ledger.mjs`).
  - Mọi thao tác ghi nhạy cảm phải kiểm tra `Idempotency-Key` và/hoặc `expectedVersion` (`409 VERSION_CONFLICT` kèm bản ghi hiện hành nếu lệch phiên bản).
  - Không tự hủy đơn COD quá 10 phút chưa nhận (chỉ đưa vào cảnh báo SLA / hàng đợi `urgentNow`).
  - Hàng cân ký: nhẹ hơn `<= allow_underweight_pct` (mặc định `5%`) tự tính tiền theo gram thực cân; vượt dung sai hoặc vượt trần phụ thu (`line_overage_cap_vnd` / `order_overage_cap_vnd`) phải tạo `order_customer_confirmations`. Nếu thiếu do cửa hàng, giữ nguyên quyền lợi `freeship_qualified_at_commit` và `promo_qualified_at_commit`.
  - Hàng `explicit_customer_approval_only` (sữa công thức / dị ứng / ăn kiêng) và dòng `is_must_have = true`: hết 10 phút chờ **không** đồng nghĩa khách đồng ý thay; chặn `pack` khi còn bất kỳ dòng `shortage_resolution = 'pending_resolution'`.
  - Tách biệt `buyer_customer_id` / `buyer_session_id` khỏi `recipient_phone`. Đơn mã `LOCAL-...` bị từ chối ở API bán thật.
- **Bảo mật**: Không bao giờ in `DATABASE_URL`, mật khẩu hay khóa bí mật ra log/terminal/test.

## 4. Lệnh Kiểm tra Trước Khi Hoàn tất
```bash
npm run db:migrate
npm run check
npm test
npm run build
```

## 5. Quy trình Phát triển theo Đặc tả (Spec-Driven Development — SDD)
Cửa hàng vận hành thực tế là **Konni Mart Cam Ranh — Hệ thống Siêu thị Nhật Bản** (Hàng nội địa Nhật Bản · Đồ dùng Mẹ & Bé · Combo đi sinh · Sữa – Bỉm – Ăn dặm; không kinh doanh rau thịt cân ký hay hàng đông lạnh). Mọi tính năng mới, phân hệ vận hành hoặc thay đổi nghiệp vụ lớn (biến thể Size bỉm/Số sữa, Combo đi sinh, quét mã vạch JAN Nhật, quản lý Date lô Sữa/TPCN, VietQR Webhook, Zalo ZNS, POS tại quầy...) áp dụng quy trình SDD dựa trên `docs/constitution.md` và thư mục `specs/<module>/`:

1. **Constitution**: Đối chiếu `docs/constitution.md`, `docs/DATABASE_DESIGN.md` và `docs/API_CONTRACT.md`.
2. **Specify (`specs/<module>/spec.md`)**: Chốt rõ nghiệp vụ, phân quyền 8 vai trò RBAC, ràng buộc giao dịch/tồn kho/tiền tệ, trường hợp ngoại lệ và **Tiêu chí nghiệm thu (Acceptance Criteria)**.
3. **Clarify**: Hỏi làm rõ ngay mọi điểm thiếu, mâu thuẫn hoặc lựa chọn nghiệp vụ trước khi thiết kế.
4. **Plan (`specs/<module>/plan.md`)**: Thiết kế migration (nếu cần), endpoint `/api/v1/admin/*`, giao diện Admin, đồng bộ sang Mini App (`/api/v1/catalog` / `/api/v1/policies`) và chiến lược kiểm thử.
5. **Checklist**: Kiểm tra chéo tính nhất quán DB ↔ API ↔ UI ↔ RBAC ↔ Audit Log.
6. **Tasks (`specs/<module>/tasks.md`)**: Chia nhỏ task theo thứ tự phụ thuộc (DB → Backend → Frontend → E2E).
7. **Analyze**: Rà soát lại toàn bộ `spec.md`, `plan.md`, `tasks.md` để loại bỏ lỗ hổng trước khi viết code.
8. **Implement**: Triển khai đúng chuẩn code, giữ nguyên Design System Admin, không thêm tính năng thừa.
9. **Converge**: Chạy `npm run build`, Playwright E2E + kiểm tra DB thực tế + kiểm tra ảnh chụp giao diện, dọn sạch dữ liệu test trong DB và đối chiếu từng AC trong `spec.md` trước khi báo hoàn tất.

### Quy tắc Rút gọn (Fast-Track)
- Sửa nhỏ cục bộ (đổi chữ, tinh chỉnh CSS, sửa 1 bug đơn giản không đổi nghiệp vụ/schema/RBAC): làm thẳng không cần tạo `specs/<module>/`, vẫn bắt buộc xác minh build & test liên quan.
- Tính năng mới hoặc nghiệp vụ nhiều bước: bắt buộc đi theo SDD theo mẫu tại `specs/README.md`.
