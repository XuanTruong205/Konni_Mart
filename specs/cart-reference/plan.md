# Kế hoạch

1. Dùng CartPage/Shop hiện tại, chỉ bổ sung state voucher và lớp trình bày.
2. Dùng ProductTile/ProductImage cho gợi ý. Giữ API/schema. App shell dùng header thương hiệu cho tab giỏ và nav có badge.
3. Kiểm thử hồi quy, viewport, build và chạy preview thực tế.

Bản 2 tách CartBackdrop, CartProductCardContent, CartVoucherField và CartRecommendation sang cart_reference_ui.dart. CartPage giữ nghiệp vụ, StoreShell chỉ tùy biến theme tab giỏ. Xuất bản vào thư mục static mà phiên Expo cũ đang dùng, giữ API origin và kiểm tra hash file qua HTTPS.
