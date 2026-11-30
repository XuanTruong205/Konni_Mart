# Phối hợp Storefront và Admin: giao hàng

Đây là đề xuất hợp đồng API để hai nhánh thống nhất, chưa phải endpoint đã triển khai. Storefront hiện chỉ dùng `delivery.areas` dạng chuỗi trong `/api/catalog`, quote hiện tại và trạng thái đơn từ API. Không suy diễn phí theo vùng, giờ đến hoặc địa chỉ đã được xác minh.

Storefront đã có adapter và giao diện v1 để kiểm thử bằng fixture trong `tests/delivery-checkout.spec.ts`. Backend thật hiện chưa hỗ trợ; không bật giao diện mới cho khách trước khi Admin triển khai và hai bên kiểm thử tích hợp. Không chỉnh backend hoặc Admin trong nhánh này.

## Kích hoạt và payload v1 đã chuẩn bị

Backend chỉ công bố `delivery.contractVersion: 1` trong `/api/catalog` khi toàn bộ API bên dưới đã hoạt động. Không có trường này: tiếp tục luồng cũ. Phiên bản khác: chặn đặt hàng, giữ giỏ và thông tin người nhận; không hạ cấp âm thầm về phí cũ. Cần giữ `delivery.areas` và `supportPhone` cho client cũ.

- `GET /api/delivery/areas`: `{ revision, areas: [{ id, name, active }] }`.
- `POST /api/delivery/verify-address`: `{ areaId, address, candidateId? }`. Trả một trong ba shape:
  - `{ status: "verified", verificationId, areaId, address, expiresAt }`.
  - `{ status: "ambiguous", candidates: [{ id, label }] }`; khách chọn rồi gửi lại cùng địa chỉ và `candidateId`.
  - `{ status: "unsupported", message }`.
- `GET /api/delivery/slots?areaId=...&date=YYYY-MM-DD`: `{ revision, slots: [{ id, startsAt, endsAt, cutoffAt, available }] }`.
- Các API giao hàng dùng Bearer phiên khách và `Cache-Control: no-store`, bao gồm xác minh và lấy lựa chọn. Thời điểm là ISO có offset, ngày giao theo `Asia/Ho_Chi_Minh`. Tiền là số nguyên VND không âm.
- `delivery` trong quote và order là `{ areaId, slotId, verificationId, expiresAt }`; hạn này là hạn xác minh do server cấp, không tin giá trị client tự gửi. Khi có `delivery`, quote trả shape Quote hiện tại cộng `delivery` khớp yêu cầu và `expiresAt` riêng cho báo giá. Khi không có `delivery`, giữ quote cũ cho giỏ, dùng làm tạm tính hàng/ưu đãi; client v1 không tuyên bố phí đó là phí cuối cùng.
- Order giữ `Idempotency-Key`, `expectedFingerprint`, `customer`, `items`, `coupon`, `paymentMethod: "cod"`; thêm `delivery`. `deliveryArea` cũ chỉ phục vụ tương thích, backend v1 lấy vùng thực từ ID và xác minh. Snapshot đơn phải chứa nội dung giao được server xác nhận, không chỉ tham chiếu dữ liệu có thể đổi.
- Server phải kiểm tra địa chỉ trong `customer` khớp nội dung đã xác minh (thống nhất chuẩn hóa khoảng trắng), vùng, giờ chốt, sức chứa và hạn quote trong transaction. Không tin `expiresAt`, phí hoặc hạn client gửi. Khóa đã tạo đơn phải được tra trước kiểm tra hết hạn/sức chứa khi retry.
- Nếu nhận `delivery` mà backend không hiểu v1: từ chối rõ ràng, không bỏ qua trường đó rồi đặt theo quy tắc cũ.

Khi timeout đặt hàng, payload `delivery` được giữ cùng yêu cầu tạm hiện có; tải lại app chỉ tra kết quả, gửi lại giữ nguyên mã và payload. Khi API trả lỗi rõ ràng `SLOT_*` hoặc `ADDRESS_*`, client bỏ lựa chọn tương ứng và giữ thông tin người nhận. `QUOTE_CHANGED` yêu cầu lấy quote mới và khách chấp nhận lại tổng tiền. Chưa có kết quả xác minh thật thì không hiển thị “đã xác minh”.

## Phân công

- Admin/backend: quản lý vùng, biểu phí, lịch và sức chứa giao hàng; xác minh địa chỉ; tính lại tiền và kiểm tra điều kiện trong transaction đặt đơn.
- Storefront: chọn vùng/khung giờ, nhập và xác nhận địa chỉ, hiển thị báo giá, xử lý thay đổi và khôi phục yêu cầu. Giữ tương thích browser và Zalo, không đưa khóa dịch vụ địa chỉ vào `VITE_*`.

## Hợp đồng đề xuất

| API | Dữ liệu cần thống nhất |
| --- | --- |
| `GET /api/delivery/areas` | `id`, `name`, `active`, `revision`; ID ổn định thay tên vùng trong dữ liệu mới. Giữ `delivery.areas` cũ trong giai đoạn chuyển đổi. |
| `POST /api/delivery/verify-address` | Nhận `areaId`, địa chỉ người dùng xác nhận; trả `verificationId`, địa chỉ chuẩn hóa, vùng thực tế, `expiresAt`, kết quả `verified / ambiguous / unsupported`. Trường hợp nhiều kết quả phải cho người dùng chọn. |
| `GET /api/delivery/slots?areaId=...&date=...` | `slotId`, `startsAt`, `endsAt` (ISO có múi giờ), `cutoffAt`, `available`, `revision`; ngày theo `Asia/Ho_Chi_Minh`. Không công khai số đơn hoặc địa chỉ của khách khác. |
| Mở rộng `POST /api/checkout/quote` | Thêm object `delivery` theo payload v1 ở trên; trả phí giao cuối cùng trong `shipping`, tổng tiền và hạn báo giá. Fingerprint phải bao gồm địa chỉ/vùng/khung giờ và revision chính sách. Chi tiết phụ phí/giảm phí cần thống nhất thêm trước khi hiển thị từng dòng. |
| Mở rộng `POST /api/orders` | Nhận object `delivery` cùng `expectedFingerprint` và khóa idempotency hiện tại. Lưu snapshot địa chỉ, tên vùng, giờ giao và phí thực tế vào đơn. |
| Mở rộng chi tiết đơn | Trả snapshot giao hàng; ETA chỉ hiển thị khi có dữ liệu thật và thời điểm cập nhật. Lịch sử trạng thái do server ghi. |

Tên trường và đường dẫn trên cần được bên Admin chốt trước khi tích hợp; dùng schema dùng chung hoặc fixture hợp đồng để tránh hai nhánh hiểu khác nhau. Backend không tin phí hay kết quả xác minh do client tự khai; kiểm tra quyền sở hữu, hạn và nội dung của `verificationId`.

## Xử lý xuyên suốt

1. Đổi địa chỉ hoặc vùng: vô hiệu xác minh, khung giờ và quote cũ; giữ các món trong giỏ. Không tự thay bằng vùng khác.
2. Địa chỉ mơ hồ: hiển thị lựa chọn và yêu cầu xác nhận. Ngoài vùng phục vụ: giữ bản nháp, giải thích và cho sửa; không tự nhận đơn.
3. Hết sức chứa, quá giờ chốt hoặc vùng bị tắt: backend từ chối với mã ổn định và trường cần sửa; Storefront tải lựa chọn mới, không tự chọn giờ thay khách.
4. Đổi phí, giá hoặc ưu đãi: trả `409` kèm `latestQuote`; khách xác nhận lại tổng tiền trước khi gửi đơn mới. Đơn đã tạo dùng snapshot đã chấp nhận.
5. Timeout sau gửi đơn: tra kết quả bằng khóa idempotency hiện có trước khi retry. Kiểm tra khóa đã tạo đơn trước khi đánh giá slot hiện tại, tránh báo hết chỗ cho chính đơn đã thành công.
6. Xác minh địa chỉ hoặc quote hết hạn: xác minh/tính lại rồi xin xác nhận nếu nội dung đổi. Không xóa tên, điện thoại, ghi chú đã nhập.
7. Từ chối quyền vị trí trên Zalo: vẫn nhập địa chỉ thủ công. Chỉ xin quyền khi khách chủ động chọn định vị; vị trí không tự đồng nghĩa địa chỉ giao đã xác minh.
8. Admin đổi trạng thái trong lúc khách hủy: server quyết định theo transaction; Storefront tải lại trạng thái. Hủy và hoàn tồn/hoàn sức chứa chỉ xảy ra một lần; không tự hủy đơn đã xử lý.
9. Mua lại: lấy giá/tồn hiện tại, chọn món rồi thêm vào giỏ; chọn lại địa chỉ và giờ giao khi checkout. Không tái sử dụng phí, ưu đãi hoặc xác minh đã hết hạn của đơn cũ.

## Điều kiện trước phát hành

- Thống nhất mã lỗi như `AREA_UNAVAILABLE`, `ADDRESS_AMBIGUOUS`, `ADDRESS_UNSUPPORTED`, `ADDRESS_VERIFICATION_EXPIRED`, `SLOT_UNAVAILABLE`, `SLOT_CUTOFF`, `QUOTE_CHANGED`; trả `details` theo từng trường theo cấu trúc lỗi hiện có.
- Kiểm thử hai người giành suất cuối, đổi phí khi đang checkout, slot qua ngày, retry sau timeout, hủy đồng thời với xác nhận, vùng bị tắt, quyền vị trí bị từ chối và API địa chỉ lỗi.
- Không gửi địa chỉ/điện thoại qua query URL, analytics hoặc log thông thường. Khóa dịch vụ bản đồ ở backend; quy định TTL, xóa dữ liệu và giới hạn tần suất xác minh.
