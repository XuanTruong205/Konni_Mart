import {DomainError} from './stock-ledger.mjs';

export function imageReference(value) {
  return typeof value==='string' && value.length<=400000 &&
    (/^https?:\/\/[^\s]+$/i.test(value) || /^\/(?!\/)[^\s]*$/.test(value) || /^data:image\/(png|jpe?g|webp|gif);base64,[A-Za-z0-9+/=]+$/i.test(value));
}
export function purchaseEligibility(p) {
  const reasons=[];
  for(const [field,code] of [['id','ID_REQUIRED'],['sku_code','SKU_REQUIRED'],['name','NAME_REQUIRED'],['category_id','CATEGORY_REQUIRED'],['unit_label','UNIT_REQUIRED']])
    if(typeof p[field]!=='string'||!p[field].trim())reasons.push(code);
  const price=p.price_vnd??p.unit_price_vnd??p.base_price_vnd;
  if(!Number.isSafeInteger(price)||price<0)reasons.push('INVALID_PRICE');
  if(p.product_group_id&&!String(p.variant_label??'').trim())reasons.push('VARIANT_LABEL_REQUIRED');
  if(p.product_group_id&&(!p.substitution_policy||p.substitution_policy==='standard'))reasons.push('SUBSTITUTION_REVIEW_REQUIRED');
  return {allowed:reasons.length===0,reasons};
}
export function productUnit(row) {
 const label=String(row.variant_label??'').trim(),unit=String(row.unit_label??'').trim();
 if(!label)return unit;
 if(!unit||label===unit||label.endsWith(' · '+unit))return label;
 return label+' · '+unit;
}
export function publicProduct(row) {
  const gallery=[...new Set([row.image_url,...(Array.isArray(row.gallery_urls)?row.gallery_urls:[])].filter(imageReference))].slice(0,9);
  return {...row,image_url:imageReference(row.image_url)?row.image_url:'',display_unit:productUnit(row),rating_avg:row.rating_count>0?Number(row.rating_avg):null,gallery_urls:gallery,variant_attributes:row.variant_attributes??{},
    variant_label:row.variant_label??'',target_market:row.target_market??'',import_channel:row.import_channel??'',
    metadataVersion:String(row.price_version??1),purchaseEligibility:purchaseEligibility(row)};
}
function text(value,name,max=120) {
  if(typeof value!=='string'||value.length>max)throw new DomainError('INVALID_PRODUCT_PROFILE','Kiểm tra thông tin sản phẩm.',400,{field:name});
  return value.trim();
}
export function normalizeProfile(body,current) {
  const profile={};
  for(const [key,col,max] of [['variantLabel','variant_label',120],['targetMarket','target_market',120],['importChannel','import_channel',160],['brand','brand',120],['origin','origin',120],['unit','unit_label',120],['barcode','barcode',64]])
    profile[col]=body[key]===undefined?current[col]??'':text(body[key],key,max);
  const group=body.productGroupId===undefined?current.product_group_id:body.productGroupId;
  profile.product_group_id=group==null||group===''?null:text(group,'productGroupId',100);
  const attributes=body.variantAttributes===undefined?current.variant_attributes??{}:body.variantAttributes;
  if(!attributes||Array.isArray(attributes)||typeof attributes!=='object'||Object.keys(attributes).length>8)
    throw new DomainError('INVALID_PRODUCT_PROFILE','Thuộc tính quy cách không hợp lệ.',400,{field:'variantAttributes'});
  profile.variant_attributes={};
  for(const [key,value] of Object.entries(attributes)) {
    if(!/^[a-z][a-zA-Z0-9_]{0,39}$/.test(key))throw new DomainError('INVALID_PRODUCT_PROFILE','Tên thuộc tính không hợp lệ.',400);
    profile.variant_attributes[key]=text(value,'variantAttributes.'+key,80);
  }
  const images=body.gallery===undefined?current.gallery_urls??[]:body.gallery;
  if(!Array.isArray(images)||images.length>8||images.some(image=>!imageReference(image)))
    throw new DomainError('INVALID_IMAGE_URL','Thư viện ảnh chỉ nhận tối đa 8 ảnh hợp lệ.',400);
  profile.gallery_urls=[...new Set(images)];
  profile.image_url=body.image===undefined?current.image_url:text(body.image,'image',400000);
  if(profile.image_url&&!imageReference(profile.image_url))throw new DomainError('INVALID_IMAGE_URL','Ảnh chính không hợp lệ.',400);
  profile.substitution_policy=body.substitutionPolicy??current.substitution_policy;
  if(!['standard','explicit_customer_approval_only','no_substitution'].includes(profile.substitution_policy))throw new DomainError('INVALID_PRODUCT_PROFILE','Quy tắc thay sản phẩm không hợp lệ.',400);
  if(profile.product_group_id&&profile.substitution_policy==='standard')throw new DomainError('VARIANT_SUBSTITUTION_UNSAFE','Sản phẩm có quy cách riêng phải yêu cầu xác nhận hoặc không thay thế.',400);
  return profile;
}

export async function cmsIssues(db,branchId,content) {
  const issues=[];
  if(!content||typeof content!=='object'||Array.isArray(content))return [{field:'contentJson',code:'OBJECT_REQUIRED'}];
  for(const key of ['storeName','announcement','heroTitle','heroSubtitle','heroEyebrow','privacyPolicyNote','deliveryPolicyNote'])
    if(content[key]!==undefined&&(typeof content[key]!=='string'||content[key].length>4000))issues.push({field:key,code:'INVALID_TEXT'});
  const [{rows:categories},{rows:products}]=await Promise.all([
    db.query('SELECT id FROM public.categories WHERE active=true'),
    db.query('SELECT p.*, COALESCE(bp.promo_price_vnd,bp.regular_price_vnd,p.base_price_vnd) AS price_vnd FROM public.products p JOIN public.branch_products bp ON bp.product_id=p.id AND bp.branch_id=$1 WHERE p.active=true AND bp.is_selling=true',[branchId]),
  ]);
  const categoryIds=new Set(categories.map(c=>c.id)), productIds=new Set(products.filter(p=>purchaseEligibility(p).allowed).map(p=>p.id));
  if(content.featuredProductIds!==undefined) {
    if(!Array.isArray(content.featuredProductIds)||content.featuredProductIds.length>50)issues.push({field:'featuredProductIds',code:'INVALID_LIST'});
    else for(const id of content.featuredProductIds)if(typeof id!=='string'||!productIds.has(id))issues.push({field:'featuredProductIds',code:'PRODUCT_NOT_AVAILABLE',id});
  }
  if(content.banners!==undefined) {
    if(!Array.isArray(content.banners)||content.banners.length>12)issues.push({field:'banners',code:'INVALID_LIST'});
    else for(const [index,banner] of content.banners.entries()) {
      if(!banner||typeof banner!=='object'||typeof banner.id!=='string'||typeof banner.title!=='string'||!imageReference(banner.image)) {issues.push({field:'banners.'+index,code:'INVALID_BANNER'});continue;}
      if(banner.active===false)continue;
      const target=banner.target??'all';
      if(!['all','catalog','sale',''].includes(target)&&!categoryIds.has(target)&&!(typeof target==='string'&&target.startsWith('product:')&&productIds.has(target.slice(8))))issues.push({field:'banners.'+index,code:'INVALID_TARGET'});
    }
  }
  if(content.blocks!==undefined) {
    if(!Array.isArray(content.blocks)||content.blocks.length>12)issues.push({field:'blocks',code:'INVALID_LIST'});
    else {
      const seen=new Set();
      for(const block of content.blocks) {
        if(!block||!['hero','categories','featured','sale','benefits'].includes(block.id)||seen.has(block.id)||!Number.isInteger(block.order)||typeof block.visible!=='boolean')issues.push({field:'blocks',code:'INVALID_BLOCK'});
        if(block)seen.add(block.id);
      }
    }
  }
  return issues;
}
export function publicCms(content,products,categories) {
  if(!content||typeof content!=='object'||Array.isArray(content))return {};
  const ids=new Set(products.map(p=>p.id)),cats=new Set(categories.map(c=>c.id));
  const safe={...content};
  if(Array.isArray(safe.featuredProductIds))safe.featuredProductIds=safe.featuredProductIds.filter(id=>ids.has(id));
  if(Array.isArray(safe.banners))safe.banners=safe.banners.filter(b=>{
    const target=b?.target??'all';return b&&imageReference(b.image)&&(['all','catalog','sale',''].includes(target)||cats.has(target)||(typeof target==='string'&&target.startsWith('product:')&&ids.has(target.slice(8))));
  });
  return safe;
}
