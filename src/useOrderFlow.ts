import { requestKey } from './services/request-key';
import { useCallback, useEffect, useRef, useState } from 'react';
import { api, ApiError, DEFAULT_CHECKOUT_AGREEMENTS, readLocal, saveLocal, clearLocal } from './services/api';
import type { CartItem, CheckoutAgreements, Customer, Order, OrderIntent, Quote } from './types';
import { deliveryApi, deliveryMode, isDeliveryQuote, sameDelivery, type DeliveryIntent, type DeliverySelection } from './services/delivery';

function readIntent(): DeliveryIntent | null {
  const v = readLocal<DeliveryIntent | null>('vn-pending-order', null);
  if (!v || typeof v.key !== 'string' || !Array.isArray(v.items) || !v.customer || typeof v.expectedFingerprint !== 'string') {
    return null;
  }
  // Policy Section 8: Never replay an unversioned or device-trial intent against the live store backend
  if (api.isLiveMode() && (v.mode === 'device_trial' || v.contractVersion !== 1 || v.key.startsWith('LOCAL-'))) {
    clearLocal('vn-pending-order');
    return null;
  }
  return v;
}

export function useOrderFlow(options: {
  cart: CartItem[];
  coupon: string;
  quote: Quote | null;
  deliveryArea: string;
  agreements: CheckoutAgreements;
  deliveryMode: 'legacy' | 'v1' | 'unsupported';
  delivery: DeliverySelection | null;
  onSuccess: (order: Order, intent: OrderIntent) => void;
  onError: (error: ApiError) => void;
}) {
  const callbacks = useRef(options);
  callbacks.current = options;
  const [pending, setPending] = useState<DeliveryIntent | null>(readIntent);
  const [busy, setBusy] = useState(false);
  const [message, setMessage] = useState('');
  const [phase, setPhase] = useState<'sending' | 'checking' | 'unresolved' | 'missing'>('unresolved');
  const locked = useRef(false);
  const preparing = useRef(false);

  const finish = (order: Order, intent: OrderIntent) => {
    const current = readLocal<CartItem[]>('vn-cart', []);
    saveLocal(
      'vn-cart',
      current.flatMap((i) => {
        const n = i.quantity - (intent.items.find((l) => l.productId === i.productId)?.quantity || 0);
        return n > 0 ? [{ ...i, quantity: n }] : [];
      })
    );
    clearLocal('vn-pending-order');
    setPending(null);
    setMessage('');
    callbacks.current.onSuccess(order, intent);
  };

  const run = async (intent: DeliveryIntent, action: 'submit' | 'check' | 'retry') => {
    if (locked.current) return;
    locked.current = true;
    setBusy(true);
    const send = action !== 'check';
    setPhase(send ? 'sending' : 'checking');
    setMessage(
      action === 'retry'
        ? 'Đang gửi lại bằng mã yêu cầu ban đầu…'
        : send
          ? 'Đang gửi đơn đến cửa hàng…'
          : 'Đang kiểm tra kết quả đơn hàng…'
    );
    try {
      if (!send) {
        const result = await api.recover(intent.key);
        if (result.order) finish(result.order, intent);
        else {
          setPhase('missing');
          setMessage('Cửa hàng chưa ghi nhận đơn này. Bạn có thể gửi lại bằng mã yêu cầu ban đầu.');
        }
      } else {
        finish(await (intent.delivery ? deliveryApi.order(intent) : api.order(intent)), intent);
      }
    } catch (error) {
      setPhase('unresolved');
      const e = error instanceof ApiError ? error : new ApiError('Chưa xác định được kết quả đơn hàng.');
      if (send && e.status >= 400 && e.status < 500 && e.status !== 408 && e.status !== 429 && e.status !== 401) {
        clearLocal('vn-pending-order');
        setPending(null);
        callbacks.current.onError(e);
      } else {
        setMessage(
          e.status === 401
            ? 'Phiên của yêu cầu này không còn truy cập được. Giữ lại mã bên dưới để cửa hàng tra cứu; không đặt lại khi chưa xác minh.'
            : `${e.message} Chưa thể xác định đơn đã tạo hay chưa. Vui lòng kiểm tra lại.`
        );
      }
    } finally {
      locked.current = false;
      setBusy(false);
    }
  };

  const runRef = useRef(run);
  runRef.current = run;
  const check = useCallback(() => {
    const intent = readIntent();
    if (intent && navigator.onLine) void runRef.current(intent, 'check');
  }, []);

  useEffect(() => {
    const resume = () => {
      if (document.visibilityState === 'visible') check();
    };
    check();
    window.addEventListener('online', check);
    document.addEventListener('visibilitychange', resume);
    return () => {
      window.removeEventListener('online', check);
      document.removeEventListener('visibilitychange', resume);
    };
  }, [check]);

  async function begin(customer: Customer) {
    if (locked.current || preparing.current || pending || !options.quote || !options.cart.length || !navigator.onLine) return;
    preparing.current = true;
    setBusy(true);
    try {
      await api.prepareSession();
      const currentCatalog = await api.catalog();
      const mode = deliveryMode(currentCatalog);
      if (mode !== options.deliveryMode || mode === 'unsupported') {
        throw new ApiError('Dịch vụ giao hàng vừa thay đổi. Vui lòng kiểm tra lại lựa chọn giao hàng.', 409, 'DELIVERY_MODE_CHANGED');
      }
      if (
        mode === 'v1' &&
        (!options.delivery ||
          !isDeliveryQuote(options.quote) ||
          !sameDelivery(options.quote.delivery, options.delivery) ||
          Date.parse(options.quote.expiresAt) <= Date.now() ||
          Date.parse(options.delivery.expiresAt) <= Date.now())
      ) {
        throw new ApiError('Báo giá hoặc xác minh địa chỉ đã hết hạn. Vui lòng kiểm tra lại.', 409, 'ADDRESS_VERIFICATION_EXPIRED');
      }
      const areas = currentCatalog.delivery?.areas || [];
      if (mode === 'legacy' && areas.length && !areas.includes(options.deliveryArea)) {
        throw new ApiError(
          'Khu vực giao hàng chưa được chọn hoặc không còn được phục vụ. Vui lòng chọn lại.',
          400,
          '',
          undefined,
          [{ field: 'area', message: 'Chọn khu vực đang được phục vụ.' }]
        );
      }
      const liveMode = api.isLiveMode();
      const intent: DeliveryIntent = {
        key: requestKey(),
        contractVersion: 1,
        mode: liveMode ? 'live_store' : 'device_trial',
        items: options.cart.map((i) => ({ ...i })),
        customer,
        coupon: options.coupon,
        expectedFingerprint: options.quote.fingerprint,
        deliveryArea: options.deliveryArea,
        agreements: options.agreements || DEFAULT_CHECKOUT_AGREEMENTS,
        createdAt: Date.now(),
        ...(mode === 'v1' && options.delivery ? { delivery: { ...options.delivery } } : {}),
      };
      if (!saveLocal('vn-pending-order', intent)) {
        throw new ApiError('Thiết bị không cho lưu mã khôi phục. Vui lòng cho phép lưu trữ trước khi đặt hàng.', 400);
      }
      setPending(intent);
      await run(intent, 'submit');
    } catch (e) {
      callbacks.current.onError(e instanceof ApiError ? e : new ApiError('Không thể chuẩn bị đơn hàng.'));
    } finally {
      preparing.current = false;
      setBusy(false);
    }
  }

  return {
    pending,
    busy,
    phase,
    message,
    begin,
    check,
    retry: () => pending && phase === 'missing' && run(pending, 'retry'),
  };
}
