import { useCallback, useEffect, useRef, useState, type FormEvent } from 'react';
import { api, ApiError } from './services/api';
import './order-care.css';
import { Image, money } from './components';
import type { Order, OrderConfirmationProposal, OrderReturnMilestone, SupportTicketSummary } from './types';
import { readDeliverySnapshot } from './services/delivery';

export const statusLabels: Record<Order['status'], string> = {
  pending: 'Chờ xác nhận',
  confirmed: 'Đã xác nhận',
  cancel_requested: 'Chờ duyệt hủy',
  shipping: 'Đang giao hàng',
  completed: 'Đã giao hàng',
  cancelled: 'Đã hủy',
};

const returnStatusLabels: Record<string, string> = {
  pending: 'Đang chờ cửa hàng xem xét',
  awaiting_second_approver: 'Đang chờ quản lý duyệt',
  approved: 'Đã duyệt hoàn · Đang chờ chi tiền',
  completed: 'Đã hoàn tiền',
  rejected: 'Từ chối hoàn',
};

const ticketStatusLabels: Record<string, string> = {
  open: 'Mới tiếp nhận',
  in_progress: 'Đang xử lý',
  resolved: 'Đã giải quyết',
  closed: 'Đã đóng',
};

export default function OrderDetail({
  id,
  onChange,
  onReorder,
  supportPhone,
}: {
  id: string;
  onChange: (o: Order) => void;
  onReorder: (o: Order) => void;
  supportPhone?: string;
}) {
  const [order, setOrder] = useState<Order | null>(null);
  const [supportTickets, setSupportTickets] = useState<SupportTicketSummary[]>([]);
  const [supportReturns, setSupportReturns] = useState<OrderReturnMilestone[]>([]);
  const delivery = order ? readDeliverySnapshot(order) : null;
  const [error, setError] = useState('');
  const [actionNotice, setActionNotice] = useState('');
  const [busy, setBusy] = useState(false);
  const [cancel, setCancel] = useState(false);
  const [reason, setReason] = useState('');
  const [loading, setLoading] = useState(false);
  const [updated, setUpdated] = useState<number | null>(null);
  const [missing, setMissing] = useState(false);
  const [uncertain, setUncertain] = useState(() => {
    try {
      return JSON.parse(sessionStorage.getItem('vn-cancel-pending') || 'null') === id;
    } catch {
      return false;
    }
  });

  // Ticket, Return & Review form states
  const [ticketCategory, setTicketCategory] = useState<SupportTicketSummary['category']>('missing_item');
  const [ticketLineId, setTicketLineId] = useState('');
  const [ticketSubject, setTicketSubject] = useState('');
  const [ticketDesc, setTicketDesc] = useState('');

  const [returnLineId, setReturnLineId] = useState('');
  const [returnQty, setReturnQty] = useState(1);
  const [returnType, setReturnType] = useState<'refund_only' | 'return_and_refund' | 'redelivery_replacement'>('refund_only');
  const [returnReason, setReturnReason] = useState('damaged_spoiled');
  const [returnNote, setReturnNote] = useState('');

  const [reviewProductId, setReviewProductId] = useState('');
  const [reviewRating, setReviewRating] = useState(5);
  const [reviewComment, setReviewComment] = useState('');

  const request = useRef(0);
  const cancelling = useRef(false);

  const markCancel = (value: boolean) => {
    setUncertain(value);
    try {
      if (value) sessionStorage.setItem('vn-cancel-pending', JSON.stringify(id));
      else if (JSON.parse(sessionStorage.getItem('vn-cancel-pending') || 'null') === id) {
        sessionStorage.removeItem('vn-cancel-pending');
      }
    } catch {}
  };

  const accept = (o: Order) => {
    setOrder(o);
    setUpdated(Date.now());
    setMissing(false);
    callback.current(o);
    if (!['pending', 'confirmed'].includes(o.status)) {
      markCancel(false);
      setCancel(false);
    }
    return o;
  };
  const acceptRef = useRef(accept);
  acceptRef.current = accept;
  const callback = useRef(onChange);
  callback.current = onChange;

  const load = useCallback(async () => {
    const current = ++request.current;
    setLoading(true);
    try {
      const [o, sup] = await Promise.all([api.detail(id), api.orderSupport(id)]);
      if (current === request.current) {
        acceptRef.current(o);
        setSupportTickets(sup.tickets.length ? sup.tickets : o.tickets || []);
        setSupportReturns(sup.returns.length ? sup.returns : o.returns || []);
        setError('');
      }
      return o;
    } catch (e) {
      if (current === request.current) {
        setMissing(e instanceof ApiError && [401, 404].includes(e.status));
        setError((e as Error).message);
      }
      return null;
    } finally {
      if (current === request.current) setLoading(false);
    }
  }, [id]);

  useEffect(() => {
    void load();
    const refresh = () => {
      if (document.visibilityState === 'visible' && navigator.onLine && !cancelling.current) void load();
    };
    const timer = setInterval(refresh, 20000);
    window.addEventListener('online', refresh);
    document.addEventListener('visibilitychange', refresh);
    return () => {
      request.current++;
      clearInterval(timer);
      window.removeEventListener('online', refresh);
      document.removeEventListener('visibilitychange', refresh);
    };
  }, [load]);

  async function confirmCancel() {
    if (cancelling.current || !navigator.onLine) return;
    cancelling.current = true;
    request.current++;
    setBusy(true);
    setError('');
    markCancel(true);
    try {
      const o = await api.cancel(id, reason.trim());
      accept(o);
      markCancel(false);
      setCancel(false);
    } catch (e) {
      const definitive = e instanceof ApiError && e.status >= 400 && e.status < 500 && ![408, 429].includes(e.status);
      if (definitive) markCancel(false);
      const latest = await load();
      if (!latest || latest.status === 'pending') {
        setError(
          definitive
            ? (e as Error).message
            : 'Chưa xác định được kết quả hủy. Kiểm tra lại trạng thái hoặc gửi lại yêu cầu hủy an toàn.'
        );
      } else if (!['cancelled', 'cancel_requested'].includes(latest.status)) {
        setError('Đơn đã chuyển bước xử lý mới; vui lòng kiểm tra trạng thái hiện tại.');
      }
    } finally {
      cancelling.current = false;
      setBusy(false);
      setLoading(false);
    }
  }

  async function handleProposalDecision(
    proposal: OrderConfirmationProposal,
    decision: 'accept_substitution' | 'accept_weight' | 'remove_item' | 'reject'
  ) {
    if (busy || !navigator.onLine) return;
    setBusy(true);
    setError('');
    try {
      const next = await api.respondConfirmation(id, proposal.id, decision);
      accept(next);
    } catch (e) {
      setError((e as Error).message);
      await load();
    } finally {
      setBusy(false);
    }
  }

  async function submitTicketForm(e: FormEvent) {
    e.preventDefault();
    if (busy || !ticketSubject.trim()) return;
    setBusy(true);
    setError('');
    setActionNotice('');
    try {
      const created = await api.createTicket(id, {
        orderItemId: ticketLineId || undefined,
        category: ticketCategory,
        subject: ticketSubject.trim(),
        description: ticketDesc.trim(),
      });
      setSupportTickets((prev) => [created, ...prev.filter((t) => t.id !== created.id)]);
      setTicketSubject('');
      setTicketDesc('');
      setActionNotice(`Đã gửi phiếu hỗ trợ ${created.id}. Cửa hàng sẽ phản hồi sớm.`);
    } catch (err) {
      setError((err as Error).message);
    } finally {
      setBusy(false);
    }
  }

  async function submitReturnForm(e: FormEvent) {
    e.preventDefault();
    const targetLineId = returnLineId || order?.lines?.[0]?.lineId || '';
    if (busy || !targetLineId) return;
    setBusy(true);
    setError('');
    setActionNotice('');
    try {
      const created = await api.createReturn(id, {
        returnType,
        reasonCategory: returnReason,
        customerNote: returnNote.trim(),
        items: [{ orderItemId: targetLineId, claimedQty: returnQty }],
      });
      setSupportReturns((prev) => [created, ...prev.filter((r) => r.id !== created.id)]);
      setReturnNote('');
      setActionNotice(`Đã tạo yêu cầu đổi trả / hoàn tiền ${created.id}.`);
    } catch (err) {
      setError((err as Error).message);
    } finally {
      setBusy(false);
    }
  }

  async function submitReviewForm(e: FormEvent) {
    e.preventDefault();
    const pid = reviewProductId || order?.items[0]?.productId || '';
    if (busy || !pid || !reviewComment.trim()) return;
    setBusy(true);
    setError('');
    setActionNotice('');
    try {
      await api.submitReview(id, {
        productId: pid,
        rating: reviewRating,
        comment: reviewComment.trim(),
      });
      setReviewComment('');
      setActionNotice('Cảm ơn bạn đã gửi đánh giá sản phẩm!');
    } catch (err) {
      setError((err as Error).message);
    } finally {
      setBusy(false);
    }
  }

  const isTrial = Boolean(order?.isDeviceTrial || order?.id.startsWith('LOCAL-'));
  const hasStartedPicking =
    !isTrial &&
    order?.fulfillmentStage &&
    ['picking', 'awaiting_customer', 'packed'].includes(order.fulfillmentStage);
  const canDirectCancel = isTrial ? order?.status === 'pending' : order?.status === 'pending' && !hasStartedPicking;
  const canRequestCancel =
    !isTrial &&
    ['pending', 'confirmed'].includes(order?.status || '') &&
    Boolean(hasStartedPicking);
  const pendingProposals = (order?.pendingConfirmations || []).filter((c) => c.status === 'pending');

  return (
    <div className="order-detail">
      {error && (
        <p role="alert" className="error">
          {error}
        </p>
      )}
      {actionNotice && (
        <p role="status" className="benefit-kept-note">
          {actionNotice}
        </p>
      )}
      {loading && <p role="status">Đang cập nhật trạng thái…</p>}
      {!order || missing ? (
        <button disabled={loading} onClick={load}>
          Tải lại đơn hàng
        </button>
      ) : (
        <>
          {updated && <p className="storefront-order-updated">Cập nhật: {new Date(updated).toLocaleTimeString('vi-VN')}</p>}
          <p className="delivery-disclaimer">
            {isTrial
              ? 'Đây là đơn thử chỉ lưu trên thiết bị này, không gửi tới cửa hàng.'
              : order.status === 'pending'
                ? 'Cửa hàng đã nhận đơn và đã giữ hàng cho bạn, đang chờ nhân viên tiếp nhận soạn.'
                : order.status === 'cancel_requested'
                  ? 'Yêu cầu hủy đang chờ Trưởng ca kiểm tra tình trạng hàng đã soạn.'
                  : order.status === 'confirmed'
                    ? 'Cửa hàng đang soạn và cân thực tế các món trong đơn.'
                    : order.status === 'shipping'
                      ? 'Đơn đang trên đường giao đến người nhận.'
                      : order.status === 'completed'
                        ? 'Đơn đã được ghi nhận giao thành công.'
                        : 'Đơn đã hủy và không tiếp tục giao.'}
          </p>

          {uncertain && (
            <div className="notice-box" role="alert">
              <strong>Đang kiểm tra yêu cầu hủy</strong>
              <p>Chưa kết luận hủy thất bại. Bạn có thể đóng rồi mở lại đơn để kiểm tra.</p>
              <button disabled={busy || loading} onClick={load}>
                Kiểm tra kết quả hủy
              </button>
            </div>
          )}

          <div className="order-card-header">
            <strong>{order.id}</strong>
            <span className={`status status-${order.status}`}>{statusLabels[order.status]}</span>
          </div>

          {/* CUSTOMER CONFIRMATION CARDS (SUBSTITUTION / ACTUAL WEIGHT) */}
          {pendingProposals.map((proposal) => {
            const p = proposal.proposalPayload || {};
            const isWeight = proposal.confirmationType === 'weight_variance';
            return (
              <section className="order-care confirmation-card" key={proposal.id} aria-label="Cần bạn xác nhận">
                <strong>{isWeight ? 'Xác nhận khối lượng thực cân' : 'Đề nghị đổi món từ cửa hàng'}</strong>
                {isWeight ? (
                  <p>
                    {p.originalProductName || 'Món cân ký'}: đặt dự kiến <strong>{p.orderedGrams}g</strong>, thực cân tại quầy{' '}
                    <strong>{p.actualGrams}g</strong>
                    {p.pricePerKgVnd ? ` (đơn giá ${money(p.pricePerKgVnd)}/kg)` : ''}.
                  </p>
                ) : (
                  <p>
                    Món tạm thiếu: <strong>{p.originalProductName}</strong> → Đề nghị thay bằng{' '}
                    <strong>{p.proposedProductName}</strong>
                    {p.proposedUnitLabel ? ` (${p.proposedUnitLabel})` : ''}
                    {p.proposedUnitPriceVnd ? ` · ${money(p.proposedUnitPriceVnd)}` : ''}.
                  </p>
                )}
                <p>
                  Tổng đơn trước đó: {money(proposal.previousPayableVnd)} → Tổng đơn mới:{' '}
                  <strong>{money(proposal.proposedPayableVnd)}</strong> (
                  {proposal.priceDeltaVnd > 0 ? `+${money(proposal.priceDeltaVnd)}` : money(proposal.priceDeltaVnd)})
                </p>
                <small>
                  Hạn phản hồi: {new Date(proposal.expiresAt).toLocaleTimeString('vi-VN')} (hết hạn không tự ý thay món hạn chế).
                </small>
                <div className="action-row">
                  <button
                    className="primary-button"
                    disabled={busy}
                    onClick={() => handleProposalDecision(proposal, isWeight ? 'accept_weight' : 'accept_substitution')}
                  >
                    {isWeight ? 'Đồng ý nhận lượng thực cân' : 'Đồng ý đổi món này'}
                  </button>
                  <button className="text-button" disabled={busy} onClick={() => handleProposalDecision(proposal, 'remove_item')}>
                    Bỏ riêng món này
                  </button>
                  <button className="danger-button" disabled={busy} onClick={() => handleProposalDecision(proposal, 'reject')}>
                    Từ chối
                  </button>
                </div>
              </section>
            );
          })}

          <ol className="order-timeline">
            {(order.history || [{ status: 'pending' as const, at: order.createdAt }]).map((h, i) => (
              <li key={i}>
                <strong>{statusLabels[h.status]}</strong>
                <small>
                  {new Date(h.at).toLocaleString('vi-VN')}
                  {h.actor === 'customer' ? ' · Bạn' : h.actor === 'store' || h.actor === 'staff' ? ' · Cửa hàng' : ''}
                </small>
                {h.reason && <p>{h.reason}</p>}
              </li>
            ))}
          </ol>

          {/* ORDER LINES: AGREED VS FULFILLED */}
          {order.lines && order.lines.length > 0
            ? order.lines.map((l) => (
                <div className="order-line" key={l.lineId}>
                  <Image src={l.image} alt={l.name} />
                  <span>
                    {l.name}
                    <small>
                      {l.saleMode === 'weight' && l.agreedGrams
                        ? `Đặt ~${l.agreedGrams}g → Thực soạn ${l.fulfilledGrams ?? l.agreedGrams}g`
                        : `Đặt ${l.agreedQty} → Thực giao ${l.fulfilledQty} (${l.unit})`}
                    </small>
                    {l.isMustHave && <small>Món bắt buộc</small>}
                  </span>
                  <strong>{money(l.fulfilledLineTotalVnd)}</strong>
                </div>
              ))
            : order.items.map((i) => (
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

          <div className="recipient">
            <h3>Thông tin người nhận</h3>
            <p>
              {order.customer.name} · {order.customer.phone}
            </p>
            <p>{order.customer.address}</p>
            {order.deliveryArea && <p>{order.deliveryArea}</p>}
            {order.customer.note && <p>Ghi chú: {order.customer.note}</p>}
          </div>

          {delivery && (
            <div className="recipient">
              <h3>Khung giờ đã hẹn</h3>
              <p>
                {new Date(delivery.startsAt).toLocaleString('vi-VN', { timeZone: 'Asia/Ho_Chi_Minh' })} –{' '}
                {new Date(delivery.endsAt).toLocaleTimeString('vi-VN', {
                  timeZone: 'Asia/Ho_Chi_Minh',
                  hour: '2-digit',
                  minute: '2-digit',
                })}
              </p>
            </div>
          )}

          {/* 3 TRUTHS BREAKDOWN: AGREED VS FULFILLED VS SETTLEMENT */}
          {order.amounts ? (
            <div className="three-truths-box">
              <div className="summary-row">
                <span>1. Tổng bạn đã đồng ý lúc đặt</span>
                <span>{money(order.amounts.agreed.payableVnd)}</span>
              </div>
              <div className="summary-row">
                <span>2. Tổng theo lượng thực giao</span>
                <strong>{money(order.amounts.fulfilled.payableVnd)}</strong>
              </div>
              {order.customerAgreements?.freeshipLocked && order.amounts.fulfilled.shippingVnd === 0 && (
                <small className="benefit-kept-note">
                  Đã giữ nguyên quyền lợi miễn phí giao hàng dù lượng thực giao thay đổi.
                </small>
              )}
              <div className="summary-row">
                <span>Đã thanh toán</span>
                <span>{money(order.amounts.settlement.paidVnd - order.amounts.settlement.refundedVnd)}</span>
              </div>
              {order.amounts.settlement.collectMoreDueVnd > 0 && (
                <div className="summary-total">
                  <span>Cần thanh toán khi nhận hàng</span>
                  <strong>{money(order.amounts.settlement.collectMoreDueVnd)}</strong>
                </div>
              )}
              {order.amounts.settlement.refundDueVnd > 0 && (
                <div className="summary-row green">
                  <span>Khoản cửa hàng cần hoàn lại</span>
                  <strong>{money(order.amounts.settlement.refundDueVnd)}</strong>
                </div>
              )}
            </div>
          ) : (
            <>
              <div className="summary-row">
                <span>Giao hàng</span>
                <span>{money(order.shipping)}</span>
              </div>
              {order.discount > 0 && (
                <div className="summary-row green">
                  <span>Ưu đãi {order.coupon}</span>
                  <span>−{money(order.discount)}</span>
                </div>
              )}
              <div className="summary-total">
                <span>Thanh toán COD</span>
                <strong>{money(order.total)}</strong>
              </div>
            </>
          )}

          {/* TWO-MILESTONE REFUND STATUS (APPROVED VS DISBURSED) */}
          {supportReturns.length > 0 && (
            <section className="order-care" aria-label="Tiến độ hoàn tiền & đổi trả">
              <strong>Hồ sơ đổi trả / hoàn tiền</strong>
              {supportReturns.map((ret) => (
                <article key={ret.id}>
                  <div>
                    <strong>Mã hồ sơ: {ret.id}</strong> · <span>{returnStatusLabels[ret.status] || ret.status}</span>
                  </div>
                  <p>Số tiền được duyệt: {money(ret.approvedRefundVnd)}</p>
                  {ret.payoutRef && <small>Mã chứng từ hoàn tiền: {ret.payoutRef}</small>}
                </article>
              ))}
            </section>
          )}

          {/* EXISTING SUPPORT TICKETS */}
          {supportTickets.length > 0 && (
            <section className="order-care" aria-label="Phiếu hỗ trợ đã gửi">
              <strong>Phiếu hỗ trợ ({supportTickets.length})</strong>
              {supportTickets.map((t) => (
                <article key={t.id}>
                  <div>
                    <strong>{t.id}</strong> · <span>{ticketStatusLabels[t.status] || t.status}</span>
                  </div>
                  <p>{t.subject}</p>
                  {t.resolutionSummary && <small>Phản hồi cửa hàng: {t.resolutionSummary}</small>}
                </article>
              ))}
            </section>
          )}

          {/* AFTER-SALES FORMS FOR LIVE STORE ORDERS */}
          {!isTrial && api.isLiveMode() && (
            <div className="aftersales-actions">
              <details className="order-care">
                <summary>Gửi phiếu hỗ trợ về đơn hàng này</summary>
                <form onSubmit={submitTicketForm}>
                  <label>
                    Vấn đề cần hỗ trợ
                    <select value={ticketCategory} onChange={(e) => setTicketCategory(e.target.value as SupportTicketSummary['category'])}>
                      <option value="missing_item">Giao thiếu món</option>
                      <option value="wrong_item">Giao sai món</option>
                      <option value="damaged">Hàng hư hỏng / kém chất lượng</option>
                      <option value="late_delivery">Giao hàng trễ</option>
                      <option value="billing_mismatch">Sai lệch số tiền thu</option>
                      <option value="other">Vấn đề khác</option>
                    </select>
                  </label>
                  {order.lines && order.lines.length > 0 && (
                    <label>
                      Dòng sản phẩm liên quan (không bắt buộc)
                      <select value={ticketLineId} onChange={(e) => setTicketLineId(e.target.value)}>
                        <option value="">Áp dụng toàn bộ đơn</option>
                        {order.lines.map((l) => (
                          <option key={l.lineId} value={l.lineId}>
                            {l.name}
                          </option>
                        ))}
                      </select>
                    </label>
                  )}
                  <label>
                    Tiêu đề ngắn gọn
                    <input value={ticketSubject} onChange={(e) => setTicketSubject(e.target.value)} placeholder="VD: Thiếu 1 hộp sữa Meiji" required />
                  </label>
                  <label>
                    Chi tiết thêm
                    <textarea rows={2} value={ticketDesc} onChange={(e) => setTicketDesc(e.target.value)} />
                  </label>
                  <button type="submit" className="primary-button" disabled={busy}>
                    Gửi phiếu hỗ trợ
                  </button>
                </form>
              </details>

              {order.status === 'completed' && order.lines && order.lines.length > 0 && (
                <details className="order-care">
                  <summary>Yêu cầu đổi trả / hoàn tiền hoặc giao bù</summary>
                  <form onSubmit={submitReturnForm}>
                    <label>
                      Chọn dòng hàng đã nhận
                      <select
                        value={returnLineId || order.lines[0].lineId}
                        onChange={(e) => {
                          setReturnLineId(e.target.value);
                          setReturnQty(1);
                        }}
                      >
                        {order.lines.map((l) => (
                          <option key={l.lineId} value={l.lineId}>
                            {l.name} (đã giao {l.fulfilledQty})
                          </option>
                        ))}
                      </select>
                    </label>
                    <label>
                      Số lượng khiếu nại
                      <input
                        type="number"
                        min={1}
                        max={Math.max(1, (order.lines.find((l) => l.lineId === (returnLineId || order.lines![0].lineId))?.fulfilledQty || 1))}
                        value={returnQty}
                        onChange={(e) => setReturnQty(Math.max(1, Number(e.target.value) || 1))}
                      />
                    </label>
                    <label>
                      Hình thức đề xuất
                      <select value={returnType} onChange={(e) => setReturnType(e.target.value as typeof returnType)}>
                        <option value="refund_only">Hoàn tiền phần thiếu / hỏng</option>
                        <option value="redelivery_replacement">Giao bù sản phẩm mới</option>
                        <option value="return_and_refund">Thu hồi hàng & hoàn tiền</option>
                      </select>
                    </label>
                    <label>
                      Lý do
                      <select value={returnReason} onChange={(e) => setReturnReason(e.target.value)}>
                        <option value="damaged_spoiled">Hư hỏng / không đạt độ tươi</option>
                        <option value="missing_item">Giao thiếu món</option>
                        <option value="wrong_item">Giao sai sản phẩm</option>
                        <option value="weight_shortage">Thiếu hụt khối lượng</option>
                      </select>
                    </label>
                    <label>
                      Ghi chú tình trạng
                      <textarea rows={2} value={returnNote} onChange={(e) => setReturnNote(e.target.value)} />
                    </label>
                    <button type="submit" className="primary-button" disabled={busy}>
                      Gửi yêu cầu hoàn / đổi trả
                    </button>
                  </form>
                </details>
              )}

              {order.status === 'completed' && order.items.length > 0 && (
                <details className="order-care">
                  <summary>Đánh giá chất lượng món đã mua</summary>
                  <form onSubmit={submitReviewForm}>
                    <label>
                      Sản phẩm
                      <select value={reviewProductId || order.items[0].productId} onChange={(e) => setReviewProductId(e.target.value)}>
                        {order.items.map((i) => (
                          <option key={i.productId} value={i.productId}>
                            {i.name}
                          </option>
                        ))}
                      </select>
                    </label>
                    <label>
                      Mức hài lòng (1–5 sao)
                      <select value={reviewRating} onChange={(e) => setReviewRating(Number(e.target.value))}>
                        <option value={5}>5 sao — Rất tươi ngon</option>
                        <option value={4}>4 sao — Hài lòng</option>
                        <option value={3}>3 sao — Bình thường</option>
                        <option value={2}>2 sao — Chưa ưng ý</option>
                        <option value={1}>1 sao — Kém</option>
                      </select>
                    </label>
                    <label>
                      Nhận xét của bạn
                      <textarea rows={2} value={reviewComment} onChange={(e) => setReviewComment(e.target.value)} required />
                    </label>
                    <button type="submit" className="primary-button" disabled={busy}>
                      Gửi đánh giá
                    </button>
                  </form>
                </details>
              )}
            </div>
          )}

          <div className="action-row">
            <button className="primary-button" disabled={busy || uncertain} onClick={() => onReorder(order)}>
              {isTrial ? 'Thêm lại vào giỏ' : 'Mua lại các món'}
            </button>
            <button className="text-button" disabled={loading || busy} onClick={load}>
              Cập nhật trạng thái
            </button>
            {(canDirectCancel || canRequestCancel) && !uncertain && (
              <button className="danger-button" disabled={busy} onClick={() => setCancel(true)}>
                {canRequestCancel ? 'Gửi yêu cầu hủy' : 'Hủy đơn hàng'}
              </button>
            )}
          </div>

          {cancel && (canDirectCancel || canRequestCancel) && (
            <div className="confirmation-box">
              <h3>{canRequestCancel ? 'Gửi yêu cầu hủy tới Trưởng ca?' : 'Bạn muốn hủy đơn này?'}</h3>
              <p>
                {canRequestCancel
                  ? 'Đơn đang được soạn tại cửa hàng. Trưởng ca sẽ kiểm tra hàng đã cân/lấy lạnh và phản hồi kết quả hủy.'
                  : 'Các món đang giữ sẽ được giải phóng một lần sau khi hủy thành công.'}
              </p>
              <label>
                Lý do {canRequestCancel ? '(khuyến khích điền rõ)' : '(không bắt buộc)'}
                <textarea maxLength={300} value={reason} onChange={(e) => setReason(e.target.value)} />
              </label>
              <div className="action-row">
                <button className="danger-button" disabled={busy} onClick={confirmCancel}>
                  {busy ? 'Đang gửi…' : canRequestCancel ? 'Xác nhận gửi yêu cầu hủy' : 'Xác nhận hủy đơn'}
                </button>
                <button disabled={busy} onClick={() => setCancel(false)}>
                  Giữ đơn hàng
                </button>
              </div>
            </div>
          )}

          {order.status === 'shipping' && (
            <p className="delivery-disclaimer">
              Đơn đang trên đường giao, không thể tự hủy trên ứng dụng.
              {supportPhone ? (
                <>
                  {' '}
                  <a href={`tel:${supportPhone}`}>Liên hệ cửa hàng</a>
                </>
              ) : (
                ' Vui lòng liên hệ cửa hàng để được điều phối hỗ trợ.'
              )}
            </p>
          )}
        </>
      )}
    </div>
  );
}
