import { useState } from 'react';
import { ArrowRight, ArrowUpRight, Basket, Check, CheckCircle, Crown, Heart, House, Leaf, List, MagnifyingGlass, MapPin, Package, Phone, ShieldCheck, ShoppingBag, SquaresFour, Truck, User, X } from '@phosphor-icons/react';
import { Empty, Image, Modal, ProductCard, Quantity, SectionTitle, money } from './components';
import type { Product } from './types';
import useShop from './useShop';
import Checkout from './Checkout';
import OrderDetail from './OrderDetail';
import CartPage from './CartPage';
import OrdersPage from './OrdersPage';
import Admin from './Admin';
import Brand from './Brand';
import SearchBox from './SearchBox';
import ProductDetail from './ProductDetail';
import Toast from './Toast';
export default function App() {
  const s=useShop();
  const [lookupPhone,setLookupPhone]=useState('');
  const {page,catalog,loadError,loadCatalog,cartCount,subtotal,quantity,products,favorites,category,setCategory,search,setSearch,sort,setSort,onlySale,setOnlySale,selected,setSelected,checkout,setCheckout,quote,quoteError,customer,setCustomer,success,setSuccess,busy,submitError,toast,setToast,policy,setPolicy,profile,go,browse,changeQuantity,toggleFavorite,visible,connectZalo}=s;
  const sf=catalog?.storefront;const del=catalog?.delivery;
  const freeThreshold=del?.freeShipThreshold??300000;const shipFee=del?.shippingFee??25000;
  const primaryPromo=catalog?.promotions?.[0];
  const heroBanner=sf?.banners?.find(b=>b.id==='hero-main'&&b.active!==false);
  const sideBanner=sf?.banners?.find(b=>b.id==='side-fruit'&&b.active!==false);
  const featuredIds=sf?.featuredProductIds?.length?sf.featuredProductIds:['salmon','milk','bread','juice'];
  const defaultBlocks=[{id:'hero',visible:true,order:1},{id:'benefits',visible:true,order:2},{id:'categories',visible:true,order:3},{id:'sale',visible:true,order:4},{id:'featured',visible:true,order:5}];
  const homeBlocks=(sf?.blocks?.length?sf.blocks:defaultBlocks).slice().sort((a,b)=>a.order-b.order).filter(b=>b.visible);
  const cards=(list:Product[])=><div className="product-grid">{list.map(p=><ProductCard key={p.id} product={p} quantity={quantity(p.id)} favorite={favorites.includes(p.id)} onFavorite={()=>toggleFavorite(p.id)} onOpen={()=>setSelected(p)} onQuantity={n=>changeQuantity(p,n)}/>)}</div>;
  if(page==='admin')return <div className="admin-shell"><header className="admin-shell-header"><a className="brand" href="#/admin" aria-label="KONNI MART — Quản trị"><Brand/></a><a className="admin-store-link" href="#/home">Về cửa hàng <ArrowUpRight size={17}/></a></header><main className="admin-workspace"><Admin/></main></div>;
  return <>
    <>{!s.online&&<div className="offline-banner" role="status">Bạn đang ngoại tuyến. Giỏ hàng vẫn được giữ; kết nối lại để đặt hàng.</div>}{loadError&&catalog&&<div className="offline-banner" role="status">Chưa cập nhật được dữ liệu mới. <button onClick={loadCatalog}>Thử lại</button></div>}</>
    <div className="announcement"><Leaf size={14} weight="fill"/><span>{sf?.announcement||'Tươi từ vườn · Lành đến nhà'}</span><span className="announcement-right">{freeThreshold>0?<>Miễn phí giao hàng cho đơn từ {money(freeThreshold)}</>:'Miễn phí giao hàng toàn cửa hàng'} <ArrowRight size={14}/></span></div>
    <header className="header"><div className="header-inner"><button className="brand" onClick={() => { setSearch(''); go('home'); }} aria-label="KONNI MART — Trang chủ"><Brand/></button><button className="delivery-address" onClick={() => setPolicy('delivery')}><MapPin size={23}/><span>Giao hàng tận nơi<strong>Chọn thực phẩm, nhận tại nhà</strong></span></button><SearchBox value={search} onChange={setSearch} products={products} onSearch={s.searchProducts} onProduct={setSelected} loading={!catalog}/><div className="header-actions"><button className="icon-button desktop-only" aria-label="Yêu thích" onClick={() => { setSearch(''); go('favorites'); }}><Heart size={25}/></button><button className="icon-button desktop-only" aria-label="Tài khoản" onClick={() => go('account')}><User size={25}/></button><button className="cart-trigger" onClick={() => go('cart')}><span className="cart-icon"><Basket size={26}/>{cartCount > 0 && <b>{cartCount}</b>}</span><span className="desktop-only">Giỏ hàng<strong>{money(subtotal)}</strong></span></button></div></div></header>
    <nav className="desktop-nav" aria-label="Danh mục chính"><div className="container nav-inner"><button className="all-categories" onClick={() => browse()}><List size={21}/> Tất cả danh mục</button>{catalog?.categories.map(c => <button key={c.id} onClick={() => browse(c.id)}>{c.name}</button>)}<button className="sale-nav" onClick={() => browse('all', true)}>Ưu đãi hôm nay <span>SALE</span></button></div></nav>
    <main className="container main-content" id="main-content">
      {loadError && !catalog ? <Empty title="Chưa kết nối được cửa hàng" description={`${loadError} Hãy kiểm tra backend đã chạy rồi thử lại.`} action="Thử kết nối lại" onAction={loadCatalog}/> : !catalog ? <div className="loading" role="status"><span className="spinner"/>Đang mang khu vườn đến bạn…</div> : <>
      {page === 'home' && homeBlocks.map(block => {
        if (block.id === 'hero') return <section key="hero" className="hero-grid">
          <div className="hero-main"><Image eager src={heroBanner?.image||'https://images.unsplash.com/photo-1542838132-92c53300491e?auto=format&fit=crop&w=1400&q=85'} alt={heroBanner?.title||'Rau củ tươi trong khu chợ'}/><div className="hero-content"><span className="hero-eyebrow"><span/> {sf?.heroEyebrow||'CHỌN TƯƠI. SỐNG LÀNH.'}</span><h1>{sf?.heroTitle||'Mang cả khu vườn về căn bếp nhỏ.'}</h1><p>{sf?.heroSubtitle||'Rau củ đúng mùa, thực phẩm chọn lọc. Một giỏ tươi ngon cho cả nhà.'}</p><button className="primary-button light" onClick={() => browse(heroBanner?.target||'vegetables')}>Đi chợ ngay <ArrowUpRight size={19}/></button><span className="hero-note"><Truck size={17}/> {freeThreshold>0?<>Miễn phí giao đơn từ {money(freeThreshold)}</>:'Miễn phí giao hàng'}</span></div></div>
          <div className="hero-side"><div className="side-promo"><div><span className="eyebrow">NGỌT LÀNH ĐÚNG MÙA</span><h2>{sideBanner?.title||'Trái cây tươi.\nNgày thêm vui.'}</h2><button className="text-button" onClick={() => browse(sideBanner?.target||'fruits')}>Khám phá ngay <ArrowRight size={17}/></button></div><Image eager src={sideBanner?.image||'https://images.unsplash.com/photo-1619566636858-adf3ef46400b?auto=format&fit=crop&w=600&q=85'} alt={sideBanner?.title||'Trái cây tươi theo mùa'}/></div>{primaryPromo && <div className="coupon-banner"><span className="coupon-stamp">{primaryPromo.type==='freeship'?'FREE':primaryPromo.type==='fixed'?`${Math.round((primaryPromo.fixedAmount||0)/1000)}K`:<>{primaryPromo.percent}<sup>%</sup></>}</span><div><span>THÊM TƯƠI, BỚT CHI</span><h3>Ưu đãi cho giỏ hàng của bạn</h3><p>Nhập <strong>{primaryPromo.code}</strong>{primaryPromo.minimum>0&&<> · Đơn từ {money(primaryPromo.minimum)}</>}</p><button onClick={s.saveCoupon}>Lưu mã ưu đãi <ArrowRight size={15}/></button></div></div>}</div>
        </section>;
        if (block.id === 'benefits') return <section key="benefits" className="benefits" aria-label="Cam kết cửa hàng">{[{ icon: Leaf, title: 'Tươi ngon mỗi ngày', text: 'Chọn lọc từ nguồn chất lượng' },{ icon: Truck, title: 'Giao đến tận nhà', text: freeThreshold>0?`Miễn phí cho đơn từ ${freeThreshold.toLocaleString('vi-VN')}đ`:'Miễn phí giao hàng' },{ icon: ShieldCheck, title: 'An tâm mua sắm', text: 'Thanh toán khi nhận hàng' },{ icon: Phone, title: 'Luôn sẵn sàng hỗ trợ', text: del?.supportPhone?`Hotline ${del.supportPhone}`:'Chăm chút từng đơn hàng' }].map(({icon: Icon,title,text}) => <div key={title}><Icon size={30} weight="light"/><span><strong>{title}</strong><small>{text}</small></span></div>)}</section>;
        if (block.id === 'categories') return <section key="categories" className="section categories-section"><SectionTitle label="BẾP NHÀ CẦN GÌ?" title="Đi chợ theo danh mục" action={() => browse()}/><div className="category-grid">{catalog.categories.map(c => <button className="category-card" key={c.id} onClick={() => browse(c.id)}><div className={`category-photo ${c.id}`}><Image src={c.image} alt={c.name}/><span><ArrowUpRight size={20}/></span></div><h3>{c.name}</h3><p>{c.subtitle}</p></button>)}</div></section>;
        if (block.id === 'sale') return <section key="sale" className="section sale-section"><SectionTitle label="GIÁ TỐT, CHỌN NGAY" title="Tươi ngon đang ưu đãi" action={() => browse('all',true)}/>{cards(products.filter(p => p.originalPrice > p.price).slice(0, 4))}</section>;
        if (block.id === 'featured') return <div key="featured"><section className="season-banner"><div><span className="eyebrow">TỪ NÔNG TRẠI ĐẾN BÀN ĂN</span><h2>Bữa ăn ngon bắt đầu<br/>từ nguyên liệu lành.</h2><p>Chọn rau củ cho bữa cơm trọn vị hôm nay.</p><button className="primary-button" onClick={() => browse('vegetables')}>Ghé gian rau củ <ArrowRight size={17}/></button></div><Image src="https://images.unsplash.com/photo-1518843875459-f738682238a6?auto=format&fit=crop&w=900&q=85" alt="Rau củ cho bữa ăn gia đình"/></section><section className="section"><SectionTitle label="THÊM VÀO GIỎ HÔM NAY" title="Gợi ý cho bếp nhà" action={() => browse()}/>{cards(products.filter(p => featuredIds.includes(p.id)))}</section></div>;
        return null;
      })}
      {(page === 'catalog' || page === 'favorites') && <section className="section catalogue"><div className="breadcrumbs"><button onClick={() => go('home')}>Trang chủ</button><span>/</span><span>{page === 'favorites' ? 'Yêu thích' : 'Cửa hàng'}</span></div><SectionTitle label={page === 'favorites' ? 'ĐỂ DÀNH CHO LẦN ĐI CHỢ TỚI' : 'CHỌN TƯƠI CHO BỮA ĂN NHÀ'} title={page === 'favorites' ? 'Sản phẩm yêu thích' : onlySale ? 'Ưu đãi hôm nay' : catalog.categories.find(c => c.id === category)?.name || 'Gian hàng KONNI MART'}/>{page === 'catalog' && <div className="category-chips"><button className={category === 'all' ? 'active' : ''} onClick={() => setCategory('all')}>Tất cả</button>{catalog.categories.map(c => <button key={c.id} className={category === c.id ? 'active' : ''} onClick={() => setCategory(c.id)}>{c.name}</button>)}</div>}{page==='catalog'&&(search||category!=='all'||onlySale)&&<div className="active-filters"><span>{search?'Tìm trong tất cả sản phẩm':'Bộ lọc đang áp dụng'}</span><button onClick={s.resetFilters}>Xóa tìm kiếm và bộ lọc</button></div>}<div className="catalogue-tools"><span>{visible.length} sản phẩm{search && ` cho “${search}”`}</span><div>{page === 'catalog' && <label className="checkbox"><input type="checkbox" checked={onlySale} onChange={e => setOnlySale(e.target.checked)}/>Đang giảm giá</label>}<select aria-label="Sắp xếp sản phẩm" value={sort} onChange={e => setSort(e.target.value)}><option value="featured">Gợi ý cho bạn</option><option value="price-asc">Giá tăng dần</option><option value="price-desc">Giá giảm dần</option></select></div></div>{visible.length ? cards(visible) : <Empty title={page === 'favorites' ? 'Chưa có sản phẩm yêu thích' : 'Chưa tìm thấy món bạn cần'} description={page === 'favorites' ? 'Chạm vào trái tim trên sản phẩm để lưu lại cho lần sau.' : 'Thử từ khóa khác hoặc xem tất cả gian hàng.'} action="Khám phá gian hàng" onAction={() => browse()}/>}</section>}
      {page === 'cart' && <CartPage shop={s}/>}
      {page === 'orders' && <OrdersPage shop={s}/>}
      {page === 'account' && <section className="account section"><div className="account-intro"><span className="account-avatar">{profile?.avatar ? <Image src={profile.avatar} alt={profile.name}/> : <User size={36}/>}</span><span className="eyebrow">CHÀO BẠN ĐẾN VỚI VƯỜN NHÀ</span><h1>{profile?.name || 'Hôm nay, mình ăn gì?'}</h1><p>Kết nối Zalo để điền nhanh tên người nhận, hoặc tiếp tục mua sắm bằng thông tin của bạn.</p><button className="primary-button" onClick={connectZalo}>Lấy tên từ Zalo <ArrowRight size={17}/></button></div>
        {s.loyalty?.enabled !== false && (
          <div className="notice-box" style={{ background: '#fff', border: '1px solid #ece3e6', borderRadius: 14, padding: 18, margin: '18px 0' }}>
            <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', flexWrap: 'wrap', gap: 10 }}>
              <strong style={{ display: 'flex', alignItems: 'center', gap: 8, fontSize: 15 }}>
                <Crown size={20} weight="fill" color="#c8102e" /> Thành viên KONNI MART · Hạng {s.loyalty?.tier?.name || 'Thành viên'}
              </strong>
              <span style={{ fontWeight: 700, color: '#c8102e', fontSize: 15 }}>{s.loyalty?.points ?? 0} điểm</span>
            </div>
            <p style={{ marginTop: 6, color: '#555' }}>
              Tích lũy hoàn tất: <strong>{money(s.loyalty?.totalSpent || 0)}</strong>
              {s.loyalty?.nextTier ? <> · Còn <strong>{money(Math.max(0, s.loyalty.nextTier.minSpend - (s.loyalty.totalSpent || 0)))}</strong> để lên hạng <strong>{s.loyalty.nextTier.name}</strong></> : ' · Đã đạt hạng cao nhất'}
            </p>
            {s.loyalty && (
              <small style={{ display: 'block', color: '#6b7280', marginTop: 4 }}>
                Quy tắc: Chi tiêu {money(s.loyalty.earnPerAmount)} = 1 điểm (×{s.loyalty.tier.bonusRate}) · 1 điểm đổi {money(s.loyalty.pointValue)} khi đặt hàng.
              </small>
            )}
            <form
              onSubmit={e => { e.preventDefault(); if (lookupPhone.trim()) void s.loadLoyalty(lookupPhone.trim()); }}
              style={{ display: 'flex', gap: 8, marginTop: 12, flexWrap: 'wrap' }}
            >
              <input
                type="tel"
                placeholder="Nhập SĐT (09xxxxxxxx) để tra cứu điểm…"
                value={lookupPhone}
                onChange={e => setLookupPhone(e.target.value)}
                style={{ flex: 1, minWidth: 200, padding: '9px 12px', borderRadius: 8, border: '1px solid #dfd2d7' }}
              />
              <button type="submit" className="primary-button" style={{ marginTop: 0 }}>Tra cứu điểm</button>
            </form>
            {s.loyalty && s.loyalty.ledger.length > 0 && (
              <div style={{ marginTop: 12, borderTop: '1px solid #f0e8eb', paddingTop: 10 }}>
                <strong style={{ fontSize: 12 }}>Lịch sử điểm gần đây ({s.loyalty.phone})</strong>
                {s.loyalty.ledger.slice(0, 4).map(l => (
                  <div key={l.id} style={{ display: 'flex', justifyContent: 'space-between', fontSize: 12, marginTop: 4 }}>
                    <span>{l.reason}</span>
                    <strong style={{ color: l.points_delta >= 0 ? '#15803d' : '#b91c1c' }}>{l.points_delta > 0 ? `+${l.points_delta}` : l.points_delta} điểm</strong>
                  </div>
                ))}
              </div>
            )}
          </div>
        )}
        <div className="account-menu">{[{ icon: Package, title:'Đơn hàng của tôi', fn:() => go('orders') },{ icon: Heart, title:'Sản phẩm yêu thích', fn:() => { setSearch(''); go('favorites'); } },{ icon: Truck, title:'Thông tin giao hàng', fn:() => setPolicy('delivery') },{ icon: ShieldCheck, title:'Quyền riêng tư', fn:() => setPolicy('privacy') }].map(({icon: Icon,title,fn}) => <button key={title} onClick={fn}><Icon size={23}/><span>{title}</span><ArrowRight size={18}/></button>)}</div><p className="account-note">Đơn hàng được lưu theo phiên trên thiết bị này. Xóa dữ liệu ứng dụng sẽ làm mất quyền truy cập lịch sử của phiên.</p></section>}
      </>}
    </main>
    <footer className="footer"><div className="container footer-inner"><div><button className="brand" onClick={() => go('home')}><Brand/></button><p>Một chút tươi lành.<br/>Một bữa cơm trọn vẹn.</p></div><div><strong>Ghé KONNI MART</strong><button onClick={() => browse()}>Tất cả sản phẩm</button><button onClick={() => browse('all',true)}>Ưu đãi hôm nay</button><button onClick={() => go('orders')}>Đơn hàng của bạn</button></div><div><strong>Mua sắm an tâm</strong><button onClick={() => setPolicy('delivery')}>Giao hàng & thanh toán</button><button onClick={() => setPolicy('privacy')}>Quyền riêng tư</button><span>Thanh toán khi nhận hàng</span></div><div className="footer-story"><Leaf size={26}/><p>Chọn thực phẩm bằng sự quan tâm.<br/>Gửi đến bạn bằng sự tử tế.</p><span>KONNI MART · Cửa hàng thực phẩm</span></div></div><div className="container footer-bottom">© {new Date().getFullYear()} KONNI MART <span>Tươi từ vườn, lành đến nhà.</span></div></footer>
    <nav className="bottom-nav" aria-label="Điều hướng Mini App">{[{ id: 'home' as const, icon: House, label: 'Trang chủ' },{ id: 'catalog' as const, icon: SquaresFour, label: 'Danh mục' },{ id: 'cart' as const, icon: Basket, label: 'Giỏ hàng' },{ id: 'orders' as const, icon: ShoppingBag, label: 'Đơn hàng' },{ id: 'account' as const, icon: User, label: 'Tài khoản' }].map(({id, icon: Icon, label}) => <button key={id} className={page === id ? 'active' : ''} aria-current={page === id ? 'page' : undefined} onClick={() => { go(id); }}><span><Icon size={23} weight={page === id ? 'fill' : 'regular'}/>{id === 'cart' && cartCount > 0 && <b>{cartCount}</b>}</span>{label}</button>)}</nav>
    {selected && <Modal title="Chi tiết sản phẩm" onClose={() => setSelected(null)} wide><ProductDetail product={selected} quantity={quantity(selected.id)} cartSubtotal={subtotal} favorite={favorites.includes(selected.id)} onQuantity={n=>changeQuantity(selected,n)} onFavorite={()=>toggleFavorite(selected.id)} onCart={()=>go('cart')} onContinue={()=>setSelected(null)}/></Modal>}
    {checkout && <Modal title="Thông tin nhận hàng" onClose={()=>{if(!busy)setCheckout(false);}}><Checkout customer={customer} onCustomer={setCustomer} quote={quote} busy={busy} online={s.online} error={submitError||quoteError||s.couponError} reviewWarning={s.priceChanges.length ? s.priceChanges.map(({product:p,old})=>`${p.name}: ${money(old)} → ${money(p.price)}`).join('; ') : undefined} onReview={()=>{s.acknowledgePrices();s.setSubmitError('');}} fieldErrors={s.fieldErrors} onSubmit={s.flow.begin} onZalo={connectZalo} onPrivacy={()=>{setCheckout(false);setPolicy('privacy');}} areas={catalog?.delivery?.areas||[]} area={s.deliveryArea} onArea={s.setDeliveryArea} slots={catalog?.delivery?.slots||[]} slot={s.deliverySlot} onSlot={s.setDeliverySlot} loyalty={s.loyalty} redeemPoints={s.redeemPoints} onRedeemPoints={s.setRedeemPoints}/></Modal>}
    
      {success && <Modal title="Đã nhận đơn hàng" onClose={() => setSuccess(null)}><div className="success-state"><CheckCircle size={64} weight="fill"/><h2>Cảm ơn bạn đã chọn KONNI MART!</h2><p>Đơn <strong>{success.id}</strong> đang chờ xác nhận.</p><p>Thanh toán {money(success.total)} khi nhận hàng.</p><button className="primary-button" onClick={() => { setSuccess(null); go('orders'); }}>Xem đơn hàng <ArrowRight size={18}/></button></div></Modal>}
    {policy && <Modal title={policy === 'delivery' ? 'Giao hàng & thanh toán' : 'Quyền riêng tư'} onClose={() => setPolicy(null)}><div className="policy-content">{policy === 'delivery' ? <><h3>Phí giao hàng</h3><p>{sf?.deliveryPolicyNote||`${money(shipFee)} cho đơn dưới ${money(freeThreshold)}. Miễn phí giao hàng từ ${money(freeThreshold)}, tính trên giá trị sản phẩm trước mã giảm.`}</p><h3>Xác nhận đơn</h3><p>Đơn hàng mới ở trạng thái chờ xác nhận. Cửa hàng cần xác nhận địa chỉ, khu vực phục vụ và thời gian giao với người nhận.</p><h3>Thanh toán & ưu đãi</h3><p>Thanh toán khi nhận hàng (COD).{primaryPromo?` Mã ${primaryPromo.code}: ${primaryPromo.title}.`:''}</p></> : <><h3>Chính sách riêng tư</h3><p>{sf?.privacyPolicyNote||'Họ tên, số điện thoại, địa chỉ, ghi chú và nội dung đơn hàng được gửi tới máy chủ để xử lý đơn. Không nhập thông tin nhạy cảm vào ghi chú.'}</p><h3>Dữ liệu trên thiết bị</h3><p>Ứng dụng lưu giỏ hàng, danh sách yêu thích và khóa phiên mua hàng trên thiết bị. Phiên có hiệu lực 30 ngày. Không chia sẻ khóa phiên cho người khác.</p><h3>Thông tin Zalo</h3><p>Ứng dụng chỉ yêu cầu tên hiển thị và ảnh khi bạn bấm lấy thông tin từ Zalo. Đây không phải đăng nhập tài khoản; lịch sử đơn hàng vẫn gắn với phiên thiết bị.</p></>}</div></Modal>}
    {cartCount>0&&!['cart','admin'].includes(page)&&!checkout&&!selected&&!s.flow.pending&&<button className="quick-cart" onClick={()=>go('cart')}><Basket size={22}/><span><strong>{cartCount} sản phẩm · {money(subtotal)}</strong><small>Tạm tính, chưa gồm phí giao và ưu đãi</small></span><b>Xem giỏ <ArrowRight size={16}/></b></button>}
    {s.orderId&&<Modal title="Chi tiết đơn hàng" onClose={()=>s.setOrderId(null)}><OrderDetail id={s.orderId} onChange={o=>s.setOrders(v=>v.map(i=>i.id===o.id?o:i))} onReorder={s.reorder} supportPhone={catalog?.delivery?.supportPhone}/></Modal>}
    {s.clearConfirm&&<Modal title="Xóa toàn bộ giỏ hàng?" onClose={()=>s.setClearConfirm(false)}><p>Tất cả sản phẩm trong giỏ sẽ được bỏ. Bạn có thể tiếp tục mua sắm sau đó.</p><div className="action-row"><button className="danger-button" onClick={s.clearCart}>Xác nhận xóa giỏ</button><button onClick={()=>s.setClearConfirm(false)}>Giữ giỏ hàng</button></div></Modal>}
    {s.sessionExpired&&!s.flow.pending&&<Modal title="Phiên mua sắm đã hết hạn" dismissible={false} onClose={()=>{}}><p>Phiên cũ không còn truy cập được lịch sử đơn. Tạo phiên mới sẽ giữ giỏ hàng hiện tại.</p><div className="action-row"><button className="primary-button" onClick={s.renewSession}>Tạo phiên mua sắm mới</button></div></Modal>}
    {s.flow.pending&&<Modal title="Kiểm tra kết quả đặt hàng" dismissible={false} onClose={()=>{}}><div className="recovery-panel"><p role="status">{s.flow.message||'Đang kiểm tra kết quả đơn hàng…'}</p><p>Giỏ hàng được giữ nguyên cho đến khi biết kết quả. Không đặt đơn mới.</p><small>Mã yêu cầu: <code>{s.flow.pending.key}</code></small><div className="action-row"><button className="primary-button" disabled={s.flow.busy||!s.online} onClick={s.flow.check}>Kiểm tra kết quả</button><button disabled={s.flow.busy||!s.online} onClick={s.flow.retry}>Gửi lại cùng yêu cầu</button></div></div></Modal>}
    {toast && <Toast message={toast} action={s.toastAction} onClose={()=>setToast('')}/>}
  </>;
}
