# Konni Mart Admin & Unified Backend API (`/api/v1`)

Kho mã nguồn độc lập cho **Backend API (`/api/v1`)** và **Admin Konni Mart** (vận hành vòng đời đơn thực phẩm trên Supabase PostgreSQL), tách biệt hoàn toàn với kho Zalo Mini App tại `../Konni_Mart`.

## Cấu trúc thư mục
- `migrations/` — Bộ SQL chuẩn hóa PostgreSQL (62 bảng có bật RLS bảo mật 100%, hỗ trợ sổ tồn trung tâm, lô FEFO, cân thực tế ±5%, thay món có hạn 10 phút, tách Người mua / Người nhận và đối soát COD).
- `scripts/migrate.mjs` — Công cụ chạy migration tự động & khởi tạo chi nhánh đầu tiên (`konni-main`).
- `server/` — Backend Express + PostgreSQL (`db.mjs`, `stock-ledger.mjs`, `app.mjs`, `index.mjs`).
- `src/` — Giao diện Web Admin Konni Mart (React + TypeScript + Vite).
- `tests/` — Kiểm thử tích hợp & đồng thời thực tế trực tiếp trên PostgreSQL.

## Lệnh sử dụng
```bash
npm run db:migrate            # Chạy các bản migration mới (idempotent)
npm run db:reset-and-migrate  # Xóa toàn bộ bảng cũ và dựng lại từ đầu (chỉ dùng môi trường thử nghiệm)
npm run check                 # Kiểm tra kiểu TypeScript
npm test                      # Chạy bộ test giao dịch & đồng thời trên Supabase
npm run dev:api               # Chạy API server tại http://localhost:4000
npm run dev:web               # Chạy giao diện Admin tại http://localhost:5174
npm run build                 # Build bản production cho Admin
```
