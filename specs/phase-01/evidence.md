# Bằng chứng Phase 0–1 — 07/12/2026

## Kết luận và gate

Phần triển khai local hoàn tất; **G0/G1 nghiệm thu môi trường thật chưa đóng**. Không chạy migrate, đặt đơn hoặc đổi dữ liệu Production. Không triển khai Vercel hay cập nhật Expo trong đợt này. Verifier Zalo thật chưa triển khai: tính năng bind/claim bị từ chối rõ ràng, không mô phỏng.

## Baseline và môi trường

- Baseline Flutter trước thay đổi: 65/65 pass.
- Đã đọc nhánh codex, quy trình AGENTS, contract/database schema/stock ledger; giữ nguyên thay đổi React và file khác không thuộc phase.
- Kiểm kê cấu hình chỉ xuất boolean: backendConfigPresent=true, stagingConfigPresent=false, isolatedTargetVerified=false, writeTestsEnabled=false. Không in/copy URI/secret. Hai vị trí đã kiểm tra là môi trường backend hiện tại và checkout backend cũ; không khẳng định không có staging ở nơi khác.
- Expo là Flutter web trong WebView. Không suy ra đã có xác minh SDK Zalo hoặc đã kiểm tra iPhone thật.

## Yêu cầu -> thay đổi -> bằng chứng

| ID | Code | Bằng chứng mới |
|---|---|---|
| P1-01 | flutter_app/lib/shop.dart | Test sửa nested payload trong khi bootstrap chờ, snapshot vẫn nguyên; hồi quy cùng key/body và restart; 2 lớp khóa ordering/pending giữ nguyên |
| P1-02 | shop.dart | Secure storage ghi intent throw -> 0 order POST, giỏ còn, có INTENT_STORAGE_UNAVAILABLE |
| P1-03 | shop.dart, orders.dart | Tái hiện test đỏ delete storage lỗi trước sửa; sau sửa trả đúng mã, giữ pending/khóa. Test persistCart=false và retry -> không gửi đơn mới |
| P1-04 | api.dart, shop.dart, admin/server/app.mjs, storefront.mjs | Context sai key, thiếu, sai branch, tiền âm và ID sai đều không accepted. Strict intent khôi phục qua restart. Capability và context additive |
| P1-05 | shop.dart, storefront.mjs | TIMEOUT/5xx/session/conflict/unknown giữ pending; HTTP replay cùng key trả cùng mã, payload khác conflict; recovery missing/processing/completed tách biệt |
| P1-06 | shop.dart, tests hồi quy | Test owner khác không resend; clearDevice chặn pending; khôi phục dùng phiên ban đầu, không xóa phần giỏ chưa mua |
| P1-07 | admin/server/storefront.mjs | HTTP không DB: ID/token client không bind account, claim không khả dụng, phone không đọc đơn khác phiên, customer_id cũ không mở rộng list |
| P1-08 | orders.dart, main.dart | Widget cleanup title đã ghi nhận, có retry, không resend; receipt giữ mã và không overflow ở 320px/200%; copy lookup nói đúng scope phiên |

HTTP tests sử dụng fixture tại ranh giới database, không chứng minh locking/atomicity PostgreSQL thật. Stock ledger không bị sửa. Chưa chạy lại ca hai request tranh SKU cuối trên staging đợt này.

## Lệnh kiểm tra

- Flutter analyze: pass, no issues.
- Flutter test: **84/84 pass**, gồm 19 ca mới trong order_safety_test.dart và 65 ca cũ.
- Flutter build web --release --no-wasm-dry-run: pass. Không thay entry production hoặc lưu test fixture trong build phát hành.
- Root npm run build: pass (cảnh báo chunk lớn hiện có).
- admin npm run check và npm run build: pass (cảnh báo chunk lớn hiện có).
- admin npm test: **14 ca pass**, không fail; các test/suite ghi PostgreSQL chưa cấu hình được skip rõ. Không gọi skip là đã nghiệm thu DB.
- git diff --check: kiểm trước commit.
- Ảnh receipt kiểm thử đã xem: artifact tại workspace phase01/receipt-cleanup-320-200.png. Có test font riêng để không dùng ảnh phông Ahem ô vuông; phông này không được thêm vào app. Ảnh dùng MaterialApp fixture để kiểm hình học, không thay đánh giá theme/runtime iPhone.

## Thay đổi tương thích cần biết

- Backend cần phát hành trước App để client mới nhận orderRequestContractVersion=1. Nếu server cũ chưa công bố capability, client hỗ trợ legacy có kiểm ID định dạng và branch nếu có; không tuyên bố đã dùng strict context trên runtime cũ.
- Account-wide history/loyalty và lost-session lookup chỉ bằng mã+phone không còn được mở bởi cơ chế chưa verified. Phiên gốc vẫn xem đơn. Sau khi triển khai cần có quy trình hỗ trợ mất phiên và verifier Zalo thật trước khi bật cross-device.
- Bộ test cũ trước đây tự dùng DATABASE_URL được đổi sang đích opt-in: KONNI_CHECKOUT_TEST_DATABASE_URL + KONNI_TEST_DATABASE_ISOLATED=1, kiểm ref khác project production. Profile test cần thêm KONNI_PROFILE_DB_TEST=1. Không dùng --legacy-peer-deps.

## Việc còn lại trước khi đóng gate

1. Cấu hình và xác minh Supabase test riêng, giữ bí mật ngoài chat/Git. Chạy lại PG integration với fixture đúng dữ liệu hiện tại; bộ checkout cũ còn dùng SKU/zone seed nên phải tách fixture trước khi nghiệm thu, không bật lại hàng mẫu.
2. Nghiệm thu submit/recovery/cleanup cùng đơn trên App, orders và Admin; kiểm đồng thời giữ tồn đúng một lần trên PostgreSQL.
3. iPhone thật: mạng chậm/mất mạng, kill/reopen, Back, storage unavailable, phiên hết hạn và lookup mất quyền; xác nhận copy/CTA.
4. Phát hành backend additive, xác nhận capability/guard rồi App; rollback code có kiểm soát, không rollback về bind Zalo giả. Chưa có verifier thì giữ capability accountLinkingEnabled=false.

Phase 2 chỉ chuẩn bị dữ liệu/model độc lập; không dùng tiến độ giao diện để đóng các gate an toàn chưa nghiệm thu.

Ảnh fixture đã xem và lưu cùng commit: [receipt cleanup 320px / 200%](receipt-cleanup-320-200.png).

## Nghiệm thu lại — 07/12/2026

84/84 Flutter và 14 ca backend tiếp tục đạt; Admin check/build đạt. Đã thay fixture PostgreSQL seed bằng branch/SKU/zone/slot riêng cho từng lần chạy. Bộ DB chưa chạy do thiếu cấu hình cách ly. Catalog Production trả 200 nhưng chưa có capability Phase 1. Xem [acceptance.md](acceptance.md) cho ma trận gate và các bước nghiệm thu thiết bị.
Flutter web release build chạy lại đạt (exit 0); chưa phát hành runtime.

## Tiếp nối: công cụ nghiệm thu và điều kiện Supabase

- node --check runner và fixture HTTP: đạt.
- Kiểm CLI thiếu config và URI cùng project (placeholder): cả hai từ chối exit 2, không có sentinel mật khẩu trong output. Không gọi database ở các ca từ chối này.
- Lệnh nghiệm thu với môi trường thực: not_run / STAGING_CONFIG_REQUIRED. Report tại admin/test-results/phase1-postgres.json (không commit).
- Admin npm run check và npm test chạy lại: đạt; 14 ca không DB đạt, các bộ PostgreSQL vẫn skip. Root npm run check cũng đạt, không sửa/stage các file React đang dở.
- Supabase UI đã xác minh quota và nhánh; chi tiết trong acceptance.md. Chưa có URI riêng để ghi thử. Không thay thế bằng database đang dùng.
- Fixture proxy sau commit và 15 ca thiết bị đã chuẩn bị, chưa coi là bằng chứng thực thi PostgreSQL/iPhone.
- Admin npm run build chạy lại: đạt, còn cảnh báo kích thước chunk. Người dùng chọn đăng nhập tài khoản Supabase khác còn quota Free; đã mở phiên đăng nhập riêng, chưa có staging mới.

## PostgreSQL dùng chung — đã được duyệt và thực thi

Đỏ: test chế độ shared chưa có export, thất bại; sau khi cơ chế xét duyệt yêu cầu xác nhận phạm vi, đã gỡ test tạm và giữ guard. Sau xác nhận rõ của người dùng, triển khai exception chỉ cho fixture Phase 1; 2 test chọn đích đạt. Các suite khác vẫn gọi isolatedTestDatabase, không được mở ghi lên KONNI.

Preflight shared và ca tích hợp thực đã đạt. Bằng chứng cùng mã KM261207-0123, các số tồn/slot và kiểm dọn dữ liệu ở postgres-evidence.json. Bộ backend mặc định: 15 pass, 0 fail; ca PG được chạy riêng qua lệnh opt-in, không suy từ skip trong npm test. Admin check/build đạt, còn cảnh báo chunk lớn. Flutter không đổi trong đợt này; kết quả 84/84 của đợt trước vẫn được ghi riêng.

## Runtime ứng viên đã kiểm chứng

Deployment ứng viên READY, --skip-domain; Edge đọc trực tiếp JSON catalog xác nhận capability v1 và khóa account binding. Chưa promote domain, chưa phát hành App mới, chưa nghiệm thu iPhone vật lý. Chi tiết cùng trạng thái bảo vệ được ghi trong candidate-evidence.json. Secret bypass CLI tự sinh đã được thu hồi, không tắt Vercel Authentication.
