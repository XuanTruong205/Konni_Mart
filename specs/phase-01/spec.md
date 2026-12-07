# Phase 0–1: đặt đơn an toàn

07/12/2026. Ranh giới kiểm thử đã được giao trong kế hoạch phase: Shop.place/recover qua HTTP/storage, và createApp qua HTTP. Không test private method. Không chỉnh React/Admin UI hoặc tạo đơn Production.

## Baseline/contract

- Flutter web/Expo không chứng minh SDK Zalo. API/PostgreSQL trong admin/. Đích database test phải được xác minh độc lập, không dựa tên staging. Test client dùng HTTP/storage fixture; backend HTTP guard dùng pool fixture; ghi DB chỉ sau khi xác minh cách ly.
- Contract additive: catalog orderRequestContractVersion=1. Order/recovery completed trả requestContext {version:1,idempotencyKey,branchId}; không expose token/hash phiên. Client yêu cầu context theo capability/intent đã lưu; context có mặt luôn phải khớp. Legacy vẫn hỗ trợ ID định dạng KM + ngày + số và branch nếu có.
- missing/not_found chỉ là thời điểm tra cứu, retry cùng key/payload. processing là request chưa có order. Không bỏ pending vì timeout/5xx/auth/conflict/unknown.
- Zalo chưa có verifier thật: disable binding/claim/lookup cấp quyền từ phone; customer_id cũ không mở rộng quyền account. Đơn cùng session vẫn truy cập được. Không giả đăng nhập Zalo.

## Tiêu chí

| ID | Hành vi |
|---|---|
| P1-01 | Intent snapshot trước await; bấm lặp/restart/mất mạng giữ cùng key/body/owner/branch |
| P1-02 | Storage ghi intent lỗi: không POST orders, giữ giỏ/form, lỗi có mã |
| P1-03 | Server success nhưng lưu giỏ/delete pending lỗi: trả đúng mã đơn, giữ khóa/cảnh báo; retry cleanup không tạo đơn |
| P1-04 | Sai ID/schema/context/key/branch: không success, giữ pending |
| P1-05 | Lỗi chắc chắn chưa commit được xử lý theo contract; các lỗi mơ hồ giữ pending |
| P1-06 | Recovery thiếu/đổi owner không tạo phiên mới hay resend; clearDevice chặn pending |
| P1-07 | Chặn identity giả/claim/lookup mở quyền chưa verify; bearer session vẫn làm việc |
| P1-08 | UI phân biệt chưa rõ kết quả với đã nhận nhưng local cleanup lỗi, receipt không mất mã |

G0/G1 ghi nghiệm thu staging/iPhone riêng; code/mock pass không đồng nghĩa Production đã an toàn toàn bộ. Không thay schema.

## Bổ sung nghiệm thu tiếp nối

Lệnh công khai npm run test:phase1:postgres (trong admin/) phải từ chối thiếu cấu hình, chưa opt-in hoặc cùng project. Preflight chỉ đọc schema/RLS/lịch sử migration. Không tự migrate/seed database đang dùng. Kết quả PostgreSQL passed không tự đổi trạng thái iPhone hay bản phát hành thành đạt. Báo cáo không chứa URI/token/raw lỗi kết nối.

Ca HTTP PostgreSQL bổ sung: proxy nhận trọn phản hồi đã commit rồi cắt socket client, đồng thời có yêu cầu cùng key; recovery và replay phải giữ cùng mã, tồn/slot chỉ giữ một lần. Chỉ xem đạt sau thực thi trên PostgreSQL cách ly.

## Thay đổi phạm vi được duyệt: dùng chung KONNI

Người dùng chọn dùng chung KONNI và xác nhận cho phép chế độ --shared-branch: tạo/dọn chi nhánh, SKU, nhân viên, phiên và đơn thử có ID riêng; không sửa đơn/tồn của chi nhánh thật; chấp nhận bộ đếm mã đơn chung có thể có khoảng trống. Đây thay điều kiện bắt buộc project riêng cho riêng ca Phase 1, không mở quyền cho các bộ PostgreSQL khác.

Mặc định runner vẫn yêu cầu project cách ly. Chỉ --shared-branch mới bật KONNI_PHASE1_SHARED_BRANCH_TEST trong tiến trình con; không lưu cờ này vào .env. Fixture dùng danh mục inactive, branch không phải mặc định, dữ liệu có UUID riêng. Cần kiểm tra dọn dữ liệu bằng truy vấn chỉ đọc sau chạy. Không giả lập isolationVerified=true.
