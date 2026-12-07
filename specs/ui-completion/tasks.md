# Checklist thực hiện

- [x] Xác nhận người dùng muốn SDD, không phải HDD.
- [x] Rà lớp Page/Sheet, state và API trong Flutter hiện có.
- [x] Phân biệt đã có giao diện với còn thiếu UX/dữ liệu/API.
- [x] Ghi đặc tả, thứ tự, tiêu chí và phụ thuộc; đối chiếu không tạo UI biến thể/tài khoản giả.
- [ ] T1: Hoàn thiện tìm kiếm brand/unit và trạng thái lỗi — SEARCH-01..03.
- [ ] T2: Checkout lỗi trường/vùng/slot và thẻ tiền — CHECKOUT-01.
- [ ] T3: Màn kết quả/pending và một hành động tiếp theo — RECEIPT-01.
- [ ] T4: Theo dõi đơn/hủy/nhận đồng thời — ORDER-01.
- [ ] T5: Preview mua lại có đổi giá/tồn/quy cách; không thay SKU.
- [ ] T6: Hỗ trợ/đổi trả có tiến độ, chứng cứ sau khi chốt API.
- [ ] T7: Tài khoản khách/tra cứu, chính sách retry, yêu thích và đánh giá.
- [ ] T8: SKU thật + hợp đồng biến thể/gallery/bộ lọc; triển khai sau dữ liệu.
- [ ] T9: Xác minh Zalo phía backend và quyền lịch sử trước UI liên kết/điểm.
- [ ] T10: Nghiệm thu iPhone/staging đối chiếu đủ ba nơi; chưa có bằng chứng thì giữ chưa đạt.

Đợt này chỉ hoàn thành khảo sát/SDD, chưa sửa UI hay API. Người dùng chưa được yêu cầu nhập dữ liệu trẻ em để hoàn thành bất kỳ mục nào.

## Checklist v2

- [x] Ghi state model xuyên màn hình và ma trận tình huống trong journeys-v2.md.
- [x] Bổ sung 8 chuỗi kiểm thử đa sự cố và contract cần phối hợp Admin.
- [ ] T0a: Test server committed nhưng lưu giỏ/xóa pending lỗi; tách success khỏi cleanup.
- [ ] T0b: Xác thực response order/intent/owner/branch theo contract, không chỉ prefix KM.
- [ ] T0c: Map error code với mức chắc chắn đã/chưa ghi đơn; không bỏ pending vì timeout.
- [ ] T0d: Rà verify Zalo và quyền tra cứu/claim trước UI cross-device/loyalty.
- [ ] T11: Duyệt hành vi UI/CTA/giữ nháp theo từng ID trong ma trận, đánh dấu có test/bằng chứng thay vì chỉ done theo trang.
- [ ] T12: Chạy 8 chuỗi nghiệm thu, map UI/API/DB/Admin, iPhone thật, dữ liệu thật được duyệt.

Bản v2 là mở rộng đặc tả, chưa tuyên bố đã xử lý toàn bộ tình huống hay sửa lỗi chưa tái hiện.

## Tiến độ theo phase

Kế hoạch chi tiết: [phases.md](phases.md). Trạng thái hiện tại: chỉ tài liệu kế hoạch đã hoàn thành.

- [ ] Phase 0: Baseline, contract, môi trường, UI state và dữ liệu đầu vào — G0.
- [ ] Phase 1: Phiên/ownership, gửi/khôi phục và cleanup — G1.
- [ ] Phase 2: SKU/biến thể, dữ liệu mẹ bé và CMS — G2.
- [ ] Phase 3: Home/danh mục/tìm kiếm/chi tiết — G3.
- [ ] Phase 4: Giỏ/người nhận/vùng/slot/quote/checkout — G4.
- [ ] Phase 5: Receipt/tracking/hủy/mua lại — G5.
- [ ] Phase 6: Hậu mãi/chứng cứ/hoàn tiền/đánh giá — G6.
- [ ] Phase 7: Tài khoản/địa chỉ/chính sách/thông báo — G7.
- [ ] Phase 8: Tích hợp/iPhone/data readiness/rollout — G8.
- [ ] Phase 9: Theo dõi sau phát hành/runbook/tối ưu — G9.

## Cập nhật Phase 0–1 ngày 07/12/2026

Phần code/mock-test đã triển khai tại [phase-01](../phase-01/tasks.md), 84 Flutter tests và 14 backend tests đạt. G0/G1 staging/iPhone chưa đóng, chưa phát hành Production. Các checkbox phase ở trên giữ chưa đạt cho tới khi đủ bằng chứng nghiệm thu thật.

## Phase 2 ngày 08/12/2026

Phần API/model/Flutter đã triển khai và nghiệm thu kỹ thuật tại [phase-02](../phase-02/acceptance.md): 87 Flutter test, 21 backend test mặc định, PostgreSQL scoped fixture Phase 2 và hồi quy Phase 1 đạt. Migration 004/005 additive đã áp trên KONNI bằng --schema-only. Chưa có SKU đang bán; G2 data readiness/form Admin/iPhone chưa đóng. Không dùng checkbox kỹ thuật để khẳng định đã mở bán.
