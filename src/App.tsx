import { ArrowRight, Basket, CheckCircle, Heart, House, Leaf, List, MapPin, Package, ShieldCheck, ShoppingBag, SquaresFour, Truck, User } from '@phosphor-icons/react';
import { Empty, Image, Modal, ProductCard, SectionTitle, money } from './components';
import type { Product } from './types';
import useShop from './useShop';
import HomePage from './HomePage';
import StorePolicy from './StorePolicy';
import { readContent } from './storefront-content';
import Checkout from './Checkout';
import OrderDetail from './OrderDetail';
import OrderRebuy from './OrderRebuy';
import CartPage from './CartPage';
import OrdersPage from './OrdersPage';
import Brand from './Brand';
import SearchBox from './SearchBox';
import ProductDetail from './ProductDetail';
import Toast from './Toast';
import DeliveryArea from './DeliveryArea';
import './storefront-ux.css';
import './checkout-ux.css';

export default function App() {
  const s = useShop();
  const site = readContent(s.catalog);
  const {
    page,
    catalog,
    loadError,
    loadCatalog,
    cartCount,
    subtotal,
    quantity,
    products,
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
    quote,
    quoteError,
    customer,
    setCustomer,
    success,
    setSuccess,
    busy,
    submitError,
    toast,
    setToast,
    policy,
    setPolicy,
    profile,
    go,
    browse,
    changeQuantity,
    toggleFavorite,
    visible,
    connectZalo,
  } = s;

  const cards = (list: Product[]) => (
    <div className="product-grid">
      {list.map((p) => (
        <ProductCard
          key={p.id}
          product={p}
          quantity={quantity(p.id)}
          favorite={favorites.includes(p.id)}
          onFavorite={() => toggleFavorite(p.id)}
          onOpen={() => setSelected(p)}
          onQuantity={(n) => changeQuantity(p, n)}
        />
      ))}
    </div>
  );

  const isTrialReceipt = Boolean(success && (success.isDeviceTrial || success.id.startsWith('LOCAL-')));

  return (
    <>
      <>
        {!s.online && (
          <div className="offline-banner" role="status">
            Bạn đang ngoại tuyến. Giỏ hàng vẫn được giữ; kết nối lại để đặt hàng.
          </div>
        )}
        {loadError && catalog && (
          <div className="offline-banner" role="status">
            Chưa cập nhật được dữ liệu mới. <button onClick={loadCatalog}>Thử lại</button>
          </div>
        )}
      </>
      <div className="announcement">
        <Leaf size={14} weight="fill" />
        <span>{site.announcement}</span>
        <span className="announcement-right">
          {s.delivery.mode === 'legacy'
            ? `Miễn phí giao hàng cho đơn từ ${money(site.freeShipThreshold)}`
            : 'Phí giao được tính theo địa chỉ và khung giờ'}{' '}
          <ArrowRight size={14} />
        </span>
      </div>
      <header className="header">
        <div className="header-inner">
          <button
            className="brand"
            onClick={() => {
              setSearch('');
              go('home');
            }}
            aria-label="KONNI MART — Trang chủ"
          >
            <Brand name={site.storeName} />
          </button>
          <button className="delivery-address" onClick={() => s.setDeliveryPicker(true)}>
            <MapPin size={23} />
            <span>
              Giao hàng tận nơi
              <strong>{s.deliveryAreas.includes(s.deliveryArea) ? s.deliveryArea : 'Chọn khu vực giao hàng'}</strong>
            </span>
          </button>
          <SearchBox value={search} onChange={setSearch} products={products} branchId={catalog?.branchId} onSearch={s.searchProducts} onProduct={setSelected} loading={!catalog} />
          <div className="header-actions">
            <button
              className="icon-button desktop-only"
              aria-label="Yêu thích"
              onClick={() => {
                setSearch('');
                go('favorites');
              }}
            >
              <Heart size={25} />
            </button>
            <button className="icon-button desktop-only" aria-label="Tài khoản" onClick={() => go('account')}>
              <User size={25} />
            </button>
            <button className="cart-trigger" onClick={() => go('cart')}>
              <span className="cart-icon">
                <Basket size={26} />
                {cartCount > 0 && <b>{cartCount}</b>}
              </span>
              <span className="desktop-only">
                Giỏ hàng<strong>{money(subtotal)}</strong>
              </span>
            </button>
          </div>
        </div>
      </header>
      <nav className="desktop-nav" aria-label="Danh mục chính">
        <div className="container nav-inner">
          <button className="all-categories" onClick={() => browse()}>
            <List size={21} /> Tất cả danh mục
          </button>
          {catalog?.categories.map((c) => (
            <button key={c.id} onClick={() => browse(c.id)}>
              {c.name}
            </button>
          ))}
          <button className="sale-nav" onClick={() => browse('all', true)}>
            Ưu đãi hôm nay <span>SALE</span>
          </button>
        </div>
      </nav>
      <button className="storefront-mobile-area" onClick={() => s.setDeliveryPicker(true)}>
        <MapPin size={17} />
        <span>{s.deliveryAreas.includes(s.deliveryArea) ? s.deliveryArea : 'Chọn khu vực giao hàng'}</span>
        <ArrowRight size={15} />
      </button>
      {toast && <div className="storefront-feedback-space" aria-hidden="true" />}
      <main className="container main-content" id="main-content">
        {loadError && !catalog ? (
          <Empty
            title="Chưa kết nối được cửa hàng"
            description={`${loadError} Hãy kiểm tra backend đã chạy rồi thử lại.`}
            action="Thử kết nối lại"
            onAction={loadCatalog}
          />
        ) : !catalog ? (
          <div className="loading" role="status">
            <span className="spinner" />
            Đang mang khu vườn đến bạn…
          </div>
        ) : (
          <>
            {page === 'home' && <HomePage shop={s} />}
            {(page === 'catalog' || page === 'favorites') && (
              <section className="section catalogue">
                <div className="breadcrumbs">
                  <button onClick={() => go('home')}>Trang chủ</button>
                  <span>/</span>
                  <span>{page === 'favorites' ? 'Yêu thích' : 'Cửa hàng'}</span>
                </div>
                <SectionTitle
                  label={page === 'favorites' ? 'ĐỂ DÀNH CHO LẦN ĐI CHỢ TỚI' : 'CHỌN TƯƠI CHO BỮA ĂN NHÀ'}
                  title={
                    page === 'favorites'
                      ? 'Sản phẩm yêu thích'
                      : onlySale
                        ? 'Ưu đãi hôm nay'
                        : catalog.categories.find((c) => c.id === category)?.name || 'Gian hàng KONNI MART'
                  }
                />
                {page === 'catalog' && (
                  <div className="category-chips">
                    <button className={category === 'all' ? 'active' : ''} onClick={() => setCategory('all')}>
                      Tất cả
                    </button>
                    {catalog.categories.map((c) => (
                      <button key={c.id} className={category === c.id ? 'active' : ''} onClick={() => setCategory(c.id)}>
                        {c.name}
                      </button>
                    ))}
                  </div>
                )}
                {page === 'catalog' && (search || category !== 'all' || onlySale) && (
                  <div className="active-filters">
                    <span>{search ? 'Tìm trong tất cả sản phẩm' : 'Bộ lọc đang áp dụng'}</span>
                    <button onClick={s.resetFilters}>Xóa tìm kiếm và bộ lọc</button>
                  </div>
                )}
                <div className="catalogue-tools">
                  <span>
                    {visible.length} sản phẩm{search && ` cho “${search}”`}
                  </span>
                  <div>
                    {page === 'catalog' && (
                      <label className="checkbox">
                        <input type="checkbox" checked={onlySale} onChange={(e) => setOnlySale(e.target.checked)} />
                        Đang giảm giá
                      </label>
                    )}
                    <select aria-label="Sắp xếp sản phẩm" value={sort} onChange={(e) => setSort(e.target.value)}>
                      <option value="featured">Gợi ý cho bạn</option>
                      <option value="price-asc">Giá tăng dần</option>
                      <option value="price-desc">Giá giảm dần</option>
                    </select>
                  </div>
                </div>
                {visible.length ? (
                  cards(visible)
                ) : (
                  <Empty
                    title={page === 'favorites' ? 'Chưa có sản phẩm yêu thích' : 'Chưa tìm thấy món bạn cần'}
                    description={
                      page === 'favorites'
                        ? 'Chạm vào trái tim trên sản phẩm để lưu lại cho lần sau.'
                        : 'Thử từ khóa khác hoặc xem tất cả gian hàng.'
                    }
                    action="Khám phá gian hàng"
                    onAction={() => browse()}
                  />
                )}
              </section>
            )}
            {page === 'cart' && <CartPage shop={s} />}
            {page === 'orders' && <OrdersPage shop={s} />}
            {page === 'account' && (
              <section className="account section">
                <div className="account-intro">
                  <span className="account-avatar">
                    {profile?.avatar ? <Image src={profile.avatar} alt={profile.name} /> : <User size={36} />}
                  </span>
                  <span className="eyebrow">CHÀO BẠN ĐẾN VỚI VƯỜN NHÀ</span>
                  <h1>{profile?.name || 'Hôm nay, mình ăn gì?'}</h1>
                  <p>Kết nối Zalo để điền nhanh tên và đồng bộ đơn mua tại cửa hàng, hoặc mua sắm ngay không cần đăng nhập.</p>
                  <div className="action-row">
                    <button className="primary-button" onClick={connectZalo}>
                      {profile ? 'Làm mới từ Zalo' : 'Lấy tên từ Zalo'} <ArrowRight size={17} />
                    </button>
                    {(profile || s.verifiedAccount) && (
                      <button className="danger-button" onClick={s.logoutAccount}>
                        Đăng xuất trên thiết bị này
                      </button>
                    )}
                  </div>
                  {s.loyalty && (
                    <div className="order-care" style={{ textAlign: 'left', marginTop: 16 }}>
                      <strong>
                        Hạng {s.loyalty.tier.name} · {s.loyalty.pointsBalance} điểm
                      </strong>
                      <p>Chi tiêu tích lũy: {money(s.loyalty.lifetimeSpentVnd)}</p>
                      {s.loyalty.ledger.slice(0, 3).map((entry) => (
                        <small key={String(entry.id)}>
                          {entry.pointsDelta > 0 ? `+${entry.pointsDelta}` : entry.pointsDelta} điểm · {entry.reason}
                        </small>
                      ))}
                    </div>
                  )}
                </div>
                <div className="account-menu">
                  {[
                    { icon: Package, title: 'Đơn hàng của tôi', fn: () => go('orders') },
                    {
                      icon: Heart,
                      title: 'Sản phẩm yêu thích',
                      fn: () => {
                        setSearch('');
                        go('favorites');
                      },
                    },
                    { icon: Truck, title: 'Thông tin giao hàng', fn: () => setPolicy('delivery') },
                    { icon: ShieldCheck, title: 'Quyền riêng tư', fn: () => setPolicy('privacy') },
                  ].map(({ icon: Icon, title, fn }) => (
                    <button key={title} onClick={fn}>
                      <Icon size={23} />
                      <span>{title}</span>
                      <ArrowRight size={18} />
                    </button>
                  ))}
                </div>
                <p className="account-note">
                  Lịch sử đơn vãng lai gắn với phiên mua sắm hiện tại; SĐT người nhận hàng không tự động mở quyền xem lịch sử đơn. Nếu dùng máy chung, hãy bấm Đăng xuất sau khi mua.
                </p>
              </section>
            )}
          </>
        )}
      </main>
      <footer className="footer">
        <div className="container footer-inner">
          <div>
            <button className="brand" onClick={() => go('home')}>
              <Brand name={site.storeName} />
            </button>
            <p>
              Một chút tươi lành.
              <br />
              Một bữa cơm trọn vẹn.
            </p>
          </div>
          <div>
            <strong>Ghé KONNI MART</strong>
            <button onClick={() => browse()}>Tất cả sản phẩm</button>
            <button onClick={() => browse('all', true)}>Ưu đãi hôm nay</button>
            <button onClick={() => go('orders')}>Đơn hàng của bạn</button>
          </div>
          <div>
            <strong>Mua sắm an tâm</strong>
            <button onClick={() => setPolicy('delivery')}>Giao hàng & thanh toán</button>
            <button onClick={() => setPolicy('privacy')}>Quyền riêng tư</button>
            <span>Thanh toán khi nhận hàng</span>
          </div>
          <div className="footer-story">
            <Leaf size={26} />
            <p>
              Chọn thực phẩm bằng sự quan tâm.
              <br />
              Gửi đến bạn bằng sự tử tế.
            </p>
            <span>KONNI MART · Cửa hàng thực phẩm</span>
          </div>
        </div>
        <div className="container footer-bottom">
          © {new Date().getFullYear()} KONNI MART <span>Tươi từ vườn, lành đến nhà.</span>
        </div>
      </footer>
      <nav className="bottom-nav" aria-label="Điều hướng Mini App">
        {[
          { id: 'home' as const, icon: House, label: 'Trang chủ' },
          { id: 'catalog' as const, icon: SquaresFour, label: 'Danh mục' },
          { id: 'cart' as const, icon: Basket, label: 'Giỏ hàng' },
          { id: 'orders' as const, icon: ShoppingBag, label: 'Đơn hàng' },
          { id: 'account' as const, icon: User, label: 'Tài khoản' },
        ].map(({ id, icon: Icon, label }) => (
          <button
            key={id}
            className={page === id ? 'active' : ''}
            aria-current={page === id ? 'page' : undefined}
            onClick={() => {
              go(id);
            }}
          >
            <span>
              <Icon size={23} weight={page === id ? 'fill' : 'regular'} />
              {id === 'cart' && cartCount > 0 && <b>{cartCount}</b>}
            </span>
            {label}
          </button>
        ))}
      </nav>
      {selected && (
        <Modal title="Chi tiết sản phẩm" onClose={() => setSelected(null)} wide>
          <ProductDetail
            product={selected}
            quantity={quantity(selected.id)}
            cartSubtotal={subtotal}
            favorite={favorites.includes(selected.id)}
            onQuantity={(n) => changeQuantity(selected, n)}
            onFavorite={() => toggleFavorite(selected.id)}
            onCart={() => go('cart')}
            onContinue={() => setSelected(null)}
          />
        </Modal>
      )}
      {s.deliveryPicker && (
        <Modal title="Khu vực giao hàng" onClose={() => s.setDeliveryPicker(false)}>
          <DeliveryArea
            scheduled={s.delivery.mode !== 'legacy'}
            areas={s.deliveryAreas}
            area={s.deliveryArea}
            online={s.online}
            failed={!!loadError}
            onSelect={s.chooseDeliveryArea}
            onRetry={loadCatalog}
          />
        </Modal>
      )}
      {checkout && !s.flow.pending && (
        <Modal
          title="Thông tin nhận hàng"
          onClose={() => {
            if (!busy) setCheckout(false);
          }}
        >
          <Checkout
            isLiveMode={s.isLiveMode}
            loyalty={s.loyalty}
            agreements={s.agreements}
            onAgreements={s.setAgreements}
            onToggleMustHave={s.toggleMustHave}
            savedRecipient={s.savedRecipient}
            remember={s.rememberRecipient}
            onRemember={s.setRememberRecipient}
            onForget={s.removeSavedRecipient}
            delivery={s.delivery}
            customer={customer}
            onCustomer={setCustomer}
            quote={quote}
            busy={busy}
            online={s.online}
            error={submitError || quoteError || s.couponError}
            reviewWarning={
              s.deliveryReview ||
              (s.priceChanges.length
                ? s.priceChanges.map(({ product: p, old }) => `${p.name}: ${money(old)} → ${money(p.price)}`).join('; ')
                : undefined)
            }
            onReview={() => {
              s.acknowledgePrices();
              s.acceptDeliveryQuote();
              s.setSubmitError('');
            }}
            fieldErrors={s.fieldErrors}
            onSubmit={s.flow.begin}
            cartProblem={s.cartIssues.map((i) => i.text).join(' ')}
            onEditCart={() => {
              setCheckout(false);
              go('cart');
            }}
            onClearDraft={s.clearDraft}
            onRetry={s.retryCart}
            onZalo={connectZalo}
            onPrivacy={() => {
              setCheckout(false);
              setPolicy('privacy');
            }}
            areas={catalog?.delivery?.areas || []}
            area={s.deliveryArea}
            onArea={s.setDeliveryArea}
          />
        </Modal>
      )}

      {success && (
        <Modal
          title={isTrialReceipt ? 'Đã lưu đơn trên thiết bị' : 'Cửa hàng đã nhận đơn'}
          onClose={() => setSuccess(null)}
        >
          <div className="success-state">
            <CheckCircle size={64} weight="fill" />
            <h2>{isTrialReceipt ? 'Đã lưu đơn thử' : 'Cửa hàng đã nhận đơn'}</h2>
            <p role="status">
              {isTrialReceipt ? (
                <>
                  Mã đơn trên thiết bị <strong>{success.id}</strong> . Đơn thử chỉ lưu trên thiết bị này.
                </>
              ) : (
                <>
                  Mã đơn của bạn <strong>{success.id}</strong> . Cửa hàng đã giữ hàng và đang tiếp nhận soạn.
                </>
              )}
            </p>
            <p>Thanh toán {money(success.total)} khi nhận hàng.</p>
            <button
              className="primary-button"
              onClick={() => {
                setSuccess(null);
                go('orders');
              }}
            >
              Xem đơn hàng <ArrowRight size={18} />
            </button>
          </div>
        </Modal>
      )}
      {policy && (
        <Modal title={policy === 'delivery' ? 'Giao hàng & thanh toán' : 'Quyền riêng tư'} onClose={() => setPolicy(null)}>
          <StorePolicy catalog={catalog} kind={policy} scheduled={s.delivery.mode !== 'legacy'} />
        </Modal>
      )}
      {cartCount > 0 && !['cart'].includes(page) && !checkout && !selected && !s.flow.pending && (
        <button className="quick-cart" onClick={() => go('cart')}>
          <Basket size={22} />
          <span>
            <strong>
              {cartCount} sản phẩm · {money(subtotal)}
            </strong>
            <small>Tạm tính, chưa gồm phí giao và ưu đãi</small>
          </span>
          <b>
            Xem giỏ <ArrowRight size={16} />
          </b>
        </button>
      )}
      {s.reorderOrder && (
        <Modal title="Chọn món mua lại" onClose={() => s.setReorderOrder(null)}>
          <OrderRebuy order={s.reorderOrder} cart={s.cart} onConfirm={s.confirmReorder} blocked={!!s.flow.pending} />
        </Modal>
      )}
      {s.orderId && (
        <Modal title="Chi tiết đơn hàng" onClose={() => s.setOrderId(null)}>
          <OrderDetail
            id={s.orderId}
            onChange={(o) => {
              if (o.isDeviceTrial || o.id.startsWith('LOCAL-')) {
                s.refreshTrialOrders();
              } else {
                s.setOrders((v) => v.map((i) => (i.id === o.id ? o : i)));
              }
            }}
            onReorder={s.reorder}
            supportPhone={catalog?.delivery?.supportPhone}
          />
        </Modal>
      )}
      {s.clearConfirm && (
        <Modal title="Xóa toàn bộ giỏ hàng?" onClose={() => s.setClearConfirm(false)}>
          <p>Tất cả sản phẩm trong giỏ sẽ được bỏ. Bạn có thể tiếp tục mua sắm sau đó.</p>
          <div className="action-row">
            <button className="danger-button" onClick={s.clearCart}>
              Xác nhận xóa giỏ
            </button>
            <button onClick={() => s.setClearConfirm(false)}>Giữ giỏ hàng</button>
          </div>
        </Modal>
      )}
      {s.sessionExpired && !s.flow.pending && (
        <Modal title="Phiên mua sắm đã hết hạn" dismissible={false} onClose={() => {}}>
          <p>Phiên cũ không còn truy cập được lịch sử đơn. Tạo phiên mới sẽ giữ giỏ hàng hiện tại.</p>
          <div className="action-row">
            <button className="primary-button" onClick={s.renewSession}>
              Tạo phiên mua sắm mới
            </button>
          </div>
        </Modal>
      )}
      {s.flow.pending && (
        <Modal
          title={s.flow.phase === 'sending' ? 'Đang gửi đơn hàng' : 'Kiểm tra kết quả đặt hàng'}
          dismissible={false}
          onClose={() => {}}
        >
          <div className="recovery-panel">
            <p role="status">{s.flow.message || 'Đang kiểm tra kết quả đơn hàng…'}</p>
            <p>
              {s.online
                ? 'Giỏ hàng và thông tin người nhận được giữ đến khi cửa hàng xác nhận kết quả.'
                : 'Khi có mạng trở lại, ứng dụng sẽ kiểm tra đơn bằng mã bên dưới.'}
            </p>
            <small>
              Mã yêu cầu: <code>{s.flow.pending.key}</code>
            </small>
            {!s.flow.busy && (
              <div className="action-row">
                <button className="primary-button" disabled={!s.online} onClick={s.flow.check}>
                  Kiểm tra kết quả
                </button>
                {s.flow.phase === 'missing' && (
                  <button disabled={!s.online} onClick={s.flow.retry}>
                    Gửi lại cùng yêu cầu
                  </button>
                )}
              </div>
            )}
          </div>
        </Modal>
      )}
      {toast && <Toast onPause={s.setToastPaused} message={toast} action={s.toastAction} onClose={() => setToast('')} />}
    </>
  );
}
