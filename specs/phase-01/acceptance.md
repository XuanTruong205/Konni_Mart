# Nghiệm thu Phase 1 — 07/12/2026

## Kết luận

**Chưa đủ điều kiện đóng Phase 1.** Kiểm thử tự động local đạt; chưa có bằng chứng giao dịch PostgreSQL cách ly, nghiệm thu iPhone vật lý hoặc runtime phát hành mới.

Baseline triển khai: commit `328094a` trên `codex`. Đợt nghiệm thu này bổ sung fixture PostgreSQL độc lập; không thay giao diện hoặc dữ liệu vận hành.

## Bằng chứng chạy lại

| Kiểm tra | Kết quả | Giới hạn |
|---|---|---|
| Flutter analyze | Đạt, không có issue | Phân tích tĩnh |
| Flutter test | 84/84 đạt | HTTP/storage fixture và widget; không phải iPhone thật |
| Backend npm test | 14 đạt, 0 thất bại | Các test/suite PostgreSQL bị skip khi thiếu đích cách ly |
| Admin npm run check | Đạt | TypeScript |
| Admin npm run build | Đạt | Còn cảnh báo chunk trên 500 kB |
| Flutter build web --release --no-wasm-dry-run | Đạt, exit 0 | Build local, chưa phát hành |
| Fixture PostgreSQL mới | node --check đạt; chưa thực thi DB | Không coi skip là đạt nghiệp vụ |
| Production GET /api/v1/catalog | HTTP 200; chưa có orderRequestContractVersion/accountLinkingEnabled | Chưa công bố capability Phase 1; không suy diễn toàn bộ deployment từ một endpoint |

Không chạy db:migrate: chưa xác minh đích ghi cách ly và Phase 1 không thay schema. Không đặt đơn Production, không lấy DATABASE_URL làm đích thử thay thế.

## Đối chiếu tiêu chí

| Tiêu chí | Local | Còn phải nghiệm thu thực tế |
|---|---|---|
| P1-01: snapshot, gửi lặp, restart giữ nguyên intent | Đạt | Hai request đồng thời trên PostgreSQL chỉ có một đơn/một lần giữ tồn |
| P1-02: không gửi đơn nếu không lưu được intent | Đạt | Hành vi storage/runtime trên thiết bị |
| P1-03: server nhận nhưng cleanup lỗi vẫn giữ mã đơn | Đạt | Mở lại app, recovery và cleanup trên cùng phiên thật |
| P1-04: kiểm ID/schema/context/key/branch | Đạt | Backend phát hành capability v1 trước App |
| P1-05: kết quả mơ hồ không cho tạo đơn mới | Đạt | Mất phản hồi sau commit và đối chiếu bản ghi DB |
| P1-06: quyền sở hữu, phiên cũ và giỏ chưa mua | Đạt | Kiểm trên thiết bị và phiên thật |
| P1-07: không mở quyền bằng identity chưa verified | Đạt | Kiểm guard sau phát hành; Zalo verifier thật vẫn ngoài phạm vi |
| P1-08: receipt/cảnh báo/CTA đúng trạng thái | Đạt qua widget | iPhone thật, bàn phím, mạng chậm và vòng đời app |

## Bộ PostgreSQL đã chuẩn bị

`admin/tests/storefront-supabase.test.mjs` tạo branch, SKU, danh mục, vùng giao và khung giờ mang ID ngẫu nhiên riêng. Không phụ thuộc carrot, Quận 7 hoặc chi nhánh seed; không sửa sức chứa khung giờ của cửa hàng. Dọn fixture theo chính branch/ID của lần chạy, kể cả đơn đã commit nhưng client chưa giữ được mã.

Ca kiểm thử chuẩn bị: xác minh địa chỉ; báo giá theo phí vùng; gửi đồng thời cùng key; recovery completed cùng mã/context; một đơn/một giữ tồn/một suất giao; đổi payload bị conflict; khung giờ hết chỗ; phiên khác không đọc được đơn/request; Admin thấy cùng mã, nhận đơn có kiểm version; hủy lặp chỉ nhả tồn và suất giao một lần. Đây là ca HTTP API, không thay thế thao tác giao diện App/Admin trên iPhone thật. Ca proxy được bổ sung ở đợt tiếp nối bên dưới.

Chỉ bật sau khi cấu hình trong `admin/.env` (không đưa giá trị vào Git/chat):

```dotenv
KONNI_CHECKOUT_TEST_DATABASE_URL=<URI project Supabase thử riêng>
KONNI_TEST_DATABASE_ISOLATED=1
```

Helper phải xác nhận project ref khác `DATABASE_URL`; tên project có chữ staging không đủ chứng minh cách ly. Kiểm tra hiện tại: backendConfigPresent=true, stagingConfigPresent=false, isolatedTargetVerified=false, writeTestsEnabled=false.

## Điều kiện đóng nghiệm thu tiếp theo

1. Xác minh đích staging riêng, schema/migrations đúng phiên bản; chạy bộ PostgreSQL và ghi bằng chứng commit/tồn/slot trước-sau cùng mã đơn.
2. Dùng App và Admin kết nối cùng staging: đặt đơn, đối chiếu cùng mã tại receipt, bảng orders và danh sách/chi tiết Admin.
3. iPhone vật lý: (a) địa chỉ trong/ngoài vùng và slot vừa hết chỗ; (b) ngắt mạng sau gửi, bấm lại, đóng/mở app vẫn cùng đơn, không mất giỏ chưa mua; (c) phiên hết hạn/đổi phiên và cleanup lỗi có CTA đúng, không cho gửi đơn mới khi kết quả chưa rõ.
4. Sau khi gate staging đạt, phát hành backend trước App; đọc lại catalog và kiểm guard/runtime mới. Ghi URL, phiên bản, thiết bị/iOS, thời điểm và kết quả. Không đóng Phase 1 chỉ bằng build thành công.

Log local: `D:/MyProjects/MIni_App/phase01/acceptance-flutter.log`, `D:/MyProjects/MIni_App/phase01/acceptance-api.log`, `D:/MyProjects/MIni_App/phase1-acceptance/backend.log`. Không có URI/token trong báo cáo.

## Kiểm tra tiếp nối theo yêu cầu tự lấy URI

Đã vào phiên Supabase đăng nhập trên Edge. Tổ chức Xuan Truong chỉ hiển thị KONNI; project ref khớp kết nối backend đang dùng (so sánh trong bộ nhớ, không in URI). Trang Branches chưa có nhánh thử; tạo nhánh yêu cầu Pro. Trang New Project bị chặn vì chủ tài khoản đã đủ hai project Free trên các tổ chức (KONNI và một project MedicalHealthcareMobileAppSql). Không dừng/xóa project khác hoặc mua gói khi chưa được người dùng chọn.

Đã khôi phục DATABASE_URL hiện có từ checkout backend cũ vào admin/.env của repo hợp nhất; file được Git ignore, test writes vẫn tắt. Đây là kết nối đang dùng, **không phải đã cấu hình staging riêng**.

Đã bổ sung cd admin; npm run test:phase1:postgres. Lệnh hỗ trợ URI staging alias SUPABASE_STAGING_DB_URL nhưng vẫn kiểm project khác DATABASE_URL và yêu cầu KONNI_TEST_DATABASE_ISOLATED=1. Preflight đọc schema/RLS/migrations trước khi chạy fixture; không tự migrate. Thiếu cấu hình và cùng project đều được kiểm chứng trả exit 2 và không lộ sentinel mật khẩu. Báo cáo hiện tại: status=not_run, reason=STAGING_CONFIG_REQUIRED. npm wrapper có thể trả exit 1; exit 2 là mã trực tiếp của runner.

Ca fixture đã nâng cấp để cắt socket sau khi API đã xử lý đơn, thay cho chỉ đọc lại kết quả POST. Cú pháp đạt; ca PostgreSQL vẫn chưa chạy. Bộ không DB tiếp tục 14 đạt/0 lỗi, Admin typecheck đạt; không có thay đổi mã Flutter trong đợt tiếp nối.

Xem [checklist iPhone/phát hành](device-acceptance.md). Toàn bộ gate PostgreSQL, iPhone và runtime tiếp tục để mở; không đánh dấu hoàn tất từ tài liệu/bộ chạy đã chuẩn bị.
