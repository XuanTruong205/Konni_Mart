# Đặc tả chuẩn bị xây Admin Konni Mart

**Người dùng tài liệu:** nhóm Admin, Mini App, backend, vận hành và QA. **Mục tiêu đợt đầu:** một cửa hàng bán thực phẩm qua Mini App, thu COD, soạn đúng hàng và đối chiếu được tiền cuối ca. Tài liệu mô tả hệ thống cần xây. Các API và màn hình dưới đây là đề xuất để hai nhóm thống nhất trước khi lập trình.

## 1. Điểm xuất phát và ranh giới tích hợp

Mini App hiện dùng React/Vite, đọc danh mục mẫu từ [src/catalog.json](../src/catalog.json). [Lớp dữ liệu của app](../src/services/api.ts) cung cấp catalog, quote, order, recover, orders, detail và cancel ngay trên thiết bị. Đơn có tiền tố LOCAL- và được lưu trong localStorage dưới khóa konni-device-orders. Bản thử đang tính phí giao 25.000 đồng, miễn phí từ 300.000 đồng. Khi bán thật, phí và ngưỡng phải lấy từ cấu hình có phiên bản của cửa hàng.

Backend mới chịu trách nhiệm xác thực, tính giá, giữ tồn, ghi đơn và kiểm tra quyền. Admin và Mini App cùng đọc kết quả từ backend. Nhóm Mini App giữ các điểm gọi hiện có để nối dần sang dịch vụ thật theo môi trường. Chỉ mở chế độ bán thật khi cả hai phía đã đối soát thành công trên staging. Xem thêm [kiến trúc hiện tại](ARCHITECTURE.md) và [luồng mua thử](STOREFRONT_JOURNEYS.md).

## 2. Tám quyết định nghiệp vụ và tác động lên Admin

| Mã | Quy tắc cần áp dụng | Admin cần có | Tình huống cần xử lý |
|---|---|---|---|
| NV01 · Nguồn tồn | Một sổ tồn cho từng chi nhánh và SKU. Khả dụng = thực tế − đã giữ − cách ly. Đơn vị cơ sở là phần hoặc gram. Hàng đóng gói khác quy cách có SKU riêng. | Thẻ kho hiển thị bốn số lượng, đơn vị, lô và lịch sử biến động theo chứng từ. Nhân viên ghi lý do điều chỉnh. | Quầy và app cùng mua phần cuối: chỉ giao dịch ghi giữ/xuất thành công được nhận phần đó. POS chưa đồng bộ thì phân hạn mức bán theo kênh từ đầu ca. |
| NV02 · Giữ và nhả hàng | Khi khách xác nhận, máy chủ kiểm giá, tồn, ưu đãi và slot rồi ghi tất cả cùng đơn trong một giao dịch. Giỏ và báo giá chưa giữ hàng. | Hàng đợi chờ nhận, đồng hồ, cảnh báo trưởng ca. Đề xuất cảnh báo COD sau 10 phút. Khi bàn giao, chuyển lượng giữ sang xuất; khi hủy, nhả đúng một lần. | COD quá hạn tiếp nhận vẫn chờ người xử lý. Thanh toán online ở đợt sau có thể giữ 15 phút; hết hạn phải tra cổng trước khi nhả. Tiền về sau khi nhả chuyển sang đối soát. |
| NV03 · Cân thực tế | Lưu lượng đặt, lượng thực cân, đơn giá/kg, tiền dự kiến, tiền cuối và mức khách cho phép. Đề xuất cho nhẹ hơn tối đa 5% khi khách đồng ý. Thu thêm cần trần phần trăm và tiền tối đa, cho cả dòng lẫn đơn. | Màn soạn nhập gram, tính chênh lệch, báo vượt dung sai và gửi đề nghị. Biên nhận thể hiện lượng thực giao. | Đặt 1 kg giá 50.000 đồng: 970 g tính 48.500 đồng nếu đã đồng ý; 890 g cần hỏi lại; 1.040 g tính 52.000 đồng chỉ khi nằm trong trần đã duyệt. Nếu cửa hàng giao thiếu làm mất ngưỡng miễn phí, giữ quyền lợi đã chốt. |
| NV04 · Thiếu/thay món | Checkout cho chọn bỏ phần thiếu, duyệt trước một SKU thay cụ thể hoặc đánh dấu món bắt buộc. Mặc định đề xuất bỏ phần thiếu và giảm tiền. | Hàng đợi chờ khách hiển thị hai món, quy cách, lượng, tổng mới, hạn trả lời và người phụ trách. Cho soạn các dòng khác trong lúc chờ. | Đề xuất chờ 10 phút, tối đa tới giờ bàn giao. Hết hạn áp dụng phương án khách đã chọn. Món bắt buộc chuyển trưởng ca liên hệ. Hết toàn bộ giỏ thì hủy, nhả slot và xử lý khoản đã thu. Món có ràng buộc dị ứng chỉ thay bằng SKU được duyệt rõ ràng. |
| NV05 · Hủy và hoàn | Trước soạn, khách được tự hủy. Đang soạn cần trưởng ca xử lý. Đang giao phải xác minh với người giao. Sau giao mở phiếu theo dòng. | Tách nút đề nghị, phê duyệt và xác nhận thực hiện. Ghi lượng, giá trị thực trả sau phân bổ giảm giá, lý do, người duyệt và mã chứng từ. | COD chưa thu có số hoàn bằng 0. Duyệt hoàn khác đã hoàn. Nhiều phiếu một dòng không được vượt lượng giao và tiền thực trả. Hàng lạnh trả về phải kiểm tra trước khi nhập lại. |
| NV06 · Nhận diện khách | Tách người mua khỏi người nhận. Khách vãng lai sở hữu đơn theo phiên. Đăng nhập Zalo đa thiết bị cần backend xác minh danh tính rồi gắn mã khách nội bộ. | Hồ sơ khách, đơn được liên kết, lịch sử xác minh và màn hỗ trợ tra cứu giới hạn theo quyền. | Hai khách giao cùng số điện thoại vẫn có lịch sử riêng. Chỉ liên kết đơn khách vãng lai khi chứng minh quyền với phiên cũ. Đăng xuất xóa dữ liệu hiển thị của tài khoản trước. Điểm cần tài khoản đã xác minh. |
| NV07 · POS | Đợt đầu bán online COD. Nếu có POS hiện hữu, thống nhất nguồn tồn và mã giao dịch trước khi mở bán chung. Nếu quầy bán thủ công, cần tối thiểu phiếu bán, thu tiền, xuất kho, hủy và bàn giao ca. | Ghi kênh bán, kênh nhận, ca và giao dịch gốc riêng. Có thao tác nhận tiền tại quầy cho đơn app. | Khách đặt app tới nhận tại quầy: thu tiền vào đơn đã có. Sổ kho và báo cáo chỉ ghi một lần bán. POS mất mạng chỉ bán trong hạn mức đã phân riêng. |
| NV08 · Đơn thử | Phân biệt đơn trên thiết bị với đơn thật từ lúc tạo yêu cầu. Backend tự cấp ID cho đơn thật. | Danh sách vận hành, kho, doanh thu, COD, điểm và thông báo chỉ lấy giao dịch thật. | Sau nâng cấp, đơn LOCAL- vẫn xem/xóa trên thiết bị. Mua lại chỉ chép SKU và lượng sang giỏ, lấy giá mới rồi xin xác nhận. Yêu cầu thử dở dang không được tự gửi lên backend. |

## 3. Màn hình và quyền thao tác

| Trang | Thành phần, bộ lọc và hành động bắt buộc | Người dùng chính |
|---|---|---|
| Tổng quan ca bán | Bộ lọc chi nhánh/ngày, giờ cập nhật, thẻ đơn chờ nhận, sắp trễ, chờ khách, thực thu, COD chưa đối soát. Biểu đồ đường thực thu theo ngày; bấm một điểm mở đúng giao dịch với cùng bộ lọc. Dữ liệu lỗi phải phân biệt với ngày thực thu 0. | Chủ cửa hàng, trưởng ca |
| Danh sách đơn | Tìm mã đơn, lọc khung giao, người soạn, trạng thái và sự cố. Đơn mới tự hiện theo bộ lọc. Giữ vị trí cuộn và nội dung đang chỉnh. Có hành động nhận đơn và chuyển người phụ trách. | Trưởng ca, nhân viên soạn |
| Chi tiết đơn | Đặt cạnh nhau món đã đặt và món thực giao; hiển thị snapshot người nhận, giờ hẹn, tiền ban đầu, tiền cuối, lịch sử, chuyến giao và phiếu hậu mãi. Mỗi bước có người phụ trách và hành động tiếp theo. | Vận hành, CSKH theo quyền |
| Soạn và đóng gói | Danh sách theo SKU/lô, chọn lô còn đủ điều kiện gần hết hạn trước, nhập gram, báo thiếu, gửi đề nghị, nhận phản hồi. Chặn đóng gói nếu còn dòng chưa giải quyết. | Nhân viên soạn |
| Hàng hóa và kho | Sản phẩm, ảnh, quy cách, giá, chi nhánh bán; nhập lô, hạn dùng, kiểm kê, cách ly và tiêu hủy. Sửa giá chỉ ảnh hưởng giao dịch mới. | Quản lý hàng hóa, kho |
| Giao nhận | Vùng, phí, giờ chốt, sức chứa; phân chuyến, bàn giao, ghi từng lần giao lỗi/hẹn lại, đối chiếu hàng quay về. Người giao chỉ thấy chuyến được phân. | Điều phối, người giao |
| Hỗ trợ và đổi trả | Tìm đơn, chọn dòng, lượng, lý do, bằng chứng, phương án bù/hoàn và lịch sử liên hệ. Hiện lượng và tiền còn có thể hoàn. | CSKH lập phiếu, quản lý duyệt |
| Tài chính | Theo dõi phải thu, thực thu, đã nộp, chênh lệch và khoản hoàn. Cho truy từ tổng cuối ca tới giao dịch gốc. | Kế toán, chủ cửa hàng |
| Nội dung và ưu đãi | Sửa banner, nhóm sản phẩm, mã và điều kiện; xem trước trên mobile, lưu nháp, xuất bản, khôi phục bản trước. Có giỏ mẫu để kiểm công thức giá. | Nhân viên nội dung, quản lý |
| Hệ thống | Chi nhánh, vai trò, tài khoản, thu hồi phiên, lịch vận hành, phiên bản chính sách và nhật ký. Lọc tác vụ chờ duyệt theo chi nhánh và quyền. | Chủ cửa hàng, quản trị hệ thống |

**Quyền phải kiểm tra ở API cho từng thao tác và chi nhánh.** Nhân viên kho được điều chỉnh lượng theo hạn mức; CSKH được đề nghị hoàn; quản lý duyệt theo hạn mức; kế toán ghi nhận đã thực hiện. Khoản vượt hạn mức hoặc hoàn thủ công cần người duyệt thứ hai theo chính sách cửa hàng. Mọi thay đổi giá, tồn, địa chỉ sau đặt, hủy, hoàn tiền và xuất dữ liệu khách đều ghi tác nhân, thời gian, lý do và thay đổi trước/sau. Che thông tin cá nhân ngoài phạm vi công việc.

## 4. Trạng thái và dữ liệu cần thống nhất

| Đối tượng | Vòng đời tối thiểu |
|---|---|
| Đơn | Chờ nhận → đã nhận → hoàn tất; có nhánh hủy hợp lệ trước hoàn tất. Đơn đã giao giữ lịch sử kể cả khi phát sinh hoàn một phần. |
| Soạn/giao | Chờ soạn → đang soạn ↔ chờ khách → đóng gói → bàn giao → đã giao. Giao lỗi mở lượt giao lại hoặc hoàn về. |
| Tiền | COD chờ thu → đã thu → đã bàn giao/đối soát. Chênh lệch cần hồ sơ xử lý. |
| Hậu mãi | Mở phiếu → xác minh → duyệt/từ chối → chờ thực hiện → đã hoàn/giao bù. |

Lưu riêng chi nhánh, SKU, lô, dòng biến động kho, giữ hàng, slot, đơn, dòng thực soạn, đề nghị thay, lượt giao, thanh toán/hoàn và audit. Mỗi dòng hàng có bản chụp tên, quy cách, đơn giá, lượng, giảm giá và phiên bản chính sách. Lưu tiền VND dạng số nguyên và thời điểm có múi giờ; hiển thị ngày vận hành theo Asia/Ho_Chi_Minh. Khi báo cáo doanh thu, công bố riêng giá trị đã giao, tiền thu trong kỳ và tiền hoàn trong kỳ. Đơn đã giao vẫn có thể còn COD chưa nộp và phiếu hoàn đang xử lý.

## 5. Hợp đồng giữa Mini App, backend và Admin

| Thao tác đề xuất | Dữ liệu và kết quả cần thống nhất |
|---|---|
| Xem catalog / lấy báo giá | Trả giá và tồn theo chi nhánh. Báo giá mang mã, hạn, tổng, phí, mã ưu đãi và lựa chọn cân/thay món. Server tự tính VND từ SKU và lượng. |
| Tạo đơn / tra kết quả theo mã yêu cầu | Một khóa duy nhất theo phiên và yêu cầu. Gửi lặp cùng nội dung trả cùng đơn; dùng lại khóa với nội dung khác trả xung đột. Sau timeout, app tra mã trước khi gửi lại. Chỉ hiển thị đã nhận đơn khi giao dịch đã commit. |
| Nhận đơn / cân / gửi đề nghị / trả lời | Lệnh kèm phiên bản đơn hoặc đề nghị. Server kiểm tra quyền, trạng thái, hạn, giá và tồn ngay khi ghi. Hai nhân viên cùng nhận thì người đến sau tải lại bản hiện tại. |
| Bàn giao / xác nhận giao / hủy | Mã lượt giao và sự kiện duy nhất. Hủy đồng thời với xác nhận chỉ có một kết quả hợp lệ. Đơn cũ vẫn tra được dù sản phẩm đã ngừng bán. |
| Mở phiếu / duyệt / ghi hoàn tất | Mỗi phiếu gắn đơn và dòng; giao dịch hoàn có mã thực hiện riêng. Khóa và kiểm tra tổng đã hoàn khi ghi để hai nhân viên không chi trùng. |
| Đồng bộ giao diện | Sau khi ghi thành công, phát tín hiệu cho hai giao diện tải phiên bản mới. Khi mất kết nối, giữ bản nháp, hiện thời điểm cập nhật và tra lại khi trở về app. Thông báo gửi lỗi có thể gửi lại theo mã sự kiện. |

Nhóm Admin và Mini App cùng ký duyệt fixture trước khi làm nút thao tác: đơn COD thường, đơn có dòng cân ký, món bắt buộc, đơn giao lỗi và phiếu hoàn một phần. Mỗi fixture có payload đầu vào, kết quả, trạng thái kế tiếp và số dư kho/tiền kỳ vọng. Trường hợp thay đổi giá, vùng hay khung giờ phải giữ giỏ và người nhận để khách chỉ sửa phần bị ảnh hưởng.

## 6. Nghiệm thu theo tình huống

| Mã | Thao tác kiểm thử | Bằng chứng đạt |
|---|---|---|
| T01 | Quầy và app mua SKU chỉ còn một đơn vị | Một lần cấp hàng, tồn khả dụng bằng 0, giao dịch còn lại báo hết trước khi xác nhận. |
| T02 | Bấm đặt hai lần, ngắt mạng sau commit rồi mở lại | Cùng mã đơn trên app, database staging và danh sách Admin đang mở; đúng một lần giữ kho, slot và ưu đãi. |
| T03 | Hủy đơn COD lúc nhân viên vừa nhận, sau đó gửi lại thao tác hủy | Một kết quả cuối, một lịch sử điều chỉnh, nhả kho đúng một lần. COD chưa thu không sinh khoản chi. |
| T04 | Cân lần lượt 970 g, 890 g và 1.040 g trên đơn ví dụ NV03 | Đúng tiền từng trường hợp, chặn vượt ngưỡng chưa duyệt, giữ miễn phí giao nếu cửa hàng giao thiếu. |
| T05 | Món bắt buộc hết, khách im lặng đến hạn hoặc bấm duyệt hai lần | Hết hạn chuyển trưởng ca. Chỉ đề nghị còn hiệu lực được ghi một lần; món chưa giải quyết chặn đóng gói. |
| T06 | Đã giao và thu 180.000 đồng, cuối ca chỉ nộp 150.000 đồng | Đơn vẫn đã giao. Sổ COD hiện lệch 30.000 đồng, truy được chuyến và người bàn giao. |
| T07 | Hai nhân viên hoàn đồng thời một dòng đã giảm giá | Tổng hoàn không vượt lượng và tiền thực trả. Theo được người đề nghị, người duyệt và chứng từ thanh toán. |
| T08 | Hai tài khoản có cùng số người nhận; mở app trên máy khác | Chỉ xem được đơn thuộc danh tính đã xác minh. Nhân viên sai chi nhánh bị từ chối ở API. |
| T09 | Khách đặt trên app rồi tới quầy nhận, trả tiền | Cùng mã đơn và chứng từ thu. Một lần xuất kho và một lần ghi doanh số. |
| T10 | Nâng cấp thiết bị có LOCAL- và yêu cầu thử còn dở | Không phát sinh đơn thật. Khách mua lại phải lấy báo giá mới và chủ động xác nhận. |
| T11 | Khách tranh slot cuối, Admin sửa phí trong lúc checkout | Một người giữ được slot. Bên còn lại chọn giờ mới; giá đổi cần đồng ý lại, thông tin người nhận còn nguyên. |
| T12 | Đóng cửa hàng tạm thời khi đang có đơn và phiếu hoàn | Chặn tiếp nhận đơn mới theo chi nhánh; các đơn đã nhận và phiếu cũ vẫn hoàn thành được. |

## 7. Trình tự giao việc

1. **Trước khi vẽ:** chủ cửa hàng chốt có bán tại quầy hay chưa, đơn vị quản lý tồn, dung sai từng nhóm hàng, trần phụ thu mỗi đơn, hạn phản hồi, chính sách khuyến mại khi giao thiếu và hạn mức duyệt hoàn. Ghi người phê duyệt cùng ngày hiệu lực. Các ngưỡng thử trong NV02–NV04 cần được xác nhận trước khi bật.
2. **Đợt 1, một chi nhánh COD:** xác thực nhân viên, SKU, kho, tạo/tra đơn, danh sách, chi tiết, nhận/hủy và tổng quan ca. Chạy T02, T03, T08, T10, T11 trên staging độc lập, có một lần đặt từ iPhone. Nếu có quầy dùng chung tồn, T01 và T09 là điều kiện mở bán.
3. **Đợt 2, hoàn thành một ca:** soạn, cân, thay món, giao lại, CSKH, hoàn một phần và đối soát. Chạy T04–T07 và T12; đối chiếu số dư mở ca/đóng ca. Chỉ mở SKU cân ký khi quy trình NV03 hoạt động ở cả hai giao diện.
4. **Đợt 3, mở rộng:** CMS, ưu đãi, kho nhiều lô/chi nhánh, điểm thành viên, POS đầy đủ và thanh toán online theo nhu cầu. Với thanh toán online, bổ sung test webhook trùng, tiền về muộn sau hủy và đối soát trước khi hoàn.
