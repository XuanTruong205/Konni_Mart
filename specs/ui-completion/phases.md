# Kế hoạch triển khai theo phase — KONNI MART

Ngày 07/12/2026. Phạm vi: hoàn thiện Mini App và các phần API/Admin/database cần thiết cho 78 tình huống trong [journeys-v2.md](journeys-v2.md). Không phải cam kết hoàn thành mọi ý tưởng tương lai của dự án. Tất cả phase bên dưới là **chưa nghiệm thu**, trừ tài liệu khảo sát đã viết.

Tài liệu này thay thứ tự sơ bộ trong plan.md khi có mâu thuẫn. Không bỏ các chức năng đang có để viết lại từ đầu. Chỉ làm trên codex; Flutter ở flutter_app/, backend và Admin ở admin/. Không đưa lại nhận/thanh toán tại quầy hoặc tùy chọn thiếu món/thực cân trong checkout mới.

## 1. Quy trình áp dụng cho từng phase

1. Đọc baseline code/contract và ghi rõ ca đã có, thiếu hoặc chưa kiểm chứng.
2. Viết spec riêng cho phase với state, CTA, dữ liệu giữ lại, quy tắc và tiêu chí đo được. Các thay đổi nghiệp vụ chưa chốt phải làm rõ; quyết định kỹ thuật thường lệ tự xử lý.
3. Đối chiếu contract App–API–Admin–DB; lập migration mới nếu thật sự cần, không sửa migration đã chạy.
4. Thiết kế layout/copy và trạng thái lỗi; tạo preview với fixture kiểm thử có nhãn trong test, không đưa hàng giả vào bán thật.
5. Implement theo lát cắt end-to-end: contract -> state -> API -> UI -> test. Backend không cần đổi thì giữ nguyên.
6. Nghiệm thu theo ID tình huống; lưu test output và ảnh cùng commit, ghi các phần chưa chạy. Commit/push codex sau kiểm tra.
7. Triển khai có kiểm soát, đối chiếu runtime và có rollback; kiểm thử đạt local không tự coi đã đạt staging/iPhone.

## 2. Tổng thể và phụ thuộc

| Phase | Kết quả chính | Phụ thuộc cứng | Có thể chuẩn bị trong khi chờ |
|---|---|---|---|
| 0 | Baseline, môi trường nghiệm thu, contract và hệ thống trạng thái | Không | SKU thật, asset và kiểm kê dữ liệu |
| 1 | An toàn phiên, kết quả đặt đơn và phục hồi | 0 | Thiết kế Search/Home bằng fixture riêng |
| 2 | Dữ liệu mẹ bé, SKU/biến thể và CMS thống nhất | 0; quyền thao tác từ 1 | Duyệt nội dung/ảnh hàng thật |
| 3 | Home, danh mục, tìm kiếm và chi tiết | 1, 2 cho dữ liệu tính năng được bật | API biến thể chưa sẵn: làm search/state độc lập trước |
| 4 | Giỏ, người nhận, vùng/slot, ưu đãi và checkout | 1; dữ liệu giá/SKU của 2 | Layout/tương tác có thể chuẩn bị trước 3 |
| 5 | Biên nhận, danh sách/chi tiết đơn, hủy và mua lại | 1, 4 | State/copy timeline ngay từ 0 |
| 6 | Hỗ trợ, đổi trả, hoàn tiền, đánh giá | 5; contract hậu mãi | Chuẩn bị chính sách và tiêu chuẩn chứng cứ từ 0 |
| 7 | Tài khoản, nhiều địa chỉ và tương tác giữ chân | 1; 5 cho lịch sử; verify thật cho phần account | Yêu thích/chính sách khách không phụ thuộc đăng nhập |
| 8 | Nghiệm thu tích hợp, iPhone và mở bán có kiểm soát | P0 của 1–6; phần 7 được chọn bật | Thu thập bằng chứng hồi quy ở mọi phase |
| 9 | Ổn định sau phát hành và cải tiến có số liệu | 8 | Logging tối thiểu được đưa từ 1 |

Không phải chờ hoàn thành đăng nhập, điểm hay nhiều địa chỉ mới bán được bằng phiên khách. Ngược lại, quyền sở hữu và tạo đơn an toàn là điều kiện bắt buộc kể cả khi khách không đăng nhập.

## 3. Chi tiết từng phase

### Phase 0 — Khóa nền và điều kiện nghiệm thu

**Đầu ra:** baseline tính năng hiện có, danh sách contract có/thiếu; quyết định môi trường Flutter web/Expo và môi trường Zalo thực; state glossary/copy chung; test environment được kiểm chứng tách dữ liệu cần bảo vệ.

- Kiểm tra checkout/runtime đang dùng branch/API nào; không chỉ dựa tên database 'staging'. Đặt quy tắc test ghi, dọn fixture và bảo toàn dữ liệu.
- Chốt design system: tên KONNI MART, phông hệ thống, bảng màu hiện tại, vùng chạm, safe area, pattern lỗi/empty/pending/retry và CTA.
- Lập backlog contract cho SKU/variant, quote, request recovery, action permissions/version, upload và identity. Ghi ai cung cấp dữ liệu; không đặt deadline cho dữ liệu chưa có.
- Chuẩn bị hồ sơ SKU thật, giá, quy cách, ảnh và chính sách; không tạo sản phẩm giả để đánh dấu xong.

**Gate G0:** chạy được baseline, biết rõ nơi ghi thử; contract P0 có kết quả/phiên/lỗi rõ ràng; mỗi tình huống có phase phụ trách. Chưa xác minh môi trường thì vẫn làm test mock/local an toàn, chưa chạy đặt đơn ghi thật.

### Phase 1 — Lõi an toàn: phiên, gửi đơn và khôi phục

**App:** tách trạng thái nháp/đang gửi/chưa rõ/đã ghi nhận/từ chối/cleanup lỗi. Pending tồn tại qua restart; một intent gắn key/payload/owner/branch. Tách lưu local thất bại khỏi kết quả server.

**Backend:** kiểm idempotency, response schema/ownership, recovery lifecycle và whitelist lỗi chắc chắn chưa ghi đơn; bảo vệ tra cứu/claim. Rà route Zalo đang tin dữ liệu client; chỉ bật xác minh thật sau khi có kiểm chứng, không giả lập danh tính. Không expose token nhạy cảm trong response/log.

**UI:** màn đang gửi/đang kiểm tra và biên nhận có mã yêu cầu/mã đơn thích hợp; khi session sai có đường hỗ trợ; xóa dữ liệu không làm mất pending mà không cảnh báo/quy trình xử lý.

**Gate G1:** timeout/gửi lặp/đóng app/mất lưu local/response sai không tạo thêm đơn, không giữ tồn hai lần và không lộ đơn owner khác. Có test server success nhưng cleanup throw. Claim/lookup chưa đạt thì chức năng đó chưa được bật cho khách.

### Phase 2 — Mô hình hàng Nhật và mẹ & bé

**DB/API/Admin:** kiểm kê SKU/quy cách; nhóm sản phẩm và biến thể có mã riêng; brand, quy cách, xuất xứ, thị trường và nguồn nhập phân biệt khi có dữ liệu; ảnh chính/gallery, trạng thái bán/tồn/giá. Không suy tuổi hoặc size từ tên để làm quy tắc.

**App:** map trường mới có fallback client cũ; hiển thị danh mục đúng; SKU thiếu dữ liệu bắt buộc không được mở mua sai. Phân loại hàng hạn chế thay và không tự thay sữa/size.

**CMS:** banner/category/featured trỏ đúng ID, draft/publish/rollback hợp lệ; không ghi đè nội dung Admin tự động mỗi lần deploy. Danh mục rỗng có thông báo rõ.

**Gate G2:** chọn được đúng SKU/quy cách, một bộ dữ liệu xuyên catalog/detail/cart/order; không ảnh/chứng nhận/giá/tồn giả. Chưa có SKU thật: có thể đạt contract/model test, chưa đạt data readiness và chưa mở bán.

### Phase 3 — Khám phá và chọn đúng sản phẩm

**Màn hình:** Home, danh mục, filter/sort, search/suggestions/results, chi tiết/zoom/variant; favorite entry.

- Search thống nhất tên/brand/unit theo contract; nhanh/chậm/lỗi/response cũ; phân biệt không có kết quả với mạng lỗi.
- Hiển thị quy cách/size/giai đoạn đúng chỗ quyết định; variant có tồn riêng, không chọn mặc định ngầm.
- Refresh CMS không làm nhảy vị trí/đổi đích dưới tay; deep link lỗi có đường quay lại; detail Back giữ query/filter/scroll.
- Phân biệt dữ liệu cũ với giá/tồn vừa kiểm tra. Ảnh lỗi không làm mất thao tác mua.

**Gate G3:** đi từ query đến đúng SKU rồi về đúng kết quả; brand/unit không 'gợi ý có, kết quả không'; không chọn nhầm size; test 320/390/430px và chữ 200%.

### Phase 4 — Giỏ và checkout đầy đủ

**Màn hình:** giỏ/chọn phần mua, thẻ người nhận/form sửa, chọn vùng/slot, ghi chú, ưu đãi, tổng tiền và CTA cuối.

**Nghiệp vụ:** cùng SKU cộng đúng, giá/quy cách cũ–mới có căn cứ; tồn giảm cần xác nhận; vùng/địa chỉ/slot đổi vô hiệu quote cũ; cutoff theo giờ Việt Nam; slot chỉ đảm bảo khi reserve atomic. Người nhận đã lưu chỉ sửa khi cần.

**API/Admin:** phí/ngưỡng/min order/slot/đóng cửa do Admin; 0 khác thiếu config; validation server cho vùng chồng lấn/keyword rộng; mã hết lượt/đổi điều kiện trả trạng thái và tổng mới. Không hardcode phí hoặc tự chọn vùng đầu.

**Gate G4:** khách xác nhận tổng mới trước gửi; response verify cũ không ghi đè địa chỉ mới; bấm lặp vẫn theo G1. Lỗi giữ nháp, bàn phím không che lỗi/CTA; mua ngay không đổi giỏ.

### Phase 5 — Từ nhận đơn đến giao/hủy/mua lại

**Màn hình:** receipt, đơn đang kiểm tra, danh sách đơn, detail/timeline, hủy/yêu cầu hủy, giao thất bại và preview mua lại.

**Nghiệp vụ:** 5 trục status được trình bày theo việc khách cần làm; nhân viên nhận đơn khác với server ghi nhận; COD trễ SLA không tự hủy. Hành động dựa quyền/phiên bản, conflict reload; không suy quyền từ nút cũ. Mua lại giữ đúng SKU và cho khách xem từng thay đổi.

**Backend/Admin:** allowed actions/version hoặc contract tương đương; event dedupe/thứ tự; hủy nhả tồn một lần, yêu cầu đang duyệt không ghi đã hủy. Shipment/attempt/failure phải là dữ liệu thật.

**Gate G5:** App–Admin–orders cùng mã/trạng thái/tiền; tranh chấp hủy và bắt đầu soạn xử lý đúng; mua lại không tạo đơn hoặc tự thay quy cách. Không hiển thị đã trả lần nữa chỉ vì COD chưa đối soát nội bộ.

### Phase 6 — Hậu mãi, hoàn tiền và đánh giá

**Màn hình:** danh sách/detail phiếu, tạo/bổ sung chứng cứ, yêu cầu đổi trả theo dòng/số lượng, tiến độ hoàn, form đánh giá.

**Backend/DB/Admin:** upload phân quyền theo case/order/owner; giới hạn tệp và URL; giữ draft; idempotency phiếu; số lượng đã yêu cầu/đã hoàn còn lại; trần net paid; đề nghị -> duyệt -> payout tách biệt. Không xóa chứng cứ đang dùng; retention cần quy tắc.

**UI:** trạng thái từng ảnh/từng hồ sơ, retry độc lập, lý do từ chối/bổ sung; tiền dự kiến/được duyệt/đã chi không lẫn. Không có quyền backend thì không dựng nút gửi không hoạt động.

**Gate G6:** timeout không tạo phiếu đôi; không hoàn quá tiền thực trả hoặc lượng được phép; approved không hiển thị đã nhận tiền; review đúng quyền và không sao giả.

### Phase 7 — Tài khoản, địa chỉ, chính sách và thông báo

**Nhánh khách:** tài khoản phiên dễ hiểu, tra cứu có giới hạn, yêu thích, policy retry/render an toàn, thông tin cửa hàng/kênh hỗ trợ.

**Nhánh xác minh:** chỉ sau G1 verify thật: liên kết phiên có consent, lịch sử nhiều thiết bị đúng owner, sổ địa chỉ/mặc định, thành viên/điểm nếu backend đã hỗ trợ. Không dùng recipient phone để tự gộp khách. Đổi địa chỉ mặc định không sửa đơn đã đặt.

**Thông báo:** xác định in-app, push/Zalo là các kênh khác nhau; quyền/consent/provider/capability trước; dedupe, link đúng đơn, mở từ nền phải tải state mới. Không hứa push khi đang chỉ có Expo WebView.

**Gate G7:** không lộ dữ liệu khi đổi người dùng/máy, không restore response của owner cũ; từ chối quyền tùy chọn vẫn mua được bằng guest; không có data/API thì ẩn phần điểm/notification tương ứng.

### Phase 8 — Nghiệm thu tích hợp và mở bán

- Chạy đủ 8 chuỗi mục 7 của journeys-v2.md; đối chiếu UI/HTTP/DB/Admin, không chỉ HTTP 200.
- iPhone vật lý: foreground/background/force-close/restart/Back, chữ lớn/VoiceOver, bàn phím, mạng chậm/mất mạng; tối thiểu 320/390/430px trong kiểm thử layout.
- Đối chiếu giờ VN/cutoff, slot cuối, lượt promo cuối, sửa Admin khi khách đang thao tác, lưu local lỗi.
- Duyệt data readiness, chính sách, quyền nhân viên, alert và runbook xử lý pending/nhầm giá/hủy/hoàn. Không tự đặt ngưỡng KPI khi chưa có baseline.
- Build/deploy App và API có version rõ; có rollback từng phần, không rollback schema phá dữ liệu. Không gửi đơn thử vào Production để chứng minh staging.

**Gate G8 — đủ điều kiện mở bán có kiểm soát:** không còn lỗi P0 đã biết; mọi tình huống bắt buộc có bằng chứng; tính năng thiếu ẩn/chưa bật và ghi rõ; SKU/giá/tồn/ảnh thật đã duyệt; có người xử lý hàng đợi và đối chiếu đơn. Điểm/multi-address/notification tùy chọn không phải lý do tự tuyên bố toàn bộ backlog đã xong.

### Phase 9 — Theo dõi và cải tiến sau phát hành

- Quan sát quote errors, pending age/recovery, duplicate attempts, mismatched totals, version conflicts, lỗi lưu local và hậu mãi; correlation không chứa PII/token.
- Có sự cố: giảm phạm vi rollout/tắt capability lỗi, giữ ability xem/khôi phục đơn; không tự clear pending hoặc sửa tồn thủ công để làm hết cảnh báo.
- Tổng hợp phản hồi iPhone và dữ liệu thật để ưu tiên thay đổi tiếp; thay đổi đi qua spec/test riêng. Thu hồi fixture chỉ theo ID kiểm thử, không dọn đơn khách.

**Gate G9:** có baseline, runbook và kiểm tra hồi quy ổn định; việc tối ưu tiếp là backlog có chủ đích, không hứa hết mọi sự cố.

## 4. Truy vết đủ 78 tình huống

Mỗi ID có một phase chịu trách nhiệm chính; các phase sau hồi quy lại khi dùng chung state.

| Phase | ID chính |
|---|---|
| 0 | ACCESS-01, ACCESS-02, ACCESS-04 |
| 1 | SEND-01..SEND-13; ID-01..ID-05 |
| 2 | DISC-12..DISC-15 |
| 3 | DISC-01..DISC-11; DISC-16 |
| 4 | CART-01..CART-06; ADDR-01..ADDR-07; SLOT-01..SLOT-03; MONEY-01..MONEY-06 |
| 5 | ORDER-01..ORDER-10 |
| 6 | AFTER-01..AFTER-07 |
| 7 | ID-06; ACCESS-03 |
| 8 | Hồi quy cả 78 ID và 8 chuỗi tích hợp; đặc biệt lỗi đồng thời/khôi phục |
| 9 | Quan sát và thêm ca hồi quy cho lỗi phát sinh thực tế |

## 5. Điều phối và điều kiện tiến độ

- Codex: App, state, test và phần backend trong phạm vi đã cho phép. Admin UI đang có chủ sở hữu/phối hợp riêng: chỉ đổi theo contract chung và phạm vi được người dùng giao; không tạo giao diện không có API.
- Cửa hàng: nguồn SKU/giá/tồn/ảnh, chính sách, vùng/giờ/phí và nghiệm thu nghiệp vụ. Đây là đầu vào không được agent tự bịa.
- Mỗi phase ghi acceptance evidence vào tasks của phase: yêu cầu -> commit/file -> test -> môi trường -> ảnh -> người nghiệm thu -> phần chưa đạt.
- Ước lượng thời gian chỉ sau Phase 0 khi biết dữ liệu, contract và công sức tích hợp. Không gán ngày hoàn thành giả cho các phụ thuộc chưa có.
- Nếu phase bị chặn bởi dữ liệu, tiếp tục phần độc lập (state/test/layout bằng fixture trong môi trường test); giữ gate dữ liệu chưa đạt, không chuyển giả sang done.
- Trạng thái phase: chưa làm / đang làm / chờ phụ thuộc / chờ nghiệm thu / đạt / rollback. Chỉ 'đạt' khi pass gate, không tính theo số màn hình đã vẽ.

## 6. Bắt đầu từ đâu

**Gói triển khai kế tiếp là Phase 0 rồi Phase 1**, không làm lại Home ngay. Deliverable đầu: kiểm thử server committed nhưng storage cleanup lỗi, response order không đủ/sai ngữ cảnh, timeout rồi restart và owner đổi khi pending. Sau đó mới sửa state/UI tương ứng và đối chiếu API.
