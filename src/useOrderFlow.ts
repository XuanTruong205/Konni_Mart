import { useCallback, useEffect, useRef, useState } from 'react';
import { api, ApiError, readLocal, saveLocal, clearLocal } from './services/api';
import type { CartItem, Customer, Order, OrderIntent, Quote } from './types';

function readIntent(): OrderIntent | null {
  const v = readLocal<OrderIntent | null>('vn-pending-order', null);
  return v && typeof v.key === 'string' && Array.isArray(v.items) && v.customer && typeof v.expectedFingerprint === 'string' ? v : null;
}
export function useOrderFlow(options: {
  cart: CartItem[]; coupon: string; quote: Quote | null; deliveryArea: string;
  onSuccess: (order: Order, intent: OrderIntent) => void;
  onError: (error: ApiError) => void;
}) {
  const callbacks = useRef(options); callbacks.current = options;
  const [pending, setPending] = useState<OrderIntent | null>(readIntent);
  const [busy, setBusy] = useState(false);
  const [message, setMessage] = useState('');
  const locked = useRef(false);
  const preparing = useRef(false);
  const finish = (order: Order, intent: OrderIntent) => {
    // Persist reconciliation before removing recovery data, so a reload cannot restore purchased lines.
    const current = readLocal<CartItem[]>('vn-cart', []);
    saveLocal('vn-cart', current.flatMap(i => { const n = i.quantity - (intent.items.find(l => l.productId === i.productId)?.quantity || 0); return n > 0 ? [{ ...i, quantity: n }] : []; }));
    clearLocal('vn-pending-order'); setPending(null); setMessage('');
    callbacks.current.onSuccess(order, intent);
  };
  const run = async (intent: OrderIntent, send: boolean) => {
    if (locked.current) return;
    locked.current = true; setBusy(true);
    setMessage(send ? 'Đang gửi lại yêu cầu cũ. Không tạo thêm đơn mới…' : 'Đang kiểm tra kết quả đơn hàng…');
    try {
      if (!send) {
        const result = await api.recover(intent.key);
        if (result.order) finish(result.order, intent);
        else setMessage('Chưa tìm thấy đơn đã tạo. Bạn có thể gửi lại an toàn bằng cùng mã yêu cầu.');
      } else {
        finish(await api.order(intent), intent);
      }
    } catch(error) {
      const e = error instanceof ApiError ? error : new ApiError('Chưa xác định được kết quả đơn hàng.');
      if (send && e.status >= 400 && e.status < 500 && e.status !== 408 && e.status !== 429 && e.status !== 401) {
        clearLocal('vn-pending-order'); setPending(null); callbacks.current.onError(e);
      } else setMessage(e.status === 401 ? 'Phiên của yêu cầu này không còn truy cập được. Giữ lại mã bên dưới để cửa hàng tra cứu; không đặt lại khi chưa xác minh.' : `${e.message} Chưa thể xác định đơn đã tạo hay chưa. Vui lòng kiểm tra lại.`);
    } finally { locked.current = false; setBusy(false); }
  };
  const runRef = useRef(run); runRef.current = run;
  const check = useCallback(() => { const intent = readIntent(); if (intent && navigator.onLine) void runRef.current(intent, false); }, []);
  useEffect(() => { const resume=()=>{if(document.visibilityState==='visible')check();};check();window.addEventListener('online',check);document.addEventListener('visibilitychange',resume);return()=>{window.removeEventListener('online',check);document.removeEventListener('visibilitychange',resume);}; }, [check]);
  async function begin(customer: Customer) {
    if (locked.current || preparing.current || pending || !options.quote || !options.cart.length || !navigator.onLine) return;
    preparing.current = true; setBusy(true);
    try {
      await api.prepareSession();
      const currentCatalog=await api.catalog();
      const areas=currentCatalog.delivery?.areas||[];
      if(areas.length&&!areas.includes(options.deliveryArea))throw new ApiError('Khu vực giao hàng chưa được chọn hoặc không còn được phục vụ. Vui lòng chọn lại.',400,'',undefined,[{field:'area',message:'Chọn khu vực đang được phục vụ.'}]);
      const intent: OrderIntent = { key: crypto.randomUUID(), items: options.cart.map(i => ({ ...i })), customer, coupon: options.coupon, expectedFingerprint: options.quote.fingerprint, deliveryArea: options.deliveryArea, createdAt: Date.now() };
      if (!saveLocal('vn-pending-order', intent)) throw new ApiError('Thiết bị không cho lưu mã khôi phục. Vui lòng cho phép lưu trữ trước khi đặt hàng.', 400);
      setPending(intent); await run(intent, true);
    } catch(e) { callbacks.current.onError(e instanceof ApiError ? e : new ApiError('Không thể chuẩn bị đơn hàng.')); }
    finally { preparing.current = false; setBusy(false); }
  }
  return { pending, busy, message, begin, check, retry: () => pending && run(pending, true) };
}
