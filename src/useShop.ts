import { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import { api, ApiError, readLocal, saveLocal, clearLocal } from './services/api';
import { getZaloProfile } from './services/zalo';
import { readDraft } from './Checkout';
import { useOrderFlow } from './useOrderFlow';
import type { CartItem, Catalog, LoyaltyProfile, Order, Product, Quote } from './types';
export type Page = 'home'|'catalog'|'favorites'|'cart'|'orders'|'account'|'admin';
const pages:Page[]=['home','catalog','favorites','cart','orders','account','admin'];
const route=():Page=>{const p=location.hash.slice(2).split('?')[0] as Page;return pages.includes(p)?p:'home';};
function sessionRead<T>(key:string, fallback:T):T{try{return JSON.parse(sessionStorage.getItem(key)||'null')??fallback;}catch{return fallback;}}
const initialCart=()=>{const v=readLocal<unknown>('vn-cart',[]);return Array.isArray(v)?v.filter((i):i is CartItem=>typeof i?.productId==='string'&&Number.isInteger(i?.quantity)&&i.quantity>0&&i.quantity<=99):[];};
export default function useShop(){
  const browseState=sessionRead('vn-browse',{category:'all',search:'',sort:'featured',onlySale:false});
  const [page,setPage]=useState<Page>(route);const [catalog,setCatalog]=useState<Catalog|null>(null);const [loadError,setLoadError]=useState('');
  const [cart,setCart]=useState<CartItem[]>(initialCart);const cartRef=useRef(cart);cartRef.current=cart;
  const [prices,setPrices]=useState<Record<string,number>>(()=>readLocal('vn-cart-prices',{}));
  const [favorites,setFavorites]=useState<string[]>(()=>{const v=readLocal<unknown>('vn-favorites',[]);return Array.isArray(v)?v.filter(i=>typeof i==='string'):[];});
  const [category,setCategory]=useState(browseState.category);const [search,setSearch]=useState(browseState.search);const [term,setTerm]=useState(browseState.search);const [sort,setSort]=useState(browseState.sort);const [onlySale,setOnlySale]=useState(browseState.onlySale);
  const [selected,setSelectedState]=useState<Product|null>(null);const [checkout,setCheckout]=useState(false);
  const [coupon,setCoupon]=useState('');const [couponDraft,setCouponDraft]=useState(()=>readLocal('vn-saved-coupon',''));const [couponError,setCouponError]=useState('');const [couponBusy,setCouponBusy]=useState(false);
  const [quote,setQuote]=useState<Quote|null>(null);const [quoteError,setQuoteError]=useState('');const [quoteTick,setQuoteTick]=useState(0);
  const [customer,setCustomer]=useState(readDraft);const [deliveryArea,setDeliveryArea]=useState('');const [deliverySlot,setDeliverySlot]=useState('');
  const [redeemPoints,setRedeemPoints]=useState(0);const [loyalty,setLoyalty]=useState<LoyaltyProfile|null>(null);const lastLoggedTerm=useRef('');
  const [orders,setOrders]=useState<Order[]>([]);const [ordersLoading,setOrdersLoading]=useState(false);const [ordersError,setOrdersError]=useState('');const [orderId,setOrderId]=useState<string|null>(null);
  const [success,setSuccess]=useState<Order|null>(null);const [submitError,setSubmitError]=useState('');const [fieldErrors,setFieldErrors]=useState<Record<string,string>>({});
  const [toast,setToastState]=useState('');const [toastAction,setToastAction]=useState<{label:string;run:()=>void}|null>(null);
  const [policy,setPolicy]=useState<'delivery'|'privacy'|null>(null);const [profile,setProfile]=useState<{name:string;avatar?:string}|null>(null);
  const [online,setOnline]=useState(navigator.onLine);const [clearConfirm,setClearConfirm]=useState(false);const [cartRefreshing,setCartRefreshing]=useState(false);
  const [sessionExpired,setSessionExpired]=useState(false);
  useEffect(()=>{const fn=()=>setSessionExpired(true);window.addEventListener('vn-session-expired',fn);return()=>window.removeEventListener('vn-session-expired',fn);},[]);
  const [reorderNotes,setReorderNotes]=useState<string[]>([]);const scroll=useRef<Record<string,number>>({});const routeRef=useRef(page);const productEntry=useRef(false);
  const toastId=useRef(0);
  const setToast=(text:string,action?:{label:string;run:()=>void})=>{toastId.current++;setToastState(text);setToastAction(action||null);};
  useEffect(()=>{if(!toast)return;const id=setTimeout(()=>{setToastState('');setToastAction(null);},toastAction?.label==='Hoàn tác'?6500:3500);return()=>clearTimeout(id);},[toast,toastAction]);
  const loadCatalog=useCallback(async()=>{try{const data=await api.catalog();setCatalog(data);setLoadError('');return data;}catch(e){setLoadError((e as Error).message);return null;}},[]);
  useEffect(()=>{void loadCatalog();},[loadCatalog]);
  useEffect(()=>{const update=()=>setOnline(navigator.onLine);window.addEventListener('online',update);window.addEventListener('offline',update);return()=>{window.removeEventListener('online',update);window.removeEventListener('offline',update);};},[]);
  useEffect(()=>{const t=setTimeout(()=>setTerm(search),300);return()=>clearTimeout(t);},[search]);
  useEffect(()=>{try{sessionStorage.setItem('vn-browse',JSON.stringify({category,search,sort,onlySale}));}catch{}},[category,search,sort,onlySale]);
  useEffect(()=>{saveLocal('vn-cart',cart);},[cart]);useEffect(()=>{saveLocal('vn-cart-prices',prices);},[prices]);useEffect(()=>{saveLocal('vn-favorites',favorites);},[favorites]);
  useEffect(()=>{try{sessionStorage.setItem('vn-checkout-draft',JSON.stringify(customer));}catch{}setFieldErrors({});},[customer]);
  const loadOrders=useCallback(async()=>{setOrdersLoading(true);try{setOrders(await api.orders());setOrdersError('');}catch(e){setOrdersError((e as Error).message);}finally{setOrdersLoading(false);}},[]);
  const loadLoyalty=useCallback(async(phone='')=>{if(!navigator.onLine)return null;try{const d=await api.loyalty(phone);setLoyalty(d);return d;}catch{return null;}},[]);
  useEffect(()=>{if(page==='account')void loadLoyalty(customer.phone.trim());},[page,loadLoyalty,customer.phone]);
  useEffect(()=>{if(!checkout)return;const ph=customer.phone.trim();if(/^0[35789]\d{8}$/.test(ph))void loadLoyalty(ph);else setRedeemPoints(0);},[checkout,customer.phone,loadLoyalty]);
  useEffect(()=>{
    const sync=()=>{
      const prev=routeRef.current;const next=route();
      if(next!==prev){
        scroll.current[prev]=window.scrollY;routeRef.current=next;setPage(next);
        requestAnimationFrame(()=>window.scrollTo({top:scroll.current[next]||0}));
        if(prev==='admin'&&next!=='admin'){void loadCatalog();setQuoteTick(n=>n+1);}
        if(next==='orders')void loadOrders();
      }
      const id=new URLSearchParams(location.hash.split('?')[1]||'').get('product');setSelectedState(catalog?.products.find(p=>p.id===id)||null);
    };sync();window.addEventListener('hashchange',sync);return()=>window.removeEventListener('hashchange',sync);
  },[catalog,loadCatalog,loadOrders]);
  const go=(p:Page)=>{if(location.hash.includes('?product=')){history.replaceState(null,'',`#/${route()}`);productEntry.current=false;setSelectedState(null);}if(p===route()){window.scrollTo({top:scroll.current[p]||0});return;}setCheckout(false);setOrderId(null);location.hash=`/${p}`;};
  const setSelected=(p:Product|null)=>{if(p){productEntry.current=true;location.hash=`/${route()}?product=${encodeURIComponent(p.id)}`;setSelectedState(p);}else{setSelectedState(null);if(new URLSearchParams(location.hash.split('?')[1]||'').has('product')){if(productEntry.current){productEntry.current=false;history.back();}else{history.replaceState(null,'',`#/${route()}`);}}}};
  const browse=(id='all',sale=false)=>{setCategory(id);setOnlySale(sale);setSearch('');setTerm('');scroll.current.catalog=0;go('catalog');};
  const searchProducts=()=>{setCategory('all');setOnlySale(false);setTerm(search);scroll.current.catalog=0;go('catalog');};
  const activeCatIds=useMemo(()=>new Set((catalog?.categories||[]).map(c=>c.id)),[catalog]);
  const products=catalog?.products||[];
  const activeProducts=useMemo(()=>products.filter(p=>p.active!==false&&(!activeCatIds.size||activeCatIds.has(p.categoryId))),[products,activeCatIds]);
  useEffect(()=>{document.body.classList.toggle('has-quick-cart',cart.length>0&&!['cart','admin'].includes(page)&&!selected&&!checkout);return()=>document.body.classList.remove('has-quick-cart');},[cart.length,page,selected,checkout]);
  const priceChanges=cart.flatMap(i=>{const p=products.find(p=>p.id===i.productId);return p&&prices[p.id]!==undefined&&prices[p.id]!==p.price?[{product:p,old:prices[p.id]}]:[];});
  const cartIssues=cart.flatMap(i=>{const p=products.find(p=>p.id===i.productId);return !p||p.active===false?[{id:i.productId,text:`${p?.name||'Sản phẩm'} không còn bán.`,max:0}]:i.quantity>Math.min(p.stock,99)?[{id:p.id,text:`${p.name} chỉ còn ${p.stock} phần.`,max:Math.min(p.stock,99)}]:[];});
  useEffect(()=>{if(page!=='orders')return;void loadOrders();const timer=setInterval(()=>{if(document.visibilityState==='visible'&&navigator.onLine)void loadOrders();},20000);return()=>clearInterval(timer);},[page,loadOrders]);
  useEffect(()=>{if(page!=='cart')return;let active=true;setCartRefreshing(true);void loadCatalog().finally(()=>{if(active)setCartRefreshing(false);});return()=>{active=false;};},[page,loadCatalog]);
  useEffect(()=>{
    const refresh=()=>{if(navigator.onLine){void loadCatalog();setQuoteTick(n=>n+1);if(routeRef.current==='orders')void loadOrders();}};
    const onStorage=(e:StorageEvent)=>{if(e.key==='km-catalog-sync-ts')refresh();};
    let bc:BroadcastChannel|null=null;
    try{if(typeof BroadcastChannel!=='undefined'){bc=new BroadcastChannel('konni-mart-catalog');bc.onmessage=()=>refresh();}}catch{}
    window.addEventListener('focus',refresh);window.addEventListener('online',refresh);
    window.addEventListener('km-catalog-updated',refresh);window.addEventListener('storage',onStorage);
    return()=>{
      window.removeEventListener('focus',refresh);window.removeEventListener('online',refresh);
      window.removeEventListener('km-catalog-updated',refresh);window.removeEventListener('storage',onStorage);
      bc?.close();
    };
  },[loadCatalog,loadOrders]);
  useEffect(()=>{
    if(page!=='cart'&&!checkout)return;if(!cart.length){setQuote(null);setQuoteError('');return;}
    let active=true;setQuote(null);setQuoteError('');
    const ph=customer.phone.trim();const pts=redeemPoints>0&&/^0[35789]\d{8}$/.test(ph)?redeemPoints:0;
    const timer=setTimeout(async()=>{try{const q=await api.quote(cart,coupon,pts>0?ph:undefined,pts>0?pts:undefined);if(active)setQuote(q);}catch(e){if(!active)return;const err=e as ApiError;
      if(pts>0&&err.status===400){setRedeemPoints(0);setToast(err.message);}
      else if(coupon&&err.status===400){setCoupon('');setCouponError(`Mã đã bỏ: ${err.message}`);setToast(`Giỏ không còn đủ điều kiện dùng ${coupon}.`);}else setQuoteError(err.message);
    }},180);return()=>{active=false;clearTimeout(timer);};
  },[cart,coupon,redeemPoints,customer.phone,page,checkout,online,quoteTick]);
  const flow=useOrderFlow({cart,coupon,quote,deliveryArea,deliverySlot,redeemPoints,onSuccess:(order,intent)=>{
    setCart(items=>items.flatMap(i=>{const n=i.quantity-(intent.items.find(l=>l.productId===i.productId)?.quantity||0);return n>0?[{...i,quantity:n}]:[];}));
    setSuccess(order);setCheckout(false);setCoupon('');setCouponDraft('');setDeliverySlot('');setRedeemPoints(0);clearLocal('vn-saved-coupon');setCustomer({name:'',phone:'',address:'',note:''});try{sessionStorage.removeItem('vn-checkout-draft');}catch{}
    void loadCatalog();go('orders');void loadOrders();
  },onError:e=>{setSubmitError(e.message);setCheckout(true);setFieldErrors(Object.fromEntries(e.details.map(d=>[d.field.replace('customer.',''),d.message])));if(e.latestQuote)setQuote(e.latestQuote);else{setQuoteTick(n=>n+1);void loadCatalog();}}});
  const changeQuantity=(p:Product,n:number)=>{
    if(flow.pending){setToast('Vui lòng kiểm tra kết quả đơn đang chờ trước khi sửa giỏ.');return;}
    const prev=cartRef.current.find(i=>i.productId===p.id);if(n<=0){setCart(items=>items.filter(i=>i.productId!==p.id));if(prev)setToast(`Đã bỏ ${p.name} khỏi giỏ.`,{label:'Hoàn tác',run:()=>setCart(items=>items.some(i=>i.productId===p.id)?items:[...items,prev])});return;}
    if(p.active===false||!p.stock){setToast('Sản phẩm hiện đã hết hàng hoặc ngừng bán.');return;}
    const value=Math.min(n,p.stock,99);if(!prev)setPrices(v=>({...v,[p.id]:p.price}));
    setCart(items=>items.some(i=>i.productId===p.id)?items.map(i=>i.productId===p.id?{...i,quantity:value}:i):[...items,{productId:p.id,quantity:value}]);
    if(!prev)setToast(`Đã thêm ${p.name} vào giỏ.`,{label:'Xem giỏ',run:()=>go('cart')});
    else if(value===Math.min(p.stock,99))setToast('Bạn đã chọn hết số lượng hiện có hoặc đạt giới hạn 99 phần.');
  };
  const toggleFavorite=(id:string)=>{const had=favorites.includes(id);setFavorites(v=>had?v.filter(x=>x!==id):[...v,id]);setToast(had?'Đã bỏ khỏi yêu thích.':'Đã lưu vào yêu thích.',had&&page==='favorites'?{label:'Hoàn tác',run:()=>setFavorites(v=>v.includes(id)?v:[...v,id])}:undefined);};
  const visible=useMemo(()=>{const norm=(s:string)=>s.toLowerCase().normalize('NFD').replace(/[\u0300-\u036f]/g,'').replace(/đ/g,'d');let result=activeProducts.filter(p=>(page!=='favorites'||favorites.includes(p.id))&&(page!=='catalog'||category==='all'||p.categoryId===category)&&(!onlySale||page!=='catalog'||p.originalPrice>p.price)&&norm(`${p.name} ${p.origin}`).includes(norm(term)));if(sort==='price-asc')result=[...result].sort((a,b)=>a.price-b.price);if(sort==='price-desc')result=[...result].sort((a,b)=>b.price-a.price);return result;},[activeProducts,page,favorites,category,onlySale,term,sort]);
  useEffect(()=>{
    const q=term.trim();if(!online||!catalog||q.length<2||lastLoggedTerm.current===q)return;
    lastLoggedTerm.current=q;
    const norm=(s:string)=>s.toLowerCase().normalize('NFD').replace(/[\u0300-\u036f]/g,'').replace(/đ/g,'d');
    const hits=activeProducts.filter(p=>norm(`${p.name} ${p.origin}`).includes(norm(q))).length;
    api.trackSearch(q,hits);
  },[term,online,catalog,activeProducts]);
  const connectZalo=async()=>{try{const p=await getZaloProfile();setProfile(p);setCustomer(c=>({...c,name:p.name||c.name}));setToast('Đã lấy tên hiển thị từ Zalo.');}catch(e){setToast((e as Error).message);}};
  const applyCoupon=async()=>{if(couponBusy)return;const code=couponDraft.trim().toUpperCase();setCouponError('');if(!code){setCoupon('');return;}setCouponBusy(true);try{const q=await api.quote(cart,code);setCoupon(code);setQuote(q);setToast(`Đã áp dụng ${code}.`);}catch(e){setCouponError((e as Error).message);}finally{setCouponBusy(false);}};
  const beginCheckout=()=>{if(cartIssues.length||priceChanges.length||flow.pending||!online||cartRefreshing)return;setSubmitError('');setFieldErrors({});setCheckout(true);};
  const acknowledgePrices=()=>setPrices(p=>({...p,...Object.fromEntries(products.map(p=>[p.id,p.price]))}));
  const fixCartIssue=(id:string,max:number)=>{const p=products.find(p=>p.id===id);if(max&&p)changeQuantity(p,max);else setCart(c=>c.filter(i=>i.productId!==id));};
  const reorder=async(order:Order)=>{const fresh=await loadCatalog();if(!fresh){setToast('Chưa kiểm tra được giá và tồn kho. Vui lòng thử lại.');return;}const next=[...cartRef.current];const notes:string[]=[];const snapshot:Record<string,number>={};
    for(const line of order.items){const p=fresh.products.find(p=>p.id===line.productId);if(!p||p.active===false||!p.stock){notes.push(`${line.name}: không còn bán hoặc hết hàng.`);continue;}const index=next.findIndex(i=>i.productId===p.id);const current=index<0?0:next[index].quantity;const amount=Math.min(current+line.quantity,p.stock,99);if(index<0)next.push({productId:p.id,quantity:amount});else next[index]={productId:p.id,quantity:amount};snapshot[p.id]=p.price;if(amount-current<line.quantity)notes.push(`${p.name}: chỉ thêm được ${Math.max(0,amount-current)} phần.`);if(p.price!==line.price)notes.push(`${p.name}: giá hiện tại ${p.price.toLocaleString('vi-VN')}đ, khác đơn cũ.`);}
    setPrices(v=>({...v,...snapshot}));setCart(next);setOrderId(null);setReorderNotes(notes);go('cart');setToast('Đã cập nhật giỏ theo giá và tồn kho hiện tại.');};
  const clearCart=()=>{setCart([]);setClearConfirm(false);setToast('Đã xóa toàn bộ giỏ hàng.');};
  const resetFilters=()=>{setCategory('all');setSearch('');setTerm('');setSort('featured');setOnlySale(false);};
  const saveCoupon=()=>{const code=catalog?.promotions?.[0]?.code||'VUON10';setCouponDraft(code);saveLocal('vn-saved-coupon',code);setToast(`Đã lưu mã ${code}. Chỉ áp dụng khi giỏ đủ điều kiện.`);};
  const renewSession=async()=>{try{await api.newSession();setSessionExpired(false);setOrders([]);setOrdersError('');setQuoteTick(n=>n+1);if(page==='orders')void loadOrders();setToast('Đã tạo phiên mới. Giỏ hàng của bạn vẫn được giữ.');}catch(e){setToast((e as Error).message);}};
  return {sessionExpired,renewSession,page,catalog,loadError,loadCatalog,cart,setCart,cartCount:cart.reduce((n,i)=>n+i.quantity,0),subtotal:cart.reduce((n,i)=>n+(products.find(p=>p.id===i.productId)?.price||0)*i.quantity,0),quantity:(id:string)=>cart.find(i=>i.productId===id)?.quantity||0,products:activeProducts,allProducts:products,favorites,category,setCategory,search,setSearch,sort,setSort,onlySale,setOnlySale,selected,setSelected,checkout,setCheckout,coupon,setCoupon,couponDraft,setCouponDraft,couponError,couponBusy,applyCoupon,quote,quoteError,customer,setCustomer,orders,ordersLoading,ordersError,loadOrders,success,setSuccess,busy:flow.busy,submitError,setSubmitError,toast,setToast,toastAction,policy,setPolicy,profile,go,browse,searchProducts,changeQuantity,toggleFavorite,visible,connectZalo,fieldErrors,deliveryArea,setDeliveryArea,deliverySlot,setDeliverySlot,redeemPoints,setRedeemPoints,loyalty,loadLoyalty,online,flow,beginCheckout,priceChanges,acknowledgePrices,cartIssues,fixCartIssue,cartRefreshing,clearConfirm,setClearConfirm,clearCart,resetFilters,saveCoupon,orderId,setOrderId,reorder,reorderNotes,setReorderNotes,setOrders};
}
