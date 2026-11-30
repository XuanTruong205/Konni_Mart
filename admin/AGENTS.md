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
