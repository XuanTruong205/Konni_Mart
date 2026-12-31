import { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import {
  api,
  ApiError,
  DEFAULT_CHECKOUT_AGREEMENTS,
  readLocal,
  readVerifiedAccount,
  saveLocal,
  clearLocal,
  type VerifiedAccountState,
} from './services/api';
import { getZaloProfile } from './services/zalo';
import { readDraft } from './Checkout';
import { useOrderFlow } from './useOrderFlow';
import useDelivery from './useDelivery';
import { deliveryApi, isDeliveryQuote } from './services/delivery';
import { readSavedRecipient, saveRecipient, forgetRecipient, emptyRecipient, sameRecipient } from './recipient';
import { readContent } from './storefront-content';
import type { CartItem, Catalog, CheckoutAgreements, Order, Product, Quote } from './types';

export type Page = 'home' | 'catalog' | 'favorites' | 'cart' | 'orders' | 'account';
const pages: Page[] = ['home', 'catalog', 'favorites', 'cart', 'orders', 'account'];
const route = (): Page => {
  const p = location.hash.slice(2).split('?')[0] as Page;
  return pages.includes(p) ? p : 'home';
};

function sessionRead<T>(key: string, fallback: T): T {
  try {
    return JSON.parse(sessionStorage.getItem(key) || 'null') ?? fallback;
  } catch {
    return fallback;
  }
}

const initialCart = () => {
  const v = readLocal<unknown>('vn-cart', []);
  return Array.isArray(v)
    ? v
        .filter(
          (i): i is CartItem =>
            typeof i?.productId === 'string' &&
            Number.isInteger(i?.quantity) &&
            i.quantity > 0 &&
            i.quantity <= 99
        )
        .map((i) => ({ productId: i.productId, quantity: i.quantity, ...(i.isMustHave ? { isMustHave: true } : {}) }))
    : [];
};

export default function useShop() {
  const browseState = sessionRead('vn-browse', { category: 'all', search: '', sort: 'featured', onlySale: false });
  const [page, setPage] = useState<Page>(route);
  const [catalog, setCatalog] = useState<Catalog | null>(null);
  const [loadError, setLoadError] = useState('');
  const [cart, setCart] = useState<CartItem[]>(initialCart);
  const cartRef = useRef(cart);
  cartRef.current = cart;
  const [prices, setPrices] = useState<Record<string, number>>(() => readLocal('vn-cart-prices', {}));
  const [favorites, setFavorites] = useState<string[]>(() => {
    const v = readLocal<unknown>('vn-favorites', []);
    return Array.isArray(v) ? v.filter((i) => typeof i === 'string') : [];
  });
  const [category, setCategory] = useState(browseState.category);
  const [search, setSearch] = useState(browseState.search);
  const [term, setTerm] = useState(browseState.search);
  const [sort, setSort] = useState(browseState.sort);
  const [onlySale, setOnlySale] = useState(browseState.onlySale);
  const [selected, setSelectedState] = useState<Product | null>(null);
  const [checkout, setCheckout] = useState(false);
  const [coupon, setCoupon] = useState('');
  const [couponDraft, setCouponDraft] = useState(() => readLocal('vn-saved-coupon', ''));
  const [couponError, setCouponError] = useState('');
  const [couponBusy, setCouponBusy] = useState(false);
  const [agreements, setAgreements] = useState<CheckoutAgreements>(() =>
    sessionRead<CheckoutAgreements>('vn-checkout-agreements', DEFAULT_CHECKOUT_AGREEMENTS)
  );
  const [quote, setQuote] = useState<Quote | null>(null);
  const [quoteError, setQuoteError] = useState('');
  const [quoteTick, setQuoteTick] = useState(0);
  const [savedRecipient, setSavedRecipient] = useState(readSavedRecipient);
  const [rememberRecipient, setRememberRecipientState] = useState(() =>
    sessionRead<boolean>('vn-remember-recipient', !!savedRecipient)
  );
  const [customer, setCustomer] = useState(() => {
    const draft = readDraft();
    return Object.values(draft).some((v) => v.trim()) ? draft : savedRecipient?.customer || emptyRecipient();
  });
  const [deliveryArea, setArea] = useState(() => sessionRead<string>('vn-delivery-area', savedRecipient?.area || ''));
  const [deliveryPicker, setDeliveryPicker] = useState(false);
  const setDeliveryArea = (value: string) => {
    setArea(value);
    try {
      sessionStorage.setItem('vn-delivery-area', JSON.stringify(value));
    } catch {}
  };
  const draftCustomer = useRef(customer);

  const [orders, setOrders] = useState<Order[]>([]);
  const [trialOrders, setTrialOrders] = useState<Order[]>(() => api.deviceTrialOrders());
  const [ordersLoading, setOrdersLoading] = useState(false);
  const [ordersError, setOrdersError] = useState('');
  const [orderId, setOrderId] = useState<string | null>(() => sessionRead<string | null>('vn-cancel-pending', null));
  const [ordersUpdatedAt, setOrdersUpdatedAt] = useState<number | null>(null);
  const ordersRequest = useRef(0);
  const [reorderOrder, setReorderOrder] = useState<Order | null>(null);

  type Receipt = Pick<Order, 'id' | 'total' | 'isDeviceTrial'>;
  const [success, setReceipt] = useState<Receipt | null>(() =>
    route() === 'orders' ? sessionRead<Receipt | null>('vn-order-receipt', null) : null
  );
  function setSuccess(value: Receipt | null) {
    const receipt = value ? { id: value.id, total: value.total, isDeviceTrial: !!value.isDeviceTrial } : null;
    try {
      if (receipt) sessionStorage.setItem('vn-order-receipt', JSON.stringify(receipt));
      else sessionStorage.removeItem('vn-order-receipt');
    } catch {}
    setReceipt(receipt);
  }
  useEffect(() => {
    const clearIfLeaving = () => {
      if (route() !== 'orders') setSuccess(null);
    };
    clearIfLeaving();
    window.addEventListener('hashchange', clearIfLeaving);
    return () => window.removeEventListener('hashchange', clearIfLeaving);
  }, []);

  const [submitError, setSubmitError] = useState('');
  const [fieldErrors, setFieldErrors] = useState<Record<string, string>>({});
  const [toast, setToastState] = useState('');
  const [toastAction, setToastAction] = useState<{ label: string; run: () => void } | null>(null);
  const [toastPaused, setToastPaused] = useState(false);
  const [policy, setPolicy] = useState<'delivery' | 'privacy' | null>(null);
  const [verifiedAccount, setVerifiedAccount] = useState<VerifiedAccountState | null>(readVerifiedAccount);
  const [loyalty, setLoyalty] = useState<import('./types').LoyaltyProfile | null>(null);
  const [profile, setProfile] = useState<{ name: string; avatar?: string } | null>(() => {
    const acc = readVerifiedAccount();
    return acc ? { name: acc.name, avatar: acc.avatar } : null;
  });

  useEffect(() => {
    let active = true;
    if (verifiedAccount && api.isLiveMode()) {
      api.loyaltyProfile().then((prof) => {
        if (active) setLoyalty(prof);
      });
    } else {
      setLoyalty(null);
    }
    return () => {
      active = false;
    };
  }, [verifiedAccount]);
  const [online, setOnline] = useState(navigator.onLine);
  const [clearConfirm, setClearConfirm] = useState(false);
  const [cartRefreshing, setCartRefreshing] = useState(false);
  const delivery = useDelivery(catalog, customer.address, checkout, online, deliveryArea);
  const [deliveryReview, setDeliveryReview] = useState('');
  useEffect(() => {
    if (delivery.mode !== 'v1') setDeliveryReview('');
  }, [delivery.mode]);
  const [sessionExpired, setSessionExpired] = useState(false);
  useEffect(() => {
    const fn = () => setSessionExpired(true);
    window.addEventListener('vn-session-expired', fn);
    return () => window.removeEventListener('vn-session-expired', fn);
  }, []);
  const [reorderNotes, setReorderNotes] = useState<string[]>([]);
  const scroll = useRef<Record<string, number>>({});
  const routeRef = useRef(page);
  const productEntry = useRef(false);
  const toastId = useRef(0);
  const setToast = (text: string, action?: { label: string; run: () => void }) => {
    toastId.current++;
    setToastPaused(false);
    setToastState(text);
    setToastAction(action || null);
  };
  useEffect(() => {
    if (!toast || toastPaused) return;
    const id = setTimeout(() => {
      setToastState('');
      setToastAction(null);
    }, toastAction ? 8000 : 4500);
    return () => clearTimeout(id);
  }, [toast, toastAction, toastPaused]);

  useEffect(() => {
    try {
      sessionStorage.setItem('vn-checkout-agreements', JSON.stringify(agreements));
    } catch {}
  }, [agreements]);

  const setRememberRecipient = (value: boolean) => {
    setRememberRecipientState(value);
    try {
      sessionStorage.setItem('vn-remember-recipient', JSON.stringify(value));
    } catch {}
    if (!value) {
      forgetRecipient();
      setSavedRecipient(null);
    }
  };
  const removeSavedRecipient = () => {
    const clear = !!savedRecipient && sameRecipient(customer, savedRecipient.customer);
    setRememberRecipient(false);
    if (clear) setCustomer(emptyRecipient());
    setToast('Đã xóa người nhận lưu trên thiết bị.');
  };

  const catalogRequest = useRef(0);
  const loadCatalog = useCallback(async () => {
    const request = ++catalogRequest.current;
    try {
      const data = await api.catalog();
      if (request === catalogRequest.current) {
        setCatalog((previous) => (JSON.stringify(previous) === JSON.stringify(data) ? previous : data));
        setLoadError('');
      }
      return data;
    } catch (e) {
      if (request === catalogRequest.current) setLoadError((e as Error).message);
      return null;
    }
  }, []);

  useEffect(() => {
    void loadCatalog();
  }, [loadCatalog]);
  useEffect(() => {
    const update = () => setOnline(navigator.onLine);
    window.addEventListener('online', update);
    window.addEventListener('offline', update);
    return () => {
      window.removeEventListener('online', update);
      window.removeEventListener('offline', update);
    };
  }, []);
  useEffect(() => {
    const t = setTimeout(() => setTerm(search), 300);
    return () => clearTimeout(t);
  }, [search]);
  useEffect(() => {
    try {
      sessionStorage.setItem('vn-browse', JSON.stringify({ category, search, sort, onlySale }));
    } catch {}
  }, [category, search, sort, onlySale]);
  useEffect(() => {
    saveLocal('vn-cart', cart);
  }, [cart]);
  useEffect(() => {
    saveLocal('vn-cart-prices', prices);
  }, [prices]);
  useEffect(() => {
    saveLocal('vn-favorites', favorites);
  }, [favorites]);
  useEffect(() => {
    if (draftCustomer.current === customer) return;
    draftCustomer.current = customer;
    try {
      if (Object.values(customer).some((v) => v.trim())) {
        sessionStorage.setItem('vn-checkout-draft', JSON.stringify({ customer, savedAt: Date.now() }));
      } else {
        sessionStorage.removeItem('vn-checkout-draft');
      }
    } catch {}
    setFieldErrors({});
  }, [customer]);

  useEffect(() => {
    const sync = () => {
      const next = route();
      if (next !== routeRef.current) {
        scroll.current[routeRef.current] = window.scrollY;
        routeRef.current = next;
        setPage(next);
        requestAnimationFrame(() => window.scrollTo({ top: scroll.current[next] || 0 }));
      }
      const id = new URLSearchParams(location.hash.split('?')[1] || '').get('product');
      setSelectedState(catalog?.products.find((p) => p.id === id) || null);
    };
    sync();
    window.addEventListener('hashchange', sync);
    return () => window.removeEventListener('hashchange', sync);
  }, [catalog]);

  const go = (p: Page) => {
    if (location.hash.includes('?product=')) {
      history.replaceState(null, '', `#/${route()}`);
      productEntry.current = false;
      setSelectedState(null);
    }
    if (p === route()) {
      window.scrollTo({ top: scroll.current[p] || 0 });
      return;
    }
    setCheckout(false);
    setOrderId(null);
    location.hash = `/${p}`;
  };
  const setSelected = (p: Product | null) => {
    if (p) {
      productEntry.current = true;
      location.hash = `/${route()}?product=${encodeURIComponent(p.id)}`;
      setSelectedState(p);
    } else {
      setSelectedState(null);
      if (new URLSearchParams(location.hash.split('?')[1] || '').has('product')) {
        if (productEntry.current) {
          productEntry.current = false;
          history.back();
        } else {
          history.replaceState(null, '', `#/${route()}`);
        }
      }
    }
  };
  const browse = (id = 'all', sale = false) => {
    setCategory(id);
    setOnlySale(sale);
    setSearch('');
    setTerm('');
    scroll.current.catalog = 0;
    go('catalog');
  };
  const searchProducts = () => {
    setCategory('all');
    setOnlySale(false);
    setTerm(search);
    scroll.current.catalog = 0;
    go('catalog');
  };

  const products = catalog?.products || [];
  const activeCategories = new Set(catalog?.categories.map((c) => c.id) || []);
  const content = readContent(catalog);
  useEffect(() => {
    document.title = `${content.storeName} · Thực phẩm tươi mỗi ngày`;
  }, [content.storeName]);
  const deliveryAreas = catalog?.delivery?.areas || [];
  const deliveryInvalid = deliveryAreas.length > 0 && !deliveryAreas.includes(deliveryArea);
  const chooseDeliveryArea = (value: string) => {
    if (!online || !deliveryAreas.includes(value)) return;
    setDeliveryArea(value);
    setDeliveryPicker(false);
    setToast(`Đã chọn ${value}. Kiểm tra địa chỉ người nhận khi đặt hàng.`);
  };
  useEffect(() => {
    document.body.classList.toggle('has-quick-cart', cart.length > 0 && !['cart'].includes(page) && !selected && !checkout);
    return () => document.body.classList.remove('has-quick-cart');
  }, [cart.length, page, selected, checkout]);

  const priceChanges = cart.flatMap((i) => {
    const p = products.find((p) => p.id === i.productId);
    return p && prices[p.id] !== undefined && prices[p.id] !== p.price ? [{ product: p, old: prices[p.id] }] : [];
  });
  const cartIssues = cart.flatMap((i) => {
    const p = products.find((p) => p.id === i.productId);
    return !p || p.active === false || !activeCategories.has(p.categoryId)
      ? [{ id: i.productId, text: `${p?.name || 'Sản phẩm'} không còn bán.`, max: 0 }]
      : i.quantity > Math.min(p.stock, 99)
        ? [{ id: p.id, text: `${p.name} chỉ còn ${p.stock} phần.`, max: Math.min(p.stock, 99) }]
        : [];
  });

  const refreshTrialOrders = useCallback(() => {
    setTrialOrders(api.deviceTrialOrders());
  }, []);

  const loadOrders = useCallback(async () => {
    refreshTrialOrders();
    if (!api.isLiveMode()) {
      setOrders([]);
      setOrdersError('');
      setOrdersUpdatedAt(Date.now());
      return;
    }
    const request = ++ordersRequest.current;
    setOrdersLoading(true);
    try {
      const result = await api.orders();
      if (request === ordersRequest.current) {
        setOrders(result);
        setOrdersError('');
        setOrdersUpdatedAt(Date.now());
      }
    } catch (e) {
      if (request === ordersRequest.current) setOrdersError((e as Error).message);
    } finally {
      if (request === ordersRequest.current) setOrdersLoading(false);
    }
  }, [refreshTrialOrders]);

  useEffect(() => {
    if (page !== 'orders') return;
    const refresh = () => {
      if (document.visibilityState === 'visible' && navigator.onLine) void loadOrders();
    };
    refresh();
    const timer = setInterval(refresh, 20000);
    window.addEventListener('online', refresh);
    document.addEventListener('visibilitychange', refresh);
    return () => {
      clearInterval(timer);
      window.removeEventListener('online', refresh);
      document.removeEventListener('visibilitychange', refresh);
    };
  }, [page, loadOrders]);

  useEffect(() => {
    if (page !== 'cart') return;
    let active = true;
    setCartRefreshing(true);
    void loadCatalog().finally(() => {
      if (active) setCartRefreshing(false);
    });
    return () => {
      active = false;
    };
  }, [page, loadCatalog]);

  useEffect(() => {
    let refreshing = false;
    const refresh = () => {
      if (refreshing || !navigator.onLine || document.visibilityState !== 'visible') return;
      refreshing = true;
      void loadCatalog().finally(() => {
        refreshing = false;
      });
      setQuoteTick((n) => n + 1);
    };
    const storage = (event: StorageEvent) => {
      if (event.key === 'km-catalog-sync-ts') refresh();
    };
    let channel: BroadcastChannel | null = null;
    try {
      channel = new BroadcastChannel('konni-mart-catalog');
      channel.onmessage = refresh;
    } catch {}
    const timer = setInterval(refresh, 15000);
    window.addEventListener('focus', refresh);
    window.addEventListener('online', refresh);
    window.addEventListener('km-catalog-updated', refresh);
    window.addEventListener('storage', storage);
    document.addEventListener('visibilitychange', refresh);
    return () => {
      clearInterval(timer);
      channel?.close();
      window.removeEventListener('focus', refresh);
      window.removeEventListener('online', refresh);
      window.removeEventListener('km-catalog-updated', refresh);
      window.removeEventListener('storage', storage);
      document.removeEventListener('visibilitychange', refresh);
    };
  }, [loadCatalog, page]);

  const deliveryKey = JSON.stringify({
    mode: delivery.mode,
    selection: checkout ? delivery.selection : null,
    address: delivery.mode === 'v1' && checkout ? customer.address.trim() : '',
  });
  const purchaseRevision = useRef('');
  purchaseRevision.current = JSON.stringify({ cart, coupon, deliveryKey, agreements });
  const [quotedRevision, setQuotedRevision] = useState('');
  const deliveryQuoted = useRef({ revision: '', prices: '' });
  const quoteExpired = isDeliveryQuote(quote) && Date.parse(quote.expiresAt) <= delivery.now;
  const quoteValid = quotedRevision === purchaseRevision.current && !quoteExpired;

  useEffect(() => {
    if (page !== 'cart' && !checkout) return;
    if (!cart.length) {
      setQuote(null);
      setQuoteError('');
      return;
    }
    let active = true;
    setQuote(null);
    setQuoteError('');
    if (delivery.mode === 'unsupported') {
      setQuoteError('Dịch vụ giao hàng cần được cập nhật. Vui lòng thử lại sau.');
      return;
    }
    if (checkout && delivery.mode === 'v1' && !delivery.selection) return;
    const revision = purchaseRevision.current;
    const timer = setTimeout(async () => {
      try {
        const q = await (checkout && delivery.mode === 'v1' && delivery.selection
          ? deliveryApi.quote(cart, coupon, delivery.selection, agreements)
          : api.quote(cart, coupon, agreements, deliveryArea));
        if (active && revision === purchaseRevision.current) {
          if (isDeliveryQuote(q)) {
            const nextPrices = JSON.stringify([q.items, q.shipping, q.discount, q.total, q.coupon]);
            if (deliveryQuoted.current.revision === revision && deliveryQuoted.current.prices !== nextPrices) {
              setDeliveryReview('Báo giá vừa thay đổi. Kiểm tra phí giao và tổng thanh toán mới rồi chấp nhận trước khi đặt lại.');
            }
            deliveryQuoted.current = { revision, prices: nextPrices };
          }
          setQuote(q);
          setQuotedRevision(revision);
        }
      } catch (e) {
        if (!active || revision !== purchaseRevision.current) return;
        const err = e as ApiError;
        if (coupon && err.status === 400 && !(checkout && delivery.mode === 'v1')) {
          setCoupon('');
          setCouponError(`Mã đã bỏ: ${err.message}`);
          setToast(`Giỏ không còn đủ điều kiện dùng ${coupon}.`);
        } else {
          setQuoteError(err.message);
          if (
            checkout &&
            delivery.mode === 'v1' &&
            typeof err.code === 'string' &&
            (err.code.startsWith('ADDRESS_') || err.code.startsWith('SLOT_') || err.code === 'AREA_UNAVAILABLE')
          ) {
            delivery.invalidate(err.code);
          }
        }
      }
    }, 180);
    return () => {
      active = false;
      clearTimeout(timer);
    };
  }, [cart, coupon, page, checkout, online, quoteTick, deliveryKey, quoteExpired, agreements]);

  const flow = useOrderFlow({
    cart,
    coupon,
    quote: quoteValid ? quote : null,
    deliveryArea,
    agreements,
    deliveryMode: delivery.mode,
    delivery: delivery.selection,
    onSuccess: (order, intent) => {
      setCart((items) =>
        items.flatMap((i) => {
          const n = i.quantity - (intent.items.find((l) => l.productId === i.productId)?.quantity || 0);
          return n > 0 ? [{ ...i, quantity: n }] : [];
        })
      );
      let saved = readSavedRecipient();
      if (rememberRecipient) {
        saved = saveRecipient(order.customer, order.deliveryArea || deliveryArea);
        setSavedRecipient(saved);
        if (!saved) setToast('Đã đặt đơn. Thiết bị chưa cho phép lưu người nhận cho lần sau.');
      }
      const nextCustomer = saved?.customer || emptyRecipient();
      draftCustomer.current = nextCustomer;
      setSuccess(order);
      if (order.isDeviceTrial || order.id.startsWith('LOCAL-')) {
        refreshTrialOrders();
      } else {
        setOrders((current) => [order, ...current.filter((o) => o.id !== order.id)]);
      }
      setCheckout(false);
      setCoupon('');
      setCouponDraft('');
      clearLocal('vn-saved-coupon');
      setCustomer(nextCustomer);
      try {
        sessionStorage.removeItem('vn-checkout-draft');
      } catch {}
      void loadCatalog();
      go('orders');
      void loadOrders();
    },
    onError: (e) => {
      setSubmitError(e.message);
      setCheckout(true);
      setFieldErrors(Object.fromEntries(e.details.map((d) => [d.field.replace('customer.', ''), d.message])));
      if (delivery.mode !== 'legacy') {
        delivery.invalidate(e.code);
        if (e.code === 'QUOTE_CHANGED') {
          setDeliveryReview('Báo giá vừa thay đổi. Kiểm tra phí giao và tổng thanh toán mới rồi chấp nhận trước khi đặt lại.');
        }
        setQuote(null);
        setQuoteTick((n) => n + 1);
        void loadCatalog();
      } else if (e.latestQuote) {
        setQuote(e.latestQuote);
        setQuotedRevision(purchaseRevision.current);
      } else {
        setQuoteTick((n) => n + 1);
        void loadCatalog();
      }
    },
  });

  const changeQuantity = (p: Product, n: number) => {
    if (flow.pending) {
      setToast('Vui lòng kiểm tra kết quả đơn đang chờ trước khi sửa giỏ.');
      return;
    }
    const prev = cartRef.current.find((i) => i.productId === p.id);
    if (n <= 0) {
      setCart((items) => items.filter((i) => i.productId !== p.id));
      if (prev) {
        setToast(`Đã bỏ ${p.name} khỏi giỏ.`, {
          label: 'Hoàn tác',
          run: () => setCart((items) => (items.some((i) => i.productId === p.id) ? items : [...items, prev])),
        });
      }
      return;
    }
    if (p.active === false || !p.stock) {
      setToast('Sản phẩm hiện đã hết hàng hoặc ngừng bán.');
      return;
    }
    const value = Math.min(n, p.stock, 99);
    if (!prev) setPrices((v) => ({ ...v, [p.id]: p.price }));
    setCart((items) =>
      items.some((i) => i.productId === p.id)
        ? items.map((i) => (i.productId === p.id ? { ...i, quantity: value } : i))
        : [...items, { productId: p.id, quantity: value }]
    );
    if (!prev) setToast(`Đã thêm ${p.name} vào giỏ.`, { label: 'Xem giỏ', run: () => go('cart') });
    else if (value === Math.min(p.stock, 99)) setToast('Bạn đã chọn hết số lượng hiện có hoặc đạt giới hạn 99 phần.');
  };

  const toggleMustHave = (productId: string, checked: boolean) => {
    setCart((items) =>
      items.map((i) =>
        i.productId === productId
          ? {
              ...i,
              isMustHave: checked || undefined,
              ...(checked ? { preapprovedSubProductId: undefined, preapprovedSubMaxPriceVnd: undefined } : {}),
            }
          : i
      )
    );
  };

  const setPreapprovedSubstitute = (productId: string, sub: Product | null) => {
    setCart((items) =>
      items.map((i) =>
        i.productId === productId
          ? {
              ...i,
              preapprovedSubProductId: sub ? sub.id : undefined,
              preapprovedSubMaxPriceVnd: sub ? sub.price : undefined,
            }
          : i
      )
    );
  };

  const toggleFavorite = (id: string) => {
    const had = favorites.includes(id);
    setFavorites((v) => (had ? v.filter((x) => x !== id) : [...v, id]));
    setToast(
      had ? 'Đã bỏ khỏi yêu thích.' : 'Đã lưu vào yêu thích.',
      had && page === 'favorites' ? { label: 'Hoàn tác', run: () => setFavorites((v) => (v.includes(id) ? v : [...v, id])) } : undefined
    );
  };

  const visible = useMemo(() => {
    const norm = (s: string) => s.toLowerCase().normalize('NFD').replace(/[\u0300-\u036f]/g, '').replace(/đ/g, 'd');
    let result = products.filter(
      (p) =>
        p.active !== false &&
        catalog?.categories.some((c) => c.id === p.categoryId) &&
        (page !== 'favorites' || favorites.includes(p.id)) &&
        (page !== 'catalog' || category === 'all' || p.categoryId === category) &&
        (!onlySale || page !== 'catalog' || p.originalPrice > p.price) &&
        norm(`${p.name} ${p.origin}`).includes(norm(term))
    );
    if (sort === 'price-asc') result = [...result].sort((a, b) => a.price - b.price);
    if (sort === 'price-desc') result = [...result].sort((a, b) => b.price - a.price);
    return result;
  }, [products, catalog, page, favorites, category, onlySale, term, sort]);

  const connectZalo = async () => {
    try {
      const p = await getZaloProfile();
      setProfile(p);
      setCustomer((c) => ({ ...c, name: p.name || c.name }));
      if (api.isLiveMode()) {
        const verified = await api.verifyZaloAccount({ displayName: p.name, avatar: p.avatar }).catch(() => null);
        if (verified) setVerifiedAccount(verified);
      }
      setToast('Đã lấy tên hiển thị từ Zalo.');
    } catch (e) {
      setToast((e as Error).message);
    }
  };

  const claimSessionOrders = async () => {
    try {
      const res = await api.claimGuestOrders();
      await loadOrders();
      setToast(
        res.claimedCount > 0
          ? `Đã liên kết ${res.claimedCount} đơn hàng trên thiết bị này vào tài khoản.`
          : 'Không có đơn vãng lai mới cần liên kết.'
      );
    } catch (e) {
      setToast((e as Error).message);
    }
  };

  const logoutAccount = async () => {
    await api.logoutAccount();
    setVerifiedAccount(null);
    setLoyalty(null);
    setProfile(null);
    setOrders([]);
    setOrderId(null);
    setAgreements((a) => ({ ...a, redeemPoints: 0 }));
    setToast('Đã đăng xuất và xóa dữ liệu hiển thị của tài khoản trên thiết bị này.');
  };

  const lookupLostOrder = async (orderCode: string, recipientPhone: string) => {
    const found = await api.lookupVerifyOrder(orderCode, recipientPhone);
    setOrders((prev) => [found, ...prev.filter((o) => o.id !== found.id)]);
    setOrderId(found.id);
    setToast(`Đã tìm thấy đơn ${found.id}.`);
  };

  const deleteTrialOrder = (id: string) => {
    api.deleteDeviceTrialOrder(id);
    refreshTrialOrders();
    if (orderId === id) setOrderId(null);
    setToast('Đã xóa đơn thử trên thiết bị.');
  };

  const applyCoupon = async () => {
    if (couponBusy) return;
    const code = couponDraft.trim().toUpperCase();
    setCouponError('');
    if (!code) {
      setCoupon('');
      return;
    }
    const revision = purchaseRevision.current;
    setCouponBusy(true);
    try {
      await api.quote(cart, code, agreements, deliveryArea);
      if (revision !== purchaseRevision.current) {
        setCouponError('Giỏ vừa thay đổi. Vui lòng áp dụng lại mã cho giỏ hiện tại.');
        return;
      }
      setCoupon(code);
      setToast(`Đã kiểm tra mã ${code}. Đang cập nhật tổng cho giỏ hiện tại.`);
    } catch (e) {
      if (revision === purchaseRevision.current) setCouponError((e as Error).message);
    } finally {
      setCouponBusy(false);
    }
  };

  const retryCart = () => {
    setSubmitError('');
    void loadCatalog();
    setQuoteTick((n) => n + 1);
  };
  const clearDraft = () => {
    setCustomer({ name: '', phone: '', address: '', note: '' });
    setDeliveryArea('');
    setSubmitError('');
    setFieldErrors({});
    setToast('Đã xóa thông tin nhận hàng lưu tạm.');
  };
  const beginCheckout = () => {
    if (!quote || !quoteValid || quoteError || couponBusy || cartIssues.length || priceChanges.length || flow.pending || !online || cartRefreshing) {
      return;
    }
    setSubmitError('');
    setFieldErrors({});
    setCheckout(true);
  };
  const acknowledgePrices = () => setPrices((p) => ({ ...p, ...Object.fromEntries(products.map((p) => [p.id, p.price])) }));

  const replaceUnavailable = (sourceId: string, candidate: Product) => {
    const source = products.find((p) => p.id === sourceId);
    const replacement = products.find((p) => p.id === candidate.id);
    if (flow.pending || !online || cartRefreshing || !source || !replacement || source.id === replacement.id) return;
    if (source.active !== false && activeCategories.has(source.categoryId) && source.stock > 0) return;
    if (
      replacement.categoryId !== source.categoryId ||
      replacement.active === false ||
      !activeCategories.has(replacement.categoryId) ||
      replacement.stock < 1 ||
      replacement.price !== candidate.price
    ) {
      return;
    }
    if (!cartRef.current.some((i) => i.productId === sourceId) || cartRef.current.some((i) => i.productId === replacement.id)) {
      return;
    }
    setCart((items) => {
      if (items.some((i) => i.productId === replacement.id)) return items;
      return items.map((i) => (i.productId === sourceId ? { productId: replacement.id, quantity: 1 } : i));
    });
    setPrices((values) => ({ ...values, [replacement.id]: replacement.price }));
    setToast(`Đã đổi sang 1 phần ${replacement.name}.`);
  };

  const fixCartIssue = (id: string, max: number) => {
    const p = products.find((p) => p.id === id);
    if (max && p) changeQuantity(p, max);
    else setCart((c) => c.filter((i) => i.productId !== id));
  };

  const reorder = (order: Order) => {
    if (flow.pending) {
      setToast('Vui lòng kiểm tra đơn đang chờ trước khi sửa giỏ.');
      return;
    }
    setOrderId(null);
    setReorderOrder(order);
  };

  const confirmReorder = (items: CartItem[], fresh: Product[], replaceExistingCart = false) => {
    if (flow.pending) return;
    setCart((current) => {
      const next = replaceExistingCart ? [] : current.map((i) => ({ ...i }));
      for (const line of items) {
        const p = fresh.find((p) => p.id === line.productId);
        if (!p || p.active === false) continue;
        const existing = next.find((i) => i.productId === p.id);
        const room = Math.max(0, Math.min(p.stock, 99) - (existing?.quantity || 0));
        const n = Math.min(room, line.quantity);
        if (!n) continue;
        if (existing) existing.quantity += n;
        else next.push({ productId: p.id, quantity: n });
      }
      return next;
    });
    setPrices((v) => ({
      ...(replaceExistingCart ? {} : v),
      ...Object.fromEntries(items.map((i) => [i.productId, fresh.find((p) => p.id === i.productId)!.price])),
    }));
    setReorderOrder(null);
    setReorderNotes([
      replaceExistingCart
        ? 'Giỏ hàng đã được thay mới bằng các món đã chọn theo giá và tồn hiện tại.'
        : 'Các món đã chọn được thêm theo giá và tồn hiện tại; giỏ cũ được giữ nguyên.',
    ]);
    void loadCatalog();
    go('cart');
    setToast('Đã cập nhật giỏ hàng. Kiểm tra giỏ trước khi đặt.');
  };

  const clearCart = () => {
    setCart([]);
    setClearConfirm(false);
    setToast('Đã xóa toàn bộ giỏ hàng.');
  };
  const resetFilters = () => {
    setCategory('all');
    setSearch('');
    setTerm('');
    setSort('featured');
    setOnlySale(false);
  };
  const saveCoupon = (code = content.promotions[0]?.code) => {
    if (!code) return;
    setCouponDraft(code);
    saveLocal('vn-saved-coupon', code);
    setToast(`Đã lưu mã ${code}. Chỉ áp dụng khi giỏ đủ điều kiện.`);
  };
  const renewSession = async () => {
    try {
      await api.newSession();
      setSessionExpired(false);
      setVerifiedAccount(null);
      setOrders([]);
      setOrdersError('');
      setQuoteTick((n) => n + 1);
      if (page === 'orders') void loadOrders();
      setToast('Đã tạo phiên mới. Giỏ hàng của bạn vẫn được giữ.');
    } catch (e) {
      setToast((e as Error).message);
    }
  };

  return {
    isLiveMode: api.isLiveMode(),
    loyalty,
    agreements,
    setAgreements,
    toggleMustHave,
    setPreapprovedSubstitute,
    verifiedAccount,
    claimSessionOrders,
    logoutAccount,
    lookupLostOrder,
    trialOrders,
    deleteTrialOrder,
    refreshTrialOrders,
    savedRecipient,
    rememberRecipient,
    setRememberRecipient,
    removeSavedRecipient,
    setToastPaused,
    delivery,
    deliveryReview,
    acceptDeliveryQuote: () => {
      if (quoteValid && quote) setDeliveryReview('');
    },
    ordersUpdatedAt,
    reorderOrder,
    setReorderOrder,
    confirmReorder,
    deliveryPicker,
    setDeliveryPicker,
    deliveryAreas,
    deliveryInvalid,
    chooseDeliveryArea,
    retryCart,
    clearDraft,
    sessionExpired,
    renewSession,
    page,
    catalog,
    loadError,
    loadCatalog,
    cart,
    setCart,
    cartCount: cart.reduce((n, i) => n + i.quantity, 0),
    subtotal: cart.reduce((n, i) => n + (products.find((p) => p.id === i.productId)?.price || 0) * i.quantity, 0),
    quantity: (id: string) => cart.find((i) => i.productId === id)?.quantity || 0,
    products: products.filter((p) => p.active !== false && activeCategories.has(p.categoryId)),
    allProducts: products,
    favorites,
    category,
    setCategory,
    search,
    setSearch,
    sort,
    setSort,
    onlySale,
    setOnlySale,
    selected,
    setSelected,
    checkout,
    setCheckout,
    coupon,
    setCoupon,
    couponDraft,
    setCouponDraft,
    couponError,
    couponBusy,
    applyCoupon,
    quote: quoteValid ? quote : null,
    quoteError,
    customer,
    setCustomer,
    orders,
    ordersLoading,
    ordersError,
    loadOrders,
    success,
    setSuccess,
    busy: flow.busy,
    submitError,
    setSubmitError,
    toast,
    setToast,
    toastAction,
    policy,
    setPolicy,
    profile,
    go,
    browse,
    searchProducts,
    changeQuantity,
    toggleFavorite,
    visible,
    connectZalo,
    fieldErrors,
    deliveryArea,
    setDeliveryArea,
    online,
    flow,
    beginCheckout,
    priceChanges,
    acknowledgePrices,
    cartIssues,
    fixCartIssue,
    replaceUnavailable,
    cartRefreshing,
    clearConfirm,
    setClearConfirm,
    clearCart,
    resetFilters,
    saveCoupon,
    orderId,
    setOrderId,
    reorder,
    reorderNotes,
    setReorderNotes,
    setOrders,
  };
}
