-- ============================================================================
-- 003_import_storefront_catalog.sql
-- Migrates 100% of Konni Mart Storefront categories, products, branch stock,
-- and promotions from legacy static catalog.json into Supabase PostgreSQL.
-- ============================================================================

INSERT INTO public.categories (id, name, subtitle, image_url, fresh_claim_window_hours, sort_order, active) VALUES
  ('vegetables', 'Rau củ',      'Tươi từ nông trại',    'https://images.unsplash.com/photo-1518843875459-f738682238a6?auto=format&fit=crop&w=600&q=85', 24, 10, true),
  ('fruits',     'Trái cây',    'Ngọt lành tự nhiên',   'https://images.unsplash.com/photo-1619566636858-adf3ef46400b?auto=format&fit=crop&w=600&q=85', 24, 11, true),
  ('seafood',    'Hải sản',     'Tươi ngon mỗi ngày',   'https://images.unsplash.com/photo-1510130387422-82bed34b37e9?auto=format&fit=crop&w=600&q=85', 12, 12, true),
  ('dairy',      'Sữa & trứng', 'Dinh dưỡng mỗi sáng',  'https://images.unsplash.com/photo-1563636619-e9143da7973b?auto=format&fit=crop&w=600&q=85', 24, 13, true),
  ('bakery',     'Bánh mì',     'Thơm từ lò bánh',      'https://images.unsplash.com/photo-1509440159596-0249088772ff?auto=format&fit=crop&w=600&q=85', 12, 14, true),
  ('drinks',     'Đồ uống',     'Một chút tươi mát',    'https://images.unsplash.com/photo-1613478223719-2ab802602423?auto=format&fit=crop&w=600&q=85', 48, 15, true)
ON CONFLICT (id) DO UPDATE SET
  name = EXCLUDED.name,
  subtitle = EXCLUDED.subtitle,
  image_url = EXCLUDED.image_url,
  active = true;

INSERT INTO public.products (
  id, sku_code, category_id, name, origin, unit_label,
  sale_mode, price_per_kg_vnd, estimated_weight_grams,
  storage_mode, substitution_policy, base_price_vnd, compare_at_price_vnd,
  image_url, description, tags, rating_avg, active
) VALUES
  (
    'tomato', 'KM-SF-TOMATO', 'vegetables', 'Cà chua Đà Lạt', 'Đà Lạt', '500g',
    'unit', NULL, NULL, 'chilled', 'standard', 28000, 35000,
    'https://images.unsplash.com/photo-1546094096-0df4bcaaa337?auto=format&fit=crop&w=600&q=85',
    'Cà chua Đà Lạt được chọn lọc kỹ, đóng gói theo phần 500g, phù hợp cho bữa ăn gia đình.',
    ARRAY['VietGAP', 'Tươi mỗi ngày'], 4.90, true
  ),
  (
    'broccoli', 'KM-SF-BROCCOLI', 'vegetables', 'Bông cải xanh', 'Lâm Đồng', '500g',
    'unit', NULL, NULL, 'chilled', 'standard', 39000, 49000,
    'https://images.unsplash.com/photo-1459411621453-7b03977f4bfc?auto=format&fit=crop&w=600&q=85',
    'Bông cải xanh được chọn lọc kỹ, đóng gói theo phần 500g, phù hợp cho bữa ăn gia đình.',
    ARRAY['VietGAP'], 4.80, true
  ),
  (
    'carrot', 'KM-SF-CARROT', 'vegetables', 'Cà rốt hữu cơ', 'Đà Lạt', '500g',
    'unit', NULL, NULL, 'chilled', 'standard', 24000, 30000,
    'https://images.unsplash.com/photo-1447175008436-054170c2e979?auto=format&fit=crop&w=600&q=85',
    'Cà rốt hữu cơ được chọn lọc kỹ, đóng gói theo phần 500g, phù hợp cho bữa ăn gia đình.',
    ARRAY['Hữu cơ'], 4.80, true
  ),
  (
    'avocado', 'KM-SF-AVOCADO', 'fruits', 'Bơ sáp Đắk Lắk', 'Đắk Lắk', '1kg',
    'unit', NULL, NULL, 'ambient', 'standard', 59000, 75000,
    'https://images.unsplash.com/photo-1523049673857-eb18f1d7b578?auto=format&fit=crop&w=600&q=85',
    'Bơ sáp Đắk Lắk được chọn lọc kỹ, đóng gói theo phần 1kg, phù hợp cho bữa ăn gia đình.',
    ARRAY['Theo mùa'], 4.90, true
  ),
  (
    'strawberry', 'KM-SF-STRAWBERRY', 'fruits', 'Dâu tây Đà Lạt', 'Đà Lạt', '250g',
    'unit', NULL, NULL, 'chilled', 'standard', 89000, 109000,
    'https://images.unsplash.com/photo-1464965911861-746a04b4bca6?auto=format&fit=crop&w=600&q=85',
    'Dâu tây Đà Lạt được chọn lọc kỹ, đóng gói theo phần 250g, phù hợp cho bữa ăn gia đình.',
    ARRAY['Tươi mỗi ngày'], 4.80, true
  ),
  (
    'orange', 'KM-SF-ORANGE', 'fruits', 'Cam vàng mọng nước', 'Vĩnh Long', '1kg',
    'weight', 45000, 1000, 'ambient', 'standard', 45000, 45000,
    'https://images.unsplash.com/photo-1547514701-42782101795e?auto=format&fit=crop&w=600&q=85',
    'Cam vàng mọng nước bán theo cân thực tế (~1kg/phần), phù hợp cho bữa ăn gia đình.',
    ARRAY['Theo mùa'], 4.80, true
  ),
  (
    'salmon', 'KM-SF-SALMON', 'seafood', 'Cá biển tươi', 'Khánh Hòa', '500g',
    'unit', NULL, NULL, 'chilled', 'standard', 189000, 219000,
    'https://images.unsplash.com/photo-1510130387422-82bed34b37e9?auto=format&fit=crop&w=600&q=85',
    'Cá biển tươi bảo quản lạnh chuẩn 0-4 độ C, đóng gói theo phần 500g.',
    ARRAY['Bảo quản lạnh'], 4.90, true
  ),
  (
    'shrimp', 'KM-SF-SHRIMP', 'seafood', 'Tôm sú tươi', 'Cà Mau', '500g',
    'unit', NULL, NULL, 'chilled', 'standard', 149000, 149000,
    'https://images.unsplash.com/photo-1565680018434-b513d5e5fd47?auto=format&fit=crop&w=600&q=85',
    'Tôm sú tươi Cà Mau bảo quản lạnh, đóng gói theo phần 500g.',
    ARRAY['Bảo quản lạnh'], 4.80, true
  ),
  (
    'milk', 'KM-SF-MILK', 'dairy', 'Sữa tươi nguyên kem', 'Việt Nam', '1 lít',
    'unit', NULL, NULL, 'chilled', 'standard', 38000, 45000,
    'https://images.unsplash.com/photo-1563636619-e9143da7973b?auto=format&fit=crop&w=600&q=85',
    'Sữa tươi nguyên kem đóng gói 1 lít, bảo quản mát.',
    ARRAY['Bảo quản lạnh'], 4.80, true
  ),
  (
    'eggs', 'KM-SF-EGGS', 'dairy', 'Trứng gà thả vườn', 'Đồng Nai', '6 quả',
    'unit', NULL, NULL, 'ambient', 'standard', 35000, 35000,
    'https://images.unsplash.com/photo-1506976785307-8732e854ad03?auto=format&fit=crop&w=600&q=85',
    'Trứng gà thả vườn hộp 6 quả tươi mới mỗi ngày.',
    ARRAY['Tươi mỗi ngày'], 4.90, true
  ),
  (
    'bread', 'KM-SF-BREAD', 'bakery', 'Bánh mì sourdough', 'Bếp Konni', 'ổ 400g',
    'unit', NULL, NULL, 'ambient', 'standard', 65000, 79000,
    'https://images.unsplash.com/photo-1509440159596-0249088772ff?auto=format&fit=crop&w=600&q=85',
    'Bánh mì sourdough nướng mới trong ngày, ổ 400g.',
    ARRAY['Nướng trong ngày'], 4.80, true
  ),
  (
    'croissant', 'KM-SF-CROISSANT', 'bakery', 'Bánh croissant bơ', 'Bếp Konni', '1 chiếc',
    'unit', NULL, NULL, 'ambient', 'standard', 29000, 29000,
    'https://images.unsplash.com/photo-1555507036-ab1f4038808a?auto=format&fit=crop&w=600&q=85',
    'Bánh croissant bơ thơm giòn nướng trong ngày.',
    ARRAY['Nướng trong ngày'], 4.80, true
  ),
  (
    'juice', 'KM-SF-JUICE', 'drinks', 'Nước cam nguyên chất', 'Bếp Konni', '300ml',
    'unit', NULL, NULL, 'chilled', 'standard', 32000, 40000,
    'https://images.unsplash.com/photo-1613478223719-2ab802602423?auto=format&fit=crop&w=600&q=85',
    'Nước cam nguyên chất chai 300ml, không thêm đường.',
    ARRAY['Không thêm đường'], 4.90, true
  ),
  (
    'apple', 'KM-SF-APPLE', 'fruits', 'Táo đỏ giòn ngọt', 'New Zealand', '1kg',
    'unit', NULL, NULL, 'chilled', 'standard', 69000, 69000,
    'https://images.unsplash.com/photo-1560806887-1e4cd0b6cbd6?auto=format&fit=crop&w=600&q=85',
    'Táo đỏ nhập khẩu New Zealand giòn ngọt, phần 1kg.',
    ARRAY['Nhập khẩu'], 4.80, true
  )
ON CONFLICT (id) DO UPDATE SET
  name = EXCLUDED.name,
  category_id = EXCLUDED.category_id,
  unit_label = EXCLUDED.unit_label,
  sale_mode = EXCLUDED.sale_mode,
  price_per_kg_vnd = EXCLUDED.price_per_kg_vnd,
  estimated_weight_grams = EXCLUDED.estimated_weight_grams,
  base_price_vnd = EXCLUDED.base_price_vnd,
  compare_at_price_vnd = EXCLUDED.compare_at_price_vnd,
  image_url = EXCLUDED.image_url,
  description = EXCLUDED.description,
  tags = EXCLUDED.tags,
  active = true;

INSERT INTO public.branch_products (
  branch_id, product_id, regular_price_vnd, on_hand_qty, reserved_qty, quarantined_qty, online_buffer_qty, reorder_point, shelf_location, is_selling
) VALUES
  ('konni-main', 'tomato',     28000,  30, 0, 0, 0, 5, 'Kệ rau A1', true),
  ('konni-main', 'broccoli',   39000,  33, 0, 0, 0, 5, 'Kệ rau A2', true),
  ('konni-main', 'carrot',     24000,  36, 0, 0, 0, 5, 'Kệ rau A3', true),
  ('konni-main', 'avocado',    59000,  39, 0, 0, 0, 5, 'Kệ trái cây B1', true),
  ('konni-main', 'strawberry', 89000,  42, 0, 0, 0, 5, 'Tủ trái cây B2', true),
  ('konni-main', 'orange',     45000,  45, 0, 0, 0, 5, 'Kệ trái cây B3', true),
  ('konni-main', 'salmon',    189000,  48, 0, 0, 0, 5, 'Tủ lạnh hải sản C1', true),
  ('konni-main', 'shrimp',    149000,  51, 0, 0, 0, 5, 'Tủ lạnh hải sản C2', true),
  ('konni-main', 'milk',       38000,  54, 0, 0, 0, 5, 'Tủ mát sữa D1', true),
  ('konni-main', 'eggs',       35000,  57, 0, 0, 0, 5, 'Kệ trứng D2', true),
  ('konni-main', 'bread',      65000,  60, 0, 0, 0, 5, 'Quầy bánh E1', true),
  ('konni-main', 'croissant',  29000,  63, 0, 0, 0, 5, 'Quầy bánh E2', true),
  ('konni-main', 'juice',      32000,  66, 0, 0, 0, 5, 'Tủ đồ uống F1', true),
  ('konni-main', 'apple',      69000,  69, 0, 0, 0, 5, 'Tủ trái cây B4', true)
ON CONFLICT (branch_id, product_id) DO UPDATE SET
  regular_price_vnd = EXCLUDED.regular_price_vnd,
  is_selling = true;

INSERT INTO public.promotions (
  code, title, description, promo_type, percent_off, fixed_amount_vnd,
  min_subtotal_vnd, max_discount_vnd, stackable_with_freeship, stackable_with_points, active
) VALUES
  ('VUON10', 'Giảm 10% cho giỏ từ 150.000đ', 'Mã ưu đãi mở bán trên Mini App', 'percent', 10, 0, 150000, 50000, true, true, true)
ON CONFLICT (code) DO UPDATE SET
  title = EXCLUDED.title,
  percent_off = EXCLUDED.percent_off,
  min_subtotal_vnd = EXCLUDED.min_subtotal_vnd,
  max_discount_vnd = EXCLUDED.max_discount_vnd,
  active = true;
