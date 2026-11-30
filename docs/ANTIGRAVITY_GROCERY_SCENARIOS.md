# Bàn giao Antigravity · Kịch bản vận hành Konni Mart

**Phạm vi** gồm khách trên Web, Expo Go và Zalo Mini App, nhân viên cửa hàng, người giao, chăm sóc khách hàng, kế toán và quản trị viên. Mỗi mã bên dưới là một ca có thể chuyển thành ticket hoặc test. Các cột lần lượt là điều kiện đầu vào, hành vi mong đợi và bằng chứng cần kiểm tra.

**Cách dùng khi nhận việc.** Antigravity phụ trách giao diện Admin trên nhánh antigravity. Codex phụ trách Storefront và hợp đồng backend đã thống nhất trên codex. Dùng bộ mã ca chung khi mở PR. Chốt payload và fixture giữa hai nhánh trước khi nối nút thao tác. Không tự hoàn thành một nghiệp vụ bằng dữ liệu giả ở giao diện.

**Tình trạng hợp đồng.** Các tài liệu hiện hữu mô tả cả mã đã có và tính năng thử nghiệm. Bản hợp nhất PostgreSQL chưa được nghiệm thu. Các dòng dưới đây là tiêu chí đích. Cân hàng thực tế, webhook thanh toán, quyền theo chi nhánh, nhật ký gửi lại sự kiện và tích hợp người giao cần xác minh hoặc phát triển thêm. [Kế hoạch theo đợt](GROCERY_OPERATIONS_PLAN.md) · [Hành trình Storefront](STOREFRONT_JOURNEYS.md) · [Giao hàng](STOREFRONT_DELIVERY_API.md) · [Hậu mãi](ORDER_CARE.md) · [Kiến trúc và quyền riêng tư](ARCHITECTURE.md)

## A. Mở app, danh mục và tìm kiếm

| Mã | Khi xảy ra | Khách và nhân viên thấy gì | Backend và bằng chứng nghiệm thu |
|---|---|---|---|
| A01 | Mở lần đầu, chưa chọn địa chỉ | Duyệt được hàng, chọn vùng trước khi chốt khả năng giao | Tải catalog công khai. Giá và tồn hứa giao phải thuộc chi nhánh phục vụ |
| A02 | Lần đầu mất mạng hoặc máy chủ bảo trì | Hiện trạng thái dịch vụ và Thử lại. Có dữ liệu cũ thì vẫn xem được kèm trạng thái cập nhật | Phân biệt lỗi tải với catalog rỗng. Chặn xác nhận đơn bằng báo giá cũ |
| A03 | Mở từ liên kết vào món, đơn cũ hoặc phiếu | Mở đúng chi tiết, quay lại có đường về. Món đã ẩn có nút tìm món khác | Backend kiểm quyền với đơn. Liên kết hết hiệu lực không tiết lộ người nhận |
| A04 | Đang gõ “sua”, đổi nhanh sang “sữa chua” | Tối đa năm gợi ý có tên, giá, quy cách. Enter, chạm và Escape cho kết quả nhất quán | Bỏ kết quả trả muộn của truy vấn trước. Không có kết quả thì cho sửa hoặc bỏ bộ lọc |
| A05 | Admin ẩn danh mục, sửa ảnh hoặc banner khi app mở | Màn đang xem cập nhật. Ảnh lỗi có hình thay thế. Banner đích đã ẩn có đường về danh mục | Kiểm tra lại khi trở về foreground. Không xóa giỏ hoặc thay giá đơn đã nhận |
| A06 | Khách lọc, sắp xếp, mở món, quay lại hoặc lưu yêu thích | Giữ bộ lọc và vị trí danh sách. Món yêu thích hết hàng vẫn có cách bỏ lưu | Chỉ hiển thị trạng thái bán mới nhất. Gắn đúng SKU khi hai quy cách có cùng tên |
| A07 | Zalo từ chối quyền, SDK lỗi hoặc mở bằng Expo/Web | Vẫn nhập tay và mua như khách. Chỉ hiện thao tác Zalo thực sự hỗ trợ | Tên điền nhanh không cấp quyền đọc đơn. Kiểm tra cùng hành vi trên cả ba client |

## B. Giỏ, người nhận và thiết bị

| Mã | Khi xảy ra | Phản hồi mong đợi | Kiểm tra |
|---|---|---|---|
| B01 | Thêm từ gợi ý, danh sách hoặc hộp chi tiết | Cùng SKU tăng đúng một đơn vị cho mỗi lần chạm hợp lệ. Số lượng, tổng giỏ và nút Xem giỏ đồng bộ | Giỏ chưa trừ tồn. Trên iPhone thông báo nổi phía trên modal, dưới vùng hệ thống, nút đóng và Hoàn tác chạm được |
| B02 | Giảm về 0, xóa dòng, hoàn tác sau khi tồn đã giảm | Bỏ dòng, cho khôi phục lượng còn mua được và nêu phần thiếu. Xóa toàn giỏ cần xác nhận | Số lượng âm, phân số cho SKU bán theo phần, hoặc vượt giới hạn đều bị chặn ở server |
| B03 | Giá đổi, thiếu một phần, ngừng bán hoặc tất cả món hết | Đánh dấu từng dòng. Cho giảm lượng, chọn món thay hoặc bỏ. Giỏ trống có đường quay lại mua | Tính lại mã, phí, tổng sau mỗi thay đổi. Khách chưa chọn thì giữ nguyên món gốc |
| B04 | Nhập người nhận rồi quay lại giỏ, đổi màn hình hoặc mở lại | Khôi phục nháp trong cùng phiên còn hạn. Lần mua sau hiện thẻ người nhận đã đồng ý lưu cùng nút Sửa/Xóa | Theo hợp đồng codex, nháp 2 giờ, thông tin ghi nhớ 30 ngày. Ghi chú, slot và xác minh cũ không đi sang đơn mới |
| B05 | Giao cho người khác trên điện thoại dùng chung | Sửa riêng người nhận cho đơn. Muốn thay người nhận đã lưu phải chọn lưu rõ ràng | Tắt ghi nhớ hoặc xóa thì lần mua sau không điền lại dữ liệu đó. Không đưa số điện thoại/địa chỉ vào URL hoặc analytics |
| B06 | Tên trống, số sai, địa chỉ thiếu hoặc ghi chú quá dài | Báo tại từng trường, cuộn tới lỗi đầu, giữ các trường hợp lệ | Kiểm tra cả trên server. Bàn phím iPhone không che nút sửa/tiếp tục. Kiểm tra dán số có khoảng trắng |
| B07 | Kho thiết bị đầy, phiên hết hạn, khách đổi tài khoản trong lúc còn đơn chờ | Giải thích khả năng phục hồi. Giữ mã yêu cầu và chỉ dẫn tra cứu nếu chưa biết kết quả | Không đổi âm thầm phiên sở hữu đơn hay gửi sang tài khoản khác. Dữ liệu trả về của phiên trước không được vẽ lên phiên mới |
| B08 | Yêu cầu báo giá cũ về sau khi khách vừa sửa giỏ | Chỉ hiển thị tổng của giỏ mới nhất. Khi hai tab khác nhau, buộc kiểm tra giỏ thực tế lúc chốt | Gắn báo giá với phiên bản giỏ. Thành công của đơn cũ chỉ loại những dòng và số lượng đã mua |

## C. Vùng giao, khung giờ, giá và ưu đãi

| Mã | Điều kiện | Khách/Admin xử lý | Kết quả cần chứng minh |
|---|---|---|---|
| C01 | Chưa bật giao theo slot hoặc app gặp phiên bản hợp đồng mới | Chế độ thường hiển thị cách cửa hàng xác nhận giao. Phiên bản chưa hỗ trợ yêu cầu cập nhật trước khi chốt | Đọc khả năng từ server. Không tự hạ xuống giao thường để bỏ qua xác minh bắt buộc |
| C02 | Địa chỉ rõ, mơ hồ hoặc ngoài vùng | Rõ thì chọn giờ. Mơ hồ thì khách chọn đúng gợi ý. Ngoài vùng thì sửa địa chỉ, giữ giỏ | Mã xác minh thuộc phiên, vùng, địa chỉ và có hạn. API địa chỉ lỗi thì cho thử lại |
| C03 | Sửa số nhà, chuyển chi nhánh, vùng vừa bị tắt | Giữ nháp, tải lại danh mục liên quan, giá, phí và giờ. Hỏi lại nếu món không còn | Vô hiệu xác minh và quote cũ. Đơn đã xác nhận giữ snapshot cũ |
| C04 | Chọn đúng thời điểm chốt, sát nửa đêm, không có slot trong ngày | Hiện ngày giờ Việt Nam và ngày khả dụng tiếp theo. Khách tự chọn lại | Test ngay trước, đúng và sau cutoff. So sánh thời gian máy chủ, kể cả khi đồng hồ điện thoại sai |
| C05 | Hai khách cùng lấy chỗ cuối hoặc Admin hạ sức chứa lúc có đơn | Một khách xác nhận được. Khách còn lại nhận danh sách giờ mới. Admin thấy các đơn đã giữ chỗ | Kiểm tra và giữ chỗ trong giao dịch. Hủy chỉ giải phóng một lần. Khung đã có đơn cần mã mới khi đổi thời gian |
| C06 | Mã hết hạn, sai nhóm, hết lượt, vượt lượt theo khách hoặc thiếu giá trị tối thiểu | Nêu lý do và tổng mới. Khách bỏ mã hay đổi giỏ | Kiểm tra khi quote và commit. Hai khách tranh lượt cuối chỉ được cấp tổng số lượt cho phép |
| C07 | Miễn phí giao, phụ phí slot, mã cố định/%, trần giảm và điểm giao nhau | Liệt kê tiền hàng, giảm giá, điểm, phí giao cuối cùng và số phải trả | Fixture số nguyên VND cho ngay dưới, bằng và trên ngưỡng. Chốt thứ tự áp dụng bằng cùng fixture ở hai nhánh |
| C08 | Giá, phí, thời hạn xác minh hoặc quote đổi ngay khi bấm | Hiện trước/sau và yêu cầu kiểm tra lại, giữ người nhận | Trả xung đột kèm báo giá mới nếu có. Không trừ kho, tiêu mã hay giữ slot cho yêu cầu bị từ chối |

## D. Tạo đơn, phục hồi và tiếp nhận

| Mã | Điều kiện | Storefront/Admin | Kết quả backend |
|---|---|---|---|
| D01 | Đơn COD hợp lệ | Sau commit hiện biên nhận có mã, tổng, người nhận và nút Theo dõi. Danh sách Admin đang mở tự xuất hiện đơn phù hợp bộ lọc | Một order, một lần xuất mỗi dòng, một lần giữ slot. Cùng mã, trạng thái và số tiền trong app, public.orders và Admin |
| D02 | Bấm hai lần, hai tab gửi lại hoặc mạng gửi trùng | Nút chuyển Đang gửi, rồi hiển thị cùng biên nhận | Khóa theo phiên và Idempotency-Key. Cùng nội dung trả kết quả cũ. Cùng khóa khác nội dung báo xung đột |
| D03 | Mất mạng sau gửi, chưa rõ đã commit | Hiện Đang kiểm tra đơn, giữ giỏ và mã yêu cầu qua reload. Có đơn thì mở biên nhận; chưa có thì thử lại cùng khóa | Tra theo khóa trước mọi retry, kể cả slot đã đầy. Lỗi tra cứu khác kết quả tra thành công nhưng chưa có đơn |
| D04 | Hai giỏ mua phần hàng cuối, hoặc lỗi ghi giữa giao dịch | Khách không lấy được hàng thấy đúng dòng cần sửa. Lỗi hệ thống giữ khả năng thử lại | Không tồn âm. Nếu rollback, đơn, tồn, ưu đãi, chỗ giao và sự kiện cùng quay lại trạng thái trước |
| D05 | Admin mở trang ở bộ lọc khác, đang cuộn, mất kết nối hoặc phân trang | Tôn trọng bộ lọc. Báo số đơn mới phù hợp và cho mở; trở lại tab thì làm mới. Lỗi tải hiển thị lần cập nhật cuối | Cập nhật theo ID, tránh nhân đôi, không ghi đè form đang sửa. Kiểm tra cả khi có hai đơn cùng thời điểm |
| D06 | Hai nhân viên nhận đơn, khách hủy đúng lúc xác nhận | Trả trạng thái mới cùng người xử lý cho bên thao tác sau, công bố kết quả cho khách | Kiểm tra trạng thái trong transaction. Nhận đơn và hủy có đúng một kết quả cuối, audit có tác nhân và thời điểm |
| D07 | Đơn vượt thời hạn tiếp nhận hoặc cửa hàng đóng bất ngờ | Chuyển hàng đợi ca trưởng. Báo khách phương án giờ mới hoặc hủy | Chuyển chi nhánh cần xác nhận lại khả năng giao, tồn, giá và quyền xử lý. Không tạo thêm đơn độc lập |
| D08 | Khách hủy sau xác nhận hoặc nhân viên hủy đơn có thu tiền | Chỉ hiển thị hành động được phép theo trạng thái. Lưu lý do, thông báo kết quả và tiến độ hoàn | Nhả đúng kho/chỗ/điểm một lần. Hàng đã soạn xử lý theo tình trạng thực tế. Hoàn tiền có bản ghi riêng |

## E. Soạn, thay món, bàn giao và giao hàng

| Mã | Điều kiện | Việc phải làm | Nghiệm thu |
|---|---|---|---|
| E01 | Chi nhánh nhận đơn có nhiều lô, có lô hỏng hoặc quá hạn | Danh sách soạn hiện SKU, quy cách, lượng và lô đủ điều kiện gần hết hạn trước | Truy được lô và lượng đã lấy. Cách ly lô hỏng. Nếu thiếu hàng thì mở quy trình thiếu món |
| E02 | Thiếu một phần hoặc toàn dòng | Nhân viên đề nghị thay, bỏ dòng hoặc liên hệ theo lựa chọn khách đã chấp thuận. Khách thấy quy cách, số lượng và tổng COD mới | Gắn đề nghị với đơn, dòng, phiên bản và hạn. Chặn đóng gói khi còn món chưa giải quyết |
| E03 | Khách đồng ý, từ chối, trả lời muộn hoặc bấm hai lần | Đồng ý thì cập nhật giỏ thực xuất. Từ chối thì nhân viên chọn phương án tiếp. Hết hạn thì báo đã hết quyền duyệt | Kiểm lại giá, tồn và trạng thái khi nhận quyết định. Gửi lại cùng lựa chọn không xuất kho lần hai |
| E04 | Món thay cũng hết, vừa đổi giá hoặc tìm lại được món gốc | Hủy hiệu lực đề nghị cũ. Nhân viên gửi đề nghị mới hoặc xác nhận đã tìm đủ món gốc kèm lý do | So sánh phiên bản. Không đẩy tổng tiền tăng lên từ một chấp thuận cũ |
| E05 | Hàng thực cân nhẹ hơn/nặng hơn, hoặc tất cả dòng phải bỏ | Hiện gram đặt, gram thực, đơn giá, tổng mới. Vượt mức khách đồng ý phải xin duyệt. Hết toàn bộ thì kết thúc đơn có lý do | Lưu cả lượng đặt và lượng giao. Phân bổ giảm giá/điểm theo tiền thực trả. Quy định dung sai do cửa hàng chốt trước pilot |
| E06 | Đóng gói, tách túi lạnh, bàn giao nhân viên/đối tác | Kiểm đủ dòng, túi, tiền cần thu và người nhận chuyến. Mỗi lượt giao có mã | Chỉ bàn giao đơn đủ điều kiện. Quét lặp không tạo chuyến thứ hai |
| E07 | Tài xế đổi, giao trễ, khách muốn đổi giờ hoặc địa chỉ sau khi xuất | Nhân viên xác minh yêu cầu, thông báo giờ mới và chờ đồng ý nếu thay phí. Chỉ hiển thị ETA có căn cứ | Giữ lịch sử lời hẹn cũ, tác nhân và kết quả. Không sửa âm thầm địa chỉ trong snapshot ban đầu |
| E08 | Không liên hệ được, khách từ chối, giao thiếu túi hoặc giao nhầm | Ghi lý do và từng lần thử. Cho hẹn lại, thu hồi hoặc mở phiếu gắn với dòng thực giao | Đơn chưa đủ điều kiện không được đánh dấu hoàn tất. Cần đối soát lượng đã giao, tiền đã thu và hàng quay về |
| E09 | Giao thành công, tín hiệu đến trùng/sai thứ tự hoặc mất mạng lúc xác nhận | Nhân viên thấy kết quả đã ghi, khách thấy biên nhận cuối cùng | Dùng mã lượt giao, kiểm tra thứ tự trạng thái. Sự kiện cũ không đưa đơn hoàn tất về đang giao |
| E10 | Hàng về kho sau giao lỗi hoặc thu hồi hàng hỏng | Kho kiểm tra từng lô và điều kiện bảo quản, chọn nhập lại, cách ly hoặc tiêu hủy có lý do | Lượng bán được chỉ tăng sau kiểm tra. Nhật ký phân biệt trả hàng với xuất bán mới |

## F. Tiền, đổi trả, hỗ trợ và mua lại

| Mã | Điều kiện | Cách xử lý cho khách và nhân viên | Bằng chứng |
|---|---|---|---|
| F01 | COD thu đủ, thiếu, thừa hoặc chưa bàn giao tiền | Ghi tiền phải thu và thực thu riêng. Kế toán đưa chênh lệch vào hàng đợi có người phụ trách | Một lượt thu chỉ vào một kỳ đối soát. Điều chỉnh sau khóa sổ dùng bút toán có lý do |
| F02 | Thanh toán online thành công, khách thoát ví hoặc ứng dụng quay lại trước webhook | Hiện chờ xác minh và cho kiểm tra lại. Chỉ xác nhận đã thu khi backend xác minh | Kiểm chữ ký, mã đơn, số tiền, tiền tệ và mã giao dịch. Redirect phía khách không quyết định thanh toán |
| F03 | Đối tác báo lỗi rồi báo thành công muộn, webhook trùng hoặc tiền về sau hủy | Kế toán thấy giao dịch chưa khớp. Nếu đơn đã hủy mà tiền đã thu, mở luồng hoàn | Một mã đối tác chỉ ghi sổ một lần. Timeout chuyển chờ đối soát, không tự thu lần hai |
| F04 | Khách báo thiếu, hư hỏng, sai món, giao trễ hoặc sai tiền | Lỗi món chọn dòng và lượng; lỗi giao/tiền áp dụng toàn đơn. Hiện mã phiếu, lịch sử và người đang xử lý | Kiểm chủ đơn và lượng đã mua. Retry trả phiếu cũ. Phiếu đang mở cho bổ sung, phiếu đã đóng có đường liên hệ lại |
| F05 | Đổi ý so với giao sai/chất lượng kém; phiếu ngoài hạn | CSKH xem nhóm thực phẩm, chính sách áp dụng tại ngày mua và bằng chứng. Phản hồi lý do và đường khiếu nại | Chính sách có phiên bản. Việc xử lý hàng lỗi phải phân biệt với khách tự đổi ý |
| F06 | Hoàn hai lần từng phần của dòng đã dùng mã/điểm | Hiện lượng còn được hoàn và tiền thực trả cho phần đó. Phiếu bị từ chối ghi lý do | Tổng lượng được duyệt không vượt lượng giao. Tổng hoàn không vượt tiền thực trả. Xử lý phần lẻ nhất quán kể cả nhiều phiếu đồng thời |
| F07 | Duyệt hoàn xong nhưng ngân hàng hoặc chuyến giao bù lỗi | Khách thấy Đã duyệt, đang thực hiện. Nhân viên đối soát theo mã tham chiếu trước khi thử lại | Chỉ báo hoàn tất khi có bằng chứng thực hiện. Lỗi của cổng không tạo khoản hoàn thứ hai |
| F08 | Đặt đơn, hoàn tất, hủy, đổi trả có dùng điểm | Lịch sử điểm ghi từng lần tích, dùng và hoàn, liên kết mã đơn | Một sự kiện nghiệp vụ chỉ ghi một bút toán. Cần chứng minh quyền sở hữu trước khi đọc hoặc tiêu điểm |
| F09 | Mua lại khi SKU cũ hết, thay quy cách, đổi giá hoặc giỏ đang có hàng | Cho chọn từng dòng còn bán và xem phần không mua lại được. Hỏi trước thao tác thay giỏ đang có | Dùng giá, tồn và giới hạn hiện hành. Lấy quote mới; không tái dùng slot, phí hay coupon đã hết hạn |
| F10 | Khách gửi đánh giá, nhân viên phản hồi, nội dung cần ẩn | Hiện trạng thái đánh giá và phản hồi. CSKH có thể hướng khách mở phiếu riêng cho lỗi đơn | Kiểm chính sách đăng và quyền duyệt. Nội dung công khai không chứa địa chỉ, số điện thoại hay dữ liệu đơn của khách khác |

## G. Các nghiệp vụ Admin có thể làm thay đổi app

| Mã | Thao tác Admin | Tác động mong đợi | Ca biên bắt buộc |
|---|---|---|---|
| G01 | Sửa sản phẩm, giá, danh mục, banner, phí và thông tin cửa hàng | Lưu thành công mới phát hành phiên bản. Storefront đang mở và mở mới đều đọc cùng nội dung công khai | Hai quản trị viên lưu cùng lúc, URL ảnh lỗi, dữ liệu sai kiểu, mục bị ẩn khi đang checkout. Đơn cũ vẫn đọc được |
| G02 | Điều chỉnh tồn, kiểm kê, nhập lô, giảm giá cận hạn hoặc tiêu hủy | Kho chọn chi nhánh/lô, thấy trước chênh lệch, ghi lý do và lịch sử | Kiểm kê đồng thời có đơn mới phải đối soát trước khi chốt. Chặn xuất âm, giảm giá lô đã hết hoặc tiêu hủy hai lần |
| G03 | Nhập mua từ nhà cung cấp hoặc chuyển kho | Theo dõi đặt mua, nhận một phần, trả tiền và nhận điều chuyển riêng biệt | Hàng đang chuyển chưa bán ở kho đích. Gửi lại phiếu nhận không nhân đôi tồn. Nhận thiếu/hỏng lập chênh lệch |
| G04 | Lập mã giảm, thử giỏ mẫu, tắt chương trình đang chạy | Công thức Admin mô phỏng và checkout trả cùng tổng trên cùng dữ liệu | Mốc ngày bắt đầu/kết thúc, phạm vi SKU/chi nhánh, các giới hạn dùng đồng thời. Hóa đơn trước đó không đổi |
| G05 | Hàng đợi đơn, thao tác hàng loạt hoặc duyệt nhiều phiếu | Hiển thị kết quả từng ID và lý do từng dòng lỗi. Cho thử lại riêng dòng thất bại | Lọc/phân trang không làm chọn nhầm toàn hệ thống. Mỗi thay đổi có người, thời điểm, trạng thái trước/sau |
| G06 | Nhân viên đổi vai trò, bị khóa hoặc hết phiên giữa lúc lưu | Yêu cầu đăng nhập lại khi hết phiên, báo thiếu quyền khi sai vai trò. Sau đăng nhập, tải lại dữ liệu hiện tại | Đăng xuất/thu hồi còn hiệu lực sau cold start. Kiểm tra quyền ở API, cả khi nhân viên mở sẵn tab khác |
| G07 | Xem tổng quan, biểu đồ đường, xuất báo cáo hoặc đối soát cuối ngày | Có múi giờ, khoảng thời gian, chi nhánh, định nghĩa chỉ số. Tách đã đặt, đã giao, thực thu và đã hoàn | Ngày không đơn cho giá trị 0; API lỗi báo lỗi tải. Đổi bộ lọc nhanh không vẽ dữ liệu cũ. CSV khớp tổng và quyền truy cập |
| G08 | Gửi thông báo Zalo, khách tắt thông báo hoặc nhà cung cấp lỗi | Đơn vẫn truy được trong app. Nhân viên xem lịch sử gửi và có cách thử lại | Theo dõi theo mã sự kiện và kênh. Tách thử gửi khỏi gửi thật. Thông báo lặp không tạo lại nghiệp vụ |
| G09 | Sửa cờ tính năng, tạm dừng chi nhánh hoặc hạ mức hậu mãi | Ngừng tạo yêu cầu mới thuộc phạm vi tắt. Khách và nhân viên vẫn đọc, giải quyết hồ sơ đã nhận | Thử tắt khi có đơn đang soạn, đề nghị đang chờ và phiếu đã duyệt nhưng chưa hoàn |
| G10 | Khôi phục bản sao, cập nhật schema, triển khai lệch phiên bản | Hiển thị trạng thái dịch vụ cho thao tác bị ảnh hưởng. Kiểm đếm và đối soát trước khi mở ghi | Diễn tập trên staging, giữ đơn cũ đọc được, kiểm tra sự kiện chưa gửi sau phục hồi; chỉ phục hồi production theo quy trình phê duyệt riêng |

## H. Quy tắc dùng chung khi gặp tình huống mới

| Tín hiệu | Xử lý của hai giao diện | Quyết định của backend |
|---|---|---|
| Dữ liệu rỗng / đang tải / tải lỗi | Mỗi màn có ba trạng thái riêng. Thử lại giữ bộ lọc, giỏ, nháp | Trả danh sách rỗng chỉ khi truy vấn thành công |
| Sai dữ liệu / 400 | Gắn lỗi đúng trường và đưa focus đến lỗi đầu | Trả thông tin đủ sửa, chưa ghi giao dịch |
| Hết phiên / 401 hoặc thiếu quyền / 403 | 401 cho đăng nhập/phục hồi phù hợp vai trò. 403 giải thích quyền cần có | Bảo vệ theo chủ đơn, quyền nhân viên và phạm vi chi nhánh trước mọi thay đổi |
| Không tìm thấy / 404 | Cho trở lại danh sách. Không suy đoán thông tin của đối tượng | Tránh tiết lộ đơn, địa chỉ hoặc phiếu của người khác |
| Xung đột / 409 | Tải bản mới, hiển thị thay đổi, chỉ gửi lại sau khi người dùng quyết định nếu tiền, giờ hoặc món đổi | Trả mã nghiệp vụ ổn định. Chốt kết quả bằng khóa, phiên bản và transaction |
| Quá nhiều yêu cầu / 429 | Giữ dữ liệu, chờ theo thời gian server chỉ dẫn | Giới hạn theo nghiệp vụ. Thao tác đọc lại có thể retry với khoảng nghỉ tăng dần |
| Timeout / 5xx / app bị đóng | Phân biệt chưa gửi, đang xử lý, đã ghi nhưng mất phản hồi. Giữ mã tra cứu và nháp | Trước khi gửi lại thao tác ghi, tra theo khóa. Trường hợp chưa rõ đưa vào hàng đợi đối soát |
| Trạng thái hoặc mã lỗi mới | Hiện thông tin an toàn, nút làm mới và mã tham chiếu hỗ trợ. Chỉ mở hành động tương thích | Lưu dấu vết kỹ thuật đã lọc dữ liệu cá nhân, giao cho người phụ trách. Thêm ca hồi quy sau khi phân loại |
| Hiển thị trên iPhone | Thử giọng đọc, chữ lớn, nút quay lại hệ thống, bàn phím, modal, safe-area và app trở về foreground | Không để toast là bằng chứng duy nhất cho đặt đơn, hoàn tiền hay duyệt thay món |
| Hai bản triển khai không tương thích | Tắt nút phụ thuộc tính năng chưa có, tiếp tục cho tra cứu đơn cũ | Kiểm phiên bản hợp đồng và khả năng từ máy chủ. Production thiếu PostgreSQL phải báo lỗi cấu hình |

## I. Hợp đồng bàn giao và thứ tự Antigravity nhận việc

| Đợt | Màn Admin và route để đối chiếu | Phụ thuộc và ca chặn phát hành |
|---|---|---|
| 0 | Danh sách, chi tiết đơn. GET /api/admin/orders/query và /api/admin/orders/:id. Storefront dùng POST /api/orders rồi GET /api/order-requests/:key khi mất phản hồi | Thống nhất ID, trạng thái, tổng tiền, múi giờ và cách làm mới danh sách. D01–D06 đạt trên cùng một Supabase staging |
| 1 | Sản phẩm, CMS, phí, vùng và slot. Nhóm /api/admin/settings, /api/admin/promotions và hợp đồng /api/admin/delivery/settings | A–C và G01/G04 đạt. Để thử lỗi, vô hiệu khung giao sau lúc báo giá. Khách giữ nguyên tên và điện thoại |
| 2 | Chi tiết soạn hàng. PATCH /api/admin/orders/:id/fulfillment và hợp đồng /api/admin/orders/:id/substitutions | D06–E06 đạt. Cân thực tế, dung sai và phương án khi khách không trả lời cần chốt chính sách, schema và phân quyền trước khi bật |
| 3 | Giao, đối soát COD, hỗ trợ, đổi trả. Nhóm /api/admin/cod, /api/admin/tickets, /api/admin/returns | E07–E10, F01, F04–F07, F09 đạt. Chốt nguồn sự kiện từ người giao và chứng từ thực hiện hoàn |
| 4 | Thanh toán online, khách hàng, điểm và báo cáo | F02–F03, F08, F10, G06–G08 đạt. Chốt nhà cung cấp, webhook, quyền truy cập và bộ số liệu đối soát |
| 5 | Kho nhiều chi nhánh, kiểm kê, điều chuyển, sự cố và khôi phục | G02–G03, G05, G09–G10 đạt. Diễn tập mất kết nối và mở lại dịch vụ trước khi tăng số chi nhánh |

**Ranh giới dữ liệu.** Client gửi ID, số lượng, lựa chọn và mã yêu cầu. Máy chủ tự xác định quyền, giá, phí, giảm, lượng còn, thời hạn và người được thao tác. Dữ liệu có hiệu lực cho đơn đã xác nhận nằm trong snapshot. Danh mục mới phục vụ giao dịch mới. Lịch sử thay đổi, movement tồn và bút toán tiền/điểm truy được theo mã đơn.

**Quyết định phải chốt với vận hành.** Quản lý cửa hàng chốt bán kính phục vụ, sức chứa, giờ chốt, dung sai cân và cách giải quyết món thiếu. Trưởng ca chốt quyền hủy, chuyển chi nhánh và SLA. CSKH chốt lịch nhận khiếu nại theo loại hàng. Kế toán chốt làm tròn VND, hoàn mã/điểm, chứng từ, số tiền cần duyệt và định nghĩa thực thu. Ghi phiên bản và ngày hiệu lực cho mỗi chính sách.

## J. Biên bản nghiệm thu cho từng PR

1. Ghi mã ca, commit hai nhánh, môi trường, phiên bản API và người kiểm. Xác minh đúng staging qua định danh project/database trước khi đặt đơn. Dùng dữ liệu khách giả lập. Không đưa URL chứa mật khẩu, token hay số điện thoại thật vào biên bản.
2. Chuẩn bị hai phiên khách, hai nhân viên khác quyền, hai chi nhánh, một SKU hết, một SKU còn một phần, một slot còn một chỗ, mã gần hết lượt và một đơn đã dùng điểm. Ghi số dư đầu kỳ trước ca ảnh hưởng kho, tiền hoặc điểm.
3. Với mỗi thao tác ghi, chạy thành công, sai quyền, sai trạng thái, gửi lại, hai người thao tác đồng thời và mất phản hồi sau commit. Với màn đọc, chạy rỗng, tải lỗi, dữ liệu cũ, quay lại app và đổi bộ lọc nhanh. Ca không áp dụng cần ghi lý do.
4. Ghi Given / When / Then, mã đơn hoặc phiếu, kết quả HTTP, phản hồi trên app, phản hồi trên Admin và biến động DB. Đối chiếu theo cùng ID. Thí dụ D02 kỳ vọng hai lần gửi cùng khóa cho cùng một mã đơn, một dòng orders và đúng lượng xuất theo SKU.
5. Gắn đường dẫn test, bằng chứng staging, ảnh iPhone nếu có UI và kết luận đạt/chưa đạt. Nhóm test hiện có trong tests gồm order-confirmation, delivery-integration, order-care, cms-sync, checkout-comfort, toast-layer và cart-replacement. Một test chỉ chứng minh những điều thực sự assert.
6. Chặn mở tính năng nếu còn đơn trùng, tồn âm, lộ đơn khác, thu/hoàn trùng, báo thành công trước commit hoặc mất đường tra đơn sau timeout. Nếu gặp hành vi chưa phân loại, thêm mã ca, người phụ trách và test hồi quy vào chính tài liệu này.
