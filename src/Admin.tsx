import {useVisibleRefresh} from './useVisibleRefresh';
import { useCallback, useState, type FormEvent } from 'react';
import { ArrowRight, Eye, EyeSlash, LockKey } from '@phosphor-icons/react';
import { adminRequest, adminLogin, ApiError, api } from './services/api';
import { money, Image, Modal } from './components';
import { statusLabels } from './OrderDetail';
import type { Catalog, Order, Product } from './types';
type Audit = { id:number; actor:string; action:string; target:string; detail:Record<string,unknown>; created_at:string };
const nextStatus: Record<Order['status'], Order['status'][]> = { pending:['confirmed','cancelled'],confirmed:['shipping','cancelled'],shipping:['completed'],completed:[],cancelled:[] };
export default function Admin() {
  const [key,setKey]=useState(''); const [email,setEmail]=useState(''); const [password,setPassword]=useState('');
  const [showPassword,setShowPassword]=useState(false);
  const [orders,setOrders]=useState<Order[]>([]); const [catalog,setCatalog]=useState<Catalog|null>(null); const [audit,setAudit]=useState<Audit[]>([]);
  const [tab,setTab]=useState('orders'); const [error,setError]=useState(''); const [notice,setNotice]=useState(''); const [busy,setBusy]=useState(false);
  const [edit,setEdit]=useState<Product|null>(null); const [transition,setTransition]=useState<{order:Order;status:Order['status']}|null>(null);
  const [reason,setReason]=useState('');
  function clearSession(){setKey('');setPassword('');setOrders([]);setAudit([]);setCatalog(null);setEdit(null);setTransition(null);setNotice('');}
  function handleError(e:unknown){if(e instanceof ApiError&&e.status===401)clearSession();setError((e as Error).message);}
  async function login(e:FormEvent){e.preventDefault();if(busy)return;setBusy(true);setError('');try{const session=await adminLogin(email,password);setPassword('');await load(session.token);}catch(e){handleError(e);}finally{setBusy(false);}}
  async function logout(){if(busy)return;setBusy(true);try{await adminRequest(key,'/logout',{method:'POST'});clearSession();setError('');}catch(e){handleError(e);}finally{setBusy(false);}}
  async function load(secret=key) {
    setBusy(true); setError('');
    try {
      const results=await Promise.all([adminRequest<Order[]>(secret,'/orders'),api.catalog(),adminRequest<Audit[]>(secret,'/audit')]);
      setOrders(results[0]); setCatalog(results[1]); setAudit(results[2]); setKey(secret);
    } catch(e) { handleError(e); } finally { setBusy(false); }
  }
  const refreshOrders=useCallback(async(signal:AbortSignal)=>{
    try{
      const rows=await adminRequest<Order[]>(key,'/orders',{signal});
      if(!signal.aborted)setOrders(rows);
    }catch(e){
      if(!signal.aborted&&e instanceof ApiError&&e.status===401)handleError(e);
    }
  },[key]);
  useVisibleRefresh(Boolean(key)&&tab==='orders'&&!busy,refreshOrders);
  async function changeStatus() {
    if(!transition || busy) return; setBusy(true); setError('');
    try { await adminRequest(key,`/orders/${transition.order.id}/status`,{method:'PATCH',body:JSON.stringify({status:transition.status,reason})}); setTransition(null); setReason(''); setNotice('Đã cập nhật trạng thái đơn.'); await load(); }
    catch(e) { handleError(e); } finally { setBusy(false); }
  }
  async function save(e:FormEvent) {
    e.preventDefault(); if(!edit || busy) return; setBusy(true); setError('');
    try { await adminRequest(key,`/products/${encodeURIComponent(edit.id)}`,{method:'PUT',body:JSON.stringify(edit)}); setEdit(null); setNotice('Đã lưu sản phẩm. Giá trong các đơn cũ được giữ nguyên.'); await load(); }
    catch(e) { handleError(e); } finally { setBusy(false); }
  }
  function createProduct() { setEdit({id:'',name:'',categoryId:catalog?.categories[0].id||'vegetables',price:1000,originalPrice:0,unit:'500g',image:'https://images.unsplash.com/photo-1546094096-0df4bcaaa337',origin:'Việt Nam',tags:[],stock:0,rating:0,description:'',active:true}); }
  const formError=<>{error && <p className="error" role="alert">{error}</p>}</>;
  return <section className={key?'section admin-page':'admin-auth-page'}>{!key ? <form className="admin-login checkout-form" onSubmit={login}><span className="admin-lock-mark"><LockKey size={24}/></span><span className="admin-auth-eyebrow">KONNI MART · QUẢN TRỊ</span><h1>Đăng nhập quản trị</h1><p>Chào bạn, đăng nhập để quản lý cửa hàng.</p><label htmlFor="admin-email">Email quản trị<input id="admin-email" type="email" autoComplete="username" inputMode="email" placeholder="admin@gmail.com" required maxLength={254} value={email} disabled={busy} onChange={e=>setEmail(e.target.value)}/></label><label htmlFor="admin-password">Mật khẩu</label><div className="admin-password-field"><input id="admin-password" type={showPassword?'text':'password'} autoComplete="current-password" placeholder="Nhập mật khẩu" minLength={6} maxLength={256} required value={password} disabled={busy} onChange={e=>setPassword(e.target.value)}/><button type="button" className="password-toggle" aria-label={showPassword?'Ẩn mật khẩu':'Hiện mật khẩu'} aria-pressed={showPassword} onClick={()=>setShowPassword(v=>!v)}>{showPassword?<EyeSlash size={20}/>:<Eye size={20}/>}</button></div>{formError}<button className="primary-button full-width" disabled={busy}>{busy?'Đang đăng nhập…':<>Đăng nhập <ArrowRight size={18}/></>}</button></form> : <><h1>Quản trị KONNI MART</h1>
    <div className="action-row admin-toolbar"><span>{email}</span><button onClick={()=>load()} disabled={busy}>Làm mới dữ liệu</button><button disabled={busy} onClick={logout}>Đăng xuất</button></div>
    <div className="category-chips">{[['orders','Đơn hàng'],['products','Sản phẩm'],['audit','Nhật ký thao tác']].map(([id,label])=><button className={tab===id?'active':''} key={id} onClick={()=>setTab(id)}>{label}</button>)}</div>{formError}{notice && <p className="shipping-hint" role="status">{notice}</p>}
    {tab==='orders' && <div className="orders-list">{!orders.length && <p>Chưa có đơn hàng.</p>}{orders.map(o=><article className="order-card" key={o.id}><div className="order-card-header"><strong>{o.id}</strong><span className="status">{statusLabels[o.status]}</span></div><p>{o.customer.name} · {o.customer.phone}</p><p>{o.customer.address}</p>{o.customer.note && <p>Ghi chú: {o.customer.note}</p>}{o.items.map(i=><div className="order-line" key={i.productId}><span>{i.name}<small>{i.quantity} × {money(i.price)}</small></span><strong>{money(i.total)}</strong></div>)}<strong>Tổng COD: {money(o.total)}</strong><div className="action-row">{nextStatus[o.status].map(s=><button disabled={busy} className={s==='cancelled'?'danger-button':'primary-button'} key={s} onClick={()=>{setTransition({order:o,status:s});setReason('');setError('');}}>{s==='confirmed'?'Xác nhận đơn':s==='shipping'?'Bắt đầu giao':s==='completed'?'Xác nhận đã giao':'Hủy đơn'}</button>)}</div></article>)}</div>}
    {tab==='products' && <><button className="primary-button" onClick={createProduct}>Thêm sản phẩm mới</button><div className="admin-products">{catalog?.products.map(p=><article key={p.id}><Image src={p.image} alt={p.name}/><div><strong>{p.name}</strong><p>{money(p.price)} · Còn {p.stock} · {p.active===false?'Ngừng bán':'Đang bán'}</p></div><button className="text-button" onClick={()=>{setEdit({...p,active:p.active!==false});setError('');}}>Chỉnh sửa</button></article>)}</div></>}
    {tab==='audit' && <div className="audit-list">{!audit.length && <p>Chưa có thao tác.</p>}{audit.map(a=><article key={a.id}><strong>{a.action} · {a.target}</strong><small>{new Date(a.created_at).toLocaleString('vi-VN')} · {a.actor.startsWith('guest:')?'Khách hàng':'Quản trị'}</small><p>{Object.entries(a.detail).map(([k,v])=>`${k}: ${v}`).join(' · ')}</p></article>)}</div>}
  </>}
  {transition && <Modal title="Xác nhận thay đổi đơn hàng" onClose={()=>{if(!busy)setTransition(null);}}><p>Đơn {transition.order.id} → <strong>{statusLabels[transition.status]}</strong></p><label className="admin-reason">Ghi chú / lý do<textarea maxLength={300} value={reason} onChange={e=>setReason(e.target.value)}/></label>{formError}<div className="action-row"><button className="primary-button" disabled={busy} onClick={changeStatus}>{busy?'Đang lưu…':'Xác nhận thay đổi'}</button><button disabled={busy} onClick={()=>setTransition(null)}>Quay lại</button></div></Modal>}
  {edit && <Modal title="Thông tin sản phẩm" onClose={()=>{if(!busy)setEdit(null);}}><form className="checkout-form" onSubmit={save}>
    {(['id','name','unit','origin','image','description'] as const).map(k=><label key={k}>{({id:'Mã sản phẩm',name:'Tên sản phẩm',unit:'Quy cách',origin:'Xuất xứ',image:'URL ảnh HTTPS',description:'Mô tả'})[k]}<input required minLength={k==='description'?10:1} maxLength={k==='description'?2000:k==='name'?120:undefined} pattern={k==='id'?'[a-z0-9-]{1,80}':undefined} type={k==='image'?'url':'text'} disabled={k==='id' && !!catalog?.products.some(p=>p.id===edit.id)} value={edit[k]} onChange={e=>setEdit({...edit,[k]:e.target.value})}/></label>)}
    <label>Danh mục<select value={edit.categoryId} onChange={e=>setEdit({...edit,categoryId:e.target.value})}>{catalog?.categories.map(c=><option value={c.id} key={c.id}>{c.name}</option>)}</select></label>
    {(['price','originalPrice','stock','rating'] as const).map(k=><label key={k}>{({price:'Giá bán (đ)',originalPrice:'Giá gốc (0 nếu không giảm)',stock:'Tồn kho',rating:'Đánh giá'})[k]}<input required type="number" min={k==='price'?1000:0} max={k==='rating'?5: k==='stock'?100000:100000000} step={k==='rating'?.1:1} value={edit[k]} onChange={e=>setEdit({...edit,[k]:Number(e.target.value)})}/></label>)}
    <label>Nhãn sản phẩm (phân cách bằng dấu phẩy)<input value={edit.tags.join(', ')} onChange={e=>setEdit({...edit,tags:e.target.value.split(',').map(v=>v.trim()).filter(Boolean)})}/></label><label className="checkbox"><input type="checkbox" checked={edit.active!==false} onChange={e=>setEdit({...edit,active:e.target.checked})}/>Đang bán</label><p>Ngừng bán giữ nguyên thông tin trong các đơn cũ.</p>{formError}<button className="primary-button full-width" disabled={busy}>{busy?'Đang lưu…':'Lưu sản phẩm'}</button></form></Modal>}
  </section>;
}
