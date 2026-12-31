import { ArrowRight, Truck, ShieldCheck, X } from '@phosphor-icons/react';
import { Empty, Image, Quantity, SectionTitle, money } from './components';
import type useShop from './useShop';
import { readContent, promoTerms } from './storefront-content';

export default function CartPage({ shop: s }: { shop: ReturnType<typeof useShop> }) {
  const content = readContent(s.catalog);
  const blocked =
    !s.quote ||
    !!s.quoteError ||
    s.priceChanges.length > 0 ||
    s.cartIssues.length > 0 ||
    s.cartRefreshing ||
    !s.online ||
    !!s.flow.pending ||
    s.couponBusy;
  const delivery = (
    <div className="storefront-delivery-summary">
      <div>
        <strong>Khu vực giao hàng</strong>
        <p>
          {s.deliveryInvalid
            ? s.deliveryArea
              ? `${s.deliveryArea} không còn trong danh sách phục vụ`
              : 'Chưa chọn khu vực'
            : s.deliveryArea && s.deliveryAreas.length
              ? s.deliveryArea
              : 'Cửa hàng xác nhận phạm vi giao sau khi nhận đơn'}
        </p>
      </div>
      <button className="text-button" onClick={() => s.setDeliveryPicker(true)}>
        Chọn / đổi khu vực
      </button>
    </div>
  );

  return (
    <section className="section">
      <SectionTitle label="MỘT GIỎ TƯƠI NGON" title="Giỏ hàng của bạn" />
      {!s.cart.length ? (
        <Empty
          title="Giỏ hàng đang chờ món ngon"
          description="Ghé gian hàng để chọn thực phẩm cho bữa ăn hôm nay."
          action="Bắt đầu đi chợ"
          onAction={() => s.browse()}
        />
      ) : (
        <>
          {delivery}
          {s.deliveryInvalid && (
            <p className="delivery-disclaimer">
              Vui lòng chọn khu vực được phục vụ trước khi xác nhận đơn. Địa chỉ chi tiết sẽ được kiểm tra ở bước nhận hàng.
            </p>
          )}
          {s.reorderNotes.length > 0 && (
            <div className="notice-box" role="status">
              <strong>Lưu ý khi mua lại</strong>
              {s.reorderNotes.map((v, i) => (
                <p key={i}>{v}</p>
              ))}
              <button onClick={() => s.setReorderNotes([])}>Đã hiểu</button>
            </div>
          )}
          {s.cartRefreshing && <p role="status" className="shipping-hint">Đang kiểm tra giá và tồn kho mới nhất…</p>}
          {s.priceChanges.length > 0 && (
            <div className="notice-box" role="alert">
              <strong>Giá sản phẩm đã thay đổi</strong>
              {s.priceChanges.map(({ product: p, old }) => (
                <p key={p.id}>
                  {p.name}: {money(old)} → {money(p.price)}
                </p>
              ))}
              <button className="primary-button" onClick={s.acknowledgePrices}>
                Chấp nhận giá mới
              </button>
            </div>
          )}
          {s.cartIssues.map((issue) => {
            const source = s.allProducts.find((p) => p.id === issue.id);
            const choices =
              source && issue.max === 0
                ? s.products
                    .filter((p) => p.categoryId === source.categoryId && p.stock > 0 && !s.quantity(p.id))
                    .sort((a, b) => Math.abs(a.price - source.price) - Math.abs(b.price - source.price))
                    .slice(0, 3)
                : [];
            return (
              <section className="notice-box" key={issue.id}>
                <p role="alert">{issue.text}</p>
                <button className="primary-button" disabled={!!s.flow.pending} onClick={() => s.fixCartIssue(issue.id, issue.max)}>
                  {issue.max ? `Cập nhật còn ${issue.max} phần` : 'Xóa khỏi giỏ'}
                </button>
                {choices.length > 0 && (
                  <details>
                    <summary>Chọn món khác cùng danh mục</summary>
                    <p>Bỏ dòng {source?.name} khỏi giỏ và chọn 1 phần của món mới.</p>
                    {choices.map((p) => (
                      <button
                        className="text-button"
                        key={p.id}
                        disabled={!s.online || s.cartRefreshing || !!s.flow.pending}
                        onClick={() => s.replaceUnavailable(issue.id, p)}
                      >
                        Đổi sang {p.name} · {p.unit} · {money(p.price)}
                      </button>
                    ))}
                  </details>
                )}
              </section>
            );
          })}
          <p className="storefront-cart-help">
            Giỏ hàng chưa giữ sản phẩm. Giá và tồn kho được kiểm tra lại khi xác nhận đơn.
          </p>
          <div className="cart-layout">
            <div>
              <div className="shipping-hint">
                <Truck size={23} />
                <span>
                  {s.delivery.mode !== 'legacy' ? (
                    'Phí giao sẽ được tính sau khi xác minh địa chỉ và chọn khung giờ.'
                  ) : s.subtotal >= content.freeShipThreshold ? (
                    'Giỏ hàng đã đủ điều kiện miễn phí giao hàng.'
                  ) : (
                    <>
                      Thêm <strong>{money(content.freeShipThreshold - s.subtotal)}</strong> để được miễn phí giao hàng.
                    </>
                  )}
                </span>
              </div>
              <div className="cart-list">
                {s.cart.map((item) => {
                  const p = s.allProducts.find((p) => p.id === item.productId);
                  const isWeighted = p?.saleMode === 'weight' && p.pricePerKgVnd && p.estimatedWeightGrams;
                  const subCandidates = p && (!p.substitutionPolicy || p.substitutionPolicy === 'standard')
                    ? s.products.filter((cand) => cand.categoryId === p.categoryId && cand.id !== p.id && cand.stock > 0).slice(0, 4)
                    : [];
                  return p ? (
                    <article className="cart-line" key={p.id}>
                      <button onClick={() => s.setSelected(p)}>
                        <Image src={p.image} alt={p.name} />
                      </button>
                      <div>
                        <button className="product-name" onClick={() => s.setSelected(p)}>
                          {p.name}
                        </button>
                        <span className="unit">
                          {isWeighted
                            ? `Cân thực tế · ~${item.quantity * p.estimatedWeightGrams!}g dự kiến (${money(p.pricePerKgVnd!)}/kg)`
                            : p.unit}
                        </span>
                        <strong>{isWeighted ? `Tạm tính ${money(p.price)} / phần` : `${money(p.price)} / ${p.unit}`}</strong>
                        <p className="storefront-cart-line-total">Thành tiền: {money(p.price * item.quantity)}</p>
                        <label className="must-have-toggle">
                          <input
                            type="checkbox"
                            checked={!!item.isMustHave}
                            onChange={(e) => s.toggleMustHave(p.id, e.target.checked)}
                          />
                          <span>Món bắt buộc (hỏi tôi trước nếu thiếu)</span>
                        </label>
                        {subCandidates.length > 0 && !item.isMustHave && (
                          <div style={{ marginTop: 4 }}>
                            <select
                              aria-label={`Món thay duyệt sẵn cho ${p.name}`}
                              value={item.preapprovedSubProductId || ''}
                              onChange={(e) => {
                                const chosen = subCandidates.find((c) => c.id === e.target.value) || null;
                                s.setPreapprovedSubstitute(p.id, chosen);
                              }}
                              style={{ fontSize: 12, padding: '4px 6px', borderRadius: 6, maxWidth: '100%' }}
                            >
                              <option value="">Chưa chọn món thay sẵn (bỏ món nếu hết)</option>
                              {subCandidates.map((cand) => (
                                <option key={cand.id} value={cand.id}>
                                  Thay sẵn bằng: {cand.name} ({cand.unit} · {money(cand.price)})
                                </option>
                              ))}
                            </select>
                          </div>
                        )}
                        {p.active === false && <span className="field-error">Ngừng bán</span>}
                      </div>
                      <Quantity name={p.name} quantity={item.quantity} max={Math.min(99, p.stock)} onChange={(n) => s.changeQuantity(p, n)} />
                      <button className="icon-button" aria-label={`Xóa ${p.name}`} onClick={() => s.changeQuantity(p, 0)}>
                        <X size={18} />
                      </button>
                    </article>
                  ) : (
                    <div className="cart-line" key={item.productId}>
                      <p>Sản phẩm không còn bán.</p>
                      <button onClick={() => s.fixCartIssue(item.productId, 0)}>Xóa khỏi giỏ</button>
                    </div>
                  );
                })}
              </div>
              <div className="action-row">
                <button className="text-button" onClick={() => s.browse()}>
                  Tiếp tục mua sắm <ArrowRight size={17} />
                </button>
                <button className="danger-button" onClick={() => s.setClearConfirm(true)}>
                  Xóa toàn bộ giỏ
                </button>
              </div>
            </div>
            <aside className="order-summary">
              <h2>Tóm tắt giỏ hàng</h2>
              <form
                className="coupon-form"
                onSubmit={(e) => {
                  e.preventDefault();
                  void s.applyCoupon();
                }}
              >
                <input
                  aria-label="Mã ưu đãi"
                  placeholder={content.promotions[0]?.code || ''}
                  value={s.couponDraft}
                  onChange={(e) => s.setCouponDraft(e.target.value)}
                />
                <button disabled={s.couponBusy || !s.online} type="submit">
                  {s.couponBusy ? 'Đang kiểm tra…' : 'Áp dụng'}
                </button>
              </form>
              <small className="coupon-terms">{content.promotions.map((p) => promoTerms(p)).join(' ')}</small>
              {s.couponError && (
                <p className="error" role="alert">
                  {s.couponError}
                </p>
              )}
              {s.coupon && (
                <button
                  className="coupon-applied"
                  onClick={() => {
                    s.setCoupon('');
                    s.setCouponDraft('');
                  }}
                >
                  {s.coupon} <X size={13} /> Bỏ mã
                </button>
              )}
              {s.quoteError ? (
                <div>
                  <p className="error" role="alert">
                    {s.quoteError}
                  </p>
                  <button className="text-button" disabled={!s.online} onClick={s.retryCart}>
                    Kiểm tra lại sản phẩm
                  </button>
                </div>
              ) : !s.quote ? (
                <p role="status">Đang tính tổng từ máy chủ…</p>
              ) : (
                <>
                  <div className="summary-row">
                    <span>Tạm tính</span>
                    <span>{money(s.quote.subtotal)}</span>
                  </div>
                  <div className="summary-row">
                    <span>Giao hàng</span>
                    <span>
                      {s.delivery.mode === 'legacy' ? (s.quote.shipping ? money(s.quote.shipping) : 'Miễn phí') : 'Tính ở bước nhận hàng'}
                    </span>
                  </div>
                  {s.quote.discount > 0 && (
                    <div className="summary-row green">
                      <span>Ưu đãi</span>
                      <span>−{money(s.quote.discount)}</span>
                    </div>
                  )}
                  <div className="summary-total">
                    <span>{s.delivery.mode === 'legacy' ? 'Tổng thanh toán' : 'Tạm tính chưa phí giao'}</span>
                    <strong>{money(s.delivery.mode === 'legacy' ? s.quote.total : s.quote.subtotal - s.quote.discount)}</strong>
                  </div>
                </>
              )}
              <button className="primary-button full-width" disabled={!!blocked} onClick={s.beginCheckout}>
                {!s.online ? 'Chờ kết nối mạng' : 'Tiến hành đặt hàng'}
                <ArrowRight size={18} />
              </button>
              <p className="secure-note">
                <ShieldCheck size={16} /> Thanh toán khi nhận hàng (COD)
              </p>
            </aside>
          </div>
        </>
      )}
    </section>
  );
}
