# Kế hoạch kỹ thuật

- Backend: giữ schema; thêm metadata địa chỉ/giờ làm vào catalog, Cache-Control no-store. Dùng bộ tính phí chung kiểm tra vùng đã chọn, bỏ fallback vùng đầu tiên và phí mặc định. Giữ hợp đồng tiền nguyên VND, báo giá, fingerprint và idempotency.
- Dữ liệu: script opt-in, transaction, advisory lock, kiểm tra đúng branch và fingerprint SKU mẫu, dry-run mặc định. Archive branch_products.is_selling; vô hiệu hóa products chỉ khi không bán ở chi nhánh khác. Không động đến stock/lô/đơn. Chỉ upsert danh mục định hướng khi không đụng hàng thật; CMS là revision mới theo branch và ghi audit. Giữ cấu hình phí/vùng/giao đang tồn tại. Script không tự chạy khi deploy/migrate và không chạy lại để ghi đè thay đổi Admin.
- App: thêm trường branch name/address/operatingHours; dùng CMS cho tên, tiêu đề/mô tả; metadata branch cho điểm bán. Làm rõ trạng thái chưa có sản phẩm; không thay đổi luồng đặt đơn. Cập nhật định kỳ cùng refresh đang có để Admin sửa được phản ánh; ngừng timer khi app nền/dispose.
- Kiểm tra: unit phí/giao; PostgreSQL transaction rollback cho script và bất biến tồn; Flutter widget test nội dung CMS/config thay đổi, danh mục rỗng, không mạng; hồi quy checkout. Browser chỉ đọc public API, chặn toàn bộ request ghi.
- Xuất bản: kiểm chứng trước apply data/deploy, đối chiếu live catalog; build Flutter và thay thư mục build của preview hiện tại, giữ Expo/tunnel đang hoạt động.
- Rollback: CMS dùng revision trước. Archive SKU bảo toàn các bản ghi và trạng thái cũ trong audit; không dùng restore tự động để bật lại hàng mẫu. Code revert commit nếu cần. Không lưu bí mật vào artifact/log/commit.

## Tích hợp Git sau triển khai

Hai checkout cùng remote codex được hợp nhất lịch sử; giữ Flutter/Storefront ở gốc, đưa bản Admin/backend đã commit vào admin/. Trước khi ghi đã đối chiếu blob HEAD và sao lưu từng file. Xem docs/REPOSITORY_LAYOUT.md; kiểm thử lại check/test/build từ admin/ trước khi commit merge. Không ghi thêm database hoặc cấu hình hosting trong bước này.
