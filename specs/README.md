# Thư mục Đặc tả Tính năng — `specs/` (Spec-Driven Development)

Mỗi tính năng hoặc module mới (mức độ trung bình/lớn) được tổ chức thành một thư mục riêng:

```text
specs/
  <ten-module>/
    spec.md     # Yêu cầu nghiệp vụ, luồng người dùng, ngoại lệ, tiêu chí nghiệm thu
    plan.md     # Thiết kế kỹ thuật (UI, API, DB, rủi ro, kiểm thử)
    tasks.md    # Danh sách task nhỏ theo thứ tự phụ thuộc + trạng thái
```

## Mẫu nhanh `spec.md`
```markdown
# Spec: <Tên tính năng>

## 1. Mục tiêu & Phạm vi
- Bài toán cần giải quyết:
- Không nằm trong phạm vi (Out of scope):

## 2. Đối tượng & Luồng nghiệp vụ
- Luồng chính (Happy path):
- Các trạng thái & chuyển đổi hợp lệ:

## 3. Trường hợp Ngoại lệ & Ràng buộc
- Mất mạng / Hết tồn / Đổi giá / Quá hạn:
- Quyền truy cập & Bảo mật:

## 4. Tiêu chí Nghiệm thu (Acceptance Criteria)
- [ ] AC-1: ...
- [ ] AC-2: ...
```

## Mẫu nhanh `plan.md`
```markdown
# Plan: <Tên tính năng>

## 1. Thay đổi API / Database
## 2. Thay đổi Giao diện & State
## 3. Chiến lược Kiểm thử (Unit / Playwright E2E)
## 4. Rủi ro & Phương án Rollback
```

## Mẫu nhanh `tasks.md`
```markdown
# Tasks: <Tên tính năng>

- [ ] T1: ...
- [ ] T2: ...
- [ ] T3: Kiểm thử E2E & đối chiếu toàn bộ AC trong spec.md
```
