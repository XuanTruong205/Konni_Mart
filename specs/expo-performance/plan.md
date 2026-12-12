# Kế hoạch kỹ thuật

1. Đo cùng đường dẫn `/storefront/index.html`, 390x844 DPR3, CPU throttle4, tải lạnh/tải lại và chuyển 3 tab. Tách thử nghiệm ảnh1px khỏi số đo chính; không dùng thử nghiệm ảnh1px làm dữ liệu bán hàng.
2. Thay IndexedStack tại StoreShell bằng RetainedTabView: PageView không swipe, giữ state các trang đã ghé; chỉ cập nhật widget tree của trang đang dùng. TickerMode tắt cho trang ẩn. Carousel ngừng timer khi hidden/reduced-motion/lifecycle paused.
3. Tooling local: middleware whitelist build HTML/JS/WASM, gzip, ETag theo nội dung, revalidate khi file thay đổi. Không cài trên API. Expo URL ổn định, không xóa Cache Storage, no-dev/minify. Engine CanvasKit self-host qua tùy chọn build có sẵn.
4. Kiểm tra trước publish: test giữ state và layout ẩn, lifecycle carousel, trang chủ/giỏ/checkout; cache304/build-invalidation/privacy; TypeScript shell; analyze/build Flutter và root build. Một test nhãn tồn kho sai sẵn phải ghi nhận riêng bằng đối chiếu HEAD.
5. Sao lưu build hiện tại, cập nhật cùng cổng4189/8081 chỉ LAN, đo lại; lưu bằng chứng và commit đúng file liên quan trên codex. Không stage thay đổi API/admin/quốc gia/địa chỉ chưa liên quan.
