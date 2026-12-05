# Đồng bộ Storefront KONNI MART — 05/12/2026

## Đã áp dụng

- Gỡ 19 SKU thuộc migrations 002/003 khỏi bán hàng; lưu trữ bản ghi để bảo toàn tham chiếu đơn, lô và sổ tồn. Các SKU lưu trữ không xuất hiện trong danh sách làm việc mặc định của Admin; có thể đọc riêng bằng include_archived=true với quyền nghiệp vụ hiện hành.
- Tạo 8 danh mục hàng Nhật/mẹ & bé; ngừng hiển thị các nhóm thực phẩm tươi mẫu khi không có hàng thật. Không tạo SKU, giá, ảnh sản phẩm hay tồn giả.
- Xuất bản CMS riêng konni-main, ảnh cửa hàng thật do người dùng cung cấp, bỏ featured ID mẫu và các cam kết chưa được xác minh. Revision áp dụng đầu tiên 5, revision rút gọn tên theo phản hồi tiếp theo 6; revision 1 trước đó vẫn được giữ.
- Tên hiển thị là KONNI MART ở header, banner và giới thiệu. Cam Ranh chỉ là thông tin điểm bán/phạm vi giao, không ghép vào tên hiển thị. Giữ nguyên dòng chọn khu vực giao hàng theo lời làm rõ của người dùng.
- Public catalog thêm branch.address, Cache-Control no-store. Flutter đọc tên/nội dung từ CMS và thông tin điểm bán từ branch; cập nhật khi kéo xuống, quay lại app và mỗi 45 giây khi app đang mở.
- Giữ nguyên ba vùng Cam Ranh, phí, ngưỡng miễn phí và đơn tối thiểu đã có trong database. Bỏ fallback phí 25.000đ/vùng đầu tiên: chưa chọn vùng hợp lệ thì không có báo giá giao hàng. Phí 0 vẫn hợp lệ khi Admin cấu hình như vậy.
- Khi Admin thêm hàng thật và mở bán, Home tự nhận sản phẩm nếu chưa chọn featured IDs. Nhóm chưa có hàng có trạng thái rõ, không có nút mua hàng giả.

## Nơi quản lý

| Nội dung | Trang Admin |
|---|---|
| SKU, quy cách/size/giai đoạn, thương hiệu, giá, ảnh và trạng thái bán | [Sản phẩm & Ngành hàng](https://konni-mart-admin.vercel.app/catalog/products) |
| Địa chỉ, số hỗ trợ, thông tin cửa hàng | [Thông tin chi nhánh](https://konni-mart-admin.vercel.app/shipping/zones-slots?tab=branch) |
| Vùng phục vụ, từ khóa địa chỉ, phí giao, ngưỡng miễn phí, đơn tối thiểu, khung giờ | [Vùng giao & Khung giờ](https://konni-mart-admin.vercel.app/shipping/zones-slots) |
| Tên hiển thị, câu giới thiệu, banner và sản phẩm nổi bật | [Trang chủ & Chính sách](https://konni-mart-admin.vercel.app/miniapp/cms) |

Thêm từng SKU thật theo đúng quy cách; kiểm tra giá/tồn, ảnh, nhãn và nguồn gốc trước khi mở bán. Đợt này không có dữ liệu SKU thật từ cửa hàng để nhập. Không dùng dữ liệu E2E hoặc số tồn minh họa làm hàng bán thật.

## Bằng chứng

- Flutter analyze đạt; 65/65 Flutter tests đạt, gồm CMS đổi khi app đang mở, danh mục rỗng, địa chỉ/vùng đã lưu, chữ 200%, bấm lặp và khôi phục đơn mất phản hồi. Flutter web release build đạt.
- Mini App npm run build đạt. Backend npm test đạt 9 ca; bộ checkout trên database cách ly chưa chạy vì không có biến kết nối thử nghiệm. Bộ phí/CMS/PostgreSQL rollback mới chạy riêng đạt 6/6 trước apply.
- Backend check/build đạt trên bản xuất từ codex 289206f cộng đúng các thay đổi đợt này. Các thay đổi Admin khác đang được thực hiện đồng thời không được đưa vào bản xuất/commit này.
- Vercel deployment dpl_GUJgQHsPRLood6s3PqPjKjPdAqir READY; public API đã trả CMS và metadata mới. Đối chiếu sau apply xác nhận 19 SKU ngừng bán, 8 nhóm mới, stock/reserved và phí/vùng không đổi. Bản kiểm kê không bao gồm dữ liệu khách hàng hay bí mật.
- Không thay schema. npm run db:migrate bị automatic approval review chặn do đích có thể là Production; thay bằng truy vấn BEGIN READ ONLY xác nhận cả ba migration đã áp dụng, không có migration chờ. Không lách việc chặn bằng lệnh ghi khác.
- Không đặt đơn thật, không kiểm chứng trên iPhone vật lý. Preview giữ cùng Expo 8082 và HTTPS hiện tại; Flutter revision 63aa74ff9ef5.

## Chạy lại và khôi phục

- scripts/align-cam-ranh.mjs mặc định dry-run/ROLLBACK; --apply chỉ dùng khi chủ động gỡ đúng bộ mẫu. Audit marker profileVersion ngăn chạy lại ghi đè các chỉnh sửa Admin sau đó. Không chạy tự động lúc deploy/migrate.
- scripts/refine-brand-name.mjs chỉ tạo revision mới để rút tên hiển thị, giữ các thiết lập khác và ghi audit.
- Khôi phục CMS qua phiên bản trước trong Admin khi cần; không tự bật lại hàng mẫu. Tồn, đơn và lô không bị xóa.
- Test PostgreSQL chỉ dùng rollback hoặc fixture được dọn; không dùng đơn thật để nghiệm thu.

## Nghiệm thu mã nguồn hợp nhất

Bản Admin/backend commit 4ca1874 cùng các commit Admin trước đó được bảo toàn trong admin/; lịch sử App 3879737 giữ ở gốc. Check và build tại admin/ đạt sau npm ci; npm test đạt 10/10 ca, suite checkout trên PostgreSQL cách ly vẫn chưa chạy. Hai dòng trắng/whitespace kế thừa được chuẩn hóa, không thay nghiệp vụ. Không chạy lại migration hoặc script apply cấu hình trong bước hợp nhất. Cấu trúc và quy tắc push xem [REPOSITORY_LAYOUT.md](REPOSITORY_LAYOUT.md).
