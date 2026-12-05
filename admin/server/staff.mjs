import { mountOverview } from './overview.mjs';
import { mountLists } from './admin-lists.mjs';
import { mountAdminOps } from './admin-ops.mjs';
import { mountAdminOms } from './admin-oms.mjs';
import { randomBytes, createHash, scrypt, timingSafeEqual } from 'node:crypto';
import { promisify } from 'node:util';
import { Router } from 'express';
import { withTransaction } from './db.mjs';
import { DomainError } from './stock-ledger.mjs';

const derive = promisify(scrypt);
const digest = token => createHash('sha256').update(token).digest('hex');
const denied = () => new DomainError('UNAUTHORIZED', 'Thông tin đăng nhập hoặc phiên không hợp lệ.', 401);
const forbidden = () => new DomainError('FORBIDDEN', 'Không có quyền thực hiện thao tác.', 403);
export const handler = fn => (req,res,next) => Promise.resolve(fn(req,res,next)).catch(next);

export async function audit(db, staff, action, type, id, reason, before, after, branch = null) {
  await db.query('INSERT INTO public.audit_logs(actor_staff_id,actor_label,branch_id,action,target_type,target_id,reason,before_state,after_state) VALUES($1,$2,$3,$4,$5,$6,$7,$8,$9)',
    [staff.id,staff.email,branch,action,type,id,reason,before,after]);
}

export function requireBranch(roles) {
  return handler(async (req,res,next) => {
    const branch = req.query.branch_id ?? req.body?.branch_id;
    if(typeof branch !== 'string' || !branch || (req.body?.branch_id && req.body.branch_id!==branch))
      throw new DomainError('BRANCH_REQUIRED','Chọn một phạm vi chi nhánh hợp lệ.',400);
    if(branch==='all' && !req.staff.is_owner) throw forbidden();
    if(!req.staff.is_owner && !req.staff.roles.some(r=>r.branch_id===branch && roles.includes(r.role))) throw forbidden();
    req.branchId=branch;
    next();
  });
}

export function staffRouter(pool) {
  const router=Router();
  router.use((_req,res,next)=>{res.set('Cache-Control','no-store');next();});
  router.post('/auth/login',handler(async(req,res)=>{
    const {email,password}=req.body??{};
    if(typeof email!=='string'||typeof password!=='string'||email.length>320||password.length>256) throw denied();
    const {rows:[staff]}=await pool.query('SELECT id,email,status,password_hash,session_version FROM public.staff_users WHERE email=$1',[email.trim().toLowerCase()]);
    const [,salt,hex]=(staff?.password_hash??'').split('$');
    const key=await derive(password,salt||'konni-login-dummy',64);
    if(!staff || staff.status!=='active'|| !/^[a-f0-9]{128}$/i.test(hex??'')||!timingSafeEqual(key,Buffer.from(hex,'hex')))throw denied();
    const token=randomBytes(32).toString('hex');
    const session=await withTransaction(pool,async db=>{
      const {rows:[row]}=await db.query("INSERT INTO public.staff_sessions(token_hash,staff_id,session_version,expires_at) SELECT $1,id,session_version,now()+interval '8 hours' FROM public.staff_users WHERE id=$2 AND session_version=$3 AND status='active' AND password_hash=$4 RETURNING id,expires_at",[digest(token),staff.id,staff.session_version,staff.password_hash]);
      if(!row)throw denied();
      await audit(db,staff,'staff.login','staff_session',row.id,'Đăng nhập',null,{active:true});
      return row;
    });
    res.json({token,expiresAt:session.expires_at});
  }));
  router.use(handler(async(req,res,next)=>{
    const match=/^Bearer ([a-f0-9]{64})$/.exec(req.get('Authorization')??'');
    if(!match)throw denied();
    const {rows:[staff]}=await pool.query("SELECT u.id,u.email,u.full_name,u.is_owner,u.can_search_customer_phone,s.id AS session_id FROM public.staff_sessions s JOIN public.staff_users u ON u.id=s.staff_id WHERE s.token_hash=$1 AND s.revoked_at IS NULL AND s.expires_at>now() AND u.status='active' AND s.session_version=u.session_version",[digest(match[1])]);
    if(!staff)throw denied();
    const {rows}=await pool.query('SELECT branch_id,role FROM public.staff_branch_roles WHERE staff_id=$1',[staff.id]);
    req.staff={...staff,roles:rows};next();
  }));
  router.get('/me',(req,res)=>{const {session_id,...profile}=req.staff;res.json(profile);});
  router.post('/auth/logout',handler(async(req,res)=>{
    await withTransaction(pool,async db=>{
      const result=await db.query('UPDATE public.staff_sessions SET revoked_at=now() WHERE id=$1 AND revoked_at IS NULL',[req.staff.session_id]);
      if(result.rowCount)await audit(db,req.staff,'staff.logout','staff_session',req.staff.session_id,'Đăng xuất',{active:true},{active:false});
    });res.sendStatus(204);
  }));
  router.post('/customers/search-by-phone', requireBranch(['owner','branch_manager','cskh']), handler(async (req,res) => {
    if (!req.staff.can_search_customer_phone) throw forbidden();
    const {phone, reason} = req.body;
    if (typeof phone !== 'string' || !/^\+[1-9]\d{7,14}$/.test(phone) ||
        typeof reason !== 'string' || !reason.trim() || reason.length > 250) {
      throw new DomainError('INVALID_SEARCH','Nhập số điện thoại quốc tế và lý do tra cứu.',400);
    }
    const items = await withTransaction(pool,async db => {
      const {rows} = await db.query(
        `SELECT c.id,c.full_name FROM public.customers c
         WHERE c.phone_e164=$1 AND c.phone_verified_at IS NOT NULL
         AND EXISTS (SELECT 1 FROM public.orders o WHERE o.buyer_customer_id=c.id
           AND ($2='all' OR o.branch_id=$2))`, [phone,req.branchId]);
      await audit(db,req.staff,'customer.search_by_phone','customer',rows[0]?.id ?? 'no-match',
        reason.trim(),null,{matches:rows.length},req.branchId==='all'?null:req.branchId);
      return rows;
    });
    res.json({items});
  }));
  router.post('/orders/:id/claim', requireBranch(['owner', 'branch_manager', 'picker']), handler(async (req, res) => {
    const expectedVersion = req.body?.expectedVersion;
    if (req.branchId === 'all' || !Number.isSafeInteger(expectedVersion) || expectedVersion < 1) {
      throw new DomainError('INVALID_ORDER_VERSION', 'Chọn chi nhánh và tải lại đơn trước khi nhận.', 400);
    }
    const result = await withTransaction(pool, async (db) => {
      const { rows: [before] } = await db.query(
        `SELECT id, order_status, fulfillment_status, version
         FROM public.orders WHERE id = $1 AND branch_id = $2 FOR UPDATE`,
        [req.params.id, req.branchId]
      );
      if (!before) throw new DomainError('ORDER_NOT_FOUND', 'Không tìm thấy đơn trong chi nhánh này.', 404);
      if (before.version !== expectedVersion) {
        throw new DomainError('VERSION_CONFLICT', 'Đơn vừa được cập nhật. Hãy tải lại.', 409, { current: before });
      }
      if (before.order_status !== 'pending' || before.fulfillment_status !== 'unassigned') {
        throw new DomainError('CANNOT_CLAIM_STAGE', 'Đơn hiện không còn chờ xác nhận.', 409, { current: before });
      }
      const { rows: [after] } = await db.query(
        `UPDATE public.orders SET order_status = 'confirmed', confirmed_at = now(),
           updated_at = now(), version = version + 1
         WHERE id = $1 AND branch_id = $2
         RETURNING id, order_status, fulfillment_status, version`,
        [before.id, req.branchId]
      );
      const reason = 'Nhân viên tiếp nhận đơn COD';
      await db.query(
        `INSERT INTO public.order_status_history (
           order_id, from_order_status, to_order_status, from_fulfillment_status,
           to_fulfillment_status, actor_type, actor_staff_id, actor_label, reason
         ) VALUES ($1, 'pending', 'confirmed', 'unassigned', 'unassigned', 'staff', $2, $3, $4)`,
        [before.id, req.staff.id, req.staff.full_name, reason]
      );
      await audit(db, req.staff, 'order.claim', 'order', before.id, reason, before, after, req.branchId);
      return after;
    });
    res.json(result);
  }));
  mountOverview(router,pool,requireBranch,handler);
  mountLists(router,pool,requireBranch,handler);
  mountAdminOps(router,pool,requireBranch,handler,audit);
  mountAdminOms(router,pool,requireBranch,handler,audit);
  return router;
}



