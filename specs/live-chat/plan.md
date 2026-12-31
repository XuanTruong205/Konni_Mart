# Plan: Hệ thống Live Chat 2 chiều App ↔ Web Admin (`live-chat`)

## 1. Cơ sở dữ liệu (`017_live_chat.sql`)
- `public.chat_conversations`: khóa duy nhất `(branch_id, customer_id)`, theo dõi `status` (`open`/`closed`), `assigned_staff_id`, `last_message_id`, `last_message_preview`, `unread_for_staff`, `unread_for_customer`, `last_after_hours_notice_at`.
- `public.chat_messages`: `bigserial` `id`, `conversation_id`, `idempotency_key` duy nhất, `sender_type` (`customer|staff|system`), `message_type` (`text|image|product_card|order_card|system`), `body`, `image_data_url`, `payload_json`.
- `public.chat_quick_replies`: mẫu câu trả lời nhanh theo `branch_id`.

## 2. Backend (`server/chat.mjs`)
- `mountMemberChat(router, pool)` gắn vào `storefrontRouter` (`storefront.mjs`):
  - `GET /member/chat/unread`
  - `GET /member/chat/thread`
  - `POST /member/chat/messages`
  - `POST /member/chat/read`
- `mountAdminChat(router, pool)` gắn vào `staffRouter` (`staff.mjs`):
  - `GET /chat/unread`
  - `GET /chat/conversations`
  - `GET /chat/conversations/:id/messages`
  - `POST /chat/conversations/:id/messages`
  - `POST /chat/conversations/:id/read`
  - `PATCH /chat/conversations/:id`
  - `GET /chat/quick-replies`, `POST /chat/quick-replies/upsert`, `POST /chat/quick-replies/delete`

## 3. Admin Web (`src/LiveChatWorkspace.tsx`, `src/App.tsx`)
- Màn hình 3 cột: danh sách hội thoại + khung chat trung tâm (ảnh lightbox, Quick Replies, chọn sản phẩm thật từ catalog, nén ảnh canvas) + hồ sơ khách & 5 đơn gần nhất.
- Polling `/admin/chat/unread` mỗi 15 giây trong `App.tsx` + chuông Web Audio + Browser Notification.

## 4. Flutter App (`lib/chat_page.dart`, `shop.dart`, `main.dart`, `catalog.dart`, `orders.dart`)
- Thêm `image_picker: ^1.1.2` vào `pubspec.yaml`.
- Mở qua `openShopChat(context, shop, product: ..., order: ...)`.
- Polling delta sync 3 giây trong `ChatPage` và 25 giây badge unread trên `main.dart` (dừng sạch timer khi `dispose`).
