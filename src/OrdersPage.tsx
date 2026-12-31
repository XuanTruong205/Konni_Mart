import { Clock, Trash, WarningCircle } from '@phosphor-icons/react';
import { Empty, Image, SectionTitle, money } from './components';
import { statusLabels } from './OrderDetail';
import type useShop from './useShop';
import type { Order } from './types';
import { useMemo, useState, type FormEvent } from 'react';

export default function OrdersPage({ shop: s }: { shop: ReturnType<typeof useShop> }) {
  const [filter, setFilter] = useState('all');
  const [search, setSearch] = useState('');
  const [lookupCode, setLookupCode] = useState('');
  const [lookupPhone, setLookupPhone] = useState('');
  const [lookupBusy, setLookupBusy] = useState(false);
  const [lookupError, setLookupError] = useState('');

  const filterList = (list: Order[]) =>
    list.filter(
      (o) =>
        (filter === 'all' ||
          (filter === 'active' && !['completed', 'cancelled'].includes(o.status)) ||
          filter === o.status) &&
        `${o.id} ${o.items.map((i) => i.name).join(' ')}`.toLocaleLowerCase('vi').includes(search.trim().toLocaleLowerCase('vi'))
    );

  const visibleStore = useMemo(() => filterList(s.orders), [s.orders, filter, search]);
  const visibleTrial = useMemo(() => filterList(s.trialOrders), [s.trialOrders, filter, search]);
  const hasUnclaimedGuestOrders =
    s.isLiveMode &&
    !!s.verifiedAccount &&
    s.orders.some((o) => !o.ownership?.buyerCustomerId);

  async function submitLookup(e: FormEvent) {
    e.preventDefault();
    if (!lookupCode.trim() || !lookupPhone.trim() || lookupBusy) return;
    setLookupBusy(true);
    setLookupError('');
    try {
      await s.lookupLostOrder(lookupCode, lookupPhone);
      setLookupCode('');
      setLookupPhone('');
    } catch (err) {
      setLookupError((err as Error).message);
    } finally {
      setLookupBusy(false);
    }
  }

  return (
    <section className="section">
      <SectionTitle label="THEO DÕI GIỎ TƯƠI CỦA BẠN" title="Đơn hàng của tôi" />
      <div className="action-row">
        <button className="text-button" disabled={s.ordersLoading || !s.online} onClick={s.loadOrders}>
          {s.ordersLoading ? 'Đang cập nhật…' : 'Cập nhật đơn hàng'}
        </button>
        {hasUnclaimedGuestOrders && (
          <button className="primary-button" onClick={s.claimSessionOrders}>
            Liên kết đơn trên thiết bị này vào tài khoản Zalo
          </button>
        )}
      </div>

      <p className="storefront-order-explainer">
        Hệ thống tách rõ <strong>Đơn mua tại cửa hàng</strong> và <strong>Đơn thử trên thiết bị</strong>. Đơn thử không gửi tới cửa hàng và không ảnh hưởng tồn kho.
      </p>
      {s.ordersUpdatedAt && (
        <p className="storefront-order-updated" role="status">
          Cập nhật lần cuối: {new Date(s.ordersUpdatedAt).toLocaleTimeString('vi-VN')}
          {!s.online ? ' · Ngoại tuyến, dữ liệu có thể đã cũ.' : ''}
        </p>
      )}

      {s.isLiveMode && (
        <details className="order-care">
          <summary>Tra cứu đơn khi mất phiên hoặc đổi thiết bị</summary>
          <p>Chỉ tra cứu riêng đúng mã đơn bạn cung cấp, không mở toàn bộ lịch sử mua hàng.</p>
          <form onSubmit={submitLookup}>
            <label>
              Mã đơn hàng (VD: KM261201-0001)
              <input value={lookupCode} onChange={(e) => setLookupCode(e.target.value)} placeholder="KM..." />
            </label>
            <label>
              Số điện thoại nhận hàng của đơn đó
              <input type="tel" value={lookupPhone} onChange={(e) => setLookupPhone(e.target.value)} placeholder="09xx xxx xxx" />
            </label>
            {lookupError && (
              <p className="error" role="alert">
                {lookupError}
              </p>
            )}
            <button type="submit" className="primary-button" disabled={lookupBusy || !s.online}>
              {lookupBusy ? 'Đang xác minh…' : 'Tra cứu đơn này'}
            </button>
          </form>
        </details>
      )}

      <div className="storefront-order-filters">
        <label>
          Tìm đơn hàng
          <input value={search} onChange={(e) => setSearch(e.target.value)} placeholder="Mã đơn hoặc tên sản phẩm" />
        </label>
        <label>
          Lọc trạng thái
          <select value={filter} onChange={(e) => setFilter(e.target.value)}>
            <option value="all">Tất cả</option>
            <option value="active">Đang xử lý</option>
            <option value="completed">Đã giao hàng</option>
            <option value="cancelled">Đã hủy</option>
          </select>
        </label>
      </div>

      {s.ordersError && (
        <p className="error" role="alert">
          {s.ordersError} <button onClick={s.loadOrders}>Thử lại</button>
        </p>
      )}

      {/* SECTION 1: REAL STORE ORDERS */}
      {s.isLiveMode && (
        <div className="orders-section-group">
          <h3 className="orders-group-heading">Đơn mua tại cửa hàng ({visibleStore.length})</h3>
          {s.ordersLoading && !s.orders.length ? (
            <div className="loading">Đang tải đơn hàng từ cửa hàng…</div>
          ) : !s.orders.length ? (
            !s.ordersError && (
              <Empty
                title="Chưa có đơn mua tại cửa hàng"
                description={
                  s.verifiedAccount
                    ? 'Các đơn thuộc tài khoản đã xác minh của bạn sẽ hiển thị tại đây trên mọi thiết bị.'
                    : 'Đơn đặt trên phiên mua sắm hiện tại sẽ xuất hiện tại đây.'
                }
                action="Đi chợ ngay"
                onAction={() => s.browse()}
              />
            )
          ) : !visibleStore.length ? (
            <Empty
              title="Không có đơn cửa hàng phù hợp"
              description="Thử mã đơn khác hoặc bỏ điều kiện lọc."
              action="Bỏ lọc"
              onAction={() => {
                setFilter('all');
                setSearch('');
              }}
            />
          ) : (
            <div className="orders-list">
              {visibleStore.map((o) => {
                const needsAction = o.pendingConfirmations?.some((c) => c.status === 'pending');
                return (
                  <article className="order-card" key={o.id}>
                    {needsAction && (
                      <div className="order-urgent-banner" role="status">
                        <WarningCircle size={18} weight="fill" />
                        <span>Cửa hàng đang chờ bạn xác nhận thay món / khối lượng thực cân</span>
                      </div>
                    )}
                    <div className="order-card-header">
                      <div>
                        <button className="text-button" onClick={() => s.setOrderId(o.id)}>
                          <strong>{o.id}</strong>
                        </button>
                        <small>{new Date(o.createdAt).toLocaleString('vi-VN')}</small>
                      </div>
                      <span className={`status status-${o.status}`}>
                        <Clock size={14} />
                        {statusLabels[o.status]}
                      </span>
                    </div>
                    {o.items.map((i) => (
                      <div className="order-line" key={i.productId}>
                        <Image src={i.image} alt={i.name} />
                        <span>
                          {i.name}
                          <small>
                            {i.quantity} × {money(i.price)} · {i.unit}
                          </small>
                        </span>
                        <strong>{money(i.total)}</strong>
                      </div>
                    ))}
                    <div className="order-card-footer">
                      <span>Giao đến: {o.customer.address}</span>
                      <strong>Cần thanh toán: {money(o.total)}</strong>
                    </div>
                    <div className="action-row">
                      <button className="primary-button" onClick={() => s.setOrderId(o.id)}>
                        {needsAction ? 'Xem & Duyệt ngay' : 'Chi tiết đơn hàng'}
                      </button>
                      <button className="text-button" disabled={!!s.flow.pending} onClick={() => s.reorder(o)}>
                        Mua lại
                      </button>
                    </div>
                  </article>
                );
              })}
            </div>
          )}
        </div>
      )}

      {/* SECTION 2: DEVICE TRIAL ORDERS (LOCAL-...) */}
      {(s.trialOrders.length > 0 || !s.isLiveMode) && (
        <div className="orders-section-group">
          <h3 className="orders-group-heading">Đơn thử trên thiết bị ({visibleTrial.length})</h3>
          {!s.trialOrders.length ? (
            <Empty
              title="Chưa có đơn hàng nào"
              description="Các đơn thử đặt trên thiết bị này sẽ xuất hiện tại đây."
              action="Đi chợ ngay"
              onAction={() => s.browse()}
            />
          ) : !visibleTrial.length ? (
            <Empty
              title="Không có đơn phù hợp"
              description="Thử mã đơn khác hoặc bỏ điều kiện lọc."
              action="Bỏ lọc"
              onAction={() => {
                setFilter('all');
                setSearch('');
              }}
            />
          ) : (
            <div className="orders-list">
              {visibleTrial.map((o) => (
                <article className="order-card order-card-trial" key={o.id}>
                  <div className="order-card-header">
                    <div>
                      <button className="text-button" onClick={() => s.setOrderId(o.id)}>
                        <strong>{o.id}</strong>
                      </button>
                      <small>{new Date(o.createdAt).toLocaleString('vi-VN')} · Chỉ lưu trên thiết bị</small>
                    </div>
                    <span className={`status status-${o.status}`}>
                      <Clock size={14} />
                      {statusLabels[o.status]}
                    </span>
                  </div>
                  {o.items.map((i) => (
                    <div className="order-line" key={i.productId}>
                      <Image src={i.image} alt={i.name} />
                      <span>
                        {i.name}
                        <small>
                          {i.quantity} × {money(i.price)} · {i.unit}
                        </small>
                      </span>
                      <strong>{money(i.total)}</strong>
                    </div>
                  ))}
                  <div className="order-card-footer">
                    <span>Giao đến: {o.customer.address}</span>
                    <strong>Tổng đơn thử: {money(o.total)}</strong>
                  </div>
                  <div className="action-row">
                    <button className="primary-button" onClick={() => s.setOrderId(o.id)}>
                      Chi tiết đơn thử
                    </button>
                    <button className="text-button" disabled={!!s.flow.pending} onClick={() => s.reorder(o)}>
                      Thêm lại vào giỏ
                    </button>
                    <button className="text-button" onClick={() => s.deleteTrialOrder(o.id)} aria-label={`Xóa ${o.id}`}>
                      <Trash size={15} /> Xóa khỏi máy
                    </button>
                  </div>
                </article>
              ))}
            </div>
          )}
        </div>
      )}
    </section>
  );
}
