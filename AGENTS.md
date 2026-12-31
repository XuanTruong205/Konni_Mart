# AGENTS.md — Quy ước Phát triển theo Đặc tả (SDD) cho `Konni_Mart` (Zalo Mini App)

## 1. Phạm vi Dự án
- Kho này (`D:\MyProjects\Konni_Mart`) chứa **Zalo Mini App bán hàng Konni Mart Cam Ranh — Hệ thống Siêu thị Nhật Bản** (Hàng nội địa Nhật Bản · Đồ dùng Mẹ & Bé · Combo đi sinh · Sữa – Bỉm – Ăn dặm · Mỹ phẩm & TPCN Nhật; địa chỉ `35 Đường 22/8, P. Cam Linh, TP. Cam Ranh`, Zalo/Hotline `0906 50 01 04`), kết nối trực tiếp tới Backend API `/api/v1` và cơ sở dữ liệu PostgreSQL tại `D:\MyProjects\Konni_Mart_Admin`.
- Nguyên tắc cốt lõi toàn dự án được lưu tại `docs/constitution.md`.

## 2. Quy trình Spec-Driven Development (SDD) Bắt buộc
Mọi tính năng mới, luồng nghiệp vụ phức tạp hoặc thay đổi liên quan đến đặt hàng, thanh toán, tồn kho, hạn sử dụng (Date), biến thể size/số sữa, combo đi sinh, đổi trả đều áp dụng quy trình SDD (rút gọn khi chỉ sửa nhỏ giao diện/text/bug cục bộ để không lãng phí token):

1. **Constitution**: Đối chiếu `docs/constitution.md` và hợp đồng API trước khi đề xuất giải pháp.
2. **Specify (`specs/<module>/spec.md`)**: Đặc tả rõ đối tượng sử dụng, luồng nghiệp vụ, trạng thái, trường hợp ngoại lệ (mất mạng, đổi giá, hết hàng, cân lệch, rớt phiên) và **tiêu chí nghiệm thu (Acceptance Criteria)**.
3. **Clarify**: Hỏi làm rõ ngay các điểm mơ hồ, mâu thuẫn nghiệp vụ hoặc quyết định UX trước khi thiết kế/code.
4. **Plan (`specs/<module>/plan.md`)**: Thiết kế thay đổi UI, state, API contract, khả năng tương thích ngược và phương án kiểm thử.
5. **Checklist**: Rà soát tính đầy đủ, nhất quán giữa Mini App và Backend Admin (`/api/v1`).
6. **Tasks (`specs/<module>/tasks.md`)**: Chia nhỏ thành các task độc lập theo thứ tự phụ thuộc.
7. **Analyze**: Đối chiếu chéo `spec.md` ↔ `plan.md` ↔ `tasks.md` để chặn sai sót trước khi code.
8. **Implement**: Triển khai từng task theo đúng chuẩn code, Design System Konni Mart và hợp đồng API.
9. **Converge**: Chạy build + kiểm thử tự động (Playwright E2E / unit test), đối chiếu từng tiêu chí nghiệm thu trong `spec.md` và kiểm tra trực quan giao diện trước khi báo hoàn tất.

### Quy tắc Rút gọn (Fast-Track)
- Sửa nhỏ (đổi nhãn chữ, tinh chỉnh CSS, sửa 1 lỗi hiển thị cục bộ không đổi nghiệp vụ/API): **không** cần tạo bộ file `specs/<module>/`, làm trực tiếp và xác minh build/UI.
- Tính năng mới hoặc sửa luồng nghiệp vụ nhiều màn hình: **bắt buộc** đi theo SDD và lưu tài liệu tại `specs/<module>/` theo mẫu trong `specs/README.md`.

## 3. Quy tắc Cứng của Mini App
- **Đồng bộ thật với `/api/v1`**: Không hardcode dữ liệu giả; mọi dữ liệu sản phẩm, giá, tồn kho, khuyến mại, vùng giao, CMS và chính sách lấy từ `/api/v1/catalog` và `/api/v1/policies`.
- **An toàn đặt hàng**: Giữ `Idempotency-Key` chống trùng đơn, hỗ trợ khôi phục kết quả khi rớt mạng (`/order-requests/:key`), chặn gửi mã đơn thử `LOCAL-...` lên API bán thật.
- **Minh bạch hàng Mẹ & Bé / Nội địa Nhật**: Hiển thị rõ số lượng đặt vs thực giao, thỏa thuận hết hàng (`default_oos_action`), món bắt buộc (`isMustHave`), không tự ý đổi Sữa công thức / Size bỉm / TPCN khi chưa có xác nhận của khách.
- **Bảo mật & Riêng tư**: Tách biệt phiên người mua (`buyer`) khỏi SĐT người nhận (`recipient`); không in bí mật/token ra log.

## 4. Kiểm tra Trước Khi Hoàn tất
- `flutter analyze` đạt `No issues found!`, `flutter test` và `flutter build web --base-href /storefront/ --release` thoát mã `0`.
- Kiểm tra giao diện không tràn khung trên mobile (320px/390px) & desktop, không có lỗi API ngoài dự kiến.

## 5. Tự động Dùng Knowledge Graph (`graphify`)
- Khi hỏi hoặc sửa liên quan đến kiến trúc, luồng hoạt động hoặc quan hệ giữa nhiều file, nếu đã tồn tại `graphify-out/graph.json` thì **luôn ưu tiên tra cứu qua `graphify` (`query` / `path` / `explain`)** trước khi quét file thô.
- Với sửa nhỏ cục bộ (đổi nhãn chữ, tinh chỉnh CSS, sửa 1 lỗi hiển thị) thì sửa trực tiếp để không tốn token.
- Không tự ý rebuild toàn bộ graph trên mọi câu hỏi; chỉ cập nhật bằng `--update` khi có thay đổi lớn về cấu trúc hoặc khi người dùng yêu cầu.

## 6. Bắt buộc Đọc & Áp dụng Skill Liên quan
- Trước khi bắt đầu bất kỳ yêu cầu nào (thiết kế/sửa giao diện, sửa lỗi, tối ưu, bảo mật, viết kế hoạch, kiểm thử, deploy...), **luôn đối chiếu danh sách skill sẵn có và đọc `SKILL.md` của các skill phù hợp trước khi hành động** (không đi tắt bỏ qua skill).
- Nhóm skill ưu tiên theo loại việc:
  - Thiết kế / làm đẹp / redesign giao diện: `design-taste-frontend`, `frontend-design`, `web-design-guidelines`, `core-components` (và `mobile-design` cho Mini App).
  - Điều tra / sửa lỗi: `systematic-debugging`, `test-fixing`.
  - Kiến trúc / tìm luồng nhiều file: `graphify`, `architecture`, `software-architecture`.
  - Bảo mật / API / DB: `security-review`, `api-security-best-practices`, `database-design`.
  - Hoàn tất & xác minh: `verification-before-completion`, `lint-and-validate`.
- Khi trả lời, nêu ngắn gọn đang áp dụng skill nào (nếu có skill phù hợp).
