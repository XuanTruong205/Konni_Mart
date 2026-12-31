# Kế hoạch

1. Nghiệm thu lại G3: regression 12 ca và PostgreSQL READ ONLY; ghi pending hàng thật/thiết bị, không chặn phần độc lập.
2. Cart baseline JSON trong SharedPreferences theo API host/branch; lưu cùng hàng đợi cart hiện có; review rõ cũ/mới và stock. Tương thích cart legacy không baseline, không xóa dữ liệu cũ.
3. Checkout context signature + revision guard cho Shop changes; expiry timer một lần cho quote/verification/slot; validate response tiền; giữ submit/recovery G1.
4. Backend: cấu hình vùng và xác minh địa chỉ an toàn; redeem promo kiểm hiệu lực/branch/min/giá trị sau lock. Giữ slot reserve atomic và rollback hiện có; không đổi stock-ledger.
5. HTTP/widget tests theo lát cắt; regression, analyzer/build, evidence/ảnh; commit/push codex. Handoff API cho Anti, giữ Admin src.
