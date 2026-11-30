# Luồng mua hàng KONNI MART

Đọc từ sơ đồ 1 để theo hành trình, hoặc mở đúng sơ đồ tại bước khách đang vướng. Mũi tên thể hiện hành động hoặc kết quả. Các sơ đồ 1–6 mô tả Storefront trên nhánh codex, gồm thay đổi đổi món trước khi đặt. Sơ đồ 7 là thiết kế đề xuất cho vận hành sau đặt hàng.

## 1. Mở app, khám phá, quay lại

```mermaid
flowchart TD
 A[Mở Mini App hoặc web] --> B{Có yêu cầu đặt đơn dang dở?}
 B -->|Có| R[Tra mã yêu cầu theo sơ đồ 5]
 B -->|Không| C[Tải danh mục và CMS]
 C -->|Lần đầu lỗi| D[Hiện Thử kết nối lại] --> C
 C -->|Lần cập nhật lỗi| E[Giữ nội dung đã tải và cho thử lại]
 C -->|Thành công| H[Trang theo liên kết hoặc trang chủ]
 H --> I[Banner hoặc danh mục hoặc ưu đãi]
 H --> S[Nhập từ khóa]
 S -->|Đang nhập| P[Tối đa 5 gợi ý kèm giá và quy cách]
 P -->|Chọn bằng tay hoặc phím| Q[Chi tiết sản phẩm]
 P -->|Xem tất cả| L[Danh sách kết quả]
 S -->|Không có kết quả| X[Đổi từ khóa hoặc xóa tìm kiếm] --> S
 I --> L
 L --> F[Lọc danh mục và ưu đãi hoặc đổi sắp xếp] --> L
 L --> Q
 Q -->|Lưu yêu thích| W[Yêu thích trên thiết bị] --> Q
 Q -->|Thêm hoặc chỉnh số lượng| G[Giỏ hàng]
 H --> T[Tài khoản hoặc đơn hàng]
 T -->|Đơn cũ| O[Theo dõi hoặc mua lại theo sơ đồ 6]
 T -->|Cho phép dùng tên Zalo| N[Dùng tên để điền nhanh]
 T -->|Khách hoặc từ chối quyền| M[Điền người nhận thủ công khi đặt]
```

Khách có thể đóng gợi ý bằng Escape, quay về danh sách để chọn món khác, hoặc vào thẳng giỏ từ thanh điều hướng. Khi app đang mở và có mạng, danh mục kiểm tra cập nhật khoảng 15 giây/lần. Khi khách quay lại app, trang kiểm tra lại dữ liệu. Tên hiển thị Zalo phục vụ điền nhanh. Quyền đọc đơn vẫn thuộc phiên mua sắm.

## 2. Từ chi tiết món đến giỏ hợp lệ

```mermaid
flowchart TD
 A[Thêm món] --> B{Có thể bán?}
 B -->|Có| C[Cộng số lượng trong giới hạn tồn và 99 phần]
 C --> D[Thông báo thêm món] -->|Xem giỏ| G[Mở giỏ]
 D -->|Tiếp tục mua| A
 B -->|Hết hàng| E[Quay lại danh mục]
 G -->|Giỏ trống| H[Bắt đầu đi chợ]
 G -->|Có món| V[Đối chiếu danh mục và lấy báo giá]
 V -->|Thiếu một phần| K[Khách giảm còn số lượng thực tế] --> V
 V -->|Hết hàng hoặc ngừng bán| U{Có món cùng danh mục còn bán?}
 U -->|Có| P[Xem tối đa 3 lựa chọn gần giá cũ] -->|Khách chọn| T[Đổi cả dòng cũ sang 1 phần món mới] --> V
 U -->|Không hoặc khách muốn bỏ| Z[Xóa dòng] --> G
 V -->|Đổi giá| Y[Hiện giá cũ và mới] -->|Đồng ý| V
 V -->|Lỗi mạng| L[Giữ giỏ và thử tính lại] --> V
 V -->|Hợp lệ| M[Áp mã hoặc sang nhận hàng]
 M -->|Sai mã hoặc thiếu điều kiện| J[Sửa hoặc bỏ mã] --> M
 M -->|Sửa giỏ lúc đang kiểm tra mã| V
 M -->|Đặt hàng| O[Sơ đồ 3]
```

Khách có thể tăng, giảm, xóa một dòng, hoàn tác thao tác bỏ món thông thường hoặc xác nhận xóa toàn giỏ. Món thay thế cần có giá hiện tại, cùng danh mục đang bán và chưa có trong giỏ. Nếu danh mục bị ẩn hoặc sản phẩm gốc đã bị xóa khỏi danh mục công khai, khách vẫn có thể xóa dòng. Việc đổi chỉ xảy ra trước khi tạo đơn. Backend tính lại tổng, phí và điều kiện ưu đãi.

## 3. Thông tin nhận hàng và quyền riêng tư

```mermaid
flowchart TD
 A[Mở nhận hàng] --> B{Có nháp còn hạn trong phiên?}
 B -->|Có| C[Khôi phục nội dung nhập dở]
 B -->|Không| D{Đã chọn ghi nhớ và còn hạn?}
 D -->|Có| E[Xem người nhận đã lưu] -->|Chỉnh hoặc xóa| F[Nhập thông tin]
 D -->|Không| F
 F --> G[Tên và số điện thoại và địa chỉ]
 G --> I[Ghi chú tùy chọn]
 C --> K[Kiểm tra người nhận]
 E --> K
 I --> K
 K -->|Thiếu hoặc sai| F
 K -->|Quay lại giỏ| R[Giữ nháp trong phiên] --> A
 K -->|Hợp lệ| V[Kiểm tra giao hàng theo sơ đồ 4]
 V --> S[Đơn thành công]
 S -->|Cho phép ghi nhớ| P[Lưu tên và điện thoại và địa chỉ trên thiết bị]
 S --> X[Xóa nháp của đơn]
```

Nháp có hạn 2 giờ. Người nhận được ghi nhớ tối đa 30 ngày khi khách đồng ý và đơn thành công. Ghi chú riêng của đơn, kết quả xác minh địa chỉ và khung giờ phải được xử lý theo đơn hiện tại. Khi không lấy được tên Zalo, khách vẫn có thể nhập tên. Khi khách bỏ app trước xác nhận, mở lại trong cùng phiên sẽ ưu tiên nháp còn hạn.

## 4. Địa chỉ, phí và sức chứa giao hàng

```mermaid
flowchart TD
 A[Đọc loại dịch vụ từ backend] -->|Thông thường| L{Có danh sách khu vực?}
 L -->|Có| M[Chọn khu vực còn phục vụ]
 L -->|Không| N[Cửa hàng xác nhận phạm vi giao]
 M --> P[Hiện phí và tổng COD]
 N --> P
 A -->|Giao hàng v1| V[Xác minh địa chỉ]
 V -->|Ngoài vùng hoặc thiếu thông tin| E[Sửa địa chỉ rồi xác minh lại] --> V
 V -->|Hợp lệ| S[Tải khung giờ theo vùng]
 S -->|Hết chỗ| R[Chọn khung khác hoặc kiểm tra lại] --> S
 S -->|Còn chỗ| Q[Lấy báo giá gắn với lựa chọn]
 Q -->|Hết hạn hoặc sửa địa chỉ| V
 Q -->|Phí hoặc tổng thay đổi| C[Khách xem lại và chấp nhận báo giá]
 C --> P
 Q -->|Hợp lệ| P
 A -->|Phiên bản chưa hỗ trợ| X[Dừng xác nhận và kiểm tra lại dịch vụ]
 P --> O[Gửi đơn theo sơ đồ 5]
```

Báo giá và chỗ giao có thể thay đổi giữa hai lần chạm. Máy chủ kiểm tra lại trước khi nhận đơn. Trong chế độ thông thường, chọn khu vực chỉ xác định phạm vi phục vụ. Trong chế độ v1, báo giá gắn với kết quả xác minh và khung giờ còn hiệu lực.

## 5. Chạm xác nhận, mất mạng, mở lại app

```mermaid
flowchart TD
 A[Khách chạm xác nhận COD] --> V[Kiểm tra phiên và loại giao và hiệu lực]
 V -->|Cần sửa| E[Quay về trường hoặc lựa chọn cần sửa]
 V -->|Đạt| K[Lưu mã yêu cầu duy nhất cùng nội dung đã duyệt]
 K -->|Thiết bị từ chối lưu| F[Báo lỗi trước khi gửi]
 K -->|Đã lưu| S[Gửi đơn và khóa thao tác gửi lặp]
 S -->|Nhận mã đơn| O[Trừ đúng món đã mua và xóa yêu cầu chờ]
 S -->|Từ chối rõ ràng| E
 S -->|Timeout hoặc mất phản hồi| P[Giữ mã và giỏ]
 P -->|Mở lại hoặc có mạng| T[Tra cứu theo cùng mã]
 T -->|Đã tạo| O
 T -->|Chưa thấy| R[Khách gửi lại bằng mã cũ] --> S
 T -->|Phiên mất quyền| H[Giữ mã để cửa hàng tra cứu]
 O --> D[Xem chi tiết đơn hoặc tiếp tục mua]
```

Nếu chưa gửi mà mất mạng, khách có thể quay lại giỏ khi có mạng. Sau khi đã gửi, việc chưa thấy màn hình thành công có thể do phản hồi bị mất. Khi đó phải tra mã cũ trước. Với phiên hết hạn và không có giao dịch đang chờ, khách có thể tạo phiên mới và giữ giỏ. Lịch sử của phiên cũ không tự chuyển sang phiên mới.

## 6. Theo dõi, hủy, mua lại

```mermaid
flowchart TD
 A[Đơn hàng] -->|Danh sách trống| B[Quay lại mua sắm]
 A -->|Chọn đơn qua bộ lọc| D[Chi tiết và lịch sử trạng thái]
 D --> P[Chờ xác nhận]
 P -->|Cửa hàng xác nhận| C[Đã xác nhận] --> S[Đang giao] --> G[Đã giao]
 P -->|Khách chọn hủy| H[Nhập lý do tùy chọn]
 H -->|Giữ đơn| P
 H -->|Xác nhận hủy| X{Kết quả máy chủ}
 X -->|Đã hủy| Z[Đơn hủy và hoàn tồn]
 X -->|Cửa hàng đã xử lý| C
 X -->|Mất phản hồi| R[Tra lại trạng thái trước khi thử hủy tiếp] --> D
 S -->|Cần hỗ trợ| T[Liên hệ cửa hàng]
 C -->|Cần đổi hoặc hủy| T
 D -->|Mua lại| M[Tải giá và tồn hiện tại]
 M -->|Chọn món và số lượng còn bán| K[Gộp vào giỏ hiện tại] --> Q[Kiểm tra giỏ ở sơ đồ 2]
 M -->|Không còn món phù hợp| B
```

Chi tiết đơn cập nhật khi đang xem và có mạng, khoảng 20 giây/lần. Khách cũng có thể bấm cập nhật. Khi mất quyền hoặc không tìm thấy mã đơn, màn hình cho tải lại. Trạng thái đã giao phản ánh vận hành giao hàng. Đối soát tiền COD là nghiệp vụ riêng.

## Tra nhanh theo hành vi của khách

| Khách đang làm gì | Tình huống | Phản hồi và điểm tiếp tục |
|---|---|---|
| Mở liên kết có mã sản phẩm | Mã đã biến mất khỏi catalogue | Không có sản phẩm để mở chi tiết. Trang nền vẫn truy cập được. Nên bổ sung lời giải thích ngay trên trang đích. |
| Xem banner hoặc ưu đãi | Cửa hàng đổi nội dung khi khách đang mua | Trang chủ đọc lại CMS. Giỏ và nháp người nhận giữ riêng với dữ liệu nội dung. |
| Gõ từ khóa có dấu | Đang chọn dấu bằng bàn phím | Trong lúc nhập tổ hợp, Enter chưa chọn gợi ý. Khi hoàn tất, dùng phím mũi tên rồi Enter để mở món. |
| Lọc giá hoặc món đang giảm | Tổ hợp bộ lọc cho kết quả trống | Xóa tìm kiếm và bộ lọc hoặc chọn khám phá lại gian hàng. |
| Bỏ món yêu thích | Bấm nhầm trong danh sách yêu thích | Chạm Hoàn tác trên thông báo. Khi danh sách trống, màn hình đưa khách về gian hàng. |
| Lưu mã từ trang chủ | Giỏ chưa đủ điều kiện ưu đãi | Kiểm tra điều kiện trong giỏ. Tổng chỉ phản ánh ưu đãi khi máy chủ chấp nhận mã. |
| Mở giỏ trên điện thoại | Thông báo thao tác đang nổi | Có thể dùng hành động trên thông báo, đóng hoặc chờ tự tắt. Giỏ vẫn truy cập được từ thanh điều hướng. |
| Bấm xóa toàn bộ | Đổi ý tại hộp xác nhận | Chọn Giữ giỏ hàng. Nếu xác nhận xóa, màn hình giỏ trống có lối quay lại mua sắm. |
| Tìm khu vực bằng chữ không dấu | Có nhiều kết quả hoặc không khớp | Chọn đúng khu vực từ danh sách. Thử tên khác hoặc liên hệ cửa hàng nếu địa chỉ nằm ngoài danh sách. |
| Dùng máy chung | Muốn bỏ thông tin nhận hàng đã lưu | Xóa người nhận đã lưu. Để trống lựa chọn ghi nhớ khi đặt đơn sau. |
| Đổi địa chỉ khi đang nhận báo giá | Phản hồi cũ đến sau thay đổi | Báo giá phải khớp địa chỉ và lựa chọn giao hiện tại mới được dùng để gửi đơn. |
| Mua đơn mới trong khi đơn cũ chờ phản hồi | Có thể đã trừ tồn và giữ chỗ | Tra kết quả yêu cầu cũ trước. Khi tìm thấy đơn, chỉ đối trừ các dòng thuộc lần gửi ấy. |
| Mở lịch sử trên máy khác hoặc sau khi xóa dữ liệu | Không còn phiên cũ | Lịch sử thuộc phiên mua sắm. Tên Zalo trùng nhau không cấp quyền xem đơn cũ. |
| Mua lại khi giỏ đang có sẵn cùng món | Tổng hai lần mua vượt tồn hoặc 99 phần | Tính phần còn có thể thêm sau khi trừ lượng đã có. Hiển thị số thực thêm trước khi khách duyệt. |
| Đang xem màn mua lại | Giá, tồn hoặc quy cách đổi giữa hai lần kiểm tra | Hiện dữ liệu mới, cho khách kiểm tra lại. Mã giảm và phí giao cũ không chuyển sang đơn mới. |
| Theo dõi đơn đang giao | Khách cần biết vị trí hoặc giờ chính xác | Hiện trạng thái thực từ cửa hàng. Nếu có số hỗ trợ, khách có thể gọi trực tiếp. |
| Tìm hiểu chính sách | Muốn biết phí hoặc dữ liệu lưu trên thiết bị | Từ Tài khoản mở Thông tin giao hàng hoặc Quyền riêng tư, rồi quay về hành trình đang mua. |

## 7. Đề xuất cho giai đoạn sau đặt hàng

```mermaid
flowchart TD
 A[Nhân viên phát hiện thiếu món khi soạn] --> B[Tạo đề nghị gắn dòng đơn và hạn phản hồi]
 B --> C[Khách thấy món cũ và món mới và tổng COD dự kiến]
 C -->|Chấp nhận trước hạn| D[Máy chủ kiểm lại tồn và phiên bản đơn]
 D -->|Còn hiệu lực| E[Ghi lịch sử và cập nhật tổng COD một lần]
 D -->|Đã thay đổi| F[Lấy đề nghị mới]
 C -->|Từ chối hoặc quá hạn| G[Theo lựa chọn bỏ món hoặc liên hệ đã được khách duyệt]
 E --> H[Giao hàng]
 G -->|Còn món và tổng đã duyệt| H
 G -->|Không còn món| I[Cửa hàng xử lý hủy và giải phóng chỗ]
 H --> J[Khách báo thiếu sai hoặc hỏng từ chi tiết đơn]
 J --> K[Chọn dòng đơn và số lượng và phương án mong muốn]
 K --> L[Cấp mã tiếp nhận và thời hạn phản hồi]
 L --> M[Cửa hàng duyệt hoặc yêu cầu bổ sung]
 M --> N[Khách theo dõi giao bù hoặc hoàn tiền đến khi kết thúc]
```

**Điểm bàn giao từ Admin.** Commit `3e8e334` trên nhánh `antigravity` đã có `GET /api/orders/:id/support`, `POST /api/orders/:id/returns` và `POST /api/orders/:id/tickets` với kiểm tra phiên sở hữu đơn. Đổi trả ở bản đó lấy toàn bộ dòng đơn và dùng tổng đơn cho yêu cầu hoàn tiền. Khi tích hợp sang Storefront, cần cho khách chọn đúng dòng, giới hạn số lượng theo lần mua, chống tạo phiếu trùng khi mất phản hồi và tính phần hoàn thực tế sau ưu đãi. Nếu chỉ một hộp trứng bị vỡ, phiếu phải ghi đúng hộp trứng đó. Kiểm thử liên nhánh trên cùng backend trước khi mở tính năng.

### Thứ tự nâng cấp và cách nghiệm thu

| Ưu tiên | Trải nghiệm và phụ thuộc | Kiểm tra trước khi mở cho khách | Chỉ số theo dõi |
|---|---|---|---|
| 1 · Đổi món trong giỏ, triển khai ở đợt này | Dùng danh mục và báo giá hiện có. Khách chọn quy cách và giá trước khi đổi | Giỏ có 3 phần hết hàng chuyển sang đúng 1 phần khách chọn. Giỏ phải được tính lại | Tỷ lệ giỏ gặp thiếu hàng tiếp tục được đến checkout |
| 2 · Sau giao, báo vấn đề theo món | Tích hợp hợp đồng hỗ trợ của nhánh Admin, bổ sung dòng món, số lượng và chính sách xử lý COD | Khách mở lại thấy cùng mã phiếu. Bấm hai lần chỉ tạo một phiếu. Cho bổ sung khi thiếu bằng chứng | Thời gian phản hồi đầu tiên và tỷ lệ phiếu mở lại |
| 3 · Thiếu món trong lúc soạn | Cần sự kiện từ kho, phiên bản đơn, hạn trả lời, cập nhật tồn và tiền COD trong cùng giao dịch | Từ chối, quá hạn, hai thiết bị duyệt, hết tồn khi đang duyệt đều có kết quả xác định. Mọi tăng tiền cần khách đồng ý | Tỷ lệ đề nghị được phản hồi trước hạn và số chênh lệch COD |
| 4 · Thông báo chủ động | Dùng sự kiện đơn đã ghi thành công, quyền nhận và mẫu Zalo hợp lệ, chống gửi lặp | Mở thông báo đến đúng đơn, kiểm tra phiên. Nếu gửi lỗi khách vẫn xem lịch sử trong app | Độ trễ từ đổi trạng thái đến nhận và tỷ lệ gửi trùng |
| 5 · Cải thiện khám phá | Ghi nhận tổng hợp tìm không thấy, sửa giỏ và lỗi báo giá để ưu tiên từ đồng nghĩa hoặc bổ sung hàng | Không thu tên, số điện thoại hay địa chỉ trong dữ liệu đo lường. Có đường về danh mục khi không có kết quả | Tỷ lệ tìm không kết quả và tỷ lệ chuyển từ tìm kiếm sang thêm giỏ |

Target cho phép chọn món thay thế ngay trong giỏ cho mặt hàng đủ điều kiện. Áp dụng ở Konni Mart theo hai bước: khách tự đổi trước đặt ở sơ đồ 2, sau đó mới mở đề nghị từ nhân viên theo sơ đồ 7. [Target – lựa chọn món thay thế](https://www.target.com/help/article/000150001)

Walmart hướng khách xử lý món thay thế chưa phù hợp từ lịch sử mua. Với Konni Mart, lịch sử đơn là nơi phù hợp để bắt đầu hậu mãi vì đã có mã đơn, dòng hàng và số lượng. [Walmart – thay thế hàng và xử lý sau mua](https://www.walmart.com/help/article/Substitutions-for-Store-Pickup-and-Delivery-Items/c8dd3973509b42488da66a362af4666d)

Các chỉ số trong bảng là đề xuất đo lường. Cần thu số liệu nền trước khi chọn mục tiêu. Các tình huống chính được đối chiếu với App, SearchBox, CartPage, Checkout, useShop, useOrderFlow, OrderDetail và các kiểm thử Storefront. Sự cố bên vận chuyển, GPS trực tiếp, đối soát hoàn tiền và thông báo ngoài app cần dữ liệu thật từ hệ thống phụ trách.
