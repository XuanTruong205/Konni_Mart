import { useEffect, useState, type FormEvent } from 'react';
import { ArrowRight, CheckCircle, User } from '@phosphor-icons/react';
import { Image, money } from './components';
import type { CheckoutAgreements, Customer, DefaultOosAction, FulfillmentMethod, LoyaltyProfile, Quote } from './types';
import DeliveryFields from './DeliveryFields';
import type useDelivery from './useDelivery';
import './delivery.css';
import { sameRecipient, type SavedRecipient } from './recipient';

export function readDraft(): Customer {
  const empty = { name: '', phone: '', address: '', note: '' };
  try {
    const v = JSON.parse(sessionStorage.getItem('vn-checkout-draft') || 'null');
    if (
      v &&
      typeof v.savedAt === 'number' &&
      v.savedAt <= Date.now() &&
      Date.now() - v.savedAt < 2 * 60 * 60 * 1000 &&
      v.customer &&
      Object.keys(empty).every((k) => typeof v.customer[k] === 'string')
    ) {
      return v.customer;
    }
    sessionStorage.removeItem('vn-checkout-draft');
    return empty;
  } catch {
    return empty;
  }
}

export default function Checkout({
  isLiveMode = false,
  loyalty = null,
  agreements,
  onAgreements,
  onToggleMustHave,
  customer,
  onCustomer,
  quote,
  busy,
  online,
  error,
  fieldErrors,
  onSubmit,
  onZalo,
  onPrivacy,
  areas,
  area,
  onArea,
  reviewWarning,
  onReview,
  cartProblem,
  onEditCart,
  onClearDraft,
  onRetry,
  delivery,
  savedRecipient,
  remember,
  onRemember,
  onForget,
}: {
  isLiveMode?: boolean;
  loyalty?: LoyaltyProfile | null;
  agreements: CheckoutAgreements;
  onAgreements: (next: CheckoutAgreements) => void;
  onToggleMustHave: (productId: string, checked: boolean) => void;
  customer: Customer;
  onCustomer: (c: Customer) => void;
  quote: Quote | null;
  busy: boolean;
  online: boolean;
  error: string;
  fieldErrors: Record<string, string>;
  onSubmit: (c: Customer) => void;
  onZalo: () => void;
  onPrivacy: () => void;
  areas: string[];
  area: string;
  onArea: (v: string) => void;
  reviewWarning?: string;
  onReview?: () => void;
  cartProblem?: string;
  onEditCart: () => void;
  onClearDraft: () => void;
  onRetry: () => void;
  delivery: ReturnType<typeof useDelivery>;
  savedRecipient: SavedRecipient | null;
  remember: boolean;
  onRemember: (value: boolean) => void;
  onForget: () => void;
}) {
  const [errors, setErrors] = useState<Record<string, string>>({});
  const [editing, setEditing] = useState(!savedRecipient || !sameRecipient(customer, savedRecipient.customer));
  useEffect(() => {
    if (['name', 'phone', 'address'].some((key) => fieldErrors[key])) setEditing(true);
  }, [fieldErrors]);
  const summarized = !!savedRecipient && !editing && sameRecipient(customer, savedRecipient.customer);
  const combined = { ...fieldErrors, ...errors };
  const hasWeightedItems = Boolean(quote?.items.some((i) => i.saleMode === 'weight'));
  const isPickup = agreements.fulfillmentMethod === 'counter_pickup';
  const submitLabel = isLiveMode ? (isPickup ? 'Đặt giữ hàng nhận tại quầy' : 'Đặt đơn giao hàng') : 'Lưu đơn thử';

  function submit(e: FormEvent<HTMLFormElement>) {
    e.preventDefault();
    const trimmed = Object.fromEntries(
      Object.entries(customer).map(([k, v]) => [k, v.trim().replace(/\s+/g, ' ')])
    ) as unknown as Customer;
    trimmed.phone = trimmed.phone.replace(/[\s().-]/g, '').replace(/^\+84/, '0');
    if (isPickup && !trimmed.address) {
      trimmed.address = 'Nhận trực tiếp tại cửa hàng Konni Mart';
    }
    const next: Record<string, string> = {};
    if (trimmed.name.length < 2 || trimmed.name.length > 100) next.name = 'Nhập họ tên từ 2 đến 100 ký tự.';
    if (!/^0[35789]\d{8}$/.test(trimmed.phone)) next.phone = 'Nhập số điện thoại Việt Nam gồm 10 chữ số.';
    if (!isPickup && (trimmed.address.length < 10 || trimmed.address.length > 300)) {
      next.address = 'Nhập địa chỉ đầy đủ từ 10 đến 300 ký tự.';
    }
    if (!isPickup && delivery.mode === 'legacy' && areas.length && !areas.includes(area)) {
      next.area = 'Chọn khu vực giao hàng được hỗ trợ.';
    }
    if (!isPickup && delivery.mode !== 'legacy' && !delivery.selection) {
      next.area = 'Kiểm tra địa chỉ và chọn khung giờ giao hàng trước khi đặt.';
    }
    if (trimmed.note.length > 500) next.note = 'Ghi chú tối đa 500 ký tự.';
    setErrors(next);
    if (Object.keys(next).length) {
      const first = Object.keys(next)[0];
      (e.currentTarget.elements.namedItem(first) as HTMLElement)?.focus();
      return;
    }
    onCustomer(trimmed);
    onSubmit(trimmed);
  }

  function update(key: keyof Customer, value: string) {
    onCustomer({ ...customer, [key]: value });
    setErrors((e) => ({ ...e, [key]: '' }));
  }

  return (
    <form className="checkout-form" onSubmit={submit} noValidate>
      <p className="checkout-intro">
        {summarized
          ? 'Người nhận đã sẵn sàng. Kiểm tra đơn và phí giao bên dưới.'
          : 'Chỉ cần tên, số điện thoại và địa chỉ người nhận hàng.'}
      </p>
      <fieldset className="storefront-checkout-fields" disabled={busy}>
        {isLiveMode && (
          <div className="checkout-field checkout-agreements">
            <label htmlFor="checkout-fulfillment-method">Hình thức nhận hàng</label>
            <select
              id="checkout-fulfillment-method"
              value={agreements.fulfillmentMethod}
              onChange={(e) =>
                onAgreements({
                  ...agreements,
                  fulfillmentMethod: e.target.value as FulfillmentMethod,
                })
              }
            >
              <option value="delivery">Giao tận nơi</option>
              <option value="counter_pickup">Đặt giữ hàng & đến quầy nhận / thanh toán</option>
            </select>
          </div>
        )}

        {summarized ? (
          <div className="checkout-recipient-card">
            <div className="checkout-recipient-heading">
              <span>GIAO ĐẾN</span>
              <button type="button" onClick={() => setEditing(true)}>
                Thay đổi người nhận
              </button>
            </div>
            <strong>
              {customer.name}
              <span>{customer.phone}</span>
            </strong>
            <p>{customer.address}</p>
            <div className="checkout-recipient-footer">
              <small>Đã lưu trên thiết bị này</small>
              <button type="button" onClick={onForget}>
                Xóa người nhận đã lưu
              </button>
            </div>
          </div>
        ) : (
          <>
            {import.meta.env.VITE_ZALO_APP_ID && (
              <button type="button" className="zalo-profile-button" onClick={onZalo}>
                <User size={18} />
                Điền tên từ Zalo
              </button>
            )}
            <div className="checkout-contact-grid">
              {(['name', 'phone', ...(isPickup ? [] : (['address'] as const))] as const).map((key) => (
                <div className={`checkout-field checkout-field-${key}`} key={key}>
                  <label htmlFor={`checkout-${key}`}>
                    {{ name: 'Họ và tên', phone: 'Số điện thoại', address: 'Địa chỉ nhận hàng' }[key]}
                  </label>
                  {key === 'address' ? (
                    <textarea
                      id={`checkout-${key}`}
                      name={key}
                      rows={2}
                      autoComplete="shipping street-address"
                      placeholder="Số nhà, đường, phường/xã, tỉnh/thành"
                      value={customer[key]}
                      maxLength={300}
                      onChange={(e) => update(key, e.target.value)}
                      aria-invalid={!!combined[key]}
                      aria-describedby={combined[key] ? `error-${key}` : undefined}
                    />
                  ) : (
                    <input
                      id={`checkout-${key}`}
                      name={key}
                      type={key === 'phone' ? 'tel' : 'text'}
                      inputMode={key === 'phone' ? 'tel' : 'text'}
                      autoComplete={key === 'phone' ? 'shipping tel' : 'shipping name'}
                      placeholder={key === 'phone' ? '09xx xxx xxx' : 'Tên người nhận'}
                      value={customer[key]}
                      maxLength={key === 'phone' ? 20 : 100}
                      onChange={(e) => update(key, e.target.value)}
                      aria-invalid={!!combined[key]}
                      aria-describedby={combined[key] ? `error-${key}` : undefined}
                    />
                  )}
                  {combined[key] && (
                    <span className="field-error" id={`error-${key}`}>
                      {combined[key]}
                    </span>
                  )}
                </div>
              ))}
            </div>
            {savedRecipient && (
              <div className="checkout-recipient-footer">
                <button type="button" onClick={onForget}>
                  Xóa người nhận đã lưu
                </button>
              </div>
            )}
            <label className="checkout-remember">
              <input type="checkbox" checked={remember} onChange={(e) => onRemember(e.target.checked)} />
              <span>
                Lưu người nhận cho lần mua sau
                <small>Chỉ trên thiết bị này, tối đa 30 ngày. SĐT người nhận không dùng để gộp tài khoản.</small>
              </span>
            </label>
          </>
        )}

        <details className="checkout-note" open={customer.note ? true : undefined}>
          <summary>Thêm ghi chú cho đơn này</summary>
          <label htmlFor="checkout-note">Ghi chú (không bắt buộc)</label>
          <textarea
            id="checkout-note"
            name="note"
            rows={2}
            maxLength={500}
            value={customer.note}
            onChange={(e) => update('note', e.target.value)}
            placeholder="Ví dụ: gọi trước khi giao"
            aria-invalid={!!combined.note}
          />
          {combined.note && <span className="field-error">{combined.note}</span>}
        </details>

        {!isPickup &&
          (delivery.mode === 'legacy' ? (
            <>
              {areas.length > 0 ? (
                <div className="checkout-field">
                  <label htmlFor="delivery-area">Khu vực giao hàng</label>
                  <select
                    id="delivery-area"
                    name="area"
                    value={area}
                    onChange={(e) => {
                      onArea(e.target.value);
                      setErrors((v) => ({ ...v, area: '' }));
                    }}
                    aria-invalid={!!combined.area}
                    aria-describedby={combined.area ? 'error-area' : undefined}
                  >
                    <option value="">Chọn khu vực</option>
                    {areas.map((a) => (
                      <option key={a}>{a}</option>
                    ))}
                  </select>
                  {combined.area && (
                    <span className="field-error" id="error-area">
                      {combined.area}
                    </span>
                  )}
                </div>
              ) : (
                <p className="delivery-disclaimer">Cửa hàng sẽ xác nhận khu vực và thời gian giao trước khi giao hàng.</p>
              )}
              {areas.length > 0 && (
                <p className="delivery-disclaimer">
                  {area && !areas.includes(area)
                    ? 'Khu vực đã chọn không còn được phục vụ. Vui lòng chọn lại; thông tin người nhận vẫn được giữ.'
                    : `Nhập địa chỉ thuộc ${area || 'khu vực đã chọn'}. Cửa hàng sẽ xác nhận địa chỉ chi tiết và thời gian giao.`}
                </p>
              )}
            </>
          ) : (
            <DeliveryFields delivery={delivery} online={online} address={customer.address} />
          ))}

        <div className="checkout-field checkout-agreements">
          <label htmlFor="checkout-oos-action">Khi cửa hàng soạn thiếu món</label>
          <select
            id="checkout-oos-action"
            value={agreements.defaultOosAction}
            onChange={(e) =>
              onAgreements({
                ...agreements,
                defaultOosAction: e.target.value as DefaultOosAction,
              })
            }
          >
            <option value="remove_item">Bỏ món thiếu, giao các món còn lại (khuyên dùng)</option>
            <option value="substitute_preapproved">Thay bằng món cụ thể đã chọn sẵn (nếu không có thì bỏ món)</option>
            <option value="ask_me">Hỏi tôi trước khi bỏ hoặc thay thế (chờ phản hồi 10 phút)</option>
          </select>
          <small className="delivery-disclaimer">
            Riêng dòng đánh dấu “Món bắt buộc” hoặc sữa công thức / hàng ăn kiêng luôn hỏi bạn duyệt trước.
          </small>

          {hasWeightedItems && (
            <div className="weight-consent-box">
              <strong>Quy tắc thực phẩm bán theo cân</strong>
              <p>
                Nếu thực cân nhẹ hơn tối đa {agreements.allowUnderweightPct}%, cửa hàng tự giảm tiền đúng theo số gram giao. Nếu thiếu do cửa hàng, bạn vẫn giữ nguyên ưu đãi miễn phí giao / mã giảm.
              </p>
              <label className="checkout-remember">
                <input
                  type="checkbox"
                  checked={agreements.allowOverweightPct > 0}
                  onChange={(e) =>
                    onAgreements({
                      ...agreements,
                      allowOverweightPct: e.target.checked ? 5 : 0,
                      lineOverageCapVnd: e.target.checked ? 2500 : 0,
                      orderOverageCapVnd: e.target.checked ? 5000 : 0,
                    })
                  }
                />
                <span>
                  Cho phép cân dư tối đa 5%
                  <small>Trần tăng tối đa 2.500 ₫/món và không quá 5.000 ₫ cho toàn đơn.</small>
                </span>
              </label>
            </div>
          )}

          {loyalty && loyalty.pointsBalance > 0 && (
            <div className="weight-consent-box">
              <label htmlFor="checkout-redeem-points">
                Dùng điểm thành viên (đang có <strong>{loyalty.pointsBalance} điểm</strong>)
              </label>
              <input
                id="checkout-redeem-points"
                type="number"
                min={0}
                max={loyalty.pointsBalance}
                value={agreements.redeemPoints}
                onChange={(e) =>
                  onAgreements({
                    ...agreements,
                    redeemPoints: Math.max(0, Math.min(loyalty.pointsBalance, Number(e.target.value) || 0)),
                  })
                }
              />
            </div>
          )}
        </div>

        <details className="storefront-draft-help">
          <summary>Thông tin nhận hàng được lưu thế nào?</summary>
          <p>
            Bản nháp lưu trong phiên tối đa 2 giờ, xóa sau khi đặt thành công. Nếu chọn nhớ người nhận, tên, số điện thoại và địa chỉ được lưu trên thiết bị tối đa 30 ngày sau khi đặt thành công. Không dùng trên thiết bị dùng chung.
          </p>
          <button
            type="button"
            className="text-button"
            onClick={() => {
              setErrors({});
              setEditing(true);
              onClearDraft();
            }}
          >
            Xóa thông tin nhận hàng
          </button>
        </details>
      </fieldset>

      <h3 className="checkout-subtitle">Các món trong đơn</h3>
      {quote?.items.map((i) => (
        <div className="order-line" key={i.productId}>
          <Image src={i.image} alt={i.name} />
          <span>
            {i.name}
            <small>
              {i.saleMode === 'weight' && i.estimatedGrams && i.pricePerKgVnd
                ? `~${i.estimatedGrams}g dự kiến · ${money(i.pricePerKgVnd)}/kg`
                : `${i.quantity} × ${money(i.price)} · ${i.unit}`}
            </small>
            <label className="must-have-inline">
              <input
                type="checkbox"
                checked={!!i.isMustHave}
                disabled={busy}
                onChange={(e) => onToggleMustHave(i.productId, e.target.checked)}
              />
              <small>Món bắt buộc</small>
            </label>
          </span>
          <strong>{money(i.total)}</strong>
        </div>
      ))}

      <div className="payment-option">
        <CheckCircle size={22} weight="fill" />
        <span>{isPickup ? 'Thanh toán trực tiếp tại quầy trên đúng mã đơn này' : 'Thanh toán khi nhận hàng (COD)'}</span>
      </div>
      {quote && (
        <>
          <div className="summary-row">
            <span>Tạm tính</span>
            <span>{money(quote.subtotal)}</span>
          </div>
          <div className="summary-row">
            <span>Giao hàng</span>
            <span>{quote.shipping ? money(quote.shipping) : 'Miễn phí'}</span>
          </div>
          {quote.discount > 0 && (
            <div className="summary-row green">
              <span>Ưu đãi {quote.coupon}</span>
              <span>−{money(quote.discount)}</span>
            </div>
          )}
          {(quote.pointsDiscount ?? 0) > 0 && (
            <div className="summary-row green">
              <span>Đổi điểm thành viên</span>
              <span>−{money(quote.pointsDiscount!)}</span>
            </div>
          )}
        </>
      )}
      {error && (
        <p className="error" role="alert">
          {error}
        </p>
      )}
      {error && !cartProblem && (
        <button type="button" className="text-button" disabled={busy || !online} onClick={onRetry}>
          Kiểm tra lại giỏ và tổng tiền
        </button>
      )}
      {cartProblem && (
        <div className="notice-box" role="alert">
          <p>{cartProblem}</p>
          <button type="button" className="primary-button" disabled={busy} onClick={onEditCart}>
            Quay lại sửa giỏ hàng
          </button>
        </div>
      )}
      {reviewWarning && (
        <div className="notice-box" role="alert">
          <p>{reviewWarning}</p>
          <button type="button" className="primary-button" onClick={onReview}>
            Chấp nhận giá mới
          </button>
        </div>
      )}
      <div className="summary-total">
        <span>Tổng thanh toán</span>
        <strong>{quote ? money(quote.total) : 'Đang tính…'}</strong>
      </div>
      <p className="checkout-consent">
        Thông tin được dùng để xử lý và giao đơn. <button type="button" onClick={onPrivacy}>Xem quyền riêng tư</button>
      </p>
      <p className="storefront-order-explainer">
        {isLiveMode
          ? 'Đơn được giữ tồn ngay khi máy chủ xác nhận thành công. Bạn thanh toán khi nhận hàng.'
          : 'Đơn sẽ ở trạng thái đơn thử trên thiết bị này. Bạn thanh toán khi nhận hàng.'}
      </p>
      <div className="checkout-actions">
        <button
          aria-label={online ? submitLabel : 'Chờ kết nối mạng'}
          disabled={
            busy ||
            !quote ||
            !online ||
            !!reviewWarning ||
            !!cartProblem ||
            (!isPickup && delivery.mode !== 'legacy' && !delivery.selection)
          }
          className="primary-button full-width storefront-place-order"
          type="submit"
        >
          {busy
            ? 'Đang xác nhận đơn hàng…'
            : !online
              ? 'Chờ kết nối mạng'
              : !isPickup && delivery.mode !== 'legacy' && !delivery.selection
                ? 'Hoàn tất lựa chọn giao hàng'
                : quote
                  ? `${submitLabel} · ${money(quote.total)}`
                  : 'Đang tính tổng…'}
          <ArrowRight size={18} />
        </button>
        <button type="button" className="detail-continue" disabled={busy} onClick={onEditCart}>
          Quay lại giỏ hàng
        </button>
      </div>
    </form>
  );
}
