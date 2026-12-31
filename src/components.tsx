import { Heart, Minus, Plus, Star, ArrowRight, ShoppingBag, X } from '@phosphor-icons/react';
import { useEffect, useRef, useId, type ReactNode } from 'react';
import type { Product } from './types';
import fallbackUrl from './assets/image-fallback.svg';

export const money = (value: number) =>
  new Intl.NumberFormat('vi-VN', { style: 'currency', currency: 'VND' }).format(value);

export function Image({
  src,
  alt,
  className = '',
  eager = false,
}: {
  src: string;
  alt: string;
  className?: string;
  eager?: boolean;
}) {
  return (
    <img
      className={className}
      src={src}
      alt={alt}
      loading={eager ? 'eager' : 'lazy'}
      onError={(e) => {
        e.currentTarget.onerror = null;
        if (e.currentTarget.src !== new URL(fallbackUrl, location.href).href) {
          e.currentTarget.src = fallbackUrl;
        }
      }}
    />
  );
}

export function SectionTitle({ title, label, action }: { title: string; label?: string; action?: () => void }) {
  return (
    <div className="section-heading">
      <div>
        {label && <span className="eyebrow">{label}</span>}
        <h2>{title}</h2>
      </div>
      {action && (
        <button className="text-button" onClick={action}>
          Xem tất cả <ArrowRight size={16} />
        </button>
      )}
    </div>
  );
}

export function Quantity({
  quantity,
  onChange,
  max,
  name,
}: {
  quantity: number;
  onChange: (n: number) => void;
  max: number;
  name: string;
}) {
  return (
    <div className="quantity">
      <button aria-label={`Bớt ${name}`} onClick={() => onChange(quantity - 1)}>
        <Minus size={14} />
      </button>
      <span aria-live="polite">{quantity}</span>
      <button
        disabled={quantity >= max}
        title={quantity >= max ? 'Đã đạt số lượng tối đa hiện có' : undefined}
        aria-label={`Thêm ${name}`}
        onClick={() => onChange(quantity + 1)}
      >
        <Plus size={14} />
      </button>
    </div>
  );
}

export function ProductCard({
  product: p,
  quantity,
  favorite,
  onFavorite,
  onOpen,
  onQuantity,
}: {
  product: Product;
  quantity: number;
  favorite: boolean;
  onFavorite: () => void;
  onOpen: () => void;
  onQuantity: (n: number) => void;
}) {
  const discount = p.originalPrice > p.price ? Math.round((1 - p.price / p.originalPrice) * 100) : 0;
  const isWeighted = p.saleMode === 'weight' && p.pricePerKgVnd && p.estimatedWeightGrams;
  return (
    <article className="product-card">
      <div className="product-visual">
        <button className="product-picture" onClick={onOpen} aria-label={`Xem ${p.name}`}>
          <Image src={p.image} alt={p.name} />
        </button>
        {discount > 0 && <span className="discount">−{discount}%</span>}
        <button
          className={`favorite icon-button ${favorite ? 'is-favorite' : ''}`}
          onClick={onFavorite}
          aria-label={`${favorite ? 'Bỏ' : 'Thêm'} yêu thích ${p.name}`}
          aria-pressed={favorite}
        >
          <Heart size={19} weight={favorite ? 'fill' : 'regular'} />
        </button>
      </div>
      <div className="product-info">
        <span className="product-origin">
          {p.origin}{' '}
          <span>
            <Star size={11} weight="fill" /> {p.rating}
          </span>
        </span>
        <button className="product-name" onClick={onOpen}>
          {p.name}
        </button>
        <span className="unit">
          {isWeighted ? `Cân thực tế · ~${p.estimatedWeightGrams}g (${money(p.pricePerKgVnd!)}/kg)` : p.unit}
        </span>
        <div className="price-row">
          <strong>{isWeighted ? `~${money(p.price)}` : money(p.price)}</strong>
          {discount > 0 && <del>{money(p.originalPrice)}</del>}
        </div>
        <div className="product-bottom">
          <span className="fresh-tag">{isWeighted ? 'Bán theo cân' : p.tags[0]}</span>
          {quantity ? (
            <Quantity quantity={quantity} max={Math.min(99, p.stock)} name={p.name} onChange={onQuantity} />
          ) : (
            <button className="add-button" disabled={!p.stock} onClick={() => onQuantity(1)} aria-label={`Thêm ${p.name} vào giỏ`}>
              <Plus size={20} />
            </button>
          )}
        </div>
        {!p.stock && <small>Đã hết hàng</small>}
      </div>
    </article>
  );
}

export function Modal({
  title,
  children,
  onClose,
  wide = false,
  dismissible = true,
}: {
  title: string;
  children: ReactNode;
  onClose: () => void;
  wide?: boolean;
  dismissible?: boolean;
}) {
  const ref = useRef<HTMLDialogElement>(null);
  const titleId = useId();
  useEffect(() => {
    const dialog = ref.current;
    dialog?.showModal();
    const previous = document.body.style.overflow;
    document.body.style.overflow = 'hidden';
    return () => {
      dialog?.close();
      document.body.style.overflow = previous;
    };
  }, []);
  return (
    <dialog
      ref={ref}
      className={`modal ${wide ? 'wide' : ''}`}
      onCancel={(e) => {
        e.preventDefault();
        if (dismissible) onClose();
      }}
      onClick={(e) => {
        if (dismissible && e.target === e.currentTarget) onClose();
      }}
      aria-labelledby={titleId}
    >
      <div className="modal-inner">
        <div className="modal-heading">
          <h2 id={titleId}>{title}</h2>
          {dismissible && (
            <button className="icon-button" onClick={onClose} aria-label="Đóng">
              <X size={22} />
            </button>
          )}
        </div>
        {children}
      </div>
    </dialog>
  );
}

export function Empty({
  title,
  description,
  action,
  onAction,
}: {
  title: string;
  description: string;
  action?: string;
  onAction?: () => void;
}) {
  return (
    <div className="empty">
      <ShoppingBag size={44} weight="light" />
      <h2>{title}</h2>
      <p>{description}</p>
      {action && (
        <button className="primary-button" onClick={onAction}>
          {action}
          <ArrowRight size={17} />
        </button>
      )}
    </div>
  );
}
