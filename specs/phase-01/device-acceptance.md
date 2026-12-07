# Phase 1 — Nghiệm thu iPhone và phát hành

Trạng thái 07/12/2026: **chưa thực hiện trên iPhone vật lý**. Không đánh dấu đạt từ widget test, trình duyệt desktop hoặc build.

## Điều kiện bắt đầu

1. `cd admin; npm run test:phase1:postgres -- --shared-branch` phải exit 0, `status=passed`, không có bài bị bỏ qua. Báo cáo ở `admin/test-results/phase1-postgres.json`.
2. Theo lựa chọn đã duyệt, backend ứng viên và bản Flutter thử dùng chung Supabase KONNI; chỉ dùng dữ liệu chi nhánh thử riêng. Admin dùng cùng backend. Không chuyển URI PostgreSQL vào Flutter/Expo. App chỉ nhận URL HTTPS công khai của API qua `KONNI_API_BASE_URL`.
3. Catalog trên URL thử phải trả `orderRequestContractVersion=1` và `identity.accountLinkingEnabled=false`. Chưa có Zalo verifier thật thì không bật liên kết tài khoản.
4. Dữ liệu test có nhãn rõ, thuộc chi nhánh thử riêng, không dùng SKU/chi nhánh thật cho thao tác nghiệm thu. HTTP integration tự dọn fixture ngay sau chạy; muốn thử bằng người cần chuẩn bị fixture có vòng đời riêng trong staging, không tái dùng ID đã bị dọn.
5. Ghi lại commit App/backend, URL API, model iPhone, iOS, Expo Go/WebView hoặc bản iOS native và thời gian. Kết quả Expo WebView không chứng minh SDK Zalo hoặc bản iOS native.

## Ma trận thao tác

| Ca | Thao tác | Kết quả bắt buộc | Bằng chứng |
|---|---|---|---|
| D01 | Mở App thử, chọn SKU test, địa chỉ trong vùng, slot còn chỗ | Hiện phí/tổng chính xác trước xác nhận | Ảnh checkout, tổng VND |
| D02 | Đổi sang địa chỉ ngoài vùng rồi bấm tiếp | Chặn tạo đơn, giữ giỏ/người nhận; không tự chọn vùng khác | Ảnh lỗi và không có đơn mới |
| D03 | Hai máy cùng lấy suất giao cuối | Một đơn thành công, máy còn lại nhận hết chỗ, giữ nháp để chọn lại | Hai kết quả, capacity không vượt trần |
| D04 | Bấm đặt nhiều lần khi mạng chậm | Khóa nút, một intent/key; chỉ một đơn và một lần giữ tồn | Receipt và đối chiếu DB |
| D05 | Ngắt mạng sau gửi nhưng trước khi thấy receipt | Hiện đang kiểm tra, không báo đã thất bại chắc chắn; không cho tạo intent mới | Quay màn hình và mã sau recovery |
| D06 | Bật mạng lại, bấm kiểm tra kết quả | Trả cùng mã đơn đã commit; tồn và suất giao không tăng thêm | Cùng mã App/API/DB/Admin |
| D07 | Đóng hẳn App ở D05 rồi mở lại | Khôi phục intent đã lưu, cùng phiên/key/body; không xóa phần giỏ chưa mua | Quay màn hình mở lại |
| D08 | Back/đổi tab khi đang gửi | Khi quay lại vẫn thấy yêu cầu chờ, không có đường gửi đơn mới ngoài ý muốn | Ảnh trạng thái và số đơn |
| D09 | Mạng lỗi trước khi server nhận | Recovery not_found cho thử lại cùng intent; một đơn sau kết nối lại | Cùng key trong bằng chứng test không chứa token |
| D10 | Phiên hết hạn hoặc bị đổi khi còn pending | Giữ intent/nháp, chỉ dẫn hỗ trợ/khôi phục; không tự gửi bằng phiên khác | Ảnh CTA/lỗi quyền |
| D11 | Phiên khác nhập mã đơn và SĐT người nhận | Không đọc được đơn không thuộc phiên; không lộ nội dung người nhận | Kết quả từ chối |
| D12 | Mở receipt, reload, vào danh sách và chi tiết | Giữ mã đơn, tiền, trạng thái nhất quán; phân biệt server đã ghi nhận và nhân viên đã nhận | Ảnh 3 màn hình và Admin |
| D13 | Admin nhận đơn rồi App tải lại; thao tác Admin với version cũ | App cập nhật trạng thái; version cũ bị 409, không ghi đè | Cùng mã, version và trạng thái |
| D14 | Hủy hợp lệ, bấm lại hoặc kiểm tra sau mất phản hồi | Hủy đúng một lần; nhả tồn/suất giao một lần | DB trước–sau, App/Admin |
| D15 | Bàn phím mở, chữ lớn 200%, màn hình hẹp | Không tràn ngang, lỗi đọc được, CTA/đóng modal truy cập được | Ảnh và thông số chữ |

Lỗi secure storage và cleanup sau commit đã có test tự động. Chỉ đánh dấu kiểm chứng trên thiết bị nếu có cách tái hiện có kiểm soát ở bản thử; không xóa dữ liệu thiết bị khi còn intent chờ chỉ để ép lỗi.

## Biểu mẫu kết quả

| Mục | Giá trị |
|---|---|
| Người chạy / thời điểm | Chưa chạy |
| Thiết bị / iOS / runtime | Chưa chạy |
| Commit App / backend / URL thử | Chưa cấu hình |
| Mã đơn trên App / orders / Admin | Chưa có bằng chứng |
| D01–D15 | Chưa chạy |
| Lỗi còn mở | PostgreSQL shared-scoped đã đạt; chưa có thiết bị nghiệm thu kết nối |

Không ghi SĐT thật, sessionToken, URI database, password hoặc access token vào ảnh/báo cáo/Git.

## Trình tự phát hành sau khi đạt

1. Đạt PostgreSQL + các ca iPhone trên staging; lưu kết quả và lỗi đã xử lý.
2. Phát hành backend additive trước, đọc catalog kiểm capability và guard quyền qua HTTP; không đặt đơn khách làm smoke test.
3. Build/phát hành App trỏ đúng backend; kiểm phiên cũ và pending qua nâng phiên bản, sau đó nghiệm thu runtime.
4. Rollback phải giữ tương thích intent/context và không mở lại binding Zalo chưa verified. Lỗi checkout tăng thì tạm dừng nhận đơn theo cấu hình vận hành, giữ nguyên đơn đã nhận.
