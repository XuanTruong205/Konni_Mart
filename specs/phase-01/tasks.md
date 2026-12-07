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
- [x] PostgreSQL thật: người dùng duyệt shared KONNI; fixture chi nhánh riêng đạt gửi đồng thời/mất phản hồi/khôi phục/nhận/hủy và cleanup.
- [ ] iPhone vật lý và đối chiếu App/PostgreSQL/Admin cùng mã đơn.
- [x] Phát hành backend ứng viên --skip-domain và xác minh catalog capability bằng Edge.
- [ ] Nghiệm thu iPhone, sau đó promote domain và phát hành/kiểm bản App khách.

Chi tiết kết quả và giới hạn: [evidence.md](evidence.md). G0/G1 local implementation sẵn sàng nghiệm thu; không đánh dấu phase đạt toàn bộ khi staging/iPhone chưa chạy.

Báo cáo nghiệm thu lại ngày 07/12/2026: [acceptance.md](acceptance.md). Chưa đóng gate staging/iPhone/runtime.

- [x] Lệnh test:phase1:postgres kiểm cách ly, schema/RLS/migration; kiểm thực tế từ chối thiếu config và cùng project, không lộ giá trị kết nối.
- [x] Chuẩn bị ca HTTP proxy cắt phản hồi sau xử lý; chưa thực thi PostgreSQL thật.
- [x] Chuẩn bị [15 ca nghiệm thu thiết bị và phát hành](device-acceptance.md).
- [x] Kiểm tra Supabase bằng phiên trình duyệt: project hiện có là đích backend; chưa có branch; tạo branch cần Pro và tạo project Free bị chặn hạn mức.
- [x] Người dùng thay lựa chọn tài khoản khác bằng shared KONNI, xác nhận giới hạn ghi thử; dùng URI hiện có, không tạo project mới.
