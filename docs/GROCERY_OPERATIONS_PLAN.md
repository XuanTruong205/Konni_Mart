# Kế hoạch vận hành siêu thị trực tuyến Konni Mart

Mục tiêu của lần phát hành đầu tiên là một khách trên iPhone có thể đặt một giỏ thực phẩm COD, nhận mã đơn, theo dõi việc soạn hàng và được hỗ trợ khi giao thiếu. Nhân viên nhìn thấy chính đơn đó tại chi nhánh phụ trách. Web, Expo Go, Zalo Mini App và Admin cùng gọi Express. Mỗi môi trường dùng một PostgreSQL trên Supabase.

## Cơ sở tham khảo

Bách Hóa Xanh cho khách chọn vị trí giao và hướng dẫn kiểm tra cửa hàng phục vụ trong giỏ. Konni Mart nên xác định phạm vi phục vụ trước khi hứa có hàng. [Bách Hóa Xanh](https://www.bachhoaxanh.com/thot)

WinMart công bố cách thông báo lại khi giờ giao thay đổi và cách xử lý đơn đã thanh toán bị hủy một phần. Konni Mart cần theo dõi riêng giờ giao đã hẹn và tiền còn phải hoàn. [Giao hàng](https://winmart.vn/info/delivery-policy) · [Giao dịch](https://winmart.vn/info/transaction-policy)

Co.op Online công bố phạm vi phục vụ theo điểm bán và quy trình tiếp nhận hàng giao sai hoặc hư hỏng. Konni Mart cần liên kết từng khiếu nại với món hàng, chi nhánh và lần giao. [Giao hàng](https://cooponline.vn/chinh-sach-giao-hang) · [Quy chế hoạt động](https://cooponline.vn/quy-che-hoat-dong)

Các thiết kế dữ liệu, thuật toán và tiêu chí nghiệm thu dưới đây là đề xuất riêng cho Konni Mart. Nguồn công khai chỉ mô tả trải nghiệm và chính sách dịch vụ.

## Một đơn đi từ khách đến cửa hàng như thế nào

| Bước | Khách nhìn thấy và làm gì | Backend và nhân viên xử lý | Khi có vấn đề |
|---|---|---|---|
| 1. Mở app | Duyệt sản phẩm ngay, chọn địa chỉ đã lưu hoặc nhập tay | Xác minh vùng giao, tìm chi nhánh hoạt động đủ điều kiện phục vụ. Dùng cùng mã chi nhánh cho danh mục, giá và tồn | Từ chối vị trí vẫn nhập tay được. Ngoài vùng thì giữ giỏ và cho đổi địa chỉ |
| 2. Tìm món | Gõ “sua” thấy gợi ý “sữa”, quy cách, giá và tình trạng hàng | Tìm theo tên có dấu, không dấu và từ đồng nghĩa. Chỉ trả kết quả của phiên tìm mới nhất | Hết hàng vẫn xem được chi tiết, có món tương tự. Mất mạng giữ từ khóa và cho thử lại |
| 3. Thêm và sửa giỏ | Nút thêm chuyển thành bộ tăng giảm. Xóa món có Hoàn tác | Lưu số lượng muốn mua trên thiết bị. Gộp theo SKU và quy cách. Tính lại giỏ khi thay cửa hàng | Vượt tồn thì gợi ý lượng còn. Khi quay lại app, hiện danh sách món đổi giá hoặc ngừng bán |
| 4. Người nhận | Lần đầu nhập tên, điện thoại, địa chỉ. Lần sau xem thẻ tóm tắt, bấm Sửa hoặc Giao cho người khác | Giữ bản nháp suốt lần thanh toán. Chỉ ghi nhớ lâu dài khi khách đồng ý. Cho xóa thông tin đã lưu. Xin quyền Zalo tại thao tác cần dùng | Đổi số nhà thì xác minh lại vùng và giờ giao. Giữ tên, số điện thoại và giỏ |
| 5. Báo giá | Chọn giờ giao, mã giảm, xem tiền hàng, phí, điểm và tổng | Máy chủ kiểm tra hạn mã, đối tượng, mức tối thiểu, sức chứa khung giờ, phiên bản giá và thời hạn báo giá | Hai người chọn chỗ cuối cùng thì một người nhận chỗ, người còn lại thấy giờ gần nhất. Giá thay đổi thì hiển thị chênh lệch và xin xác nhận |
| 6. Đặt hàng | Bấm một lần, thấy đang gửi, rồi nhận mã đơn cùng nút Theo dõi | Trong một giao dịch, kiểm tra báo giá, khóa tài nguyên, ghi đơn, tồn, chỗ giao và sự kiện. Trả mã sau commit | Mất mạng sau khi bấm thì dùng mã yêu cầu cũ tra cứu. Nếu đã ghi đơn, mở biên nhận. Chỉ xóa giỏ sau khi biết kết quả |
| 7. Tiếp nhận | Khách thấy cửa hàng đã nhận và giờ dự kiến | Danh sách Admin đang mở tự cập nhật. Nhân viên đúng chi nhánh nhận đơn và bắt đầu soạn | Quá hạn nhận đơn thì cảnh báo ca trưởng. Hai nhân viên cùng nhận thì chỉ một cập nhật thành công |
| 8. Soạn và cân | Khách thấy món thiếu, khối lượng, giá thay thế và số tiền chênh lệch | Xuất lô gần hết hạn còn đủ điều kiện. Ghi khối lượng thực cân và món thực xuất. Nhân viên gửi đề nghị có hạn phản hồi | Khách có thể đồng ý, bỏ món hoặc từ chối. Hết hạn thì áp dụng lựa chọn khách đã cho phép hoặc chuyển nhân viên xử lý. Tăng tiền cần đồng ý rõ ràng |
| 9. Giao và thu tiền | Theo dõi đã đóng gói, đang giao, giờ dự kiến. Có thể báo vấn đề từ đơn | Gắn lượt giao với nhân viên hoặc đối tác, cập nhật thời gian và tiền cần thu | Trễ thì báo giờ mới. Gọi không được thì ghi lần giao, cho hẹn lại, hoặc chuyển hàng về kiểm tra. Hàng lạnh cần đánh giá trước khi nhập lại |
| 10. Sau giao | Biên nhận từng món, nút Báo thiếu/hỏng, Đánh giá, Mua lại | Hỗ trợ mở phiếu theo dòng đơn. Nhân viên xác định hoàn tiền, bù hàng hoặc từ chối kèm lý do. Mua lại tạo giỏ mới theo giá và tồn hiện tại | Hoàn một phần dựa trên số tiền thực trả đã phân bổ. Gửi yêu cầu lặp trả lại phiếu cũ. Mua lại báo riêng các món đã hết |

Thông báo ngắn trên iPhone đặt dưới vùng hệ thống, nổi trên hộp thoại và chừa chỗ cho nút thao tác. Lỗi cần sửa nằm cạnh trường nhập. Biên nhận đặt hàng và yêu cầu đổi món có màn hình riêng để khách mở lại được sau khi thông báo biến mất.

## Mô hình trạng thái và quyền thao tác

| Đối tượng | Các chuyển trạng thái chính | Điều kiện bảo vệ |
|---|---|---|
| Đơn | Chờ nhận → xác nhận → đang giao → hoàn tất. Khách hủy lúc chờ nhận, cửa hàng hủy có lý do ở các bước cho phép | Khóa đơn và kiểm tra phiên bản. Cập nhật lịch sử, tồn, chỗ giao và sự kiện cùng giao dịch |
| Soạn hàng | Chờ soạn → đang soạn → chờ khách duyệt món → đóng gói → bàn giao | Mỗi đề nghị có phiên bản, thời hạn, người trả lời. Các món thiếu đều phải có kết quả trước khi đóng gói |
| Giao hàng | Chờ nhận chuyến → đang giao → đã giao hoặc giao lỗi → hẹn lại hoặc hoàn về | Mỗi lần thử giao là một bản ghi. Chỉ nhân viên phụ trách được xác nhận kết quả |
| Thanh toán | COD chờ thu → đã thu → đã đối soát. Thanh toán online chờ xác minh → đã thu hoặc thất bại | Kiểm tra chữ ký webhook, số tiền, tiền tệ, mã giao dịch. Khóa duy nhất theo sự kiện nhà cung cấp. Webhook đến muộn phải đối soát được cả sau hủy |
| Hậu mãi | Mở phiếu → xác minh → duyệt hoặc từ chối → đã bù hoặc hoàn tất hoàn tiền | Duyệt và chi tiền là hai thao tác. Tổng tiền và lượng hoàn của mọi phiếu không vượt dòng đơn. Mã đối soát gắn với từng lần hoàn |

## Dữ liệu và hợp đồng API

Giữ adapter PostgreSQL bất đồng bộ và tên bảng production. Tận dụng orders, sessions, products, branches, branch_inventory, inventory_batches, stock_movements, promotions, loyalty_ledger, order_returns, support_tickets, store_settings và audit_log. Migration bổ sung phải chạy được trên database đã có đơn. Bản chụp tên món, quy cách, giá, khuyến mại, phí và địa chỉ của đơn cũ được giữ nguyên khi Admin cập nhật danh mục.

| Năng lực | API hoặc dữ liệu cần có | Quy tắc xử lý |
|---|---|---|
| Nội dung và danh mục | GET /api/catalog, phiên bản CMS, lọc theo chi nhánh | Chỉ công bố trường công khai. Làm mới khi app trở lại màn hình và khi phiên bản thay đổi |
| Vùng và báo giá | /api/delivery/areas, /verify-address, /slots và POST /api/checkout/quote | Báo giá gắn phiên, giỏ, vùng, thời điểm, chi nhánh và phiên bản giá. Số tiền dùng số nguyên VND. Hàng cân ký dùng gram |
| Đặt và phục hồi | POST /api/orders, GET /api/order-requests/:key và GET /api/orders/:id | Khóa duy nhất theo phiên và mã yêu cầu. Lặp cùng nội dung trả đơn cũ. Khác nội dung trả xung đột. Mọi truy vấn khách kiểm tra quyền sở hữu |
| Vận hành | Danh sách đơn Admin, đổi trạng thái, đề nghị thay, nhật ký giao và soạn | Phân quyền theo vai trò và chi nhánh. Kiểm tra phiên bản để tránh nhân viên ghi đè nhau. Tồn khả dụng có một nguồn theo chi nhánh |
| Đồng bộ | Bổ sung nhật ký sự kiện chờ gửi, có mã sự kiện, số lần thử và thời điểm gửi lại | Ghi sự kiện cùng giao dịch đơn. Gửi sau commit, thử lại có giới hạn và cảnh báo khi tồn đọng. App tải chi tiết mới khi nhận tín hiệu |
| Thanh toán và hoàn | Đề xuất bản ghi lần thanh toán, sự kiện webhook, khoản hoàn và đối soát COD | Đối chiếu theo mã đơn và mã đối tác. Nếu đối tác hết thời gian phản hồi thì tra cứu kết quả trước khi gửi lại |
| Hỗ trợ và khách hàng | /api/orders/:id/support, /tickets, /returns, /api/loyalty | Đơn khách vãng lai gắn với phiên. Gộp tài khoản hoặc đọc điểm theo số điện thoại cần bằng chứng sở hữu. Ảnh khiếu nại chỉ cho người có quyền xem |

## Thứ tự triển khai và điều kiện chuyển đợt

| Đợt | Phạm vi và người phụ trách | Nghiệm thu trước khi chuyển |
|---|---|---|
| 0. Một nguồn dữ liệu | Backend hợp nhất adapter, auth, schema và API trên codex. Admin đối chiếu hợp đồng, Storefront cấu hình đúng endpoint | Xác minh staging tách Production. Tạo đơn thử trên iPhone, đối chiếu cùng mã và tổng tiền trên app, public.orders và danh sách Admin đang mở. Gửi lại chỉ trừ tồn một lần |
| 1. Mua COD trọn vẹn | Storefront làm vùng giao, gợi ý tìm kiếm, giỏ, người nhận và báo giá. Backend kiểm tra tồn, phí và giờ | Khách quay lại chỉ cần kiểm tra người nhận. Mở lại app sau mất mạng vẫn thấy đúng biên nhận. Hai đơn tranh suất cuối có đúng một đơn thành công |
| 2. Xử lý tại cửa hàng | Backend và nhóm Admin triển khai hàng đợi, phân công, soạn theo lô, cân thực tế và duyệt món thay | Nhân viên thấy đơn mới mà không tải lại. Khách từ chối món thay thì tổng mới đúng và lịch sử truy được món nào đã bỏ |
| 3. Giao và hậu mãi | Vận hành cùng backend triển khai lượt giao, COD, hủy, phiếu thiếu/hỏng, hoàn một phần và mua lại | Chạy ba ca độc lập gồm giao lỗi rồi giao lại, hủy khi đang soạn, hoàn một món đã giảm giá. Đối chiếu tồn, tiền và trạng thái ở cả hai giao diện |
| 4. Thanh toán online và khách hàng thân thiết | Chọn đối tác sau khi rõ quy trình hoàn. Bổ sung webhook, đối soát, tích và hoàn điểm, lịch sử giao dịch | Webhook lặp, sai thứ tự hoặc đến sau khi hủy đều có kết quả xác định. Điểm và tiền chỉ ghi một lần |
| 5. Mở rộng | Thí điểm một chi nhánh rồi tăng dần. Theo dõi tỷ lệ hết hàng khi soạn, tỷ lệ giao đúng hẹn, thời gian hoàn, số đơn lệch trạng thái và lỗi checkout | Chỉ mở rộng sau khi đối soát ổn định. Có thể ngừng nhận đơn mới tại chi nhánh nhưng vẫn hoàn thành các đơn đã nhận |

Mỗi đợt chạy kiểm tra TypeScript, unit/integration, build Web/Admin/Zalo và E2E cho luồng thay đổi. Kiểm thử trên iPhone thật gồm mở trong Expo Go và trong Zalo, bàn phím, safe-area, đưa app xuống nền, quay lại, từ chối quyền và mất mạng ngay sau nút đặt hàng. Số liệu cần thu ngay từ đầu gồm thời gian nhập checkout lần hai, độ trễ từ lúc ghi đơn đến khi Admin nhìn thấy, tỷ lệ khôi phục đơn sau mất mạng và số đơn/trừ tồn trùng.

Các quyết định nghiệp vụ cần chốt trước đợt liên quan gồm phạm vi phục vụ từng chi nhánh, giới hạn chênh lệch hàng cân ký, thời hạn chờ phản hồi thay món, quyền hủy theo từng bước và chính sách thực phẩm tươi bị lỗi. Lưu các giá trị này trong cấu hình có phiên bản để nhân viên và khách cùng nhìn thấy điều kiện áp dụng cho từng đơn.
