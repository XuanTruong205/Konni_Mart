# Nghiệm thu form địa chỉ — 08/12/2026

Đổi form gồm người nhận, khu vực lấy từ Admin và số nhà/đường. Khi người dùng chủ động chọn vùng, app ghép vào địa chỉ gửi báo giá/xác minh và hiển thị địa chỉ đầy đủ. Giữ vùng lúc gõ. Nếu nhập địa chỉ thuộc vùng khác đã biết, không tự ghi đè để ép hợp lệ. Backend vẫn xác minh, không coi dropdown là xác minh địa chỉ.

Validation từng ô khi tương tác hoặc bấm Xong, autofill tên/phone/street, bàn phím next/done, minh họa icon outline, nút xác nhận đầy đủ chiều rộng. Giữ địa chỉ lưu cũ, nháp, consent lưu, khóa request pending và xác nhận tổng tiền. Không bổ sung tỉnh/huyện giả, định vị hay bản đồ chưa có API.

17/17 ca checkout/address pass (address-tests-final.log), flutter analyze mã0 và Flutter web build mã0. Kiểm thử form mới không báo lỗi sớm và quote nhận địa chỉ ghép. Bao gồm các ca cũ giá/tồn đổi, ngoài vùng, chọn slot, chống trùng và khôi phục request.

Đã cập nhật đúng static Expo cũ cùng API origin. Ảnh thực tế address-form-360.png/address-form-390.png/address-form-430.png và address-evidence.json tại D:/MyProjects/MIni_App/konni-expo-runtime. Browser dùng sản phẩm API thật, chỉ thao tác local cart và mở form, chặn API write, không tạo đơn thật hay trừ tồn.

Chưa nghiệm thu iPhone thật, chưa có API danh bạ địa chỉ toàn quốc hoặc geocoding. Khu vực đang phản ánh cấu hình cửa hàng, có thể gồm nhiều phường, khách vẫn cần ghi phường cụ thể nếu địa chỉ cần phân biệt. Chưa bổ sung tên địa chỉ Nhà/Công ty hoặc nhiều địa chỉ lưu vì không cần cho bước tối ưu này.

Commit chỉ stage thay đổi form địa chỉ và kiểm thử tương ứng, giữ thay đổi Phase4 còn lại ngoài commit.

Repository npm run build mã0, log address-root-build.log; còn cảnh báo bundle và Zod annotation hiện có.
