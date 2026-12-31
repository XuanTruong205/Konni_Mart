# Constitution — Nguyên tắc Nền tảng Konni Mart Cam Ranh (Mini App)

Tài liệu này đóng vai trò **Bước 1 (Constitution)** trong quy trình Spec-Driven Development (SDD) cho `D:\MyProjects\Konni_Mart` — **Konni Mart Cam Ranh (Hệ thống Siêu thị Nhật Bản: Hàng nội địa Nhật Bản · Đồ dùng Mẹ & Bé · Combo đi sinh · Sữa – Bỉm – Ăn dặm)**. Mọi đặc tả mới (`specs/<module>/spec.md`) phải tuân thủ các nguyên tắc dưới đây.

## 1. Kiến trúc & Công nghệ Chuẩn
- **Frontend Production (`/storefront/`)**: Flutter Web (`flutter_app/`, Material 3, hệ màu 60-30-10 trắng tinh & Đỏ Nhật Bản `#D92D20`, bộ icon 3D `konni_icons.dart`, hiệu ứng `motion_ui.dart`). *(Thư mục `src/` React/Vite là bản legacy tiền nhiệm).*
- **Validation & Data**: Parse & kiểm tra chặt chẽ kiểu dữ liệu hợp đồng API (`api.dart`, `shop.dart`, `vietnam_address.dart`).
- **Backend / Database**: Kết nối REST API `/api/v1` của `D:\MyProjects\Konni_Mart_Admin` trên PostgreSQL (Supabase).

## 2. Nguyên tắc Nghiệp vụ Bất biến
1. **Tiền tệ & Khối lượng**: 100% số nguyên `VND` và `gram`. Không tính tiền bằng số thực.
2. **Chống trùng lặp & Chịu lỗi mạng**: Mọi thao tác tạo đơn, hủy đơn, gửi phiếu hỗ trợ, đổi trả, đánh giá đều gắn `Idempotency-Key`. Giỏ hàng và bản nháp người nhận được giữ khi ngoại tuyến.
3. **Minh bạch thực phẩm tươi sống**: Phân tách rõ giá trị/trọng lượng lúc đặt (`agreed`), lúc thực giao (`fulfilled`) và quyết toán (`settlement`).
4. **Không thêm tính năng thừa**: Chỉ xây dựng tính năng phục vụ trực tiếp nhu cầu đi chợ, giao nhận, hậu mãi và đồng bộ với Admin.

## 3. Tiêu chuẩn Kiểm thử & Nghiệm thu
- Mỗi tính năng lớn phải có tiêu chí nghiệm thu (Acceptance Criteria) đo kiểm được trước khi code.
- Trước khi chốt hoàn tất: chạy `flutter analyze`, `flutter test`, `flutter build web --base-href /storefront/ --release`, đồng bộ sang `Konni_Mart_Admin/public/storefront` và kiểm tra không có lỗi API 4xx–5xx ngoài luồng.
