import { createPool } from '../server/db.mjs';
const pool=createPool();let db;
try{
 db=await pool.connect();await db.query('BEGIN');
 await db.query("SET LOCAL statement_timeout='20s'");
 await db.query("SELECT id FROM public.branches WHERE id='konni-main' FOR UPDATE");
 const {rows:[current]}=await db.query("SELECT id,content_json FROM public.cms_revisions WHERE branch_id='konni-main' AND status='published' FOR UPDATE");
 if(!current)throw new Error('Branch CMS missing');
 const content=structuredClone(current.content_json);
 content.storeName='KONNI MART';
 const clean=value=>typeof value==='string'?value.replaceAll('KONNI MART Cam Ranh','KONNI MART'):value;
 content.heroSubtitle=clean(content.heroSubtitle);
 content.banners=(content.banners||[]).map(b=>({...b,title:clean(b.title)}));
 if(JSON.stringify(content)===JSON.stringify(current.content_json)){
  await db.query('ROLLBACK');console.log('Brand name already updated');
 }else{
  content.updatedAt=new Date().toISOString();
  await db.query("UPDATE public.cms_revisions SET status='archived' WHERE id=$1",[current.id]);
  const {rows:[row]}=await db.query("INSERT INTO public.cms_revisions(branch_id,status,title_note,content_json,published_at) VALUES('konni-main','published','Rút gọn tên hiển thị thành KONNI MART',$1::jsonb,now()) RETURNING id",[JSON.stringify(content)]);
  await db.query("INSERT INTO public.audit_logs(actor_label,branch_id,action,target_type,target_id,reason,before_state,after_state) VALUES('codex:cms-refinement','konni-main','cms.refine_brand_name','cms_revision',$1,'Người dùng yêu cầu bỏ Cam Ranh trong tên hiển thị',$2::jsonb,$3::jsonb)",[String(row.id),JSON.stringify({revision:current.id,storeName:current.content_json.storeName}),JSON.stringify({revision:row.id,storeName:content.storeName})]);
  await db.query('COMMIT');console.log(JSON.stringify({cmsRevision:row.id,storeName:content.storeName}));
 }
}catch(error){if(db)await db.query('ROLLBACK').catch(()=>{});console.error('CMS_NAME_UPDATE_FAILED',error.code||error.name);process.exitCode=1;}
finally{db?.release();await pool.end();}
