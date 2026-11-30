import { ArrowRight, Basket, Check, CheckCircle, Heart } from '@phosphor-icons/react';
import { Image, Quantity, money } from './components';
import type { Product } from './types';

export default function ProductDetail({ product: p, quantity, cartSubtotal, favorite, onQuantity, onFavorite, onCart, onContinue }: {
  product: Product; quantity: number; cartSubtotal: number; favorite: boolean;
  onQuantity: (n: number) => void; onFavorite: () => void; onCart: () => void; onContinue: () => void;
}) {
  const unavailable = p.active === false || p.stock === 0;
  return <div className="product-detail">
    <Image src={p.image} alt={p.name} eager/>
    <div className="detail-content">
      <span className="eyebrow">{p.origin}</span><h2>{p.name}</h2>
      <span className="unit">Quy cách mỗi phần: {p.unit}</span>
      <div className="detail-price">{money(p.price)}{p.originalPrice > p.price && <del>{money(p.originalPrice)}</del>}</div>
      <p className="storefront-price-unit">{money(p.price)} / {p.unit}</p>
      <div className="detail-tags">{p.tags.map(t => <span key={t}><Check size={13}/>{t}</span>)}</div>
      <p>{p.description}</p>
      <p className="stock">{p.active === false ? 'Sản phẩm đã ngừng bán' : p.stock ? `Còn ${p.stock} phần` : 'Sản phẩm tạm hết hàng'}</p>
      <div className="detail-purchase">
        {quantity > 0 && <p className="in-cart-status" role="status"><CheckCircle size={17}/><span>Đã có <strong>{quantity} phần</strong> trong giỏ</span></p>}
        {quantity>0&&<p className="storefront-line-total">Riêng món này: {quantity} × {p.unit} · <strong>{money(p.price*quantity)}</strong></p>}
        <div className="detail-controls">
          {quantity > 0 && <Quantity name={p.name} quantity={quantity} max={Math.min(99, p.stock)} onChange={onQuantity}/>}
          <button className={`detail-favorite ${favorite ? 'is-favorite' : ''}`} onClick={onFavorite} aria-pressed={favorite} aria-label={favorite ? `Bỏ yêu thích ${p.name}` : `Thêm yêu thích ${p.name}`}><Heart size={22} weight={favorite ? 'fill' : 'regular'}/><span>{favorite ? 'Đã yêu thích' : 'Yêu thích'}</span></button>
        </div>
        {quantity > 0 && quantity >= Math.min(99,p.stock) && !unavailable && <p className="quantity-limit">Đã đạt số lượng tối đa hiện có.</p>}
        {quantity > 0 ? <><button className="primary-button full-width detail-primary" onClick={onCart}>Xem giỏ hàng · {money(cartSubtotal)}<ArrowRight size={19}/></button><small className="detail-total-note">Tạm tính toàn bộ giỏ, chưa gồm phí giao và ưu đãi.</small></> : <button className="primary-button full-width detail-primary" disabled={unavailable} onClick={() => onQuantity(1)}>{p.active === false ? 'Sản phẩm ngừng bán' : !p.stock ? 'Tạm hết hàng' : <>Thêm vào giỏ · {money(p.price)}<Basket size={20}/></>}</button>}
        <button className="detail-continue" onClick={onContinue}>Tiếp tục mua sắm</button>
        <p className="storefront-reservation-note">Thêm vào giỏ chưa giữ hàng. Giá và số lượng được kiểm tra lại khi đặt.</p>
      </div>
    </div>
  </div>;
}
