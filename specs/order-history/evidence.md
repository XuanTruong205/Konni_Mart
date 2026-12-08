# Nghiệm thu trang Đơn hàng — 08/12/2026

Triển khai theo brief và ảnh e529190b. Header wordmark, túi hàng/hoa vẽ Canvas native, sáu pill, tìm mã debounce180ms, card snapshot/status/sản phẩm/quy cách/qty/giá/tổng, disclosure nhiều sản phẩm, nút theo trạng thái, support footer và navigation outline. Tái dùng detail/cancel/rebuy/review/tickets và API buyer. Timeline chỉ dùng trạng thái và giờ API cung cấp.

## Kết quả

- 16/16 kiểm thử order_history_test.dart pass. Bao gồm đổi phiên và phản hồi cũ, lọc/search/empty/error/retry, hủy sau thay đổi trạng thái, hủy có reason/key, mua lại theo tồn/giá hiện tại, đánh giá, timeline, 360/375/390/412/430 với chữ200%.
- flutter analyze mã0. Flutter web build mã0, npm run build mã0.
- Toàn Flutter suite 143pass/2fail. Hai lỗi thuộc account_member_test.dart đang thay đổi đồng thời, gồm OTP/member workflow và overflow AccountPage320/200%. Không tuyên bố toàn suite pass.
- Đã cập nhật static build của Expo đang chạy, cùng URL/API origin, không restart Expo hay xóa dữ liệu trên điện thoại.
- Browser kiểm tra năm viewport qua HTTPS thật. Chỉ cho POST sessions/bootstrap để tạo phiên khách kiểm tra. Chặn các API write khác. Không tạo đơn thật, không trừ tồn.
- orders-live-*.png dùng API thật với phiên mới, giỏ đơn trống. orders-fixture-*.png và orders-fixture-lower-*.png dùng interception trong trình duyệt để kiểm tra layout có đơn, nhãn TEST-PREVIEW, không có trong production source/database.
- Ảnh/log tại D:/MyProjects/MIni_App/konni-expo-runtime/. Chi tiết kết quả trong orders-browser-evidence.json. Log test riêng order-history-tests.log; hồi quy order-history-all-tests.log; rootbuild order-history-root-build.log ở workspace.

## Giới hạn

Chưa nghiệm thu iPhone thật hay hành động ghi trên đơn thật. Minh họa Canvas tái tạo theo ảnh, chưa khẳng định pixel100%. Không vẽ status bar giả. Chưa có đơn thật trong phiên mới để chụp trạng thái có đơn. Search và Xem thêm dùng danh sách API đã trả về, chưa thêm hợp đồng phân trang server. Hỗ trợ dùng số điện thoại cấu hình/sao chép và gửi phiếu ở chi tiết, chưa thêm gọi điện/chat SDK mới. Các action từ danh sách mở detail và tải lại quyền/trạng thái trước khi mở form.

Commit chỉ chứa thay đổi trang đơn hàng. Các thay đổi Tài khoản/API ngoài phạm vi trong working tree được giữ nguyên và không stage.
