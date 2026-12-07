# Plan

1. Đọc baseline + contract/migration/stock ledger; kiểm env chỉ boolean/so sánh trong bộ nhớ, không in URI.
2. Áp kỹ năng tdd qua ranh giới công khai đã chốt trong Phase 0–1: mỗi ca fail -> sửa tối thiểu -> pass. Storage/HTTP là system boundaries.
3. Tách server success khỏi cleanup: pending giữ nếu persistCart=false hoặc delete lỗi; lastOrder giữ; warning không throw vào submit. Mua tiếp khóa đến cleanup đạt.
4. Snapshot payload trước await; context phải khớp intent khi capability v1. Không chỉ startsWith KM. Client cũ còn hoạt động với response additive.
5. Backend thêm capability/context/processing và chặn account binding chưa có verifier, bảo toàn quyền session. Không triển khai Zalo verifier giả.
6. Widget pending/receipt + hồi quy toàn bộ; Flutter analyze/test/web build; npm build root, check/test/build admin theo phạm vi. DB ghi chỉ trên đích cách ly xác minh. Browser fixture chặn request ghi thật.
7. Ghi bằng chứng/giới hạn; commit/push codex. Không migrate hoặc data apply trên production.

8. Thêm lệnh nghiệm thu riêng kiểm cách ly + schema/RLS/migration trước ghi, xuất aggregate report vào test-results (Git ignored). Chuẩn bị ma trận iPhone và trình tự backend trước App; không bỏ qua gate khi hạ tầng chưa có.

9. Theo xác nhận mới, nghiệm thu Phase 1 bằng shared scoped branch: preflight chỉ đọc -> fixture HTTP thật trên PostgreSQL -> cleanup -> đọc xác minh -> lưu mã đơn và số tồn/slot. Không migrate/seed lại database KONNI. Phát hành ứng viên với --skip-domain, chỉ promote khi gate thiết bị/runtime đạt.
