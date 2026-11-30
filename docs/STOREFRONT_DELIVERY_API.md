# Phối hợp Storefront và Admin: giao hàng

Đã triển khai hợp đồng API giao hàng v1 và adapter Storefront. Luồng cũ vẫn dùng `delivery.areas` dạng chuỗi khi v1 chưa bật. Không suy diễn phí theo vùng, giờ đến hoặc địa chỉ đã được xác minh.

Backend giao hàng được bổ sung trên `codex` theo phạm vi người dùng đã mở rộng; giao diện Admin giữ nguyên. `server/delivery.test.mjs` kiểm tra API và DB; `tests/delivery-integration.spec.ts` gọi backend thật trong môi trường SQLite riêng. `tests/delivery-checkout.spec.ts` vẫn dùng fixture để kiểm tra tình huống UI khó tái hiện. Không bật cho khách chỉ vì các fixture đạt.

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

## Phạm vi backend đã được cho phép

Người dùng đã cho phép Codex thêm backend giao hàng, tích hợp và kiểm thử, chỉ commit/push nhánh `codex`. Không sửa `src/Admin.tsx`, `src/admin-prototype/**`, `server/admin-auth.mjs` hoặc `tests/admin-login.spec.ts`.

Thiết kế triển khai:

1. Thêm `server/delivery.mjs`: schema cấu hình, tra vùng/địa chỉ, xác minh có hạn, báo giá và giữ suất giao. Bổ sung bảng SQLite bằng migration tương thích dữ liệu cũ; không ghi đè đơn hay sản phẩm.
2. Tích hợp tại `server/app.mjs`: ba API giao hàng theo hợp đồng, mở rộng quote/order, hoàn suất khi hủy trong cùng transaction hoàn tồn. Kiểm tra idempotency trước mọi điều kiện có thể đã hết hạn khi gửi lại.
3. Thêm API quản trị có xác thực bằng middleware hiện tại: `GET /api/admin/delivery/settings` trả `{ revision, settings, available }`; `PUT` nhận `{ expectedRevision, settings }`, từ chối revision cũ. Nhật ký chỉ ghi thay đổi chính sách và số lượng cấu hình, không ghi địa chỉ/điện thoại.
4. Mỗi vùng cấu hình `id`, `name`, `active`, `fee`, `freeAbove` (null nếu không có ngưỡng miễn phí), danh sách địa chỉ và khung giao. Mỗi khung có `id`, `startsAt`, `endsAt`, `cutoffAt`, `capacity`, `surcharge`, `active`. Không sửa thời gian của mã khung đã có đơn; tạo mã mới, giữ snapshot đơn cũ.
5. Khi chưa có nhà cung cấp bản đồ: chỉ xác minh bằng danh sách địa chỉ/biến thể do cửa hàng xác nhận, đối chiếu chuẩn hóa khoảng trắng và chữ hoa/thường. Ngoài danh sách trả `unsupported`; nhiều kết quả trả `ambiguous`. Không gọi đây là xác minh GPS hay tự suy luận địa chỉ trong vùng chỉ từ tên quận. Ghi rõ phương thức xác minh trong snapshot; dịch vụ bản đồ thật là bước tích hợp riêng.
6. Lưu mã xác minh gắn với phiên, vùng, nội dung nhập và địa chỉ chuẩn hóa; hạn đề xuất 15 phút, dọn dữ liệu hết hạn. Lưu báo giá đã cấp theo phiên/fingerprint, hạn tối đa 5 phút và không vượt hạn xác minh/giờ chốt. Không tin thời hạn do client gửi.
7. Sức chứa đếm từ suất đã giữ theo đơn. Đặt đơn và giữ suất trong cùng transaction `BEGIN IMMEDIATE`; hủy giải phóng suất đúng một lần. Không công khai số đơn hoặc thông tin khách trong API khung giờ.
8. `server/index.mjs` đọc cờ `DELIVERY_V1_ENABLED`, mặc định tắt. Chỉ công bố `contractVersion: 1` khi cờ máy chủ bật và cấu hình quản trị đã bật. Không chỉnh `.env` thực hoặc kích hoạt dữ liệu cửa hàng trong quá trình triển khai.
9. Thêm kiểm thử API độc lập và E2E gọi backend thật với SQLite bộ nhớ riêng. Không dùng route mock để kết luận tích hợp thật đã đạt. Mở cờ chỉ trong server kiểm thử, dọn cấu hình sau từng bài để giữ tương thích các luồng cũ.

Ma trận kiểm thử tích hợp bắt buộc:

| Tình huống | Kết quả cần đạt |
| --- | --- |
| Backend chưa bật/cấu hình chưa mở | Catalogue không công bố v1; luồng cũ tiếp tục; payload giao hàng mới không bị bỏ qua âm thầm. |
| Chọn địa chỉ, giờ, đặt COD | Phí tính bởi server, snapshot đúng địa chỉ/giờ, trừ tồn và giữ đúng một suất. |
| Mã xác minh của phiên khác, địa chỉ/vùng bị thay | Từ chối; không tạo đơn, không giữ suất, không trừ tồn. |
| Gửi thời hạn hoặc phí giả | Không thể kéo dài hạn hay thay tiền do server tính. |
| Địa chỉ mơ hồ/ngoài danh sách | Khách chọn kết quả hợp lệ hoặc sửa thông tin; không tự xác minh. |
| Hai khách giành suất cuối | Chỉ một đơn được tạo, khách còn lại nhận `SLOT_UNAVAILABLE`. |
| Hủy hai lần hoặc đồng thời với xác nhận | Hoàn tồn và suất tối đa một lần; trạng thái hợp lệ do transaction quyết định. |
| Mất phản hồi rồi tải lại/gửi lại | Tra về cùng đơn và cùng snapshot, kể cả lúc mã xác minh/khung giờ đã hết hạn sau lần tạo đầu. |
| Giá/phí/cấu hình thay đổi giữa quote và đặt | Trả `QUOTE_CHANGED` và quote mới; yêu cầu xác nhận lại; không tự tạo đơn. |
| Quá giờ chốt/ngày giao qua ngày Việt Nam | Từ chối khung đóng; không dùng múi giờ máy chủ thay ngày giao Việt Nam. |
| Admin lưu đồng thời/cấu hình lại slot đã đặt | Chặn ghi đè revision và thay thời gian mã đã có đơn; đơn cũ vẫn giữ snapshot. |
| Khởi động lại hoặc hai kết nối DB | Cấu hình, xác minh và sức chứa không mất; transaction vẫn ngăn vượt suất. |

Điều kiện bật cho khách: kiểm thử trên backend thật đạt, chủ cửa hàng nhập vùng/phí/lịch/địa chỉ thật, quy trình xác minh được chấp nhận và kiểm tra runtime Zalo trên thiết bị. Không sử dụng vùng, địa chỉ hay giá từ fixture làm cấu hình vận hành.

## Quản lý và vận hành

- `GET /api/admin/delivery/settings` và `PUT` yêu cầu token đăng nhập Admin; phiên khách hoặc không có token nhận 401. `available` phản ánh cờ runtime, không phải trạng thái đã mở cho khách. `revision` dùng để chống ghi đè khi hai nhân viên cùng sửa.
- PUT toàn bộ `{ expectedRevision, settings: { enabled, areas } }`. Một vùng: `{ id, name, active, fee, freeAbove, addresses, slots }`. Địa chỉ: `{ id, label, aliases: string[], active }`. Slot: `{ id, startsAt, endsAt, cutoffAt, capacity, surcharge, active }`. Tiền là VND; `freeAbove: null` tắt miễn phí. Đủ ngưỡng chỉ miễn phí cơ bản, phụ phí slot vẫn cộng. Ví dụ hình dạng và thao tác API có trong kiểm thử; không dùng dữ liệu thử cho vận hành.
- Chỉ bật sau khi đã nhập dữ liệu thật và duyệt kết quả kiểm thử: đặt cờ môi trường máy chủ `DELIVERY_V1_ENABLED=true`, khởi động lại, sau đó lưu cấu hình Admin với `enabled: true`. Cả hai điều kiện phải đạt. Mã triển khai không tự sửa `.env`, không thêm vùng/giá/địa chỉ mặc định và không tự mở cho khách.
- Tắt bằng cấu hình `enabled: false` hoặc cờ runtime. Đơn đã tạo vẫn tra cứu/hủy theo quyền và trạng thái; gửi lại cùng idempotency key trả đơn cũ trước kiểm tra cờ, thời hạn hoặc sức chứa. Yêu cầu mới chứa `delivery` khi dịch vụ tắt bị từ chối; không chuyển âm thầm sang biểu phí cũ.
- Xác minh theo danh sách địa chỉ cửa hàng xác nhận, khớp toàn bộ địa chỉ hoặc alias sau chuẩn hóa Unicode/khoảng trắng/chữ hoa thường. Không khớp mơ hồ tên quận; không suy luận tọa độ và chưa tích hợp geocoder. Snapshot ghi `verificationMethod: "store-address-list"`; `customer.address` trong đơn dùng địa chỉ chuẩn hóa mà khách đã xác nhận.
- Snapshot `delivery` của đơn có các ID lựa chọn, `expiresAt`, `areaName`, `address`, `startsAt`, `endsAt`, `cutoffAt`, `settingsRevision`, `verificationMethod`. Cấu hình thay đổi không sửa snapshot đơn cũ. Thời gian này là khung đã chọn, không phải vị trí trực tiếp hoặc ETA của tài xế.
- Cấu hình, mã xác minh, báo giá đã cấp và suất giữ được lưu SQLite bằng migration bổ sung. Xác minh có hạn 15 phút, báo giá tối đa 5 phút hoặc sớm hơn nếu đến giờ chốt/hạn xác minh. Dữ liệu tạm hết hạn được dọn khi API giao hàng hoạt động; không có tác vụ nền xóa khi máy chủ không có lưu lượng. Mỗi phiên giữ tối đa 100 mã xác minh và 100 báo giá còn hạn. Địa chỉ cấu hình là dữ liệu vận hành cần được chủ cửa hàng quản lý theo chính sách riêng.
- API khách chỉ trả ID/tên vùng, giờ và cờ nhận đơn, không trả danh sách địa chỉ của vùng, sức chứa hay số đơn. Cấu hình không quá 32KB mỗi request theo giới hạn JSON hiện có. Chưa có màn hình Admin cấu hình giao hàng; nhánh `antigravity` có thể nối các endpoint này mà không đổi hợp đồng Storefront.
