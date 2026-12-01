-- ============================================================================
-- 002_seed_pilot.sql
-- Pilot Store Initial Data (1 Default Branch, Thresholds 10m/15m/5%,
-- Variants 500g & 1kg, Weighted Produce, Restricted Formula SKU, Zones & Slots)
-- ============================================================================

INSERT INTO public.branches (
  id, code, name, address, support_phone, lat, lng,
  accepting_new_orders, manager_approval_limit_vnd, operating_hours, is_default, active
) VALUES (
  'konni-main',
  'KM-Q7-01',
  'Konni Mart Phú Mỹ Hưng (Cửa hàng chính)',
  '105 Nguyễn Đức Cảnh, Phường Tân Phong, Quận 7, TP. Hồ Chí Minh',
  '0909888777',
  10.724800,
  106.711600,
  true,
  500000,
  '{"mon_sun":{"open":"07:00","close":"21:30"}}'::jsonb,
  true,
  true
) ON CONFLICT (id) DO NOTHING;

INSERT INTO public.branch_operational_configs (
  branch_id,
  confirm_sla_minutes,
  substitution_wait_minutes,
  online_payment_hold_minutes,
  default_underweight_pct,
  default_overweight_pct,
  max_order_overage_cap_vnd,
  preserve_promo_on_store_shortage,
  near_expiry_warn_days
) VALUES (
  'konni-main', 10, 10, 15, 5.00, 0.00, 10000, true, 3
) ON CONFLICT (branch_id) DO NOTHING;

-- Delivery Zones for Pilot Branch
INSERT INTO public.delivery_zones (
  code, name, branch_id, district_name, ward_keywords,
  base_fee_vnd, free_ship_threshold_vnd, min_order_vnd, sort_order, active
) VALUES
  ('q7-tan-phong', 'Phường Tân Phong, Quận 7', 'konni-main', 'Quận 7', ARRAY['tan phong', 'phu my hung', 'nguyen duc canh'], 15000, 299000, 50000, 1, true),
  ('q7-tan-phu',   'Phường Tân Phú, Quận 7',   'konni-main', 'Quận 7', ARRAY['tan phu', 'nguyen luong bang', 'phu my'],      20000, 299000, 50000, 2, true),
  ('q7-tan-hung',  'Phường Tân Hưng, Quận 7',  'konni-main', 'Quận 7', ARRAY['tan hung', 'him lam', 'nguyen huu tho'],       25000, 349000, 80000, 3, true)
ON CONFLICT (code) DO NOTHING;

-- Delivery Slot Templates
INSERT INTO public.delivery_slot_templates (
  id, branch_id, label, start_time, end_time, cutoff_minutes, sla_pack_before_minutes, default_capacity, surcharge_vnd, sort_order, active
) VALUES
  ('slot-08-10', 'konni-main', '08:00 - 10:00', '08:00', '10:00', 30, 20, 20, 0, 1, true),
  ('slot-10-12', 'konni-main', '10:00 - 12:00', '10:00', '12:00', 30, 20, 25, 0, 2, true),
  ('slot-14-16', 'konni-main', '14:00 - 16:00', '14:00', '16:00', 30, 20, 25, 0, 3, true),
  ('slot-16-18', 'konni-main', '16:00 - 18:00', '16:00', '18:00', 30, 20, 30, 0, 4, true),
  ('slot-18-20', 'konni-main', '18:00 - 20:00', '18:00', '20:00', 30, 20, 20, 5000, 5, true)
ON CONFLICT (id) DO NOTHING;

-- Loyalty Tiers
INSERT INTO public.loyalty_tiers (id, name, min_lifetime_spend_vnd, earn_multiplier, sort_order) VALUES
  ('member',  'Thành viên',  0,        1.00, 1),
  ('silver',  'Hạng Bạc',    2000000,  1.20, 2),
  ('gold',    'Hạng Vàng',   5000000,  1.50, 3),
  ('diamond', 'Kim Cương',   15000000, 2.00, 4)
ON CONFLICT (id) DO NOTHING;

-- Categories
INSERT INTO public.categories (id, name, subtitle, image_url, fresh_claim_window_hours, sort_order, active) VALUES
  ('fresh-produce', 'Rau củ & Trái cây tươi', 'Thực phẩm tươi mỗi sáng', '/images/cat-fresh.jpg', 12, 1, true),
  ('dairy-eggs',    'Sữa, Trứng & Đồ mát',    'Bảo quản lạnh chuẩn Nhật', '/images/cat-dairy.jpg', 24, 2, true),
  ('jp-grocery',    'Thực phẩm Nhật Bản',     'Nhập khẩu chính ngạch',    '/images/cat-jp.jpg',    72, 3, true),
  ('mom-baby',      'Mẹ & Bé',                'Sữa công thức & ăn dặm',   '/images/cat-baby.jpg',  72, 4, true)
ON CONFLICT (id) DO NOTHING;

-- Product Group for 500g vs 1kg distinct SKUs
INSERT INTO public.product_groups (id, category_id, name, brand, description) VALUES
  ('grp-ca-rot-da-lat', 'fresh-produce', 'Cà rốt Đà Lạt đóng gói', 'Konni Farm', 'Cà rốt Đà Lạt tuyển chọn, tách riêng quy cách túi 500g và 1kg')
ON CONFLICT (id) DO NOTHING;

-- Sample SKUs (covering fixed 500g & 1kg variants, weighted produce 50k/kg, chilled milk, and restricted infant formula)
INSERT INTO public.products (
  id, product_group_id, sku_code, barcode, category_id, name, original_import_name,
  search_synonyms, brand, origin, unit_label, import_unit_label, import_pack_size,
  sale_mode, price_per_kg_vnd, estimated_weight_grams, net_weight_grams,
  storage_mode, substitution_policy, base_price_vnd, compare_at_price_vnd, image_url, description, tags, active
) VALUES
  (
    'sku-ca-rot-500g', 'grp-ca-rot-da-lat', 'KM-VEG-001', '8936000000011', 'fresh-produce',
    'Cà rốt Đà Lạt túi 500g', '', ARRAY['ca rot', 'cu ca rot'], 'Konni Farm', 'Đà Lạt, Việt Nam',
    'Túi 500g', 'Sọt 20 túi', 20, 'unit', NULL, NULL, 500,
    'chilled', 'standard', 18000, 22000, '/images/carrot-500g.jpg', 'Túi đóng gói cố định 500g', ARRAY['tuoi-song', 'rau-cu'], true
  ),
  (
    'sku-ca-rot-1kg', 'grp-ca-rot-da-lat', 'KM-VEG-002', '8936000000012', 'fresh-produce',
    'Cà rốt Đà Lạt túi 1kg', '', ARRAY['ca rot', 'ca rot 1kg'], 'Konni Farm', 'Đà Lạt, Việt Nam',
    'Túi 1kg', 'Sọt 10 túi', 10, 'unit', NULL, NULL, 1000,
    'chilled', 'standard', 33000, 40000, '/images/carrot-1kg.jpg', 'Túi đóng gói cố định 1kg tiết kiệm', ARRAY['tuoi-song', 'rau-cu'], true
  ),
  (
    'sku-cam-sanh-kg', NULL, 'KM-FRU-001', '2100001000000', 'fresh-produce',
    'Cam sành Vĩnh Long (Cân ký)', '', ARRAY['cam sanh', 'cam tuoi', 'cam vat'], 'Konni Fresh', 'Vĩnh Long, Việt Nam',
    'Phần ~1kg (50.000đ/kg)', 'Thùng 15kg', 15, 'weight', 50000, 1000, NULL,
    'ambient', 'standard', 50000, 55000, '/images/orange-kg.jpg', 'Hàng cân thực tế theo gram, đơn giá 50.000đ/kg', ARRAY['can-ky', 'trai-cay'], true
  ),
  (
    'sku-sua-meiji-1l', NULL, 'KM-DAI-001', '4902705001234', 'dairy-eggs',
    'Sữa tươi thanh trùng Meiji 946ml', '明治おいしい牛乳', ARRAY['sua tuoi', 'sua meiji', 'sua nhat'], 'Meiji', 'Nhật Bản / Thái Lan',
    'Hộp 946ml', 'Thùng 12 hộp', 12, 'unit', NULL, NULL, 946,
    'chilled', 'standard', 62000, 68000, '/images/meiji-milk.jpg', 'Bảo quản tủ mát 2-6 độ C', ARRAY['sua-tuoi', 'hang-mat'], true
  ),
  (
    'sku-sua-bot-meiji-0-1', NULL, 'KM-BAB-001', '4902705116549', 'mom-baby',
    'Sữa công thức Meiji Infant Formula 0-1 tuổi 800g', '明治ほほえみ 800g', ARRAY['sua bot', 'meiji so 0', 'sua cong thuc'], 'Meiji', 'Nhật Bản',
    'Lon 800g', 'Thùng 8 lon', 8, 'unit', NULL, NULL, 800,
    'ambient', 'explicit_customer_approval_only', 545000, 580000, '/images/meiji-formula.jpg', 'Sữa công thức trẻ nhỏ — chỉ thay thế khi khách duyệt đích danh sản phẩm', ARRAY['me-be', 'hang-nhat'], true
  )
ON CONFLICT (id) DO NOTHING;

-- Central Stock Ledger for Pilot Branch
INSERT INTO public.branch_products (
  branch_id, product_id, regular_price_vnd, on_hand_qty, reserved_qty, quarantined_qty, online_buffer_qty, reorder_point, shelf_location, is_selling
) VALUES
  ('konni-main', 'sku-ca-rot-500g',       18000,  30, 0, 0, 1, 5, 'Tủ mát A1', true),
  ('konni-main', 'sku-ca-rot-1kg',        33000,  20, 0, 0, 1, 5, 'Tủ mát A2', true),
  ('konni-main', 'sku-cam-sanh-kg',       50000,  25, 0, 0, 2, 5, 'Kệ trái cây B1', true),
  ('konni-main', 'sku-sua-meiji-1l',      62000,  15, 0, 0, 0, 4, 'Tủ sữa C1', true),
  ('konni-main', 'sku-sua-bot-meiji-0-1', 545000,  8, 0, 0, 0, 2, 'Kệ Mẹ & Bé D1', true)
ON CONFLICT (branch_id, product_id) DO NOTHING;

-- Sample Promotion
INSERT INTO public.promotions (
  code, title, description, promo_type, percent_off, fixed_amount_vnd,
  min_subtotal_vnd, max_discount_vnd, stackable_with_freeship, stackable_with_points, active
) VALUES
  ('FREESHIP50K', 'Miễn phí giao hàng đơn từ 50.000đ', 'Dùng cho giai đoạn mở bán thử nghiệm', 'freeship', 0, 0, 50000, 25000, true, true, true),
  ('KONNI20K',    'Giảm 20.000đ đơn từ 199.000đ',      'Ưu đãi chào mừng Konni Mart',         'fixed',    0, 20000, 199000, 20000, true, true, true)
ON CONFLICT (code) DO NOTHING;

-- Initial Published Policies
INSERT INTO public.policy_versions (
  policy_type, version_number, status, title, content_markdown, rules_json, effective_from
) VALUES
  (
    'weight_substitution', 1, 'published',
    'Chính sách cân thực tế & xử lý thiếu món',
    'Hàng bán theo cân cho phép nhẹ hơn tối đa 5% và tính tiền đúng số gram thực giao. Mọi khoản tăng thêm hoặc thay món bắt buộc đều cần sự đồng ý của khách hàng.',
    '{"defaultUnderweightPct":5,"defaultOverweightPct":0,"substitutionWaitMinutes":10,"preservePromoOnStoreShortage":true}'::jsonb,
    now()
  ),
  (
    'return_refund', 1, 'published',
    'Chính sách đổi trả thực phẩm tươi & hàng khô',
    'Thực phẩm tươi sống hỗ trợ khiếu nại trong 12-24h kể từ lúc nhận hàng. Khoản hoàn không vượt quá số tiền thực trả của dòng hàng.',
    '{"freshHours":24,"dryHours":72}'::jsonb,
    now()
  )
ON CONFLICT (policy_type, version_number) DO NOTHING;

-- Initial Published CMS Revision
INSERT INTO public.cms_revisions (
  branch_id, status, title_note, content_json, published_at
)
SELECT
  NULL,
  'published',
  'Phiên bản trang chủ mặc định Đợt 1',
  '{
    "storeName": "KONNI MART",
    "announcement": "Giao thực phẩm tươi & hàng Nhật tận nhà tại Quận 7",
    "heroEyebrow": "CHUẨN TƯƠI MỖI NGÀY",
    "heroTitle": "Đi chợ Konni Mart ngay trên Zalo",
    "heroSubtitle": "Cân thực tế minh bạch · Giữ giá lúc đặt · Giao đúng khung giờ",
    "banners": [],
    "featuredProductIds": ["sku-sua-meiji-1l", "sku-cam-sanh-kg", "sku-ca-rot-500g", "sku-sua-bot-meiji-0-1"]
  }'::jsonb,
  now()
WHERE NOT EXISTS (
  SELECT 1 FROM public.cms_revisions WHERE branch_id IS NULL AND status = 'published'
);
