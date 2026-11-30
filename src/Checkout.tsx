import { useState, type FormEvent } from 'react';
import { ArrowRight, CheckCircle, Gift, User } from '@phosphor-icons/react';
import { Image, money } from './components';
import type { Customer, LoyaltyProfile, Quote } from './types';

export function readDraft(): Customer {
  const empty = { name: '', phone: '', address: '', note: '' };
  try { const v = JSON.parse(sessionStorage.getItem('vn-checkout-draft') || 'null'); return v && Object.keys(empty).every(k => typeof v[k] === 'string') ? v : empty; } catch { return empty; }
}
export default function Checkout({
  customer, onCustomer, quote, busy, online, error, fieldErrors, onSubmit, onZalo, onPrivacy,
  areas, area, onArea, slots = [], slot = '', onSlot, loyalty, redeemPoints = 0, onRedeemPoints,
  reviewWarning, onReview, deliveryContractVersion,
}: {
  customer: Customer; onCustomer: (c: Customer) => void; quote: Quote | null; busy: boolean; online: boolean; error: string;
  fieldErrors: Record<string, string>; onSubmit: (c: Customer) => void; onZalo: () => void; onPrivacy: () => void;
  areas: string[]; area: string; onArea: (v: string) => void;
  slots?: { id: string; label: string; capacity: number; active: boolean }[]; slot?: string; onSlot?: (v: string) => void;
  loyalty?: LoyaltyProfile | null; redeemPoints?: number; onRedeemPoints?: (n: number) => void;
  reviewWarning?: string; onReview?: () => void;
  deliveryContractVersion?: number;
}) {
  const [errors, setErrors] = useState<Record<string, string>>({});
  const combined = { ...fieldErrors, ...errors };
  const activeSlots = slots.filter(sl => sl.active !== false);
  const requiresV1Update = deliveryContractVersion !== undefined;
  const canRedeem = Boolean(loyalty?.enabled && loyalty.points > 0 && /^0[35789]\d{8}$/.test(customer.phone.trim()));

  function submit(e: FormEvent<HTMLFormElement>) {
    e.preventDefault();
    const trimmed = Object.fromEntries(Object.entries(customer).map(([k, v]) => [k, v.trim().replace(/\s+/g, ' ')])) as unknown as Customer;
    const next: Record<string, string> = {};
    if (trimmed.name.length < 2 || trimmed.name.length > 100) next.name = 'Nhập họ tên từ 2 đến 100 ký tự.';
    if (!/^0[35789]\d{8}$/.test(trimmed.phone)) next.phone = 'Nhập số điện thoại Việt Nam gồm 10 chữ số.';
    if (trimmed.address.length < 10 || trimmed.address.length > 300) next.address = 'Nhập địa chỉ đầy đủ từ 10 đến 300 ký tự.';
    if (areas.length && !areas.includes(area)) next.area = 'Chọn khu vực giao hàng được hỗ trợ.';
    if (trimmed.note.length > 500) next.note = 'Ghi chú tối đa 500 ký tự.';
    setErrors(next);
    if (Object.keys(next).length) { const first = Object.keys(next)[0]; (e.currentTarget.elements.namedItem(first) as HTMLElement)?.focus(); return; }
    onCustomer(trimmed); onSubmit(trimmed);
  }
  function update(key: keyof Customer, value: string) { onCustomer({ ...customer, [key]: value }); setErrors(e => ({ ...e, [key]: '' })); }
  return <form className="checkout-form" onSubmit={submit} noValidate>
    <p>Kiểm tra người nhận và các món trước khi xác nhận.</p>
    <button type="button" className="zalo-profile-button" onClick={onZalo}><User size={18}/>Điền tên từ Zalo</button>
    {(['name', 'phone', 'address', 'note'] as const).map(key => <div className="checkout-field" key={key}><label htmlFor={`checkout-${key}`}>{({ name: 'Họ và tên', phone: 'Số điện thoại', address: 'Địa chỉ nhận hàng', note: 'Ghi chú (không bắt buộc)' })[key]}</label>
      {key === 'address' || key === 'note' ? <textarea id={`checkout-${key}`} name={key} autoComplete={key === 'address' ? 'street-address' : 'off'} value={customer[key]} maxLength={key === 'address' ? 300 : 500} onChange={e => update(key, e.target.value)} aria-invalid={!!combined[key]} aria-describedby={combined[key] ? `error-${key}` : undefined}/> : <input id={`checkout-${key}`} name={key} type={key === 'phone' ? 'tel' : 'text'} autoComplete={key === 'phone' ? 'tel' : 'name'} value={customer[key]} maxLength={key === 'phone' ? 15 : 100} onChange={e => update(key, e.target.value)} aria-invalid={!!combined[key]} aria-describedby={combined[key] ? `error-${key}` : undefined}/>}
      {combined[key] && <span className="field-error" id={`error-${key}`}>{combined[key]}</span>}
    </div>)}
    {areas.length > 0 ? <label htmlFor="delivery-area">Khu vực giao hàng<select id="delivery-area" name="area" value={area} onChange={e => { onArea(e.target.value); setErrors(v => ({ ...v, area: '' })); }} aria-invalid={!!combined.area}><option value="">Chọn khu vực</option>{areas.map(a => <option key={a}>{a}</option>)}</select>{combined.area && <span className="field-error">{combined.area}</span>}</label> : <p className="delivery-disclaimer">Cửa hàng sẽ xác nhận khu vực và thời gian giao trước khi giao hàng.</p>}
    {activeSlots.length > 0 && onSlot && (
      <label htmlFor="delivery-slot">Khung giờ nhận hàng
        <select id="delivery-slot" value={slot} onChange={e => onSlot(e.target.value)}>
          <option value="">Giao sớm nhất có thể</option>
          {activeSlots.map(sl => <option key={sl.id} value={sl.label}>{sl.label}</option>)}
        </select>
      </label>
    )}
    {canRedeem && loyalty && onRedeemPoints && (
      <div className="notice-box" style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', gap: 10 }}>
        <div>
          <strong style={{ display: 'flex', alignItems: 'center', gap: 6 }}><Gift size={16} /> Hạng {loyalty.tier.name} · {loyalty.points} điểm</strong>
          <p>Quy đổi tối đa {money(loyalty.points * loyalty.pointValue)} cho đơn này.</p>
        </div>
        <label style={{ display: 'flex', alignItems: 'center', gap: 6, fontWeight: 600, cursor: 'pointer', margin: 0 }}>
          <input
            type="checkbox"
            checked={redeemPoints > 0}
            onChange={e => onRedeemPoints(e.target.checked ? loyalty.points : 0)}
          />
          Dùng điểm
        </label>
      </div>
    )}
    <h3 className="checkout-subtitle">Các món trong đơn</h3>
    {quote?.items.map(i => <div className="order-line" key={i.productId}><Image src={i.image} alt={i.name}/><span>{i.name}<small>{i.quantity} × {money(i.price)} · {i.unit}</small></span><strong>{money(i.total)}</strong></div>)}
    <div className="payment-option"><CheckCircle size={22} weight="fill"/><span>Thanh toán khi nhận hàng (COD)</span></div>
    {quote && <>
      <div className="summary-row"><span>Tạm tính</span><span>{money(quote.subtotal)}</span></div>
      <div className="summary-row"><span>Giao hàng</span><span>{quote.shipping ? money(quote.shipping) : 'Miễn phí'}</span></div>
      {quote.discount > 0 && <div className="summary-row green"><span>Ưu đãi {quote.coupon}</span><span>−{money(quote.discount)}</span></div>}
      {(quote.pointsDiscount || 0) > 0 && <div className="summary-row green"><span>Đổi {quote.pointsRedeemed} điểm thành viên</span><span>−{money(quote.pointsDiscount || 0)}</span></div>}
    </>}
    {requiresV1Update && <div className="notice-box" role="alert"><p>Cửa hàng đang áp dụng xác minh địa chỉ &amp; khung giờ giao hàng (phiên bản v{deliveryContractVersion}). Vui lòng cập nhật phiên bản ứng dụng mới nhất trước khi đặt hàng; tên và số điện thoại của bạn vẫn được giữ lại.</p></div>}
    {error && <p className="error" role="alert">{error}</p>}
    {reviewWarning && <div className="notice-box" role="alert"><p>{reviewWarning}</p><button type="button" className="primary-button" onClick={onReview}>Chấp nhận giá mới</button></div>}
    <div className="summary-total"><span>Tổng thanh toán</span><strong>{quote ? money(quote.total) : 'Đang tính…'}</strong></div>
    <p className="checkout-consent">Thông tin được dùng để xử lý và giao đơn. <button type="button" onClick={onPrivacy}>Xem quyền riêng tư</button></p>
    <button disabled={busy || !quote || !online || !!reviewWarning || requiresV1Update} className="primary-button full-width" type="submit">{busy ? 'Đang xác nhận đơn hàng…' : !online ? 'Chờ kết nối mạng' : requiresV1Update ? 'Cần cập nhật ứng dụng để chọn khung giờ' : 'Xác nhận đặt hàng'}<ArrowRight size={18}/></button>
  </form>;
}
