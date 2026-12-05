# Constitution — Nguyên tắc Nền tảng Konni Mart Cam Ranh (Admin & Backend)

Tài liệu này là **Bước 1 (Constitution)** trong quy trình Spec-Driven Development (SDD) cho `D:\MyProjects\Konni_Mart_Admin` — hệ thống quản trị cho **Konni Mart Cam Ranh (Hệ thống Siêu thị Nhật Bản: Hàng nội địa Nhật Bản · Đồ dùng Mẹ & Bé · Combo đi sinh · Sữa – Bỉm – Ăn dặm · 35 Đường 22/8, P. Cam Linh, TP. Cam Ranh · Hotline/Zalo 0906 50 01 04)**.

## 1. Kiến trúc & Nguồn Sự thật
- **Backend**: Node.js + Express (`/api/v1` và `/api/v1/admin/*`) chạy trên PostgreSQL (Supabase), triển khai serverless qua `api/` trên Vercel.
- **Admin UI**: React + TypeScript + Vite (`src/`), dùng chung Design System (`admin.css`, `catalog.css`, `orders.css`, `overview.css`).
- **Tài liệu nền bắt buộc đối chiếu**:
  - `docs/DATABASE_DESIGN.md` & `migrations/001_konni_mart_schema.sql` (62 bảng, RLS bật 100%).
  - `docs/API_CONTRACT.md` (hợp đồng REST cho cả Mini App và Admin).

## 2. Nguyên tắc Bất biến
1. **Toàn vẹn dữ liệu & Giao dịch**: Tiền là số nguyên `VND`, khối lượng là số nguyên `gram`; khóa dòng `FOR UPDATE` theo thứ tự chuẩn; kiểm tra `Idempotency-Key` và `expectedVersion` (`409` khi xung đột).
2. **Bảo mật & Phân quyền (RBAC + PII)**:
   - Kiểm tra đúng vai trò chi nhánh (`owner`, `branch_manager`, `warehouse`, `picker`, `shipper`, `cskh`, `content_editor`, `accountant`).
   - Mở khóa SĐT khách bắt buộc có cờ `can_search_customer_phone`, lý do rõ ràng và ghi `audit_logs`.
   - Duyệt kép 2 người (Dual-Control) cho khoản hoàn tiền `> 500.000 ₫`.
   - Không in secrets/credentials ra terminal, log hay test.
3. **Không làm tính năng thừa**: Giữ Sidebar gọn gàng, mọi màn hình đều phục vụ thao tác vận hành thật và đồng bộ tức thì sang Mini App.
4. **Quy tắc Git & Triển khai**: Luôn xác minh `npm run build` + Playwright E2E + dọn sạch dữ liệu test trong DB trước khi commit trên nhánh làm việc; chỉ push remote khi người dùng yêu cầu.
