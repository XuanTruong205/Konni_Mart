import {randomUUID} from 'node:crypto';
import {withTransaction} from './db.mjs';
import {DomainError} from './stock-ledger.mjs';
import {normalizeProfile,publicProduct,cmsIssues} from './catalog-profile.mjs';

const roles=['branch_manager','content_editor','warehouse'];
function branch(req) {if(req.branchId==='all')throw new DomainError('SELECT_BRANCH','Chọn một chi nhánh để thao tác.',400);}
function reason(body) {if(!body||Array.isArray(body)||typeof body!=='object')throw new DomainError('INVALID_REQUEST','Nội dung yêu cầu không hợp lệ.',400);if(typeof body.reason!=='string'||!body.reason.trim()||body.reason.length>500)throw new DomainError('REASON_REQUIRED','Nhập lý do thay đổi.',400);return body.reason.trim();}
function version(current,expected) {
 if(expected==null||!/^\d+$/.test(String(expected))||String(current)!==String(expected))throw new DomainError('VERSION_CONFLICT','Dữ liệu đã thay đổi. Hãy tải lại.',409,{currentVersion:String(current)});
}
export async function assertCatalogScope(db,req,productIds) {
 if(req.staff.is_owner)return;
 const {rows}=await db.query('SELECT DISTINCT branch_id FROM public.branch_products WHERE product_id=ANY($1::text[])',[productIds]);
 if(rows.some(row=>!req.staff.roles.some(r=>r.branch_id===row.branch_id&&roles.includes(r.role))))throw new DomainError('GLOBAL_PRODUCT_PERMISSION_REQUIRED','Hồ sơ dùng chung ở chi nhánh ngoài quyền của bạn; cần chủ cửa hàng cập nhật.',403);
}
async function contentBase(db,id) { return await currentCms(db,id) ?? (await db.query("SELECT * FROM public.cms_revisions WHERE branch_id IS NULL AND status='published' ORDER BY published_at DESC,id DESC LIMIT 1")).rows[0] ?? null; }
async function lockBranch(db,id) {const r=await db.query('SELECT id FROM public.branches WHERE id=$1 FOR UPDATE',[id]);if(!r.rowCount)throw new DomainError('BRANCH_NOT_FOUND','Không tìm thấy chi nhánh.',404);}
async function currentCms(db,id) {return (await db.query("SELECT * FROM public.cms_revisions WHERE branch_id=$1 AND status='published' ORDER BY published_at DESC,id DESC LIMIT 1",[id])).rows[0]??null;}
async function publish(db,req,audit,content,title,sourceId,expected) {
 const before=await currentCms(db,req.branchId);
 if(expected!==undefined&&String(before?.id??'')!==String(expected??''))throw new DomainError('VERSION_CONFLICT','Nội dung đã được xuất bản bởi người khác. Hãy tải lại.',409,{currentPublishedId:before?.id??null});
 const issues=await cmsIssues(db,req.branchId,content);
 if(issues.length)throw new DomainError('INVALID_CMS_REFERENCES','Nội dung hoặc liên kết CMS chưa hợp lệ.',400,{issues});
 await db.query("UPDATE public.cms_revisions SET status='archived',version=version+1 WHERE branch_id=$1 AND status='published'",[req.branchId]);
 const {rows:[after]}=await db.query("INSERT INTO public.cms_revisions(branch_id,status,title_note,content_json,rolled_back_from_id,created_by,published_by,published_at) VALUES($1,'published',$2,$3::jsonb,$4,$5,$5,now()) RETURNING *",[req.branchId,title,JSON.stringify({...content,updatedAt:new Date().toISOString()}),sourceId,req.staff.id]);
 await audit(db,req.staff,sourceId?'cms.rollback':'cms.publish','cms_revision',String(after.id),title,before,after,req.branchId);
 return after;
}

export function mountCatalogProfiles(router,pool,requireBranch,handler,audit) {
 router.post('/catalog/groups/upsert',requireBranch(roles),handler(async(req,res)=>{
  branch(req);const why=reason(req.body);const name=String(req.body.name??'').trim();const category=String(req.body.categoryId??'').trim();
  if(!name||name.length>160||!category)throw new DomainError('INVALID_GROUP','Nhập tên nhóm và danh mục.',400);
  const result=await withTransaction(pool,async db=>{
   if(!(await db.query('SELECT id FROM public.categories WHERE id=$1',[category])).rowCount)throw new DomainError('CATEGORY_NOT_FOUND','Danh mục không tồn tại.',404);
   const id=req.body.id?String(req.body.id):'group-'+randomUUID();
   if(!/^[A-Za-z0-9][A-Za-z0-9_-]{1,99}$/.test(id))throw new DomainError('INVALID_GROUP','Mã nhóm không hợp lệ.',400);
   const before=(await db.query('SELECT * FROM public.product_groups WHERE id=$1 FOR UPDATE',[id])).rows[0];
   if(before){version(before.version,req.body.expectedVersion);const products=await db.query('SELECT id,category_id FROM public.products WHERE product_group_id=$1',[id]);await assertCatalogScope(db,req,products.rows.map(p=>p.id));if(products.rows.some(p=>p.category_id!==category))throw new DomainError('GROUP_CATEGORY_CONFLICT','Nhóm và SKU phải cùng danh mục.',409);}
   const values=[id,category,name,String(req.body.brand??'').slice(0,120),String(req.body.description??'').slice(0,4000)];
   let after;
   try { after=(await db.query(before?'UPDATE public.product_groups SET category_id=$2,name=$3,brand=$4,description=$5,version=version+1,updated_at=now() WHERE id=$1 RETURNING *':'INSERT INTO public.product_groups(id,category_id,name,brand,description) VALUES($1,$2,$3,$4,$5) RETURNING *',values)).rows[0]; }
   catch(error){if(error.code==='23505')throw new DomainError('VERSION_CONFLICT','Nhóm vừa được tạo bởi người khác. Hãy tải lại.',409);throw error;}
   await audit(db,req.staff,'product_group.save','product_group',id,why,before??null,after,req.branchId);return after;
  });res.json(result);
 }));
 router.post('/catalog/products/:id/metadata',requireBranch(roles),handler(async(req,res)=>{
  if(['regularPriceVnd','initialStock','stockDelta','promoPriceVnd'].some(key=>Object.hasOwn(req.body??{},key)))throw new DomainError('PROFILE_PRICE_STOCK_SEPARATE','Giá và tồn cần cập nhật qua chức năng riêng.',400);
  branch(req);const why=reason(req.body);
  const result=await withTransaction(pool,async db=>{
   const {rows:[before]}=await db.query('SELECT p.* FROM public.products p WHERE p.id=$1 AND EXISTS(SELECT 1 FROM public.branch_products bp WHERE bp.product_id=p.id AND bp.branch_id=$2) FOR UPDATE',[req.params.id,req.branchId]);
   if(!before)throw new DomainError('PRODUCT_NOT_FOUND','SKU không thuộc chi nhánh.',404);
   await assertCatalogScope(db,req,[before.id]);version(before.price_version,req.body.expectedVersion);
   const p=normalizeProfile(req.body,before);
   if(p.product_group_id){const g=(await db.query('SELECT category_id FROM public.product_groups WHERE id=$1 FOR SHARE',[p.product_group_id])).rows[0];if(!g||g.category_id!==before.category_id)throw new DomainError('GROUP_CATEGORY_CONFLICT','Nhóm không tồn tại hoặc khác danh mục SKU.',409);}
   let after;
   try {after=(await db.query('UPDATE public.products SET product_group_id=$2,variant_label=$3,variant_attributes=$4::jsonb,target_market=$5,import_channel=$6,gallery_urls=$7::text[],image_url=$8,substitution_policy=$9,brand=$10,origin=$11,unit_label=$12,barcode=$13,price_version=price_version+1,updated_at=now() WHERE id=$1 RETURNING *',[before.id,p.product_group_id,p.variant_label,JSON.stringify(p.variant_attributes),p.target_market,p.import_channel,p.gallery_urls,p.image_url,p.substitution_policy,p.brand,p.origin,p.unit_label,p.barcode||null])).rows[0];}
   catch(error){if(error.code==='23505')throw new DomainError('DUPLICATE_VARIANT_OR_BARCODE','Nhãn quy cách trong nhóm hoặc mã vạch đã được sử dụng.',409);throw error;}
   await audit(db,req.staff,'product.profile_update','product',before.id,why,before,after,req.branchId);
   return publicProduct(after);
  });res.json(result);
 }));
 router.get('/cms/revisions/:id',requireBranch(['branch_manager','content_editor']),handler(async(req,res)=>{
  branch(req);const row=(await pool.query('SELECT * FROM public.cms_revisions WHERE id::text=$1 AND branch_id=$2',[req.params.id,req.branchId])).rows[0];
  if(!row)throw new DomainError('CMS_NOT_FOUND','Không tìm thấy phiên bản CMS tại chi nhánh.',404);res.json(row);
 }));
 router.post('/cms/drafts',requireBranch(['branch_manager','content_editor']),handler(async(req,res)=>{
  branch(req);const why=reason(req.body);
  const result=await withTransaction(pool,async db=>{
   await lockBranch(db,req.branchId);const current=await contentBase(db,req.branchId);
   const content={...(current?.content_json??{}),...(req.body.contentJson??{})};
   if(req.body.contentJson!==undefined&&(!req.body.contentJson||Array.isArray(req.body.contentJson)||typeof req.body.contentJson!=='object'))throw new DomainError('INVALID_CMS','Nội dung CMS phải là object.',400);
   const title=String(req.body.titleNote??why).slice(0,250);
   const {rows:[row]}=await db.query("INSERT INTO public.cms_revisions(branch_id,status,title_note,content_json,created_by) VALUES($1,'draft',$2,$3::jsonb,$4) RETURNING *",[req.branchId,title,JSON.stringify(content),req.staff.id]);
   await audit(db,req.staff,'cms.draft_create','cms_revision',String(row.id),why,null,row,req.branchId);
   return {...row,issues:await cmsIssues(db,req.branchId,content),basePublishedId:current?.branch_id===req.branchId?current.id:null};
  });res.status(201).json(result);
 }));
 router.post('/cms/revisions/:id/save',requireBranch(['branch_manager','content_editor']),handler(async(req,res)=>{
  branch(req);const why=reason(req.body);
  const result=await withTransaction(pool,async db=>{
   const before=(await db.query("SELECT * FROM public.cms_revisions WHERE id::text=$1 AND branch_id=$2 AND status='draft' FOR UPDATE",[req.params.id,req.branchId])).rows[0];
   if(!before)throw new DomainError('CMS_DRAFT_NOT_FOUND','Chỉ được sửa bản nháp tại chi nhánh.',404);version(before.version,req.body.expectedVersion);
   if(!req.body.contentJson||Array.isArray(req.body.contentJson)||typeof req.body.contentJson!=='object')throw new DomainError('INVALID_CMS','Nội dung CMS phải là object.',400);
   const content={...before.content_json,...req.body.contentJson};
   const row=(await db.query('UPDATE public.cms_revisions SET content_json=$2::jsonb,title_note=$3,version=version+1 WHERE id=$1 RETURNING *',[before.id,JSON.stringify(content),String(req.body.titleNote??before.title_note).slice(0,250)])).rows[0];
   await audit(db,req.staff,'cms.draft_save','cms_revision',String(row.id),why,before,row,req.branchId);return {...row,issues:await cmsIssues(db,req.branchId,content)};
  });res.json(result);
 }));
 for(const action of ['publish','rollback'])router.post('/cms/revisions/:id/'+action,requireBranch(['branch_manager','content_editor']),handler(async(req,res)=>{
  branch(req);const why=reason(req.body);
  if(!Object.hasOwn(req.body,'expectedPublishedId'))throw new DomainError('CMS_BASE_REQUIRED','Tải phiên bản đang xuất bản trước khi tiếp tục.',400);
  const result=await withTransaction(pool,async db=>{
   await lockBranch(db,req.branchId);
   const source=(await db.query('SELECT * FROM public.cms_revisions WHERE id::text=$1 AND branch_id=$2 FOR UPDATE',[req.params.id,req.branchId])).rows[0];
   if(!source)throw new DomainError('CMS_NOT_FOUND','Phiên bản không thuộc chi nhánh.',404);
   if(action==='publish'&&source.status!=='draft')throw new DomainError('CMS_NOT_DRAFT','Chỉ xuất bản từ bản nháp.',409);
   if(action==='rollback'&&source.status!=='archived')throw new DomainError('CMS_NOT_ARCHIVED','Chỉ quay lại một bản đã lưu trữ.',409);
   version(source.version,req.body.expectedVersion);
   const row=await publish(db,req,audit,source.content_json,why,action==='rollback'?source.id:null,req.body.expectedPublishedId);
   if(action==='publish')await db.query("UPDATE public.cms_revisions SET status='archived',version=version+1 WHERE id=$1",[source.id]);
   return row;
  });res.status(201).json(result);
 }));
 // Backward-compatible Admin form: patch existing content, never replace all blocks.
 router.post('/cms/publish',requireBranch(['branch_manager','content_editor']),handler(async(req,res)=>{
  branch(req);const title=String(req.body?.titleNote??'').trim();if(!title)throw new DomainError('INVALID_CMS','Nhập ghi chú phiên bản.',400);
  const result=await withTransaction(pool,async db=>{
   await lockBranch(db,req.branchId);const current=await contentBase(db,req.branchId);const content={...(current?.content_json??{})};
   for(const key of ['announcement','heroTitle'])if(Object.hasOwn(req.body,key)){if(typeof req.body[key]!=='string')throw new DomainError('INVALID_CMS','Nội dung phải là chữ.',400);content[key]=req.body[key].trim();}
   return publish(db,req,audit,content,title,null,req.body.expectedPublishedId);
  });res.status(201).json(result);
 }));
}
