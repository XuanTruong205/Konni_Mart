# Tasks — 07/12/2026

- [x] Đọc baseline/contract/schema/ledger; giữ phạm vi codex.
- [x] Baseline Flutter 65/65; kiểm kê env an toàn, chưa có đích staging được xác minh.
- [x] P1-03 cleanup failure tái hiện fail -> fix -> pass.
- [x] P1-01/02 payload snapshot/storage failure.
- [x] P1-04 response ID/schema/context/key/branch.
- [x] P1-05/06 recovery/error/owner matrix, replay/conflict HTTP.
- [x] P1-07 HTTP identity/lookup guards; không giả verify.
- [x] P1-08 UI/widget/ảnh 320px chữ 200%.
- [x] Analyze; 84 Flutter tests; 14 backend tests; build App/root/Admin đạt.
- [x] Test ghi DB opt-in, khác project; không fallback production.
- [x] Chuẩn bị fixture checkout PostgreSQL độc lập SKU/zone/branch seed; kiểm cú pháp đạt.
- [ ] PostgreSQL cách ly: cấu hình, chạy fixture và nghiệm thu đồng thời trên DB thật.
- [ ] iPhone vật lý và đối chiếu App/PostgreSQL/Admin cùng mã đơn.
- [ ] Phát hành backend/App sau gate staging, xác minh runtime.

Chi tiết kết quả và giới hạn: [evidence.md](evidence.md). G0/G1 local implementation sẵn sàng nghiệm thu; không đánh dấu phase đạt toàn bộ khi staging/iPhone chưa chạy.

Báo cáo nghiệm thu lại ngày 07/12/2026: [acceptance.md](acceptance.md). Chưa đóng gate staging/iPhone/runtime.

- [x] Lệnh test:phase1:postgres kiểm cách ly, schema/RLS/migration; kiểm thực tế từ chối thiếu config và cùng project, không lộ giá trị kết nối.
- [x] Chuẩn bị ca HTTP proxy cắt phản hồi sau xử lý; chưa thực thi PostgreSQL thật.
- [x] Chuẩn bị [15 ca nghiệm thu thiết bị và phát hành](device-acceptance.md).
- [x] Kiểm tra Supabase bằng phiên trình duyệt: project hiện có là đích backend; chưa có branch; tạo branch cần Pro và tạo project Free bị chặn hạn mức.
- [ ] Mở hạn mức hoặc cung cấp tài khoản/đích thử riêng, sau đó lấy URI và chạy nghiệm thu DB.
