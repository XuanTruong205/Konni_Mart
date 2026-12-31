import { useEffect, useRef, useState } from 'react';
import { api } from './services/api';
import { Image, money } from './components';
import type { CartItem, Order, Product, RebuyPreviewLine } from './types';

export default function OrderRebuy({
  order,
  cart,
  onConfirm,
  blocked,
}: {
  order: Order;
  cart: CartItem[];
  onConfirm: (items: CartItem[], products: Product[], replaceExistingCart?: boolean) => void;
  blocked: boolean;
}) {
  const [preview, setPreview] = useState<{ lines: RebuyPreviewLine[]; products: Product[] } | null>(null);
  const [choices, setChoices] = useState<Record<string, boolean>>({});
  const [replaceCart, setReplaceCart] = useState(false);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');
  const [changed, setChanged] = useState(false);
  const locked = useRef(false);

  const load = async () => {
    setBusy(true);
    setError('');
    try {
      const data = await api.rebuyPreview(order);
      setPreview(data);
    } catch (e) {
      setError((e as Error).message);
    } finally {
      setBusy(false);
    }
  };

  useEffect(() => {
    let active = true;
    api
      .rebuyPreview(order)
      .then((data) => {
        if (active) setPreview(data);
      })
      .catch((e) => {
        if (active) setError(e.message);
      });
    return () => {
      active = false;
    };
  }, [order]);

  function plan(lines: RebuyPreviewLine[]) {
    return lines.map((line) => {
      const existing = replaceCart ? 0 : cart.find((i) => i.productId === line.productId)?.quantity || 0;
      const available = line.active ? Math.max(0, Math.min(99, line.availableStock) - existing) : 0;
      return { line, existing, amount: Math.min(line.requestedQty, available) };
    });
  }

  const rows = preview ? plan(preview.lines) : [];
  const selected = rows.filter((r) => choices[r.line.productId] !== false && r.amount > 0);
  const total = selected.reduce((n, r) => n + r.line.currentPriceVnd * r.amount, 0);

  async function confirm() {
    if (locked.current || blocked || !selected.length || !preview) return;
    locked.current = true;
    setBusy(true);
    setError('');
    try {
      const fresh = await api.rebuyPreview(order);
      const signature = (ls: RebuyPreviewLine[]) =>
        JSON.stringify(plan(ls).map((r) => [r.line.productId, r.line.currentPriceVnd, r.amount, r.line.active, r.line.currentUnit]));
      if (signature(fresh.lines) !== signature(preview.lines)) {
        setPreview(fresh);
        setChanged(true);
        return;
      }
      onConfirm(
        selected.map((r) => ({ productId: r.line.productId, quantity: r.amount })),
        fresh.products,
        replaceCart
      );
    } catch (e) {
      setError((e as Error).message);
    } finally {
      locked.current = false;
      setBusy(false);
    }
  }

  return (
    <div className="storefront-rebuy">
      <p>
        Chọn các món muốn mua lại từ đơn <strong>{order.id}</strong> theo giá và tồn kho hiện hành. Mã giảm, khung giờ và phí giao của đơn cũ không được dùng lại.
      </p>
      {cart.length > 0 && (
        <div className="checkout-agreements" role="radiogroup" aria-label="Cách thêm vào giỏ hiện tại">
          <label className="checkout-remember">
            <input type="radio" name="rebuy-mode" checked={!replaceCart} onChange={() => setReplaceCart(false)} />
            <span>Giữ nguyên {cart.length} món đang có trong giỏ và cộng thêm</span>
          </label>
          <label className="checkout-remember">
            <input type="radio" name="rebuy-mode" checked={replaceCart} onChange={() => setReplaceCart(true)} />
            <span>Thay thế toàn bộ giỏ hàng hiện tại bằng các món bên dưới</span>
          </label>
        </div>
      )}
      {error && (
        <div className="error" role="alert">
          {error}{' '}
          <button disabled={busy} onClick={load}>
            Thử lại
          </button>
        </div>
      )}
      {!preview && !error && <p role="status">Đang kiểm tra giá và tồn kho…</p>}
      {changed && (
        <p className="notice-box" role="alert">
          Giá, quy cách hoặc số lượng vừa thay đổi. Kiểm tra lại các món trước khi xác nhận.
        </p>
      )}
      {rows.map(({ line, existing, amount }) => (
        <label className="storefront-rebuy-line" key={line.productId}>
          <input
            type="checkbox"
            checked={amount > 0 && choices[line.productId] !== false}
            disabled={!amount || busy}
            onChange={(e) => setChoices((v) => ({ ...v, [line.productId]: e.target.checked }))}
          />
          <Image src={line.image} alt={line.name} />
          <span>
            <strong>{line.name}</strong>
            <small>
              {!line.active
                ? 'Không còn bán'
                : !line.availableStock
                  ? 'Tạm hết hàng'
                  : !amount
                    ? 'Giỏ đã đạt tồn kho hoặc giới hạn 99 phần'
                    : `Thêm ${amount} phần · ${line.currentUnit}`}
            </small>
            {existing > 0 && <small>Giỏ đang có {existing} phần.</small>}
            {amount > 0 && amount < line.requestedQty && (
              <small>
                Đơn cũ {line.requestedQty} phần; hiện chỉ thêm được {amount}.
              </small>
            )}
            {line.active && line.currentPriceVnd !== line.oldPriceVnd && (
              <small>
                Giá cũ {money(line.oldPriceVnd)} → hiện tại {money(line.currentPriceVnd)}
              </small>
            )}
            {line.active && line.currentUnit !== line.oldUnit && (
              <small>
                Quy cách đổi: {line.oldUnit} → {line.currentUnit}
              </small>
            )}
          </span>
          {amount > 0 && <b>{money(line.currentPriceVnd * amount)}</b>}
        </label>
      ))}
      {preview && (
        <>
          <div className="summary-total">
            <span>Tạm tính các món thêm</span>
            <strong>{money(total)}</strong>
          </div>
          {!selected.length && <p role="status">Chưa có món có thể thêm được chọn.</p>}
          <button className="primary-button full-width" disabled={busy || blocked || !selected.length} onClick={confirm}>
            {busy ? 'Đang kiểm tra lại…' : replaceCart ? 'Thay giỏ hàng bằng các món đã chọn' : 'Thêm các món đã chọn vào giỏ'}
          </button>
        </>
      )}
    </div>
  );
}
