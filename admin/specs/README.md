# Thư mục Đặc tả Tính năng — `specs/` (Spec-Driven Development)

Mỗi tính năng hoặc phân hệ mới tại `Konni_Mart_Admin` được lưu thành một thư mục riêng:

```text
specs/
  <ten-module>/
    spec.md     # Yêu cầu nghiệp vụ, phân quyền RBAC, ngoại lệ, tiêu chí nghiệm thu (AC)
    plan.md     # Thiết kế DB migration, API /api/v1/admin/*, UI Admin & kế hoạch kiểm thử
    tasks.md    # Danh sách task nhỏ theo thứ tự phụ thuộc + tiến độ
```

## Mẫu nhanh `spec.md`
```markdown
# Spec: <Tên phân hệ / tính năng>

## 1. Mục tiêu & Phạm vi
- Vấn đề vận hành cần giải quyết:
- Không nằm trong phạm vi (Out of scope):

## 2. Phân quyền RBAC & Luồng nghiệp vụ
- Vai trò được phép thao tác:
- Luồng chính (Happy path):
- Đồng bộ sang Mini App (nếu có):

## 3. Ràng buộc Dữ liệu, Ngoại lệ & Audit Log
- Ràng buộc giao dịch / Idempotency / Version conflict:
- Sự kiện bắt buộc ghi `audit_logs`:
- Các trường hợp lỗi cần chặn (400 / 403 / 409):

## 4. Tiêu chí Nghiệm thu (Acceptance Criteria)
- [ ] AC-1: ...
- [ ] AC-2: ...
```

## Mẫu nhanh `plan.md`
```markdown
# Plan: <Tên phân hệ / tính năng>

## 1. Database / Migration (nếu có)
## 2. Backend API (`server/` & `api/`)
## 3. Frontend Admin (`src/`)
## 4. Kế hoạch Kiểm thử (Unit + Playwright E2E + Dọn DB test)
```

## Mẫu nhanh `tasks.md`
```markdown
# Tasks: <Tên phân hệ / tính năng>

- [ ] T1: Backend API & kiểm tra phân quyền RBAC
- [ ] T2: Giao diện Admin & xử lý trạng thái lỗi/loading
- [ ] T3: Build, Playwright E2E, kiểm tra ảnh chụp & đối chiếu toàn bộ AC
```
