# Kế hoạch hoàn thiện giao diện theo SDD

## Cơ sở và giới hạn

Rà soát ngày 07/12/2026 dựa mã Flutter và API local, đối chiếu tài liệu nghiệm thu trước. Chưa chạy app hay test mới trong đợt viết kế hoạch, không lấy các số test cũ làm bằng chứng cho thay đổi chưa triển khai. React/constitution cũ mô tả công nghệ khác Flutter; giữ nguyên tài liệu của công việc khác, dùng Flutter thực tế và bất biến backend làm cơ sở cho phạm vi này.

## Hướng thiết kế

- Màu: nền #FFFDFB, bề mặt trắng #FFFFFF, phụ #F8E8EB, hành động #C8102E, chữ #2D2528. Không thêm gradient/icon trang trí.
- Chữ hệ thống theo nền tảng, body 14–16, nhãn 12–13, tiêu đề 20–25; kiểm tra text scale thay vì cố định chiều cao.
- Giữ header/tabs hiện có. Nội dung trái, nhóm theo quyết định khách cần đưa ra; sheet dùng cho thao tác ngắn, trang riêng cho đổi trả/mua lại dài. Một CTA chính cố định khi cần.
- Giữ tên KONNI MART, nhận diện hàng Nhật/mẹ bé; thông tin địa phương ở điểm bán/vùng giao. Không tự vẽ logo hoặc tạo gallery giả.

## Các đợt có thể nghiệm thu

1. **Tìm đúng và hoàn tất mua**: tìm kiếm thống nhất tên/brand/unit; Checkout lỗi theo trường, tóm tắt tiền; receipt/pending rõ. Tái sử dụng state đặt đơn, không viết lại idempotency.
2. **Theo dõi và xử lý đơn**: danh sách, chi tiết, hủy, mua lại. Tách widget khỏi file orders.dart khi cần, giữ hợp đồng và quyền; làm riêng spec trạng thái trước code.
3. **Sau mua và tài khoản khách**: hỗ trợ/đổi trả, đánh giá, yêu thích, chính sách, tra cứu. Upload chứng cứ cần hợp đồng backend và quyền trước. Bổ sung retry và giữ nháp.
4. **Đúng sản phẩm mẹ bé**: SKU thật, nhóm biến thể, size/số sữa, ảnh bao bì/gallery và bộ lọc. DB/API trước rồi UI; hỗ trợ client/dữ liệu cũ, không mặc định SKU khi nhóm thiếu dữ liệu.
5. **Tài khoản bền vững**: sửa xác minh Zalo phía server, ownership/claim/lookup, sau đó mới liên kết phiên, nhiều địa chỉ, điểm và thông báo. Expo WebView không đồng nghĩa SDK Zalo đã khả dụng.
6. **Chốt mở bán**: iPhone thật, dữ liệu sản phẩm thật, trải nghiệm lỗi/chậm, khung giờ hết chỗ và một đơn staging đối chiếu App/PostgreSQL/Admin.

## Kiểm tra và rollback

Mỗi đợt map tiêu chí -> task -> file -> test -> ảnh kiểm chứng. Chạy Flutter analyze/test/build web; npm build kho theo AGENTS; API thay đổi phải check/test/build backend. Không chạy migration ghi production chỉ để đủ checklist. Giao diện rollback qua commit; CMS revision tách riêng. Chỉ đánh dấu xong khi có bằng chứng mới cho đúng phạm vi.

## Điều chỉnh thứ tự theo v2

0. Chốt contract kết quả tạo đơn/khôi phục/ownership, test server success nhưng storage cleanup lỗi, whitelist lỗi bỏ pending và response sai schema. Không bật định danh nếu server chưa verify thật.
1. Duyệt bộ trạng thái và copy cho DISC/CART/ADDR/SLOT/MONEY/SEND/ORDER/AFTER/ID/ACCESS tại journeys-v2.md.
2. Triển khai theo từng hành trình có thể nghiệm thu, giữ thứ tự phụ thuộc API -> state -> UI -> test -> ảnh -> đối chiếu Admin/DB. Không triển khai đồng loạt chỉ theo danh sách trang.
3. Nghiệm thu 8 chuỗi lỗi kết hợp trong mục 7 trước khi kết luận luồng hoàn tất. Đây là kế hoạch, chưa sửa UI/API.

## Kế hoạch phase chính thức

[Kế hoạch triển khai Phase 0–9](phases.md) quy định phạm vi, phụ thuộc, gate và truy vết cả 78 tình huống. Khi khác thứ tự sơ bộ ở trên, áp dụng phases.md. Bắt đầu Phase 0 -> 1; không đánh dấu UI hoàn tất chỉ vì đã có trang.
