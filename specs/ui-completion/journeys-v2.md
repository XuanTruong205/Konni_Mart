# Đặc tả trải nghiệm xuyên suốt v2 — KONNI MART

Ngày 07/12/2026. Bổ sung cho `spec.md`; đây là yêu cầu đề xuất và tiêu chí nghiệm thu, **không phải danh sách tính năng đã hoàn tất**. Phạm vi Mini App Flutter, phối hợp Admin/API khi luồng phụ thuộc. Không thể cam kết bao phủ mọi sự cố có thể xảy ra; ma trận này là cơ sở kiểm thử và được bổ sung từ lỗi thực tế.

## 1. Đơn vị thiết kế là quyết định của khách

Một màn hình không chỉ có loading/success/error. Nó còn chịu ảnh hưởng của:

- Danh tính: khách mới, khách cùng phiên, phiên hết hạn, tài khoản xác minh, phiên khác thiết bị.
- Mức tin cậy dữ liệu: mới tải, dữ liệu cũ, lỗi cập nhật, không tương thích hợp đồng.
- Hàng hóa: SKU/quy cách, đang bán/hết hàng/ngừng bán, thiếu dữ liệu, đổi giá và tồn.
- Ngữ cảnh giao: chi nhánh, địa chỉ, vùng, phí, đơn tối thiểu, khung giờ và cutoff giờ Việt Nam.
- Tác vụ: chưa gửi, đang gửi, chưa rõ kết quả, bị từ chối chắc chắn, đã ghi nhận, đã ghi nhận nhưng lưu máy lỗi.
- Vòng đời app: foreground/background, khởi động lại, Back, bàn phím, đọc màn hình/chữ lớn.

Không nhân toàn bộ tổ hợp thành hàng nghìn bài vô nghĩa: dùng kiểm thử theo rủi ro, các cặp tương tác và bắt buộc kiểm thử chuỗi đa sự cố ở mục 7.

Mỗi trạng thái phải trả lời được: **khách biết gì; làm gì tiếp; giữ gì khi quay lại; ai xác nhận kết quả; bằng chứng nằm ở đâu**. Tránh thêm màn hình khi một thông báo ngay trong ngữ cảnh đã đủ.

## 2. Những bất biến không được đánh đổi để làm giao diện đẹp

1. Buyer/phiên sở hữu đơn tách recipient/SĐT nhận. Không dùng thông tin trẻ em để bắt đăng ký mua hàng.
2. Một SKU là một quy cách cụ thể. Size bỉm/số sữa/dòng sản phẩm khác là lựa chọn có ý nghĩa nghiệp vụ; không tự thay.
3. Tổng cuối là báo giá server hợp lệ, tiền VND nguyên. Giao diện không tự sửa giá, tự cho freeship hoặc tự cộng thêm phí khi API thiếu trường.
4. Sau khi bắt đầu gửi, một purchase intent gắn key + payload + phiên + chi nhánh. Timeout không phải từ chối. Khi kết quả chưa rõ, không cho gửi một ý định mới để né trạng thái pending.
5. Đơn được server ghi nhận không thể biến thành thất bại chỉ vì lưu giỏ/người nhận/biên nhận trên máy thất bại. Cleanup local và xác minh order là hai bước khác nhau.
6. Chờ xác nhận, yêu cầu hủy, hoàn tiền được duyệt và hoàn đã chi là các trạng thái khác nhau. Không dùng chung một nhãn 'thành công'.
7. Quyền và trạng thái từ server quyết định thao tác; không tin mỗi nút đang hiện. Phiên bản mới hơn có thể vô hiệu nút trước lúc khách bấm.
8. Không quay lại nhận/thanh toán tại quầy hoặc tùy chọn thiếu món/thực cân trong checkout mới. Đơn lịch sử có thể vẫn cần trình bày dữ liệu cũ đúng nghĩa.

## 3. Sơ đồ trạng thái mua hàng

```mermaid
flowchart TD
  A[Khám phá và chọn đúng SKU] --> B[Giỏ hoặc mua ngay]
  B --> C[Người nhận và vùng giao]
  C --> D[Kiểm tra giá tồn phí và slot trên server]
  D -->|Lỗi sửa được| C
  D -->|Đủ dữ liệu| E[Báo giá còn hạn]
  E -->|Sửa địa chỉ giỏ hoặc mã| D
  E -->|Hết hạn hoặc config đổi| D
  E -->|Khách xác nhận số tiền| F[Lưu purchase intent an toàn]
  F -->|Không lưu được| G[Giữ form và thử lại; chưa gửi đơn]
  F -->|Đã lưu| H[Gửi cùng key payload và phiên]
  H -->|Server trả đơn hợp lệ| I[Cửa hàng đã ghi nhận đơn]
  H -->|Từ chối chắc chắn| J[Giữ giỏ; sửa và báo giá lại]
  H -->|Timeout hoặc phản hồi không hợp lệ| K[Đang kiểm tra đơn đã gửi]
  K --> L[Tra cứu yêu cầu bằng key]
  L -->|Đã có đơn| I
  L -->|Đang xử lý| K
  L -->|Chưa có; được phép gửi lại| H
  L -->|Phiên không đúng| M[Khôi phục đúng phiên hoặc hỗ trợ]
  I --> N[Biên nhận và theo dõi]
  I -->|Lưu máy lỗi| O[Giữ mã đơn; thử cleanup lại, không gửi đơn mới]
  O --> N
```

Khi quote đã thay đổi sau kiểm tra server, trở về E để khách xác nhận lại, không tự đi thẳng tới H. Mua ngay không tự gộp hoặc xóa giỏ đang có.

## 4. Ma trận tình huống và phản ứng giao diện

Các hàng dưới là hợp đồng trải nghiệm phải xây/test; nhiều hành vi đã có một phần trong mã nhưng chưa được đánh dấu đạt ở đây.

### 4.1. Vào app, tìm và hiểu sản phẩm

| ID | Tình huống | Hiển thị/hành động tiếp | Trạng thái cần giữ và đối chiếu |
|---|---|---|---|
| DISC-01 | Lần đầu chưa chọn vùng | Cho xem hàng; mời chọn vùng khi cần; không ép nhập địa chỉ đầy đủ | Không tự tạo phiên định danh chỉ để xem |
| DISC-02 | Lần sau có vùng/người nhận | Tóm tắt; chỉ hỏi lại phần đã hết hiệu lực | So branch/zone với config hiện hành |
| DISC-03 | Không tải được lần đầu | Lỗi kết nối có retry, không giả danh mục rỗng | Tránh vòng quay vô hạn |
| DISC-04 | Refresh lỗi nhưng đã có dữ liệu | Cho xem bản cũ có nhãn; mua phải tái kiểm tra | Không biến dữ liệu cũ thành giá/tồn cam kết |
| DISC-05 | CMS banner còn nhưng SKU/category đã gỡ | Nêu nội dung đã đổi, mở danh mục hiện có theo lựa chọn | Không tự mở SKU gần giống |
| DISC-06 | Admin đổi CMS khi đang cuộn | Cập nhật không đẩy khách về đầu hoặc thay nút ngay dưới tay | Giữ navigation/filter/scroll, hoãn tái bố cục nếu cần |
| DISC-07 | Gõ nhanh, xóa, đổi query, response cũ về muộn | Chỉ query hiện hành được render; kết quả khác với loading | Debounce không phải biện pháp duy nhất chống response cũ |
| DISC-08 | Tìm brand/unit/không dấu/SKU/JAN | Bộ tìm kiếm thống nhất ý nghĩa dữ liệu; không có trường thì không quảng cáo hỗ trợ | Hợp đồng search: trường, chuẩn hóa, scope branch, phân trang |
| DISC-09 | Không có kết quả vs API lỗi | Rỗng: đổi từ khóa/bộ lọc; lỗi: retry + fallback có nhãn | Không dùng câu 'không có hàng' cho lỗi máy chủ |
| DISC-10 | Danh mục có hàng nhưng lọc ra 0 | Hiện filter đang áp dụng, xóa riêng hoặc tất cả | Giữ category/sort khi clear filters |
| DISC-11 | Kết quả vừa hết hàng hoặc đổi giá | Vẫn giải thích được trạng thái khi mở detail | Tái kiểm tra đúng SKU, không chuyển món khác |
| DISC-12 | Nhiều phiên bản bao bì/quy cách gần giống | Tên, ảnh, quy cách và size/giai đoạn ở cùng vùng quyết định | Không chỉ phân biệt bằng màu/chữ trong ảnh |
| DISC-13 | Chưa chọn biến thể | Chọn chính xác trước thêm/mua; không mặc định ngầm số sữa | ID từng SKU, tồn riêng; disable lựa chọn không bán |
| DISC-14 | Ảnh lỗi/thiếu mô tả/thiếu nguồn gốc | Placeholder trung tính; trường chưa có ghi rõ/ẩn hợp lý | Không bịa chứng nhận, hạn dùng hoặc nguồn nhập |
| DISC-15 | Muốn so sánh hai size hoặc thành phần | Chỉ so những thuộc tính cùng nghĩa từ dữ liệu | Không đề xuất số sữa dựa tuổi trẻ suy đoán |
| DISC-16 | Yêu thích xong mất lưu local | Báo thay đổi tạm/chưa lưu, cho thử lưu lại | Không báo thành công bền vững giả |

### 4.2. Giỏ, người nhận, giao hàng và tiền

| ID | Tình huống | Hiển thị/hành động tiếp | Trạng thái cần giữ và đối chiếu |
|---|---|---|---|
| CART-01 | Thêm cùng SKU ở home/detail/mua lại | Một dòng đúng SKU, cộng lượng có giới hạn | Serialize thao tác; lưu lỗi không cộng thêm khi retry |
| CART-02 | Người dùng chọn một phần giỏ | Tổng/nút mua chỉ phản ánh phần chọn | Đơn thành công không xóa phần chưa mua |
| CART-03 | Có hàng đã ngừng bán | Tách dòng không mua được, cho bỏ hoặc giữ lại phù hợp | Không chặn vô lý phần hợp lệ; không tự thay SKU |
| CART-04 | Tồn giảm thấp hơn số khách chọn | Giải thích còn bao nhiêu, khách xác nhận điều chỉnh | Không âm tồn, không hạ lượng im lặng |
| CART-05 | Đổi giá/quy cách khi giữ giỏ lâu | Trình bày cũ/mới và tổng ảnh hưởng khi có snapshot | Không bịa giá cũ nếu chưa lưu snapshot |
| CART-06 | Đổi chi nhánh/vùng kéo theo giỏ khác | Review khả dụng/tổng mới, giải thích dòng bị ảnh hưởng | Không chuyển giỏ/quote sang branch mới không xác nhận |
| ADDR-01 | Người nhận đã lưu hợp lệ | Một thẻ tên/phone/address và Sửa | Chỉ mở form khi cần sửa; không hỏi lặp |
| ADDR-02 | Nhập cho người khác | Cho đổi recipient, không đổi buyer | Không dùng SĐT để claim tài khoản/đơn |
| ADDR-03 | Sửa địa chỉ trong lúc verify/quote còn chạy | Vô hiệu kết quả cũ, tính lại sau khi dừng gõ | Revision/token kiểm response, không ghi đè form mới |
| ADDR-04 | Địa chỉ khớp nhiều vùng hoặc từ khóa quá rộng | Hỏi rõ vùng; không mặc định phương án rẻ nhất | Backend xác thực cùng branch; keyword 'Cam Ranh' không đủ phân phường |
| ADDR-05 | Ngoài vùng/chưa công bố vùng | Nêu chưa phục vụ và kênh hỗ trợ; không bịa phí | Giữ form; không fallback vùng đầu/25.000đ |
| ADDR-06 | Verification hết hạn hoặc tên phường thay đổi | Tái kiểm tra, giải thích chỉ khi cần khách hành động | Địa chỉ gốc và normalized không bị trộn |
| ADDR-07 | Từ chối quyền lấy tên/vị trí | Nhập thủ công; không chặn mua chỉ vì thiếu quyền tùy chọn | Không giả SDK thành công trong Expo |
| SLOT-01 | Đang mở app qua cutoff/nửa đêm | Slot cũ không còn hợp lệ; chọn lại phù hợp ngày VN | Không dùng timezone máy để tự quyết ngày giao |
| SLOT-02 | Slot vừa hết chỗ sau quote | Cho chọn slot khác, giữ người nhận và giỏ | Không hứa chỗ trước reserve atomic lúc commit |
| SLOT-03 | Ngày nghỉ/Admin đóng slot hoặc tạm dừng nhận | Giải thích thay đổi và thời điểm thử lại nếu API có | Không tự hủy đơn đã ghi nhận |
| MONEY-01 | Mã sai/hết lượt/chưa đạt ngưỡng | Lỗi tại thẻ ưu đãi, tổng rõ không có mã | Không xóa người nhận; không giữ discount cũ |
| MONEY-02 | Ưu đãi tranh chấp lượt cuối | Báo server từ chối/quote mới, xác nhận lại tiền | Không hiển thị giá thấp rồi commit giá cao |
| MONEY-03 | Phí 0 khác thiếu cấu hình | 0 hiển thị miễn phí; thiếu config chặn quote có hướng dẫn | Không coerce null/undefined thành 0 |
| MONEY-04 | Nhiều dòng tiền, ngưỡng dựa subtotal khác | Giải thích tiền hàng, giảm, phí, phụ phí và tổng phải trả | Công thức/ngưỡng do server; không suy từ banner |
| MONEY-05 | Giá giảm hoặc tổng tăng sau refresh | Cho xem báo giá mới và xác nhận cuối | Không tự submit sau refresh kể cả tổng giảm |
| MONEY-06 | Policy/quote contract thay đổi | Giữ nháp, báo cần cập nhật nếu client không hiểu | Không gửi payload version lạ |

### 4.3. Gửi đơn, nhận kết quả, phục hồi

| ID | Tình huống | Hiển thị/hành động tiếp | Bất biến |
|---|---|---|---|
| SEND-01 | Bấm hai lần, nhấn Enter và nút cùng lúc | Một tiến trình gửi, trạng thái tại CTA | Một intent/key/payload |
| SEND-02 | Không lưu được intent trước khi gọi API | Chưa gửi; giữ form, retry kho lưu | Không gửi khi không thể phục hồi intent |
| SEND-03 | API nhận nhưng timeout/5xx/response thiếu mã | Đang kiểm tra đơn; tra key | Không gợi ý tạo đơn mới |
| SEND-04 | Force-close sau gửi, mở lại | Ưu tiên khôi phục trước CTA mua khác | Pending bền theo API origin/owner |
| SEND-05 | Server trả missing trong lúc request đầu còn xử lý | Gửi lại chỉ cùng key/body; server chống race | Missing không phải chứng minh chắc chắn chưa có đơn |
| SEND-06 | Server đã trả đơn, xóa giỏ/lưu lastOrder lỗi | Hiện mã đơn đã nhận; retry cleanup | Không biến thành màn lỗi đặt hàng; cleanup idempotent |
| SEND-07 | Thay phiên/hết phiên khi pending | Khôi phục theo cơ chế được server cho phép/hỗ trợ | Không gửi intent cũ bằng buyer mới |
| SEND-08 | Khách sửa giỏ tại tab/màn khác khi pending | Khóa phần cần bảo vệ; nêu vì sao | Cleanup chỉ dòng/số lượng thuộc intent; không xóa hàng thêm sau |
| SEND-09 | Server từ chối chắc chắn có code chuẩn | Giải phóng pending theo hợp đồng; giữ nháp và dẫn sửa | Không coi mọi 4xx đều có thể bỏ pending |
| SEND-10 | Khôi phục không trả lời nhiều lần | Retry có backoff, giữ key, kênh hỗ trợ và mã yêu cầu | Không polling dồn dập hoặc tiết lộ token |
| SEND-11 | Nhận order sai schema/branch/ownership | Không nhận là thành công chỉ do chuỗi ID bắt đầu KM | Xác minh schema và liên hệ intent trên server |
| SEND-12 | Khách Back trong lúc gửi | Cảnh báo/hạn chế rời đúng ngữ cảnh; vẫn khôi phục sau đó | Không reset state do widget dispose |
| SEND-13 | WebView origin/tunnel đổi | Nêu khả năng mất session local, giữ quy trình tra cứu hợp lệ | Không hứa tự migrate storage giữa hai origin |

### 4.4. Theo dõi, hủy và sau giao

| ID | Tình huống | Hiển thị/hành động tiếp | Quy tắc liên hệ Admin/API |
|---|---|---|---|
| ORDER-01 | Đã ghi nhận nhưng chưa nhân viên nhận | Mã đơn + chờ cửa hàng xác nhận; SLA trễ thành thông báo | Không tự hủy COD quá 10 phút |
| ORDER-02 | 5 trục trạng thái không cùng tiến độ | Một status chính theo công việc khách cần làm; các nhãn phụ giao/tiền/hậu mãi | Không gộp hoàn tiền pending thành đơn canceled |
| ORDER-03 | Push/refresh trùng hoặc đến sai thứ tự | Chỉ render phiên bản mới nhất; tap thông báo tải lại | Dedupe event, không phát âm/thông báo lặp |
| ORDER-04 | Detail mở lâu, staff bắt đầu soạn trước khi hủy | Nêu trạng thái mới; yêu cầu hủy nếu API cho | Version conflict reload; không báo hủy xong |
| ORDER-05 | Khách gửi hủy rồi mất mạng | Đang kiểm tra kết quả hủy; retry theo idempotency của thao tác | Key hủy riêng với key tạo đơn |
| ORDER-06 | Quản lý từ chối yêu cầu hủy | Lý do, trạng thái đang thực hiện và hỗ trợ | Không trả nút hủy tức thời bằng state local |
| ORDER-07 | Giao thất bại, khách không nghe máy | Hiện lượt giao/lý do, liên hệ hoặc đề nghị hẹn lại nếu API có | Không tự thay địa chỉ khi hàng đã đi |
| ORDER-08 | Đã giao nhưng chưa đối soát COD | Khách thấy trạng thái nhận/thanh toán đúng chứng cứ | COD reconciliation nội bộ không đòi khách trả lần nữa |
| ORDER-09 | Bấm 'đã nhận hàng' khi chưa kiểm hàng | Xác nhận rõ tác động; chỉ bật theo API | Không ép bấm để được hỗ trợ |
| ORDER-10 | Rebuy có hết hàng/đổi giá/quy cách ngừng bán | Preview từng dòng, khách chọn phần mua lại | Giữ đơn cũ và giỏ hiện tại; không auto substitute |
| AFTER-01 | Một đơn có nhiều phiếu hỗ trợ/đổi trả | Từng hồ sơ/mã/timeline riêng; hiển thị đang chờ ai | Không gộp ticket và refund thành một status |
| AFTER-02 | Yêu cầu một phần số lượng, đã hoàn một phần | Hiện số lượng còn được yêu cầu và khoản dự kiến có nhãn | Trần backend net_customer_paid, không hứa hoàn bằng giá niêm yết |
| AFTER-03 | Upload ảnh lỗi/chậm/hết hạn hoặc thiếu quyền ảnh | Retry riêng từng ảnh, giữ nội dung, trạng thái tệp rõ | Upload scope owner/order, giới hạn định dạng/kích thước, không public PII |
| AFTER-04 | Gửi phiếu hai lần/timeout | Khôi phục hồ sơ cùng key, không tạo hai phiếu | Tách lifecycle draft/upload/submitted |
| AFTER-05 | Được duyệt hoàn nhưng chưa có payout | Hiện đã duyệt và chờ thực hiện, chưa ghi 'đã nhận tiền' | CSKH/duyệt/kế toán 3 bước; phản ánh số đã chi |
| AFTER-06 | Hoàn bị từ chối hoặc cần thêm bằng chứng | Hiện lý do và cách bổ sung nếu được phép | Không làm form trắng hoặc mất ảnh cũ |
| AFTER-07 | Đánh giá chỉ cho dòng đã mua, gửi lặp | Chỉ hiển thị quyền được API cho; trạng thái đã gửi và chỉnh nếu hỗ trợ | Không giả sao, lượt mua hay ảnh review |

### 4.5. Tài khoản, riêng tư và khả năng tiếp cận

| ID | Tình huống | Hành vi cần đạt |
|---|---|---|
| ID-01 | Đăng nhập/claim bị lỗi hoặc bị giả mạo | Không thay owner chỉ vì client gửi zaloUserId; server phải xác minh thật rồi mới liên kết lịch sử/điểm |
| ID-02 | SĐT người nhận trùng tài khoản khác | Không gộp lịch sử hoặc cấp quyền xem đơn theo phone |
| ID-03 | Muốn xóa dữ liệu khi có pending | Cảnh báo mất khả năng khôi phục; kiểm tra pending trước, không đưa ra nút làm mất intent chưa rõ kết quả |
| ID-04 | Người khác dùng cùng máy | Phân biệt dữ liệu phiên/local với tài khoản; không render lịch sử owner cũ sau response muộn |
| ID-05 | Tra cứu mã + SĐT sai nhiều lần | Lỗi không tiết lộ đơn/khách tồn tại; rate-limit/server proof theo hợp đồng trước khi mở rộng quyền |
| ID-06 | Nhiều địa chỉ/đổi mặc định | Thay địa chỉ mặc định không sửa đơn đã gửi; giữ bản recipient snapshot trên đơn |
| ACCESS-01 | Font 200%, VoiceOver, tăng tương phản | Nhãn đầy đủ, thứ tự focus, lỗi được đọc, không chỉ dùng màu; CTA không tràn |
| ACCESS-02 | Bàn phím che form/đang loading | Focus lỗi đầu, cuộn đúng trường; không nhảy focus do polling |
| ACCESS-03 | Link/chính sách do CMS cung cấp | Render an toàn, scheme cho phép, không thực thi HTML/JS; lỗi tải có retry |
| ACCESS-04 | Ảnh lớn, mạng yếu, dung lượng máy thấp | Lazy-load/placeholder, không chặn form bởi ảnh, lưu lỗi báo đúng; không retry vô hạn |

## 5. Những khoảng trống cần kiểm chứng trước khi thiết kế lại

Đã đọc trực tiếp `shop.dart` và `checkout.dart` ngày 07/12:

- `_finish` ghi `lastOrder` rồi lưu giỏ/xóa pending. Nếu các bước storage này throw sau server success, cần kiểm thử có giữ màn nhận đơn hay bị trả về lỗi gửi. Đây là **rủi ro cần test**, chưa kết luận lỗi đã tái hiện.
- `_confirmedOrder` chỉ kiểm `orderId.startsWith('KM')`: cần hợp đồng response đủ để gắn đúng intent/branch, không thiết kế success dựa prefix duy nhất.
- Danh sách lỗi cho phép xóa pending cần map với API mới, gồm trường hợp cấu hình giao chưa đầy đủ. Không thêm code vào whitelist khi chưa chứng minh server chưa ghi đơn.
- Tìm kiếm local chỉ tên/xuất xứ, khác lời mời nhập brand/quy cách; model chưa có biến thể/gallery. Đây là thiếu thực tế đã đọc trong mã.
- Route Zalo local hiện chưa xác minh server, không được che thiếu backend bằng UI đăng nhập đẹp.

Các điểm này làm thứ tự P0 thay đổi: **hợp đồng kết quả/ownership và bảo toàn intent trước; sau đó mới cải thiện hình thức checkout và các màn phụ**.

## 6. Hợp đồng UI–API cần thống nhất

| Nhóm | Nội dung tối thiểu cần chốt | Điều kiện mở UI |
|---|---|---|
| Catalog/search | ID ổn định, brand/unit, biến thể/ảnh khi có, trạng thái bán, branch, quy tắc search | Không tạo chip/filter không có dữ liệu |
| Quote | Các dòng tiền, fingerprint, expiresAt, branch, zone/slot/verification, lỗi có khả năng sửa | Sửa input làm vô hiệu quote; tổng thiếu không được cho đặt |
| Order request | Phân biệt missing/processing/rejected/committed; order liên hệ key/owner, retry an toàn | Loading/uncertain riêng; success có bằng chứng server |
| Order actions | allowed actions và version hoặc cơ chế conflict tương đương, kết quả durable | Mọi nút nhạy cảm vẫn kiểm server, không suy từ client |
| Delivery | Trạng thái/lượt giao/hẹn lại, dữ liệu tối thiểu khách được xem | Không bản đồ/vị trí shipper giả, không ETA suy đoán |
| Support/refund | Case ID, trạng thái theo bước, quyền bổ sung, số đã trả/được duyệt/đã chi, upload scope | Không hứa tiền đã hoàn chỉ từ trạng thái approved |
| Identity | Server-verified identity, session lifecycle, claim rules, chống dò tra cứu | Không bật cross-device/loyalty trước khi đạt |

Không tự đổi contract trong đợt viết đặc tả. Backend chưa có trường nào thì ghi phụ thuộc và fallback an toàn thay vì dùng dữ liệu tưởng tượng.

## 7. Nghiệm thu theo chuỗi, không chỉ bấm từng nút

1. Gõ brand -> mở detail -> chọn SKU -> thêm -> đổi giá/slot ở Admin -> quote -> xác nhận tổng mới -> gửi mất mạng -> mở lại -> đúng một mã đơn/giữ tồn một lần.
2. Chọn một phần giỏ -> gửi -> server nhận -> ghi storage máy lỗi -> mở lại -> xem đúng đơn; phần giỏ không mua và SKU thêm sau vẫn còn.
3. Lưu recipient -> đổi vùng trong Admin -> app foreground -> sửa địa chỉ -> response verify cũ về -> không hiển thị phí/slot cũ.
4. Detail đơn cũ -> staff nhận soạn -> khách hủy -> conflict/request approval -> mở lại -> cùng trạng thái, không nhả tồn hai lần.
5. Đơn giao một phần -> request hoàn một phần -> ảnh lỗi/retry -> nhân viên duyệt -> chưa payout -> app hiển thị chờ chi; payout hoàn tất mới cập nhật số đã hoàn.
6. Đặt cùng recipient phone từ hai buyer -> tra cứu/claim/response về muộn -> không thấy đơn owner khác.
7. 320px + chữ 200% + bàn phím + mạng chậm -> sửa trường lỗi, Back, retry; không mất dữ liệu và không bấm nhầm CTA.
8. CMS đổi banner/nhóm và sản phẩm ngừng bán khi khách đang cuộn -> nội dung cũ không dẫn mua sai SKU, navigation giữ ổn định.

Điều kiện PASS: cả UI, HTTP/result, database và Admin nhất quán khi có thay đổi ghi. Không chỉ dựa screenshot đẹp hoặc HTTP 200. Dữ liệu ghi kiểm thử phải trên môi trường được xác minh phù hợp; không tạo đơn production để làm demo.

## 8. Quan sát vận hành và tiêu chí mở bán

- Đo bằng request/correlation ID không chứa bí mật: quote thất bại theo code, pending kéo dài, phục hồi được đơn, xung đột hành động, mismatch tổng, lỗi lưu local và tỷ lệ checkout; không log tên/SĐT/địa chỉ/token.
- Không tự đặt mục tiêu tỷ lệ khi chưa có baseline. Bất biến bắt buộc: không đơn/giữ tồn trùng, không lộ đơn khác owner, không submit tổng chưa xác nhận, không thông báo hoàn tiền sai.
- P0 phải có test và bằng chứng UI mới; P1 có thể rollout từng phần bằng capability/config được chốt. Mỗi đợt có code rollback và CMS revision rollback riêng.
- Hàng thật/giá/tồn/ảnh/quy cách phải được cửa hàng duyệt; chưa có hàng thì không đánh dấu đã nghiệm thu toàn bộ hành trình mua.
- iPhone thật, app nền/khởi động lại và server Admin hoạt động đồng thời là điều kiện nghiệm thu còn thiếu, không thay bằng browser desktop.
