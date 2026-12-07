# Bằng chứng Phase 2 — 08/12/2026

- Flutter analyze: không có issue.
- Flutter test: 87/87 đạt (84 ca cũ và 3 ca profile/gallery/variant mới).
- Flutter widget với phông Segoe UI/Roboto test mapping + Material icons: 320px/chữ 200% đạt, ảnh detail-320-200.png đã được xem. Fixture dùng placeholder, không giả ảnh hàng thật; chưa phải iPhone.
- Flutter build web --release --no-wasm-dry-run: exit 0.
- Admin npm run check, npm run build: exit 0; còn cảnh báo chunk lớn.
- Admin npm test: 21 pass, 0 fail; suite PostgreSQL mặc định vẫn skip theo guard.
- PostgreSQL Phase 2 opt-in: 1/1 đạt, 0 skip; mã thử KM261208-0183, profile snapshot giữ nguyên sau cập nhật, quote cũ bị từ chối, 8 vai trò, CMS version/reference/rollback. Xem postgres-evidence.json.
- PostgreSQL Phase 1 shared regression: 1/1 đạt sau thay đổi fingerprint/snapshot, giữ tính chống trùng và nhả tồn một lần. Không sửa stock-ledger.mjs.
- Read-only cleanup: 0 branch/SKU/group/category/order thử còn lại, 1 branch mặc định. Data readiness: 19 SKU cũ còn giữ, 0 SKU đang bán, 74/74 bảng bật RLS.
- Migration 004 và 005: chạy --schema-only thành công, không bootstrap owner hoặc seed lại dữ liệu/CMS/giá/tồn.
- Root npm run build: exit 0; cảnh báo chú thích Zod/tree-shaking và chunk lớn hiện có. Không sửa/stage React đang dở.
- Runtime: chưa deploy backend Phase 2 hoặc App khách, chưa promote domain; Phase 1 candidate giữ nguyên. G2 dữ liệu thật, form Admin mới và iPhone vẫn mở.

Log Flutter: D:/MyProjects/MIni_App/phase2-flutter-final.log. API contract cho Antigravity: admin/docs/PHASE2_API_HANDOFF.md. Không có URI, mật khẩu hoặc token trong bằng chứng commit.