import {DomainError} from './stock-ledger.mjs';
import {publicProduct} from './catalog-profile.mjs';

// Both entry points deliberately share predicates and ordering. strpos treats
// percent/underscore literally, unlike LIKE, and each word must match.
export function mountDiscovery(app,pool) {
 const handler=suggest=>async(req,res,next)=>{
  res.set('Cache-Control','no-store');
  try {
   const raw=req.query.q??'';
   if(typeof raw!=='string'||raw.length>120)throw new DomainError('INVALID_SEARCH','Từ khóa tối đa 120 ký tự.',400);
   const q=raw.trim().replace(/\s+/g,' ');
   const pageNumber=(value,fallback,max)=>{
    if(value===undefined)return fallback;
    if(typeof value!=='string'||!/^\d+$/.test(value)||Number(value)>max)throw new DomainError('INVALID_SEARCH','Phân trang không hợp lệ.',400);
    return Number(value);
   };
   const limit=suggest?5:pageNumber(req.query.limit,20,30);
   const offset=suggest?0:pageNumber(req.query.offset,0,Number.MAX_SAFE_INTEGER-30);
   if(!limit)throw new DomainError('INVALID_SEARCH','Số kết quả phải lớn hơn 0.',400);
   if(req.query.branch_id!==undefined&&(typeof req.query.branch_id!=='string'||!req.query.branch_id||req.query.branch_id.length>100))throw new DomainError('INVALID_SEARCH','Chi nhánh không hợp lệ.',400);
   const branches=req.query.branch_id
    ?await pool.query('SELECT id FROM public.branches WHERE id=$1 AND active=true',[req.query.branch_id])
    :await pool.query('SELECT id FROM public.branches WHERE is_default=true AND active=true ORDER BY id LIMIT 1');
   if(!branches.rowCount)throw new DomainError('BRANCH_NOT_FOUND','Không tìm thấy chi nhánh phục vụ.',404);
   const branchId=branches.rows[0].id;
   if(!q)return res.json({items:[],branchId,hasMore:false,nextOffset:null});
   const result=await pool.query(`SELECT
    p.id,p.product_group_id,p.sku_code,p.barcode,p.original_import_name,p.search_synonyms,
    p.category_id,p.name,p.brand,p.origin,p.image_url,p.unit_label,p.sale_mode,
    p.variant_label,p.variant_attributes,p.target_market,p.import_channel,p.gallery_urls,p.price_version,p.substitution_policy,
    p.price_per_kg_vnd,p.estimated_weight_grams,p.compare_at_price_vnd,p.description,p.storage_mode,
    COALESCE(bp.promo_price_vnd,bp.regular_price_vnd,p.base_price_vnd) AS price_vnd,
    bp.online_available_qty AS stock
    FROM public.products p JOIN public.branch_products bp ON bp.product_id=p.id AND bp.branch_id=$1
    WHERE p.active=true AND bp.is_selling=true AND NOT EXISTS (
     SELECT 1 FROM regexp_split_to_table(public.konni_normalize_vi($2), E'\\\\s+') AS terms(term)
     WHERE strpos(public.konni_normalize_vi(concat_ws(' ',p.name,p.original_import_name,p.brand,p.origin,
       p.unit_label,p.sku_code,p.barcode,p.variant_label,array_to_string(p.search_synonyms,' '),
       (SELECT string_agg(a.key||' '||a.value,' ') FROM jsonb_each_text(p.variant_attributes) AS a))),terms.term)=0
    ) ORDER BY (bp.online_available_qty>0) DESC,p.name ASC,p.id ASC LIMIT $3 OFFSET $4`,[branchId,q,limit+1,offset]);
   const hasMore=result.rows.length>limit;
   res.json({items:result.rows.slice(0,limit).map(publicProduct),branchId,hasMore,nextOffset:hasMore?offset+limit:null});
  }catch(error){next(error);}
 };
 app.get('/api/v1/products/suggest',handler(true));
 app.get('/api/v1/products/search',handler(false));
}
