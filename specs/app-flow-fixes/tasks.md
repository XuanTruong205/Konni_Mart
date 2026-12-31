# Tasks: Sửa toàn bộ lỗi luồng hoạt động (`app-flow-fixes`)

- [x] T1: Rà soát toàn bộ backend & app để khoanh vùng 7 lỗi luồng hoạt động
- [x] T2: Tạo tài liệu đặc tả SDD (`spec.md`, `plan.md`, `tasks.md`)
- [x] T3: Sửa `D:\MyProjects\Konni_Mart_Admin\server\storefront-member.mjs` (`GET /member/me`, `POST /auth/phone/verify-otp`, `PATCH /member/profile`) và kiểm tra syntax + PostgreSQL thật
- [x] T4: Cập nhật `shop.dart`, `gamification_widgets.dart`, `orders.dart`, `account_page.dart`, `main.dart` (bao gồm xóa dòng "Khu vực giao hàng")
- [x] T5: Thêm `flutter_app/test/app_flow_fixes_test.dart`, chạy `flutter analyze` & `flutter test`
- [x] T6: Build Flutter Web release, đồng bộ `public/storefront/`, deploy `npx vercel --prod --yes` và kiểm thử live API `/api/v1/member/me`
- [x] T7: Hoàn tất checklist nghiệm thu và viết `walkthrough.md`
