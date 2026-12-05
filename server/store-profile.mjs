import { DomainError } from './stock-ledger.mjs';

export const profileVersion = 'cam-ranh-brand-2026-12-05-v1';
export const storeCategories = [
  ['baby-diapers', 'Bỉm & tã', 'Chọn đúng loại, size và số miếng'],
  ['baby-formula', 'Sữa & dinh dưỡng', 'Xem rõ giai đoạn và quy cách theo nhãn'],
  ['baby-food', 'Ăn dặm & đồ dùng ăn', 'Sản phẩm và dụng cụ ăn dặm'],
  ['baby-bottles', 'Bình sữa & phụ kiện', 'Bình sữa, núm ti và phụ kiện'],
  ['baby-care', 'Vệ sinh & chăm bé', 'Đồ dùng chăm sóc hằng ngày'],
  ['mom-baby', 'Mẹ & đồ đi sinh', 'Đồ dùng cho mẹ và chuẩn bị đón bé'],
  ['jp-grocery', 'Thực phẩm Nhật', 'Xem rõ nguồn gốc và quy cách'],
  ['household', 'Nhà cửa & tiêu dùng', 'Tiện ích cho gia đình'],
];

// Explicit identity pairs from migrations 002/003, never a category-wide delete.
export const sampleSkus = [
  ['apple', 'KM-SF-APPLE'], ['avocado', 'KM-SF-AVOCADO'],
  ['bread', 'KM-SF-BREAD'], ['broccoli', 'KM-SF-BROCCOLI'],
  ['carrot', 'KM-SF-CARROT'], ['croissant', 'KM-SF-CROISSANT'],
  ['eggs', 'KM-SF-EGGS'], ['juice', 'KM-SF-JUICE'],
  ['milk', 'KM-SF-MILK'], ['orange', 'KM-SF-ORANGE'],
  ['salmon', 'KM-SF-SALMON'], ['shrimp', 'KM-SF-SHRIMP'],
  ['strawberry', 'KM-SF-STRAWBERRY'], ['tomato', 'KM-SF-TOMATO'],
  ['sku-ca-rot-1kg', 'KM-VEG-002'], ['sku-ca-rot-500g', 'KM-VEG-001'],
  ['sku-cam-sanh-kg', 'KM-FRU-001'], ['sku-sua-bot-meiji-0-1', 'KM-BAB-001'],
  ['sku-sua-meiji-1l', 'KM-DAI-001'],
];

export function brandContent(image) {
  const url = new URL(image);
  if (url.protocol !== 'https:') throw new Error('An HTTPS storefront photo is required');
  return {
    storeName: 'KONNI MART',
    announcement: 'Hàng Nhật cho mẹ, bé và gia đình. Liên hệ cửa hàng khi cần hỗ trợ chọn sản phẩm.',
    heroEyebrow: 'Hàng nội địa Nhật · Mẹ & Bé',
    heroTitle: 'Hàng Nhật cho mẹ, bé và gia đình',
    heroSubtitle: 'Xem rõ thông tin, chọn đúng quy cách và mua lại thuận tiện tại KONNI MART.',
    banners: [{ id: 'cam-ranh-store', title: 'Khám phá KONNI MART', image: url.href, target: 'all', active: true }],
    blocks: ['hero','categories','featured','sale','benefits'].map((id,order)=>({id,order,visible:id!=='sale'})),
    featuredProductIds: [],
    deliveryPolicyNote: 'Vùng giao, phí giao và ngưỡng miễn phí theo cấu hình hiện hành của cửa hàng. Tổng tiền được xác nhận trước khi đặt đơn.',
    privacyPolicyNote: 'Thông tin người nhận được sử dụng để xử lý đơn hàng và hỗ trợ sau mua.',
    updatedAt: new Date().toISOString(),
  };
}

// Caller owns BEGIN/COMMIT or ROLLBACK; safe for a preview using a real PG transaction.
export async function applyCamRanhProfile(db, { branchId = 'konni-main', image }) {
  await db.query('SELECT pg_advisory_xact_lock(hashtext($1))', ['store-profile:' + branchId]);
  const { rows: [branch] } = await db.query('SELECT * FROM public.branches WHERE id=$1 FOR UPDATE', [branchId]);
  if (!branch || !/cam ranh/i.test(branch.name + ' ' + branch.address)) {
    throw new DomainError('PROFILE_BRANCH_MISMATCH', 'Chỉ áp dụng gói thương hiệu cho chi nhánh Cam Ranh đã xác nhận.', 409);
  }
  const { rowCount: already } = await db.query(
    "SELECT 1 FROM public.audit_logs WHERE branch_id=$1 AND action='storefront.brand_alignment' AND after_state->>'profileVersion'=$2 LIMIT 1",
    [branchId, profileVersion]);
  if (already) return { status: 'already_applied', branchId, profileVersion };

  const ids = sampleSkus.map(([id])=>id);
  const { rows: samples } = await db.query('SELECT id,sku_code FROM public.products WHERE id=ANY($1::text[]) ORDER BY id FOR UPDATE', [ids]);
  const expected = new Map(sampleSkus);
  if (samples.some(p=>expected.get(p.id)!==p.sku_code)) {
    throw new DomainError('SAMPLE_IDENTITY_CHANGED', 'SKU mẫu đã thay đổi; cần kiểm tra thủ công trước khi dọn.', 409);
  }
  const { rows: beforeStock } = await db.query('SELECT * FROM public.branch_products WHERE branch_id=$1 AND product_id=ANY($2::text[]) ORDER BY product_id FOR UPDATE', [branchId,ids]);
  const { rows: beforeZones } = await db.query('SELECT * FROM public.delivery_zones WHERE branch_id=$1 ORDER BY id FOR UPDATE', [branchId]);
  const { rows: [previousCms] } = await db.query("SELECT id,content_json FROM public.cms_revisions WHERE status='published' AND (branch_id=$1 OR branch_id IS NULL) ORDER BY (branch_id IS NOT NULL) DESC LIMIT 1", [branchId]);

  await db.query('UPDATE public.branch_products SET is_selling=false,updated_at=now() WHERE branch_id=$1 AND product_id=ANY($2::text[])', [branchId,ids]);
  await db.query(`UPDATE public.products p SET active=false,updated_at=now()
    WHERE p.id=ANY($1::text[]) AND NOT EXISTS (
      SELECT 1 FROM public.branch_products bp WHERE bp.product_id=p.id AND bp.is_selling)`, [ids]);
  const legacyCategories = ['fresh-produce','dairy-eggs','vegetables','fruits','seafood','dairy','bakery','drinks'];
  await db.query(`UPDATE public.categories c SET active=false,updated_at=now()
    WHERE c.id=ANY($1::text[]) AND NOT EXISTS (SELECT 1 FROM public.products p WHERE p.category_id=c.id AND p.active)`, [legacyCategories]);
  for (const [index, [id,name,subtitle]] of storeCategories.entries()) {
    const { rows: [current] } = await db.query('SELECT id,name FROM public.categories WHERE id=$1', [id]);
    // Existing mom-baby / jp-grocery are seed categories. Never repurpose another category ID silently.
    if (current && !['mom-baby','jp-grocery'].includes(id) && current.name !== name) {
      throw new DomainError('CATEGORY_IDENTITY_CHANGED', 'Mã danh mục đã được sử dụng cho nội dung khác.', 409);
    }
    await db.query(`INSERT INTO public.categories(id,name,subtitle,image_url,fresh_claim_window_hours,sort_order,active)
      VALUES($1,$2,$3,'',72,$4,true) ON CONFLICT(id) DO UPDATE
      SET name=EXCLUDED.name,subtitle=EXCLUDED.subtitle,image_url='',sort_order=EXCLUDED.sort_order,active=true,updated_at=now()`, [id,name,subtitle,index+1]);
  }
  // Preserve live Cam Ranh zones and all configured fees; retire only old pilot Q7 zones.
  await db.query("UPDATE public.delivery_zones SET active=false,updated_at=now() WHERE branch_id=$1 AND code=ANY($2::text[])", [branchId,['q7-tan-phong','q7-tan-phu','q7-tan-hung']]);
  await db.query(`UPDATE public.branches SET code=CASE WHEN code='KM-Q7-01' THEN 'KM-CR-01' ELSE code END,
    lat=CASE WHEN lat=10.724800 AND lng=106.711600 THEN NULL ELSE lat END,
    lng=CASE WHEN lat=10.724800 AND lng=106.711600 THEN NULL ELSE lng END,updated_at=now() WHERE id=$1`, [branchId]);
  const content = brandContent(image);
  await db.query("UPDATE public.cms_revisions SET status='archived' WHERE branch_id=$1 AND status='published'", [branchId]);
  const { rows: [cms] } = await db.query(`INSERT INTO public.cms_revisions(branch_id,status,title_note,content_json,published_at)
    VALUES($1,'published',$2,$3::jsonb,now()) RETURNING id`, [branchId,'Đồng bộ thương hiệu Cam Ranh — gỡ danh mục mẫu',JSON.stringify(content)]);

  const { rows: afterStock } = await db.query('SELECT * FROM public.branch_products WHERE branch_id=$1 AND product_id=ANY($2::text[]) ORDER BY product_id', [branchId,ids]);
  const inventory = rows => rows.map(({is_selling,updated_at,...row})=>row);
  if (JSON.stringify(inventory(beforeStock))!==JSON.stringify(inventory(afterStock))) throw new Error('Inventory invariant failed');
  const result = { status:'applied',branchId,profileVersion,archivedSampleCount:samples.length,categories:storeCategories.length,cmsRevision:cms.id,previousCmsRevision:previousCms?.id ?? null };
  await db.query(`INSERT INTO public.audit_logs(actor_label,branch_id,action,target_type,target_id,reason,before_state,after_state)
    VALUES('codex:storefront-alignment',$1,'storefront.brand_alignment','branch',$1,$2,$3::jsonb,$4::jsonb)`,
    [branchId,'Người dùng yêu cầu gỡ hàng mẫu và đồng bộ hàng Nhật, mẹ & bé tại Cam Ranh',
    JSON.stringify({branch,selling:beforeStock.map(p=>({productId:p.product_id,isSelling:p.is_selling})),zones:beforeZones,cmsRevision:previousCms?.id}),JSON.stringify(result)]);
  return result;
}
