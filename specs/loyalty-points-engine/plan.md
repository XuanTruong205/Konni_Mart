# Plan: Hệ thống Cơ chế Tính & Đổi điểm Toàn diện (`loyalty-points-engine`)

## 1. Database Migration (`Konni_Mart_Admin`)
- Bổ sung 8 cột cơ chế tích/đổi điểm cho `public.gamification_settings` (với `DEFAULT` theo Cách 1: `point_value_vnd = 100`, `max_redeem_pct_of_subtotal = 50`, `min_redeem_points = 1`, `apply_points_to_shipping = false`).
- Tạo bảng `public.loyalty_reward_vouchers` và seed 2 gói đổi điểm mẫu.

## 2. Backend (`Konni_Mart_Admin/server/`)
- `admin-closed-loop.mjs`: `loadLoyaltyPolicy`, `computeRedeemablePoints`, cập nhật `awardOrderLoyaltyPoints` đọc `online_earn_vnd_per_point`, cập nhật `checkPromotionEligibility` kiểm tra `ownerCustomerId`.
- `storefront.mjs`: Tích hợp `computeRedeemablePoints` & tính `estimatedEarnPoints` trong `computeQuoteData`, ẩn voucher cá nhân khỏi `/catalog`.
- `storefront-member.mjs`: Cập nhật `loadLoyaltyPayload` trả về `policy`, `rewardCatalog`, `redeemedVouchers`; thêm `POST /member/loyalty/redeem-voucher`.
- `admin-growth-chain.mjs`: Mở rộng `workspace` & `settings`, cập nhật `member-card/transact` theo `point_value_vnd`, thêm `reward-vouchers/upsert` & `delete`.

## 3. Admin & Flutter App
- `Konni_Mart_Admin/src/GamificationPanel.tsx`: Giao diện cấu hình tỷ lệ + giới hạn + xem trước công thức + quản lý gói đổi Voucher.
- `Konni_Mart/flutter_app/lib/shop.dart`, `checkout.dart`, `growth_widgets.dart`, `member_screens.dart`: Shopee Xu 1 công tắc, dòng `+X điểm`, `Cách tích & đổi điểm`, đổi điểm lấy voucher và chọn voucher cá nhân.
