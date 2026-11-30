import { useCallback, useEffect, useMemo, useState, type FormEvent } from 'react';
import {
  CaretLeft,
  CaretRight,
  ChatCircleText,
  CheckCircle,
  Clock,
  ClockCounterClockwise,
  Coins,
  Crown,
  CurrencyCircleDollar,
  Eye,
  EyeSlash,
  Gift,
  Headset,
  MagnifyingGlass,
  NotePencil,
  Plus,
  ShieldWarning,
  Star,
  Users,
  WarningCircle,
} from '@phosphor-icons/react';
import { Modal, money } from '../components';
import { adminApi, can } from './adminApi';
import type { AdminRole, CustomerCrm, LoyaltyConfig, ProductReview, SupportTicket } from './types';

interface Props {
  token: string;
  role: AdminRole;
  mode: 'customers' | 'tickets' | 'reviews' | 'loyalty';
  onNotify: (msg: string, isErr?: boolean) => void;
}

const PAGE_SIZE = 10;

function riskBadge(level: CustomerCrm['riskLevel']) {
  if (level === 'high') return { cls: 'red', label: 'Rủi ro cao' };
  if (level === 'medium') return { cls: 'amber', label: 'Cần lưu ý' };
  return { cls: 'green', label: 'Uy tín' };
}

function ticketStatusBadge(status: SupportTicket['status']) {
  if (status === 'resolved') return { cls: 'green', label: 'Đã giải quyết' };
  if (status === 'closed') return { cls: 'neutral', label: 'Đã đóng' };
  if (status === 'in_progress') return { cls: 'blue', label: 'Đang xử lý' };
  return { cls: 'amber', label: 'Mới tiếp nhận' };
}

function ticketPriorityBadge(priority: string) {
  if (priority === 'urgent') return { cls: 'red', label: 'Khẩn cấp' };
  if (priority === 'high') return { cls: 'amber', label: 'Cao' };
  return { cls: 'neutral', label: 'Bình thường' };
}

function ticketCategoryLabel(cat: string) {
  const map: Record<string, string> = {
    quality: 'Chất lượng đồ tươi',
    delivery: 'Giao hàng / Trễ giờ',
    missing_item: 'Thiếu / sai món',
    payment: 'Tiền COD',
  };
  return map[cat] || cat;
}

function PaginationBar({
  page,
  total,
  label,
  onChange,
}: {
  page: number;
  total: number;
  label: string;
  onChange: (next: number) => void;
}) {
  const totalPages = Math.max(1, Math.ceil(total / PAGE_SIZE));
  const safePage = Math.min(page, totalPages);
  const start = total === 0 ? 0 : (safePage - 1) * PAGE_SIZE + 1;
  const end = Math.min(total, safePage * PAGE_SIZE);
  const pages = Array.from({ length: totalPages }, (_, i) => i + 1).slice(Math.max(0, safePage - 3), Math.max(5, safePage + 2));

  return (
    <div className="ap-pagination">
      <span>Hiển thị {start} – {end} trên {total} {label}</span>
      <div className="ap-page-nums">
        <button type="button" disabled={safePage <= 1} aria-label="Trang trước" onClick={() => onChange(safePage - 1)}>
          <CaretLeft size={14} />
        </button>
        {pages.map(p => (
          <button key={p} type="button" className={p === safePage ? 'active' : ''} onClick={() => onChange(p)}>
            {p}
          </button>
        ))}
        <button type="button" disabled={safePage >= totalPages} aria-label="Trang sau" onClick={() => onChange(safePage + 1)}>
          <CaretRight size={14} />
        </button>
      </div>
    </div>
  );
}

export function CustomersSection({ token, role, mode, onNotify }: Props) {
  const [customers, setCustomers] = useState<CustomerCrm[]>([]);
  const [q, setQ] = useState('');
  const [custTab, setCustTab] = useState<'all' | 'low' | 'medium' | 'high' | 'vip'>('all');
  const [custSort, setCustSort] = useState<'spent' | 'orders' | 'cancel' | 'recent'>('spent');
  const [custPage, setCustPage] = useState(1);
  const [detailCustomer, setDetailCustomer] = useState<CustomerCrm | null>(null);
  const [noteForm, setNoteForm] = useState({ tags: '', note: '', riskOverride: '' });

  const [tickets, setTickets] = useState<SupportTicket[]>([]);
  const [tktTab, setTktTab] = useState<'all' | 'open' | 'in_progress' | 'resolved' | 'urgent'>('all');
  const [tktSearch, setTktSearch] = useState('');
  const [tktCat, setTktCat] = useState('all');
  const [tktPage, setTktPage] = useState(1);
  const [tktModal, setTktModal] = useState(false);
  const [tktForm, setTktForm] = useState({
    orderId: '',
    customerPhone: '',
    customerName: '',
    category: 'quality',
    priority: 'normal',
    subject: '',
    description: '',
  });
  const [editTkt, setEditTkt] = useState<SupportTicket | null>(null);

  const [reviews, setReviews] = useState<ProductReview[]>([]);
  const [revTab, setRevTab] = useState<'all' | 'approved' | 'hidden' | 'unreplied' | 'low_rating'>('all');
  const [revSearch, setRevSearch] = useState('');
  const [revRating, setRevRating] = useState('all');
  const [revPage, setRevPage] = useState(1);
  const [replyText, setReplyText] = useState('');
  const [replyTarget, setReplyTarget] = useState<ProductReview | null>(null);

  const [loyaltyCfg, setLoyaltyCfg] = useState<LoyaltyConfig | null>(null);
  const [ledger, setLedger] = useState<{ id: number; phone: string; points_delta: number; reason: string; actor: string; created_at: string }[]>([]);
  const [ptsForm, setPtsForm] = useState({ phone: '', pointsDelta: 50, reason: '' });
  const [ledgerQ, setLedgerQ] = useState('');
  const [ledgerPage, setLedgerPage] = useState(1);

  const load = useCallback(async () => {
    try {
      if (mode === 'customers') setCustomers(await adminApi.customers(token, q, 'all'));
      if (mode === 'tickets') setTickets(await adminApi.tickets(token));
      if (mode === 'reviews') setReviews(await adminApi.reviews(token));
      if (mode === 'loyalty') {
        const res = await adminApi.loyalty(token);
        setLoyaltyCfg(res.config);
        setLedger(res.ledger);
      }
    } catch (e) {
      onNotify((e as Error).message, true);
    }
  }, [token, mode, q, onNotify]);

  useEffect(() => {
    load();
  }, [load]);

  async function saveNote(e: FormEvent) {
    e.preventDefault();
    if (!detailCustomer) return;
    try {
      await adminApi.saveCustomerNote(token, detailCustomer.rawPhoneHash, {
        tags: noteForm.tags.split(',').map(v => v.trim()).filter(Boolean),
        note: noteForm.note,
        riskOverride: noteForm.riskOverride,
      });
      onNotify('Đã lưu ghi chú hồ sơ khách hàng.');
      setDetailCustomer(null);
      await load();
    } catch (err) {
      onNotify((err as Error).message, true);
    }
  }

  async function createTicket(e: FormEvent) {
    e.preventDefault();
    try {
      await adminApi.createTicket(token, tktForm);
      onNotify('Đã tạo phiếu hỗ trợ CSKH.');
      setTktModal(false);
      setTktForm({ orderId: '', customerPhone: '', customerName: '', category: 'quality', priority: 'normal', subject: '', description: '' });
      await load();
    } catch (err) {
      onNotify((err as Error).message, true);
    }
  }

  async function updateTicket(e: FormEvent) {
    e.preventDefault();
    if (!editTkt) return;
    try {
      await adminApi.updateTicket(token, editTkt.id, { status: editTkt.status, resolution: editTkt.resolution });
      onNotify(`Đã cập nhật phiếu ${editTkt.id}.`);
      setEditTkt(null);
      await load();
    } catch (err) {
      onNotify((err as Error).message, true);
    }
  }

  const filteredTickets = useMemo(() => {
    const term = tktSearch.trim().toLowerCase();
    return tickets.filter(t => {
      if (tktTab === 'open' && t.status !== 'open') return false;
      if (tktTab === 'in_progress' && t.status !== 'in_progress') return false;
      if (tktTab === 'resolved' && t.status !== 'resolved' && t.status !== 'closed') return false;
      if (tktTab === 'urgent' && t.priority !== 'urgent' && t.priority !== 'high') return false;
      if (tktCat !== 'all' && t.category !== tktCat) return false;
      if (term) {
        const hay = `${t.id} ${t.subject} ${t.order_id} ${t.customer_name} ${t.customer_phone}`.toLowerCase();
        if (!hay.includes(term)) return false;
      }
      return true;
    });
  }, [tickets, tktTab, tktCat, tktSearch]);

  const filteredReviews = useMemo(() => {
    const term = revSearch.trim().toLowerCase();
    return reviews.filter(r => {
      if (revTab === 'approved' && r.status !== 'approved') return false;
      if (revTab === 'hidden' && r.status !== 'hidden') return false;
      if (revTab === 'unreplied' && Boolean(r.reply?.trim())) return false;
      if (revTab === 'low_rating' && r.rating > 3) return false;
      if (revRating === 'low' && r.rating > 2) return false;
      if (revRating !== 'all' && revRating !== 'low' && r.rating !== Number(revRating)) return false;
      if (term) {
        const hay = `${r.product_id} ${r.customer_name} ${r.comment}`.toLowerCase();
        if (!hay.includes(term)) return false;
      }
      return true;
    });
  }, [reviews, revTab, revRating, revSearch]);

  const filteredCustomers = useMemo(() => {
    const list = customers.filter(c => {
      if (custTab === 'low' && c.riskLevel !== 'low') return false;
      if (custTab === 'medium' && c.riskLevel !== 'medium') return false;
      if (custTab === 'high' && c.riskLevel !== 'high') return false;
      if (custTab === 'vip' && c.totalSpent < 1500000 && !/vip|vàng|kim cương/i.test(c.tier)) return false;
      return true;
    });
    return [...list].sort((a, b) => {
      if (custSort === 'orders') return b.orderCount - a.orderCount;
      if (custSort === 'cancel') return b.cancelRate - a.cancelRate;
      if (custSort === 'recent') return (b.lastOrderAt || '').localeCompare(a.lastOrderAt || '');
      return b.totalSpent - a.totalSpent;
    });
  }, [customers, custTab, custSort]);

  const filteredLedger = useMemo(() => {
    const term = ledgerQ.trim().toLowerCase();
    if (!term) return ledger;
    return ledger.filter(l => `${l.phone} ${l.reason} ${l.actor}`.toLowerCase().includes(term));
  }, [ledger, ledgerQ]);

  if (mode === 'tickets') {
    const openCount = tickets.filter(t => t.status === 'open').length;
    const activeCount = tickets.filter(t => t.status === 'in_progress').length;
    const urgentCount = tickets.filter(t => (t.priority === 'urgent' || t.priority === 'high') && t.status !== 'resolved' && t.status !== 'closed').length;
    const resolvedCount = tickets.filter(t => t.status === 'resolved' || t.status === 'closed').length;
    const pageRows = filteredTickets.slice((tktPage - 1) * PAGE_SIZE, tktPage * PAGE_SIZE);

    return (
      <>
        <div className="ap-page-head">
          <div>
            <h2>CSKH & Khiếu nại</h2>
            <p>Tiếp nhận sự cố giao thiếu, chất lượng đồ tươi và theo dõi hướng xử lý theo SLA.</p>
          </div>
          <div className="ap-toolbar">
            {can(role, 'tickets.write') && (
              <button type="button" className="ap-btn primary sm" onClick={() => setTktModal(true)}>
                <Plus size={15} weight="bold" /> Tạo phiếu hỗ trợ
              </button>
            )}
          </div>
        </div>

        <div className="ap-kpi-grid">
          <div className="ap-stat5">
            <span className="ap-stat5-icon blue"><Headset size={18} weight="duotone" /></span>
            <div>
              <small>Tổng phiếu hỗ trợ</small>
              <strong>{tickets.length}</strong>
              <span>Tất cả kênh CSKH</span>
            </div>
          </div>
          <div className="ap-stat5">
            <span className="ap-stat5-icon amber"><Clock size={18} weight="duotone" /></span>
            <div>
              <small>Mới tiếp nhận</small>
              <strong>{openCount}</strong>
              <span>Chờ phân công xử lý</span>
            </div>
          </div>
          <div className="ap-stat5">
            <span className="ap-stat5-icon rose"><WarningCircle size={18} weight="duotone" /></span>
            <div>
              <small>Đang xử lý / Ưu tiên cao</small>
              <strong>{activeCount} / {urgentCount}</strong>
              <span>Phiếu khẩn cần theo sát</span>
            </div>
          </div>
          <div className="ap-stat5">
            <span className="ap-stat5-icon mint"><CheckCircle size={18} weight="duotone" /></span>
            <div>
              <small>Đã giải quyết</small>
              <strong>{resolvedCount}</strong>
              <span>Hoàn tất & đóng phiếu</span>
            </div>
          </div>
        </div>

        <div className="ap-panel">
          <div className="ap-underline-tabs">
            <button type="button" className={tktTab === 'all' ? 'active' : ''} onClick={() => { setTktTab('all'); setTktPage(1); }}>Tất cả ({tickets.length})</button>
            <button type="button" className={tktTab === 'open' ? 'active' : ''} onClick={() => { setTktTab('open'); setTktPage(1); }}>Mới tiếp nhận ({openCount})</button>
            <button type="button" className={tktTab === 'in_progress' ? 'active' : ''} onClick={() => { setTktTab('in_progress'); setTktPage(1); }}>Đang xử lý ({activeCount})</button>
            <button type="button" className={tktTab === 'resolved' ? 'active' : ''} onClick={() => { setTktTab('resolved'); setTktPage(1); }}>Đã giải quyết ({resolvedCount})</button>
            <button type="button" className={tktTab === 'urgent' ? 'active' : ''} onClick={() => { setTktTab('urgent'); setTktPage(1); }}>Ưu tiên cao ({urgentCount})</button>
          </div>

          <div className="ap-toolbar" style={{ marginTop: 14 }}>
            <div className="ap-search-wrap" style={{ flex: 1 }}>
              <MagnifyingGlass size={16} />
              <input className="ap-input" placeholder="Tìm mã phiếu, tiêu đề, mã đơn, SĐT khách…" value={tktSearch} onChange={e => { setTktSearch(e.target.value); setTktPage(1); }} />
            </div>
            <select className="ap-select" value={tktCat} onChange={e => { setTktCat(e.target.value); setTktPage(1); }}>
              <option value="all">Tất cả phân loại</option>
              <option value="quality">Chất lượng đồ tươi</option>
              <option value="delivery">Giao hàng / Trễ giờ</option>
              <option value="missing_item">Thiếu / sai món</option>
              <option value="payment">Tiền COD</option>
            </select>
          </div>

          <div className="ap-table-wrap">
            {!pageRows.length ? (
              <div className="ap-empty-box">
                <Headset size={40} weight="duotone" />
                <strong>Chưa có phiếu hỗ trợ phù hợp</strong>
                <p>Các khiếu nại hoặc yêu cầu hỗ trợ từ khách hàng sẽ hiển thị tại đây.</p>
                {can(role, 'tickets.write') && (
                  <button type="button" className="ap-btn sm primary" onClick={() => setTktModal(true)}>
                    <Plus size={14} /> Tạo phiếu hỗ trợ
                  </button>
                )}
              </div>
            ) : (
              <table className="ap-table">
                <thead>
                  <tr>
                    <th>Mã phiếu</th>
                    <th>Tiêu đề & Phân loại</th>
                    <th>Đơn / Khách hàng</th>
                    <th>Ưu tiên</th>
                    <th>Trạng thái</th>
                    <th>Phụ trách</th>
                    <th>Thao tác</th>
                  </tr>
                </thead>
                <tbody>
                  {pageRows.map(t => {
                    const pBadge = ticketPriorityBadge(t.priority);
                    const sBadge = ticketStatusBadge(t.status);
                    return (
                      <tr key={t.id}>
                        <td><strong>{t.id}</strong></td>
                        <td>
                          <strong>{t.subject}</strong>
                          <div><small>{ticketCategoryLabel(t.category)}{t.description ? ` · ${t.description}` : ''}</small></div>
                        </td>
                        <td>
                          <div>{t.order_id || 'Không gắn đơn'}</div>
                          <small>{t.customer_name || 'Khách lẻ'} {t.customer_phone ? `· ${t.customer_phone}` : ''}</small>
                        </td>
                        <td><span className={`ap-badge ${pBadge.cls}`}>{pBadge.label}</span></td>
                        <td><span className={`ap-badge ${sBadge.cls}`}>{sBadge.label}</span></td>
                        <td><small>{t.assignee || 'Chưa phân công'}</small></td>
                        <td>
                          {can(role, 'tickets.write') && (
                            <button type="button" className="ap-btn sm" onClick={() => setEditTkt(t)}>Xử lý</button>
                          )}
                        </td>
                      </tr>
                    );
                  })}
                </tbody>
              </table>
            )}
          </div>

          <PaginationBar page={tktPage} total={filteredTickets.length} label="phiếu" onChange={setTktPage} />
        </div>

        {tktModal && (
          <Modal title="Tạo phiếu hỗ trợ khách hàng" onClose={() => setTktModal(false)}>
            <form onSubmit={createTicket} className="ap-form-grid">
              <div className="ap-field">
                <label htmlFor="tkt-order">Mã đơn (nếu có)</label>
                <input id="tkt-order" className="ap-input" value={tktForm.orderId} onChange={e => setTktForm({ ...tktForm, orderId: e.target.value })} />
              </div>
              <div className="ap-field">
                <label htmlFor="tkt-phone">SĐT khách</label>
                <input id="tkt-phone" className="ap-input" value={tktForm.customerPhone} onChange={e => setTktForm({ ...tktForm, customerPhone: e.target.value })} />
              </div>
              <div className="ap-field">
                <label htmlFor="tkt-name">Tên khách</label>
                <input id="tkt-name" className="ap-input" value={tktForm.customerName} onChange={e => setTktForm({ ...tktForm, customerName: e.target.value })} />
              </div>
              <div className="ap-field">
                <label htmlFor="tkt-cat">Phân loại</label>
                <select id="tkt-cat" className="ap-select" value={tktForm.category} onChange={e => setTktForm({ ...tktForm, category: e.target.value })}>
                  <option value="quality">Chất lượng đồ tươi</option>
                  <option value="delivery">Giao hàng / Trễ giờ</option>
                  <option value="missing_item">Thiếu / sai món</option>
                  <option value="payment">Tiền COD</option>
                </select>
              </div>
              <div className="ap-field wide">
                <label htmlFor="tkt-priority">Mức độ ưu tiên</label>
                <select id="tkt-priority" className="ap-select" value={tktForm.priority} onChange={e => setTktForm({ ...tktForm, priority: e.target.value })}>
                  <option value="normal">Bình thường</option>
                  <option value="high">Cao</option>
                  <option value="urgent">Khẩn cấp</option>
                </select>
              </div>
              <div className="ap-field wide">
                <label htmlFor="tkt-subj">Tiêu đề</label>
                <input id="tkt-subj" className="ap-input" required minLength={3} value={tktForm.subject} onChange={e => setTktForm({ ...tktForm, subject: e.target.value })} />
              </div>
              <div className="ap-field wide">
                <label htmlFor="tkt-desc">Mô tả chi tiết</label>
                <textarea id="tkt-desc" className="ap-textarea" rows={3} value={tktForm.description} onChange={e => setTktForm({ ...tktForm, description: e.target.value })} />
              </div>
              <button type="submit" className="ap-btn primary ap-field wide">Tạo phiếu</button>
            </form>
          </Modal>
        )}

        {editTkt && (
          <Modal title={`Xử lý ${editTkt.id}`} onClose={() => setEditTkt(null)}>
            <form onSubmit={updateTicket} style={{ display: 'flex', flexDirection: 'column', gap: 12 }}>
              <div className="ap-field">
                <label htmlFor="edit-tkt-status">Trạng thái</label>
                <select id="edit-tkt-status" className="ap-select" value={editTkt.status} onChange={e => setEditTkt({ ...editTkt, status: e.target.value as SupportTicket['status'] })}>
                  <option value="open">Mới tiếp nhận</option>
                  <option value="in_progress">Đang xử lý</option>
                  <option value="resolved">Đã giải quyết</option>
                  <option value="closed">Đóng phiếu</option>
                </select>
              </div>
              <div className="ap-field">
                <label htmlFor="edit-tkt-res">Hướng xử lý / Kết quả</label>
                <textarea id="edit-tkt-res" className="ap-textarea" rows={3} value={editTkt.resolution} onChange={e => setEditTkt({ ...editTkt, resolution: e.target.value })} />
              </div>
              <button type="submit" className="ap-btn primary">Lưu cập nhật</button>
            </form>
          </Modal>
        )}
      </>
    );
  }

  if (mode === 'reviews') {
    const approvedCount = reviews.filter(r => r.status === 'approved').length;
    const hiddenCount = reviews.filter(r => r.status !== 'approved').length;
    const unrepliedCount = reviews.filter(r => !r.reply?.trim()).length;
    const lowCount = reviews.filter(r => r.rating <= 3).length;
    const avgScore = reviews.length ? (reviews.reduce((s, r) => s + r.rating, 0) / reviews.length).toFixed(1) : '0.0';
    const pageRows = filteredReviews.slice((revPage - 1) * PAGE_SIZE, revPage * PAGE_SIZE);

    return (
      <>
        <div className="ap-page-head">
          <div>
            <h2>Đánh giá sản phẩm</h2>
            <p>Kiểm duyệt đánh giá từ khách hàng, ẩn nội dung vi phạm và phản hồi công khai.</p>
          </div>
        </div>

        <div className="ap-kpi-grid">
          <div className="ap-stat5">
            <span className="ap-stat5-icon blue"><ChatCircleText size={18} weight="duotone" /></span>
            <div>
              <small>Tổng đánh giá</small>
              <strong>{reviews.length}</strong>
              <span>Từ đơn hàng đã giao</span>
            </div>
          </div>
          <div className="ap-stat5">
            <span className="ap-stat5-icon amber"><Star size={18} weight="fill" /></span>
            <div>
              <small>Điểm trung bình</small>
              <strong>{avgScore} / 5</strong>
              <span>Mức hài lòng chung</span>
            </div>
          </div>
          <div className="ap-stat5">
            <span className="ap-stat5-icon mint"><Eye size={18} weight="duotone" /></span>
            <div>
              <small>Đang hiển thị</small>
              <strong>{approvedCount}</strong>
              <span>{hiddenCount} đánh giá đang ẩn</span>
            </div>
          </div>
          <div className="ap-stat5">
            <span className="ap-stat5-icon rose"><WarningCircle size={18} weight="duotone" /></span>
            <div>
              <small>Chưa phản hồi</small>
              <strong>{unrepliedCount}</strong>
              <span>{lowCount} đánh giá 1–3 sao</span>
            </div>
          </div>
        </div>

        <div className="ap-panel">
          <div className="ap-underline-tabs">
            <button type="button" className={revTab === 'all' ? 'active' : ''} onClick={() => { setRevTab('all'); setRevPage(1); }}>Tất cả ({reviews.length})</button>
            <button type="button" className={revTab === 'approved' ? 'active' : ''} onClick={() => { setRevTab('approved'); setRevPage(1); }}>Hiển thị ({approvedCount})</button>
            <button type="button" className={revTab === 'hidden' ? 'active' : ''} onClick={() => { setRevTab('hidden'); setRevPage(1); }}>Đã ẩn ({hiddenCount})</button>
            <button type="button" className={revTab === 'unreplied' ? 'active' : ''} onClick={() => { setRevTab('unreplied'); setRevPage(1); }}>Chưa trả lời ({unrepliedCount})</button>
            <button type="button" className={revTab === 'low_rating' ? 'active' : ''} onClick={() => { setRevTab('low_rating'); setRevPage(1); }}>1–3 sao ({lowCount})</button>
          </div>

          <div className="ap-toolbar" style={{ marginTop: 14 }}>
            <div className="ap-search-wrap" style={{ flex: 1 }}>
              <MagnifyingGlass size={16} />
              <input className="ap-input" placeholder="Tìm mã sản phẩm, tên khách, nội dung đánh giá…" value={revSearch} onChange={e => { setRevSearch(e.target.value); setRevPage(1); }} />
            </div>
            <select className="ap-select" value={revRating} onChange={e => { setRevRating(e.target.value); setRevPage(1); }}>
              <option value="all">Tất cả số sao</option>
              <option value="5">5 sao</option>
              <option value="4">4 sao</option>
              <option value="3">3 sao</option>
              <option value="low">1 – 2 sao</option>
            </select>
          </div>

          <div className="ap-table-wrap">
            {!pageRows.length ? (
              <div className="ap-empty-box">
                <Star size={40} weight="duotone" />
                <strong>Chưa có đánh giá sản phẩm nào</strong>
                <p>Đánh giá của khách hàng sau khi nhận hàng sẽ xuất hiện tại đây để bạn kiểm duyệt.</p>
              </div>
            ) : (
              <table className="ap-table">
                <thead>
                  <tr>
                    <th>Sản phẩm</th>
                    <th>Khách hàng</th>
                    <th>Đánh giá</th>
                    <th>Nội dung & Phản hồi</th>
                    <th>Trạng thái</th>
                    <th>Thao tác</th>
                  </tr>
                </thead>
                <tbody>
                  {pageRows.map(r => (
                    <tr key={r.id}>
                      <td><code>{r.product_id}</code></td>
                      <td>
                        <strong>{r.customer_name}</strong>
                        <div><small>{r.created_at ? new Date(r.created_at).toLocaleDateString('vi-VN') : ''}</small></div>
                      </td>
                      <td><span className={`ap-badge ${r.rating >= 4 ? 'amber' : 'red'}`}>{r.rating}/5 ★</span></td>
                      <td>
                        <div>{r.comment}</div>
                        {r.reply && <div style={{ fontSize: 12, color: '#b4232c', marginTop: 4 }}>Phản hồi shop: {r.reply}</div>}
                      </td>
                      <td>
                        <span className={`ap-badge ${r.status === 'approved' ? 'green' : 'neutral'}`}>
                          {r.status === 'approved' ? 'Hiển thị' : 'Đã ẩn'}
                        </span>
                      </td>
                      <td>
                        <div className="ap-toolbar">
                          <button type="button" className="ap-btn sm" onClick={() => { setReplyTarget(r); setReplyText(r.reply || ''); }}>
                            <ChatCircleText size={14} /> Trả lời
                          </button>
                          <button
                            type="button"
                            className="ap-btn sm"
                            onClick={async () => {
                              await adminApi.moderateReview(token, r.id, { status: r.status === 'approved' ? 'hidden' : 'approved' });
                              await load();
                            }}
                          >
                            {r.status === 'approved' ? <><EyeSlash size={14} /> Ẩn</> : <><Eye size={14} /> Hiện</>}
                          </button>
                        </div>
                      </td>
                    </tr>
                  ))}
                </tbody>
              </table>
            )}
          </div>

          <PaginationBar page={revPage} total={filteredReviews.length} label="đánh giá" onChange={setRevPage} />
        </div>

        {replyTarget && (
          <Modal title={`Phản hồi đánh giá · ${replyTarget.customer_name}`} onClose={() => setReplyTarget(null)}>
            <form
              onSubmit={async e => {
                e.preventDefault();
                await adminApi.moderateReview(token, replyTarget.id, { reply: replyText });
                onNotify('Đã lưu phản hồi.');
                setReplyTarget(null);
                await load();
              }}
              style={{ display: 'flex', flexDirection: 'column', gap: 10 }}
            >
              <div className="ap-field">
                <label htmlFor="rev-reply">Nội dung phản hồi công khai</label>
                <textarea id="rev-reply" className="ap-textarea" rows={3} required value={replyText} onChange={e => setReplyText(e.target.value)} placeholder="Cảm ơn anh/chị đã tin dùng sản phẩm của KONNI MART…" />
              </div>
              <button type="submit" className="ap-btn primary">Gửi phản hồi</button>
            </form>
          </Modal>
        )}
      </>
    );
  }

  if (mode === 'loyalty') {
    const ledgerRows = filteredLedger.slice((ledgerPage - 1) * PAGE_SIZE, ledgerPage * PAGE_SIZE);
    return (
      <>
        <div className="ap-page-head">
          <div>
            <h2>Thành viên & Điểm</h2>
            <p>Thiết lập quy tắc tích điểm theo giá trị đơn hàng, phân hạng và cộng/trừ điểm thủ công.</p>
          </div>
        </div>

        <div className="ap-kpi-grid">
          <div className="ap-stat5">
            <span className={`ap-stat5-icon ${loyaltyCfg?.enabled ? 'mint' : 'neutral'}`}><Crown size={18} weight="duotone" /></span>
            <div>
              <small>Chương trình thành viên</small>
              <strong>{loyaltyCfg?.enabled ? 'Đang kích hoạt' : 'Đang tạm tắt'}</strong>
              <span>{loyaltyCfg?.tiers.length || 0} hạng thành viên</span>
            </div>
          </div>
          <div className="ap-stat5">
            <span className="ap-stat5-icon blue"><Coins size={18} weight="duotone" /></span>
            <div>
              <small>Mức tích điểm</small>
              <strong>{money(loyaltyCfg?.earnPerAmount || 0)}</strong>
              <span>Chi tiêu để nhận 1 điểm</span>
            </div>
          </div>
          <div className="ap-stat5">
            <span className="ap-stat5-icon amber"><Gift size={18} weight="duotone" /></span>
            <div>
              <small>Giá trị quy đổi</small>
              <strong>{money(loyaltyCfg?.pointValue || 0)}</strong>
              <span>Giá trị mỗi 1 điểm thưởng</span>
            </div>
          </div>
          <div className="ap-stat5">
            <span className="ap-stat5-icon rose"><ClockCounterClockwise size={18} weight="duotone" /></span>
            <div>
              <small>Giao dịch sổ điểm</small>
              <strong>{ledger.length}</strong>
              <span>Điều chỉnh thủ công & thưởng</span>
            </div>
          </div>
        </div>

        <div className="ap-grid-equal">
          <div className="ap-panel">
            <div className="ap-panel-head">
              <div>
                <h3>Cấu hình Thành viên & Hạng thẻ</h3>
                <p>Quy đổi điểm tự động từ đơn hàng hoàn tất.</p>
              </div>
            </div>
            {loyaltyCfg && (
              <form
                onSubmit={async e => {
                  e.preventDefault();
                  await adminApi.saveLoyaltyConfig(token, loyaltyCfg);
                  onNotify('Đã lưu quy tắc tích điểm.');
                }}
                style={{ display: 'flex', flexDirection: 'column', gap: 12 }}
              >
                <label style={{ display: 'flex', gap: 8, alignItems: 'center', fontSize: 13.5, fontWeight: 600 }}>
                  <input type="checkbox" checked={loyaltyCfg.enabled} onChange={e => setLoyaltyCfg({ ...loyaltyCfg, enabled: e.target.checked })} />
                  Kích hoạt tích điểm thành viên toàn cửa hàng
                </label>
                <div className="ap-form-grid">
                  <div className="ap-field">
                    <label htmlFor="loy-earn">Mức chi tiêu được 1 điểm (đ)</label>
                    <input id="loy-earn" className="ap-input" type="number" min={1000} value={loyaltyCfg.earnPerAmount} onChange={e => setLoyaltyCfg({ ...loyaltyCfg, earnPerAmount: Number(e.target.value) })} />
                  </div>
                  <div className="ap-field">
                    <label htmlFor="loy-val">Giá trị quy đổi 1 điểm (đ)</label>
                    <input id="loy-val" className="ap-input" type="number" min={1} value={loyaltyCfg.pointValue} onChange={e => setLoyaltyCfg({ ...loyaltyCfg, pointValue: Number(e.target.value) })} />
                  </div>
                </div>
                <div className="ap-table-wrap">
                  <table className="ap-table">
                    <thead><tr><th>Hạng thành viên</th><th>Chi tiêu tối thiểu</th><th>Hệ số nhân điểm</th></tr></thead>
                    <tbody>
                      {loyaltyCfg.tiers.map(t => (
                        <tr key={t.id}>
                          <td><span className="ap-badge blue">{t.name}</span></td>
                          <td><strong>{money(t.minSpend)}</strong></td>
                          <td>×{t.bonusRate}</td>
                        </tr>
                      ))}
                    </tbody>
                  </table>
                </div>
                {can(role, 'loyalty.write') && <button type="submit" className="ap-btn primary">Lưu cấu hình thành viên</button>}
              </form>
            )}
          </div>

          <div className="ap-panel">
            <div className="ap-panel-head">
              <div>
                <h3>Điều chỉnh điểm & Lịch sử giao dịch</h3>
                <p>Cộng bù điểm khi khách gặp sự cố hoặc tặng thưởng sự kiện.</p>
              </div>
            </div>
            {can(role, 'loyalty.write') && (
              <form
                onSubmit={async e => {
                  e.preventDefault();
                  await adminApi.adjustPoints(token, ptsForm);
                  onNotify('Đã cập nhật điểm thành viên.');
                  setPtsForm({ phone: '', pointsDelta: 50, reason: '' });
                  await load();
                }}
                className="ap-form-grid"
                style={{ marginBottom: 14 }}
              >
                <div className="ap-field">
                  <label htmlFor="pts-phone">SĐT khách hàng</label>
                  <input id="pts-phone" className="ap-input" required value={ptsForm.phone} onChange={e => setPtsForm({ ...ptsForm, phone: e.target.value })} placeholder="09xx…" />
                </div>
                <div className="ap-field">
                  <label htmlFor="pts-delta">Số điểm (+/-)</label>
                  <input id="pts-delta" className="ap-input" type="number" required value={ptsForm.pointsDelta} onChange={e => setPtsForm({ ...ptsForm, pointsDelta: Number(e.target.value) })} />
                </div>
                <div className="ap-field wide">
                  <label htmlFor="pts-reason">Lý do điều chỉnh</label>
                  <input id="pts-reason" className="ap-input" required value={ptsForm.reason} onChange={e => setPtsForm({ ...ptsForm, reason: e.target.value })} placeholder="VD: Bù điểm giao trễ đơn #KM…" />
                </div>
                <button type="submit" className="ap-btn primary ap-field wide">Ghi nhận giao dịch điểm</button>
              </form>
            )}

            <div className="ap-toolbar">
              <div className="ap-search-wrap" style={{ flex: 1 }}>
                <MagnifyingGlass size={16} />
                <input className="ap-input" placeholder="Tìm theo SĐT, lý do, người thực hiện…" value={ledgerQ} onChange={e => { setLedgerQ(e.target.value); setLedgerPage(1); }} />
              </div>
            </div>

            <div className="ap-table-wrap">
              {!ledgerRows.length ? (
                <div className="ap-empty-box">
                  <Coins size={36} weight="duotone" />
                  <strong>Chưa có giao dịch điều chỉnh điểm</strong>
                  <p>Mọi thao tác cộng hoặc trừ điểm thủ công sẽ được ghi lại tại đây.</p>
                </div>
              ) : (
                <table className="ap-table">
                  <thead><tr><th>SĐT</th><th>Biến động</th><th>Lý do</th><th>Người thực hiện</th></tr></thead>
                  <tbody>
                    {ledgerRows.map(l => (
                      <tr key={l.id}>
                        <td><strong>{l.phone}</strong></td>
                        <td>
                          <span className={`ap-badge ${l.points_delta >= 0 ? 'green' : 'red'}`}>
                            {l.points_delta > 0 ? `+${l.points_delta}` : l.points_delta} điểm
                          </span>
                        </td>
                        <td>{l.reason}</td>
                        <td><small>{l.actor}</small></td>
                      </tr>
                    ))}
                  </tbody>
                </table>
              )}
            </div>
            <PaginationBar page={ledgerPage} total={filteredLedger.length} label="giao dịch" onChange={setLedgerPage} />
          </div>
        </div>
      </>
    );
  }

  const totalSpentAll = customers.reduce((s, c) => s + c.totalSpent, 0);
  const lowRiskCount = customers.filter(c => c.riskLevel === 'low').length;
  const mediumRiskCount = customers.filter(c => c.riskLevel === 'medium').length;
  const highRiskCount = customers.filter(c => c.riskLevel === 'high').length;
  const vipCount = customers.filter(c => c.totalSpent >= 1500000 || /vip|vàng|kim cương/i.test(c.tier)).length;
  const pageRows = filteredCustomers.slice((custPage - 1) * PAGE_SIZE, custPage * PAGE_SIZE);

  return (
    <>
      <div className="ap-page-head">
        <div>
          <h2>Hồ sơ khách hàng</h2>
          <p>Tổng hợp chi tiêu theo SĐT, phân hạng thành viên, tỉ lệ hủy và cảnh báo rủi ro COD.</p>
        </div>
      </div>

      <div className="ap-kpi-grid">
        <div className="ap-stat5">
          <span className="ap-stat5-icon blue"><Users size={18} weight="duotone" /></span>
          <div>
            <small>Tổng khách hàng</small>
            <strong>{customers.length}</strong>
            <span>Gom nhóm theo SĐT</span>
          </div>
        </div>
        <div className="ap-stat5">
          <span className="ap-stat5-icon mint"><CurrencyCircleDollar size={18} weight="duotone" /></span>
          <div>
            <small>Tổng chi tiêu tích lũy</small>
            <strong>{money(totalSpentAll)}</strong>
            <span>Trung bình {money(customers.length ? Math.round(totalSpentAll / customers.length) : 0)}/khách</span>
          </div>
        </div>
        <div className="ap-stat5">
          <span className="ap-stat5-icon amber"><Crown size={18} weight="duotone" /></span>
          <div>
            <small>Khách VIP / Chi tiêu cao</small>
            <strong>{vipCount}</strong>
            <span>Từ 1.500.000đ hoặc hạng cao</span>
          </div>
        </div>
        <div className="ap-stat5">
          <span className="ap-stat5-icon rose"><ShieldWarning size={18} weight="duotone" /></span>
          <div>
            <small>Cảnh báo rủi ro COD</small>
            <strong>{highRiskCount}</strong>
            <span>{mediumRiskCount} khách cần lưu ý</span>
          </div>
        </div>
      </div>

      <div className="ap-panel">
        <div className="ap-underline-tabs">
          <button type="button" className={custTab === 'all' ? 'active' : ''} onClick={() => { setCustTab('all'); setCustPage(1); }}>Tất cả ({customers.length})</button>
          <button type="button" className={custTab === 'low' ? 'active' : ''} onClick={() => { setCustTab('low'); setCustPage(1); }}>Uy tín ({lowRiskCount})</button>
          <button type="button" className={custTab === 'medium' ? 'active' : ''} onClick={() => { setCustTab('medium'); setCustPage(1); }}>Cần lưu ý ({mediumRiskCount})</button>
          <button type="button" className={custTab === 'high' ? 'active' : ''} onClick={() => { setCustTab('high'); setCustPage(1); }}>Rủi ro cao ({highRiskCount})</button>
          <button type="button" className={custTab === 'vip' ? 'active' : ''} onClick={() => { setCustTab('vip'); setCustPage(1); }}>Khách VIP ({vipCount})</button>
        </div>

        <div className="ap-toolbar" style={{ marginTop: 14 }}>
          <div className="ap-search-wrap" style={{ flex: 1 }}>
            <MagnifyingGlass size={16} />
            <input className="ap-input" placeholder="Tìm tên khách hàng hoặc số điện thoại…" value={q} onChange={e => { setQ(e.target.value); setCustPage(1); }} />
          </div>
          <select className="ap-select" value={custSort} onChange={e => setCustSort(e.target.value as typeof custSort)}>
            <option value="spent">Sắp xếp: Chi tiêu cao nhất</option>
            <option value="orders">Sắp xếp: Nhiều đơn nhất</option>
            <option value="recent">Sắp xếp: Đặt gần nhất</option>
            <option value="cancel">Sắp xếp: Tỉ lệ hủy cao</option>
          </select>
        </div>

        <div className="ap-table-wrap">
          {!pageRows.length ? (
            <div className="ap-empty-box">
              <Users size={40} weight="duotone" />
              <strong>Chưa có dữ liệu khách hàng</strong>
              <p>Hồ sơ khách hàng sẽ được tự động tổng hợp khi cửa hàng phát sinh đơn đặt hàng.</p>
            </div>
          ) : (
            <table className="ap-table">
              <thead>
                <tr>
                  <th>Khách hàng</th>
                  <th>Hạng & Điểm</th>
                  <th>Tổng chi tiêu</th>
                  <th>Đơn / Hủy</th>
                  <th>Đơn gần nhất</th>
                  <th>Rủi ro COD</th>
                  <th>Ghi chú CSKH</th>
                  <th>Thao tác</th>
                </tr>
              </thead>
              <tbody>
                {pageRows.map(c => {
                  const rBadge = riskBadge(c.riskLevel);
                  return (
                    <tr key={c.rawPhoneHash}>
                      <td>
                        <strong>{c.name}</strong>
                        <div><small>{c.phone} · {c.areas.join(', ') || 'Chưa rõ khu vực'}</small></div>
                      </td>
                      <td>
                        <span className="ap-badge blue">{c.tier}</span>
                        <div><small>{c.points} điểm</small></div>
                      </td>
                      <td><strong>{money(c.totalSpent)}</strong></td>
                      <td>{c.orderCount} đơn ({c.cancelRate}% hủy)</td>
                      <td><small>{c.lastOrderAt ? new Date(c.lastOrderAt).toLocaleDateString('vi-VN') : '—'}</small></td>
                      <td><span className={`ap-badge ${rBadge.cls}`}>{rBadge.label}</span></td>
                      <td><small>{c.note || c.tags.join(', ') || '—'}</small></td>
                      <td>
                        <button
                          type="button"
                          className="ap-btn sm"
                          onClick={() => {
                            setDetailCustomer(c);
                            setNoteForm({ tags: c.tags.join(', '), note: c.note, riskOverride: '' });
                          }}
                        >
                          <NotePencil size={14} /> Chi tiết
                        </button>
                      </td>
                    </tr>
                  );
                })}
              </tbody>
            </table>
          )}
        </div>

        <PaginationBar page={custPage} total={filteredCustomers.length} label="khách hàng" onChange={setCustPage} />
      </div>

      {detailCustomer && (
        <Modal title={`Hồ sơ khách hàng · ${detailCustomer.name}`} onClose={() => setDetailCustomer(null)}>
          <div style={{ display: 'flex', flexDirection: 'column', gap: 14 }}>
            <div className="ap-mini-stats" style={{ display: 'grid', gridTemplateColumns: 'repeat(3, 1fr)', gap: 8 }}>
              <div className="ap-panel" style={{ padding: 10 }}>
                <small style={{ color: '#6b7280' }}>Chi tiêu</small>
                <div style={{ fontWeight: 700 }}>{money(detailCustomer.totalSpent)}</div>
              </div>
              <div className="ap-panel" style={{ padding: 10 }}>
                <small style={{ color: '#6b7280' }}>Đơn hoàn tất / Hủy</small>
                <div style={{ fontWeight: 700 }}>{detailCustomer.completedCount} / {detailCustomer.cancelledCount}</div>
              </div>
              <div className="ap-panel" style={{ padding: 10 }}>
                <small style={{ color: '#6b7280' }}>Hạng & Điểm</small>
                <div style={{ fontWeight: 700 }}>{detailCustomer.tier} · {detailCustomer.points}đ</div>
              </div>
            </div>

            {detailCustomer.latestAddress && (
              <div style={{ fontSize: 13, color: '#374151' }}>
                <strong>Địa chỉ gần nhất:</strong> {detailCustomer.latestAddress}
              </div>
            )}

            {detailCustomer.recentOrders?.length > 0 && (
              <div>
                <div style={{ fontSize: 12.5, fontWeight: 700, marginBottom: 6 }}>Đơn hàng gần đây</div>
                <div className="ap-table-wrap">
                  <table className="ap-table">
                    <thead><tr><th>Mã đơn</th><th>Giá trị</th><th>Trạng thái</th><th>Ngày đặt</th></tr></thead>
                    <tbody>
                      {detailCustomer.recentOrders.map(o => (
                        <tr key={o.id}>
                          <td><strong>{o.id}</strong></td>
                          <td>{money(o.total)}</td>
                          <td><span className="ap-badge neutral">{o.status}</span></td>
                          <td><small>{new Date(o.createdAt).toLocaleDateString('vi-VN')}</small></td>
                        </tr>
                      ))}
                    </tbody>
                  </table>
                </div>
              </div>
            )}

            {can(role, 'customers.write') && (
              <form onSubmit={saveNote} style={{ display: 'flex', flexDirection: 'column', gap: 10 }}>
                <div className="ap-field">
                  <label htmlFor="cust-tags">Nhãn phân nhóm (cách dấu phẩy)</label>
                  <input id="cust-tags" className="ap-input" value={noteForm.tags} onChange={e => setNoteForm({ ...noteForm, tags: e.target.value })} placeholder="Khách quen, Ưa giao sáng" />
                </div>
                <div className="ap-field">
                  <label htmlFor="cust-risk">Đánh dấu mức rủi ro thủ công</label>
                  <select id="cust-risk" className="ap-select" value={noteForm.riskOverride} onChange={e => setNoteForm({ ...noteForm, riskOverride: e.target.value })}>
                    <option value="">Tự động theo lịch sử</option>
                    <option value="low">Uy tín (Low)</option>
                    <option value="medium">Cần lưu ý (Medium)</option>
                    <option value="high">Rủi ro cao (High)</option>
                  </select>
                </div>
                <div className="ap-field">
                  <label htmlFor="cust-note">Ghi chú nội bộ CSKH</label>
                  <textarea id="cust-note" className="ap-textarea" rows={3} value={noteForm.note} onChange={e => setNoteForm({ ...noteForm, note: e.target.value })} />
                </div>
                <button type="submit" className="ap-btn primary">Lưu hồ sơ</button>
              </form>
            )}
          </div>
        </Modal>
      )}
    </>
  );
}
