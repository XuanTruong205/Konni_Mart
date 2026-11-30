import { useState, type FormEvent } from 'react';
import { ArrowRight, CheckCircle, User } from '@phosphor-icons/react';
import { Image, money } from './components';
import type { Customer, Quote } from './types';
import DeliveryFields from './DeliveryFields';
import type useDelivery from './useDelivery';
import './delivery.css';

export function readDraft(): Customer {
  const empty = { name: '', phone: '', address: '', note: '' };
  try { const v = JSON.parse(sessionStorage.getItem('vn-checkout-draft') || 'null'); if(v&&typeof v.savedAt==='number'&&v.savedAt<=Date.now()&&Date.now()-v.savedAt<2*60*60*1000&&v.customer&&Object.keys(empty).every(k => typeof v.customer[k] === 'string'))return v.customer;sessionStorage.removeItem('vn-checkout-draft');return empty; } catch { return empty; }
}
export default function Checkout({ customer, onCustomer, quote, busy, online, error, fieldErrors, onSubmit, onZalo, onPrivacy, areas, area, onArea, reviewWarning, onReview, cartProblem, onEditCart, onClearDraft, onRetry, delivery }: {
  customer: Customer; onCustomer: (c: Customer) => void; quote: Quote | null; busy: boolean; online: boolean; error: string;
  fieldErrors: Record<string, string>; onSubmit: (c: Customer) => void; onZalo: () => void; onPrivacy: () => void;
  areas: string[]; area: string; onArea: (v:string) => void;
  reviewWarning?: string; onReview?: () => void;
  cartProblem?:string;onEditCart:()=>void;onClearDraft:()=>void;onRetry:()=>void;
  delivery:ReturnType<typeof useDelivery>;
}) {
  const [errors, setErrors] = useState<Record<string,string>>({});
  const combined = { ...fieldErrors, ...errors };
  function submit(e: FormEvent<HTMLFormElement>) {
    e.preventDefault();
    const trimmed = Object.fromEntries(Object.entries(customer).map(([k,v]) => [k,v.trim().replace(/\s+/g,' ')])) as unknown as Customer;
    trimmed.phone=trimmed.phone.replace(/[\s().-]/g,'').replace(/^\+84/,'0');
    const next: Record<string,string> = {};
    if (trimmed.name.length < 2 || trimmed.name.length > 100) next.name = 'Nhập họ tên từ 2 đến 100 ký tự.';
    if (!/^0[35789]\d{8}$/.test(trimmed.phone)) next.phone = 'Nhập số điện thoại Việt Nam gồm 10 chữ số.';
    if (trimmed.address.length < 10 || trimmed.address.length > 300) next.address = 'Nhập địa chỉ đầy đủ từ 10 đến 300 ký tự.';
    if (delivery.mode==='legacy' && areas.length && !areas.includes(area)) next.area = 'Chọn khu vực giao hàng được hỗ trợ.';
    if (delivery.mode!=='legacy'&&!delivery.selection) next.area = 'Kiểm tra địa chỉ và chọn khung giờ giao hàng trước khi đặt.';
    if (trimmed.note.length > 500) next.note = 'Ghi chú tối đa 500 ký tự.';
    setErrors(next);
    if (Object.keys(next).length) { const first = Object.keys(next)[0]; (e.currentTarget.elements.namedItem(first) as HTMLElement)?.focus(); return; }
    onCustomer(trimmed); onSubmit(trimmed);
  }
  function update(key: keyof Customer, value: string) { onCustomer({ ...customer, [key]: value }); setErrors(e => ({ ...e, [key]: '' })); }
  return <form className="checkout-form" onSubmit={submit} noValidate>
    <p>Kiểm tra người nhận và các món trước khi xác nhận.</p>
    <fieldset className="storefront-checkout-fields" disabled={busy}>
    <button type="button" className="zalo-profile-button" onClick={onZalo}><User size={18}/>Điền tên từ Zalo</button>
    {(['name','phone','address','note'] as const).map(key => <div className="checkout-field" key={key}><label htmlFor={`checkout-${key}`}>{({name:'Họ và tên',phone:'Số điện thoại',address:'Địa chỉ nhận hàng',note:'Ghi chú (không bắt buộc)'})[key]}</label>
      {key === 'address' || key === 'note' ? <textarea id={`checkout-${key}`} name={key} autoComplete={key === 'address' ? 'street-address' : 'off'} value={customer[key]} maxLength={key === 'address' ? 300 : 500} onChange={e => update(key,e.target.value)} aria-invalid={!!combined[key]} aria-describedby={combined[key] ? `error-${key}` : undefined}/> : <input id={`checkout-${key}`} name={key} type={key === 'phone' ? 'tel' : 'text'} autoComplete={key === 'phone' ? 'tel' : 'name'} value={customer[key]} maxLength={key === 'phone' ? 15 : 100} onChange={e => update(key,e.target.value)} aria-invalid={!!combined[key]} aria-describedby={combined[key] ? `error-${key}` : undefined}/>}
      {combined[key] && <span className="field-error" id={`error-${key}`}>{combined[key]}</span>}
    </div>)}
    {delivery.mode==='legacy'?<>{areas.length > 0 ? <div className="checkout-field"><label htmlFor="delivery-area">Khu vực giao hàng</label><select id="delivery-area" name="area" value={area} onChange={e => { onArea(e.target.value); setErrors(v => ({ ...v, area:'' })); }} aria-invalid={!!combined.area} aria-describedby={combined.area?'error-area':undefined}><option value="">Chọn khu vực</option>{areas.map(a => <option key={a}>{a}</option>)}</select>{combined.area && <span className="field-error" id="error-area">{combined.area}</span>}</div> : <p className="delivery-disclaimer">Cửa hàng sẽ xác nhận khu vực và thời gian giao trước khi giao hàng.</p>}
    {areas.length>0&&<p className="delivery-disclaimer">{area&&!areas.includes(area)?'Khu vực đã chọn không còn được phục vụ. Vui lòng chọn lại; thông tin người nhận vẫn được giữ.':`Nhập địa chỉ thuộc ${area||'khu vực đã chọn'}. Cửa hàng sẽ xác nhận địa chỉ chi tiết và thời gian giao.`}</p>}</>:<DeliveryFields delivery={delivery} online={online} address={customer.address}/>}
    <details className="storefront-draft-help"><summary>Thông tin nhận hàng được lưu thế nào?</summary><p>Lưu tạm trong phiên trên thiết bị, tối đa 2 giờ kể từ lần chỉnh sửa. Sau khi đặt thành công, bản nháp sẽ được xóa.</p><button type="button" className="text-button" onClick={()=>{setErrors({});onClearDraft();}}>Xóa thông tin nhận hàng</button></details>
    </fieldset>
    <h3 className="checkout-subtitle">Các món trong đơn</h3>
    {quote?.items.map(i => <div className="order-line" key={i.productId}><Image src={i.image} alt={i.name}/><span>{i.name}<small>{i.quantity} × {money(i.price)} · {i.unit}</small></span><strong>{money(i.total)}</strong></div>)}
    <div className="payment-option"><CheckCircle size={22} weight="fill"/><span>Thanh toán khi nhận hàng (COD)</span></div>
    {quote && <><div className="summary-row"><span>Tạm tính</span><span>{money(quote.subtotal)}</span></div><div className="summary-row"><span>Giao hàng</span><span>{quote.shipping ? money(quote.shipping) : 'Miễn phí'}</span></div>{quote.discount > 0 && <div className="summary-row green"><span>Ưu đãi {quote.coupon}</span><span>−{money(quote.discount)}</span></div>}</>}
    {error && <p className="error" role="alert">{error}</p>}
    {error&&!cartProblem&&<button type="button" className="text-button" disabled={busy||!online} onClick={onRetry}>Kiểm tra lại giỏ và tổng tiền</button>}
    {cartProblem&&<div className="notice-box" role="alert"><p>{cartProblem}</p><button type="button" className="primary-button" disabled={busy} onClick={onEditCart}>Quay lại sửa giỏ hàng</button></div>}
    {reviewWarning && <div className="notice-box" role="alert"><p>{reviewWarning}</p><button type="button" className="primary-button" onClick={onReview}>Chấp nhận giá mới</button></div>}
    <div className="summary-total"><span>Tổng thanh toán</span><strong>{quote ? money(quote.total) : 'Đang tính…'}</strong></div>
    <p className="checkout-consent">Thông tin được dùng để xử lý và giao đơn. <button type="button" onClick={onPrivacy}>Xem quyền riêng tư</button></p>
    <p className="storefront-order-explainer">Đơn sẽ ở trạng thái chờ cửa hàng xác nhận. Bạn thanh toán khi nhận hàng.</p>
    <button aria-label={online?'Xác nhận đặt hàng':'Chờ kết nối mạng'} disabled={busy || !quote || !online || !!reviewWarning || !!cartProblem || delivery.mode!=='legacy'&&!delivery.selection} className="primary-button full-width storefront-place-order" type="submit">{busy ? 'Đang xác nhận đơn hàng…' : !online ? 'Chờ kết nối mạng' : delivery.mode!=='legacy'&&!delivery.selection?'Hoàn tất lựa chọn giao hàng':quote ? `Đặt hàng · ${money(quote.total)}` : 'Đang tính tổng…'}<ArrowRight size={18}/></button>
    <button type="button" className="detail-continue" disabled={busy} onClick={onEditCart}>Quay lại giỏ hàng</button>
  </form>;
}
