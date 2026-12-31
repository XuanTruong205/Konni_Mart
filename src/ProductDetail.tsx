import { useEffect, useState } from 'react';
import { ArrowRight, Basket, Check, CheckCircle, Heart, Star } from '@phosphor-icons/react';
import { Image, Quantity, money } from './components';
import { api } from './services/api';
import type { Product, PublicReview } from './types';

export default function ProductDetail({
  product: p,
  quantity,
  cartSubtotal,
  favorite,
  onQuantity,
  onFavorite,
  onCart,
  onContinue,
}: {
  product: Product;
  quantity: number;
  cartSubtotal: number;
  favorite: boolean;
  onQuantity: (n: number) => void;
  onFavorite: () => void;
  onCart: () => void;
  onContinue: () => void;
}) {
  const unavailable = p.active === false || p.stock === 0;
  const isWeighted = p.saleMode === 'weight' && p.pricePerKgVnd && p.estimatedWeightGrams;
  const [reviews, setReviews] = useState<PublicReview[]>([]);

  useEffect(() => {
    let active = true;
    if (api.isLiveMode()) {
      api.productReviews(p.id).then((list) => {
        if (active) setReviews(list);
      });
    } else {
      setReviews([]);
    }
    return () => {
      active = false;
    };
  }, [p.id]);

  return (
    <div className="product-detail">
      <Image src={p.image} alt={p.name} eager />
      <div className="detail-content">
        <span className="eyebrow">{p.origin}</span>
        <h2>{p.name}</h2>
        <span className="unit">
          {isWeighted
            ? `Bán theo cân · Khối lượng dự kiến ~${p.estimatedWeightGrams}g / phần`
            : `Quy cách mỗi phần: ${p.unit}`}
        </span>
        <div className="detail-price">
          {isWeighted ? `Tạm tính ${money(p.price)}` : money(p.price)}
          {p.originalPrice > p.price && <del>{money(p.originalPrice)}</del>}
        </div>
        <p className="storefront-price-unit">
          {isWeighted ? `Đơn giá: ${money(p.pricePerKgVnd!)} / kg · Tính tiền theo số gram thực cân` : `${money(p.price)} / ${p.unit}`}
        </p>
        {p.substitutionPolicy === 'explicit_customer_approval_only' && (
          <p className="storefront-safety-badge">
            Sản phẩm đặc thù: cửa hàng chỉ thay thế khi bạn duyệt đích danh sản phẩm.
          </p>
        )}
        <div className="detail-tags">
          {p.tags.map((t) => (
            <span key={t}>
              <Check size={13} />
              {t}
            </span>
          ))}
        </div>
        <p>{p.description}</p>
        <p className="stock">
          {p.active === false ? 'Sản phẩm đã ngừng bán' : p.stock ? `Còn ${p.stock} phần` : 'Sản phẩm tạm hết hàng'}
        </p>
        <div className="detail-purchase">
          {quantity > 0 && (
            <p className="in-cart-status" role="status">
              <CheckCircle size={17} />
              <span>
                Đã có <strong>{quantity} phần</strong> trong giỏ
              </span>
            </p>
          )}
          {quantity > 0 && (
            <p className="storefront-line-total">
              Riêng món này:{' '}
              {isWeighted ? `~${quantity * p.estimatedWeightGrams!}g dự kiến · ` : `${quantity} × ${p.unit} · `}
              <strong>{money(p.price * quantity)}</strong>
            </p>
          )}
          <div className="detail-controls">
            {quantity > 0 && <Quantity name={p.name} quantity={quantity} max={Math.min(99, p.stock)} onChange={onQuantity} />}
            <button
              className={`detail-favorite ${favorite ? 'is-favorite' : ''}`}
              onClick={onFavorite}
              aria-pressed={favorite}
              aria-label={favorite ? `Bỏ yêu thích ${p.name}` : `Thêm yêu thích ${p.name}`}
            >
              <Heart size={22} weight={favorite ? 'fill' : 'regular'} />
              <span>{favorite ? 'Đã yêu thích' : 'Yêu thích'}</span>
            </button>
          </div>
          {quantity > 0 && quantity >= Math.min(99, p.stock) && !unavailable && (
            <p className="quantity-limit">Đã đạt số lượng tối đa hiện có.</p>
          )}
          {quantity > 0 ? (
            <>
              <button className="primary-button full-width detail-primary" onClick={onCart}>
                Xem giỏ hàng · {money(cartSubtotal)}
                <ArrowRight size={19} />
              </button>
              <small className="detail-total-note">Tạm tính toàn bộ giỏ, chưa gồm phí giao và ưu đãi.</small>
            </>
          ) : (
            <button className="primary-button full-width detail-primary" disabled={unavailable} onClick={() => onQuantity(1)}>
              {p.active === false ? (
                'Sản phẩm ngừng bán'
              ) : !p.stock ? (
                'Tạm hết hàng'
              ) : (
                <>
                  Thêm vào giỏ · {money(p.price)}
                  <Basket size={20} />
                </>
              )}
            </button>
          )}
          <button className="detail-continue" onClick={onContinue}>
            Tiếp tục mua sắm
          </button>
          <p className="storefront-reservation-note">
            Thêm vào giỏ chưa giữ hàng. Giá và số lượng được kiểm tra lại khi đặt.
          </p>
        </div>

        {reviews.length > 0 && (
          <section className="order-care" aria-label="Đánh giá từ khách đã mua">
            <strong>Đánh giá khách hàng ({reviews.length})</strong>
            {reviews.map((rev) => (
              <article key={rev.id}>
                <div>
                  <strong>{rev.displayName}</strong> ·{' '}
                  <span>
                    <Star size={12} weight="fill" /> {rev.rating}/5
                  </span>
                </div>
                <p>{rev.comment}</p>
                {rev.staffReply && <small>Phản hồi cửa hàng: {rev.staffReply}</small>}
              </article>
            ))}
          </section>
        )}
      </div>
    </div>
  );
}
