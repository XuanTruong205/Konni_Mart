# Tasks: Hệ thống Live Chat 2 chiều App ↔ Web Admin (`live-chat`)

- [x] T1: Phỏng vấn `/grill-me` chốt đối tượng chat, nội dung (Chữ + Ảnh + Thẻ SP/Đơn), 3 điểm vào và Admin 3 cột
- [x] T2: Tạo SDD docs và chạy migration PostgreSQL `017_live_chat.sql`
- [x] T3: Xây dựng `server/chat.mjs` + gắn vào `storefront.mjs` & `staff.mjs` và kiểm thử
- [x] T4: Xây dựng `src/LiveChatWorkspace.tsx` + cảnh báo unread toàn cục trong `src/App.tsx` & `npm run build`
- [x] T5: Thêm `image_picker`, tạo `lib/chat_page.dart`, cập nhật `shop.dart`, `main.dart`, `catalog.dart`, `orders.dart`
- [x] T6: Viết `test/live_chat_test.dart`, chạy `flutter analyze` & toàn bộ test suites
- [x] T7: Build Web release, deploy Vercel Production, xác minh live & cập nhật `walkthrough.md`
