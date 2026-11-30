import { useCallback, useEffect, useState, type FormEvent } from 'react';
import { ArrowRight, Basket, Check, CheckCircle, Heart, Star } from '@phosphor-icons/react';
import { Image, Quantity, money } from './components';
import { api } from './services/api';
import type { Product, PublicReview } from './types';

export default function ProductDetail({ product: p, quantity, cartSubtotal, favorite, onQuantity, onFavorite, onCart, onContinue }: {
  product: Product; quantity: number; cartSubtotal: number; favorite: boolean;
  onQuantity: (n: number) => void; onFavorite: () => void; onCart: () => void; onContinue: () => void;
}) {
  const unavailable = p.active === false || p.stock === 0;
  const [reviews, setReviews] = useState<PublicReview[]>([]);
  const [showForm, setShowForm] = useState(false);
  const [revName, setRevName] = useState('');
  const [revRating, setRevRating] = useState(5);
  const [revComment, setRevComment] = useState('');
  const [revStatus, setRevStatus] = useState('');

  const loadReviews = useCallback(async () => {
    try {
      setReviews(await api.productReviews(p.id));
    } catch {
      /* Non-blocking */
    }
  }, [p.id]);

  useEffect(() => {
    void loadReviews();
  }, [loadReviews]);

  async function submitReview(e: FormEvent) {
    e.preventDefault();
    setRevStatus('');
    try {
      await api.submitReview(p.id, { customerName: revName.trim(), rating: revRating, comment: revComment.trim() });
      setRevName('');
      setRevComment('');
      setShowForm(false);
      setRevStatus('Cảm ơn bạn đã gửi đánh giá!');
      await loadReviews();
    } catch (err) {
      setRevStatus((err as Error).message);
    }
  }

  return <div className="product-detail">
    <Image src={p.image} alt={p.name} eager/>
    <div className="detail-content">
      <span className="eyebrow">{p.origin}</span><h2>{p.name}</h2>
      <span className="unit">Quy cách: {p.unit}</span>
      <div className="detail-price">{money(p.price)}{p.originalPrice > p.price && <del>{money(p.originalPrice)}</del>}</div>
      <div className="detail-tags">{p.tags.map(t => <span key={t}><Check size={13}/>{t}</span>)}</div>
      <p>{p.description}</p>
      <p className="stock">{p.active === false ? 'Sản phẩm đã ngừng bán' : p.stock ? `Còn ${p.stock} phần` : 'Sản phẩm tạm hết hàng'}</p>
      <div className="detail-purchase">
        {quantity > 0 && <p className="in-cart-status" role="status"><CheckCircle size={17}/><span>Đã có <strong>{quantity} phần</strong> trong giỏ</span></p>}
        <div className="detail-controls">
          {quantity > 0 && <Quantity name={p.name} quantity={quantity} max={Math.min(99, p.stock)} onChange={onQuantity}/>}
          <button className={`detail-favorite ${favorite ? 'is-favorite' : ''}`} onClick={onFavorite} aria-pressed={favorite} aria-label={favorite ? `Bỏ yêu thích ${p.name}` : `Thêm yêu thích ${p.name}`}><Heart size={22} weight={favorite ? 'fill' : 'regular'}/><span>{favorite ? 'Đã yêu thích' : 'Yêu thích'}</span></button>
        </div>
        {quantity > 0 && quantity >= Math.min(99,p.stock) && !unavailable && <p className="quantity-limit">Đã đạt số lượng tối đa hiện có.</p>}
        {quantity > 0 ? <><button className="primary-button full-width detail-primary" onClick={onCart}>Xem giỏ hàng · {money(cartSubtotal)}<ArrowRight size={19}/></button><small className="detail-total-note">Tạm tính toàn bộ giỏ, chưa gồm phí giao và ưu đãi.</small></> : <button className="primary-button full-width detail-primary" disabled={unavailable} onClick={() => onQuantity(1)}>{p.active === false ? 'Sản phẩm ngừng bán' : !p.stock ? 'Tạm hết hàng' : <>Thêm vào giỏ · {money(p.price)}<Basket size={20}/></>}</button>}
        <button className="detail-continue" onClick={onContinue}>Tiếp tục mua sắm</button>
      </div>

      <div style={{ marginTop: 18, paddingTop: 14, borderTop: '1px solid #eceef2' }}>
        <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: 8 }}>
          <strong style={{ fontSize: 13 }}>Đánh giá từ khách hàng ({reviews.length})</strong>
          <button type="button" className="text-button" onClick={() => setShowForm(v => !v)}>{showForm ? 'Đóng' : 'Viết đánh giá'}</button>
        </div>
        {revStatus && <p style={{ fontSize: 12, color: '#15803d', marginBottom: 8 }}>{revStatus}</p>}
        {showForm && (
          <form onSubmit={submitReview} style={{ display: 'flex', flexDirection: 'column', gap: 8, marginBottom: 12, padding: 10, borderRadius: 10, background: '#f9fafb' }}>
            <input required minLength={2} maxLength={80} placeholder="Tên của bạn" value={revName} onChange={e => setRevName(e.target.value)} style={{ padding: '8px 10px', borderRadius: 8, border: '1px solid #d1d5db' }} />
            <select value={revRating} onChange={e => setRevRating(Number(e.target.value))} style={{ padding: '8px 10px', borderRadius: 8, border: '1px solid #d1d5db' }}>
              {[5, 4, 3, 2, 1].map(n => <option key={n} value={n}>{n} sao</option>)}
            </select>
            <textarea required minLength={2} maxLength={500} rows={2} placeholder="Cảm nhận của bạn về sản phẩm…" value={revComment} onChange={e => setRevComment(e.target.value)} style={{ padding: '8px 10px', borderRadius: 8, border: '1px solid #d1d5db' }} />
            <button type="submit" className="primary-button">Gửi đánh giá</button>
          </form>
        )}
        {!reviews.length ? (
          <small style={{ color: '#6b7280' }}>Chưa có đánh giá nào được hiển thị cho sản phẩm này.</small>
        ) : (
          <div style={{ display: 'flex', flexDirection: 'column', gap: 8 }}>
            {reviews.slice(0, 5).map(r => (
              <div key={r.id} style={{ padding: 10, borderRadius: 10, background: '#fafafa', border: '1px solid #f0f1f4', fontSize: 12.5 }}>
                <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}>
                  <strong>{r.customer_name}</strong>
                  <span style={{ display: 'inline-flex', alignItems: 'center', gap: 3, color: '#b45309', fontWeight: 700 }}><Star size={12} weight="fill" /> {r.rating}/5</span>
                </div>
                <p style={{ margin: '4px 0 0', color: '#374151' }}>{r.comment}</p>
                {r.reply && <p style={{ margin: '6px 0 0', padding: '6px 8px', borderRadius: 6, background: '#fff1f2', color: '#9f1239', fontSize: 12 }}><strong>KONNI MART:</strong> {r.reply}</p>}
              </div>
            ))}
          </div>
        )}
      </div>
    </div>
  </div>;
}
