import { useCallback, useEffect, useState, type FormEvent } from 'react';
import { MagnifyingGlass, Plus } from '@phosphor-icons/react';
import { Modal, money } from '../components';
import { adminApi, can } from './adminApi';
import type { AdminRole, CustomerCrm, LoyaltyConfig, ProductReview, SupportTicket } from './types';

interface Props {
  token: string;
  role: AdminRole;
  mode: 'customers' | 'tickets' | 'reviews' | 'loyalty';
  onNotify: (msg: string, isErr?: boolean) => void;
}

export function CustomersSection({ token, role, mode, onNotify }: Props) {
  const [customers, setCustomers] = useState<CustomerCrm[]>([]);
  const [q, setQ] = useState('');
  const [risk, setRisk] = useState('all');
  const [editCustomer, setEditCustomer] = useState<CustomerCrm | null>(null);
  const [noteForm, setNoteForm] = useState({ tags: '', note: '', riskOverride: '' });

  const [tickets, setTickets] = useState<SupportTicket[]>([]);
  const [tktModal, setTktModal] = useState(false);
  const [tktForm, setTktForm] = useState({ orderId: '', customerPhone: '', customerName: '', category: 'quality', priority: 'normal', subject: '', description: '' });
  const [editTkt, setEditTkt] = useState<SupportTicket | null>(null);

  const [reviews, setReviews] = useState<ProductReview[]>([]);
  const [replyText, setReplyText] = useState('');
  const [replyTarget, setReplyTarget] = useState<ProductReview | null>(null);

  const [loyaltyCfg, setLoyaltyCfg] = useState<LoyaltyConfig | null>(null);
  const [ledger, setLedger] = useState<{ id: number; phone: string; points_delta: number; reason: string; actor: string; created_at: string }[]>([]);
  const [ptsForm, setPtsForm] = useState({ phone: '', pointsDelta: 50, reason: '' });

  const load = useCallback(async () => {
    try {
      if (mode === 'customers') setCustomers(await adminApi.customers(token, q, risk));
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
  }, [token, mode, q, risk, onNotify]);

  useEffect(() => { load(); }, [load]);

  async function saveNote(e: FormEvent) {
    e.preventDefault();
    if (!editCustomer) return;
    try {
      await adminApi.saveCustomerNote(token, editCustomer.rawPhoneHash, {
        tags: noteForm.tags.split(',').map(v => v.trim()).filter(Boolean),
        note: noteForm.note,
        riskOverride: noteForm.riskOverride,
      });
      onNotify('Đã lưu ghi chú hồ sơ khách hàng.');
      setEditCustomer(null);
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

  if (mode === 'tickets') {
    return (
      <div className="ap-panel">
        <div className="ap-panel-head">
          <div><h2>Chăm sóc khách hàng & Khiếu nại (Tickets)</h2><p>Tiếp nhận sự cố giao thiếu, chất lượng đồ tươi và theo dõi hướng xử lý.</p></div>
          {can(role, 'tickets.write') && <button className="ap-btn primary sm" onClick={() => setTktModal(true)}><Plus size={15} /> Tạo phiếu hỗ trợ</button>}
        </div>
        <div className="ap-table-wrap">
          <table className="ap-table">
            <thead><tr><th>Mã</th><th>Tiêu đề</th><th>Đơn / Khách</th><th>Ưu tiên</th><th>Trạng thái</th><th>Phụ trách</th><th>Thao tác</th></tr></thead>
            <tbody>
              {!tickets.length ? <tr><td colSpan={7}>Chưa có phiếu hỗ trợ nào.</td></tr> : tickets.map(t => (
                <tr key={t.id}>
                  <td><strong>{t.id}</strong></td>
                  <td><strong>{t.subject}</strong><div><small>{t.description}</small></div></td>
                  <td>{t.order_id || '—'} · {t.customer_name} {t.customer_phone}</td>
                  <td><span className={`ap-badge ${t.priority === 'urgent' || t.priority === 'high' ? 'red' : 'neutral'}`}>{t.priority}</span></td>
                  <td><span className={`ap-badge ${t.status === 'resolved' || t.status === 'closed' ? 'green' : t.status === 'in_progress' ? 'blue' : 'amber'}`}>{t.status}</span></td>
                  <td><small>{t.assignee}</small></td>
                  <td>{can(role, 'tickets.write') && <button className="ap-btn sm" onClick={() => setEditTkt(t)}>Xử lý</button>}</td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
        {tktModal && (
          <Modal title="Tạo phiếu hỗ trợ khách hàng" onClose={() => setTktModal(false)}>
            <form onSubmit={createTicket} className="ap-form-grid">
              <label className="ap-field">Mã đơn (nếu có)<input className="ap-input" value={tktForm.orderId} onChange={e => setTktForm({ ...tktForm, orderId: e.target.value })} /></label>
              <label className="ap-field">SĐT khách<input className="ap-input" value={tktForm.customerPhone} onChange={e => setTktForm({ ...tktForm, customerPhone: e.target.value })} /></label>
              <label className="ap-field">Phân loại<select className="ap-select" value={tktForm.category} onChange={e => setTktForm({ ...tktForm, category: e.target.value })}><option value="quality">Chất lượng đồ tươi</option><option value="delivery">Giao hàng / Trễ giờ</option><option value="missing_item">Thiếu / sai món</option><option value="payment">Tiền COD</option></select></label>
              <label className="ap-field">Mức độ<select className="ap-select" value={tktForm.priority} onChange={e => setTktForm({ ...tktForm, priority: e.target.value })}><option value="normal">Bình thường</option><option value="high">Cao</option><option value="urgent">Khẩn cấp</option></select></label>
              <label className="ap-field wide">Tiêu đề<input className="ap-input" required minLength={3} value={tktForm.subject} onChange={e => setTktForm({ ...tktForm, subject: e.target.value })} /></label>
              <label className="ap-field wide">Mô tả<textarea className="ap-textarea" rows={3} value={tktForm.description} onChange={e => setTktForm({ ...tktForm, description: e.target.value })} /></label>
              <button className="ap-btn primary ap-field wide">Tạo phiếu</button>
            </form>
          </Modal>
        )}
        {editTkt && (
          <Modal title={`Xử lý ${editTkt.id}`} onClose={() => setEditTkt(null)}>
            <form onSubmit={updateTicket} style={{ display: 'flex', flexDirection: 'column', gap: 10 }}>
              <label className="ap-field">Trạng thái
                <select className="ap-select" value={editTkt.status} onChange={e => setEditTkt({ ...editTkt, status: e.target.value as SupportTicket['status'] })}>
                  <option value="open">Mới tiếp nhận</option><option value="in_progress">Đang xử lý</option><option value="resolved">Đã giải quyết</option><option value="closed">Đóng phiếu</option>
                </select>
              </label>
              <label className="ap-field">Hướng xử lý / Kết quả<textarea className="ap-textarea" rows={3} value={editTkt.resolution} onChange={e => setEditTkt({ ...editTkt, resolution: e.target.value })} /></label>
              <button className="ap-btn primary">Lưu cập nhật</button>
            </form>
          </Modal>
        )}
      </div>
    );
  }

  if (mode === 'reviews') {
    return (
      <div className="ap-panel">
        <div className="ap-panel-head"><div><h2>Kiểm duyệt Đánh giá sản phẩm</h2><p>Duyệt hiển thị, ẩn nội dung không phù hợp và phản hồi khách hàng.</p></div></div>
        <div className="ap-table-wrap">
          <table className="ap-table">
            <thead><tr><th>Sản phẩm</th><th>Khách hàng</th><th>Sao</th><th>Nội dung & Phản hồi</th><th>Trạng thái</th><th>Thao tác</th></tr></thead>
            <tbody>
              {!reviews.length ? <tr><td colSpan={6}>Chưa có đánh giá sản phẩm nào.</td></tr> : reviews.map(r => (
                <tr key={r.id}>
                  <td><code>{r.product_id}</code></td><td>{r.customer_name}</td><td><strong>{r.rating}/5 ★</strong></td>
                  <td>{r.comment}{r.reply && <div style={{ fontSize: 12, color: 'var(--brand-primary)', marginTop: 4 }}>Phản hồi: {r.reply}</div>}</td>
                  <td><span className={`ap-badge ${r.status === 'approved' ? 'green' : 'neutral'}`}>{r.status === 'approved' ? 'Hiển thị' : 'Đã ẩn'}</span></td>
                  <td>
                    <div className="ap-toolbar">
                      <button className="ap-btn sm" onClick={() => { setReplyTarget(r); setReplyText(r.reply || ''); }}>Trả lời</button>
                      <button className="ap-btn sm" onClick={async () => { await adminApi.moderateReview(token, r.id, { status: r.status === 'approved' ? 'hidden' : 'approved' }); load(); }}>
                        {r.status === 'approved' ? 'Ẩn' : 'Hiện'}
                      </button>
                    </div>
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
        {replyTarget && (
          <Modal title="Phản hồi đánh giá" onClose={() => setReplyTarget(null)}>
            <form onSubmit={async e => { e.preventDefault(); await adminApi.moderateReview(token, replyTarget.id, { reply: replyText }); onNotify('Đã lưu phản hồi.'); setReplyTarget(null); load(); }} style={{ display: 'flex', flexDirection: 'column', gap: 10 }}>
              <textarea className="ap-textarea" rows={3} required value={replyText} onChange={e => setReplyText(e.target.value)} placeholder="Cảm ơn anh/chị đã tin dùng sản phẩm của KONNI MART…" />
              <button className="ap-btn primary">Gửi phản hồi</button>
            </form>
          </Modal>
        )}
      </div>
    );
  }

  if (mode === 'loyalty') {
    return (
      <div className="ap-grid-equal">
        <div className="ap-panel">
          <div className="ap-panel-head"><div><h3>Cấu hình Thành viên & Tích điểm</h3><p>Quy đổi điểm từ đơn hàng hoàn tất.</p></div></div>
          {loyaltyCfg && (
            <form onSubmit={async e => { e.preventDefault(); await adminApi.saveLoyaltyConfig(token, loyaltyCfg); onNotify('Đã lưu quy tắc tích điểm.'); }} style={{ display: 'flex', flexDirection: 'column', gap: 10 }}>
              <label style={{ display: 'flex', gap: 8, alignItems: 'center', fontSize: 13 }}><input type="checkbox" checked={loyaltyCfg.enabled} onChange={e => setLoyaltyCfg({ ...loyaltyCfg, enabled: e.target.checked })} /> Kích hoạt tích điểm thành viên</label>
              <label className="ap-field">Mức chi tiêu được 1 điểm (đ)<input className="ap-input" type="number" min={1000} value={loyaltyCfg.earnPerAmount} onChange={e => setLoyaltyCfg({ ...loyaltyCfg, earnPerAmount: Number(e.target.value) })} /></label>
              <label className="ap-field">Giá trị quy đổi 1 điểm (đ)<input className="ap-input" type="number" min={1} value={loyaltyCfg.pointValue} onChange={e => setLoyaltyCfg({ ...loyaltyCfg, pointValue: Number(e.target.value) })} /></label>
              <div className="ap-table-wrap">
                <table className="ap-table">
                  <thead><tr><th>Hạng</th><th>Chi tiêu tối thiểu</th><th>Hệ số điểm</th></tr></thead>
                  <tbody>{loyaltyCfg.tiers.map(t => <tr key={t.id}><td><strong>{t.name}</strong></td><td>{money(t.minSpend)}</td><td>×{t.bonusRate}</td></tr>)}</tbody>
                </table>
              </div>
              {can(role, 'loyalty.write') && <button className="ap-btn primary">Lưu cấu hình thành viên</button>}
            </form>
          )}
        </div>
        <div className="ap-panel">
          <div className="ap-panel-head"><div><h3>Điều chỉnh điểm thủ công & Lịch sử</h3><p>Cộng bù điểm khi khách gặp sự cố hoặc tặng thưởng.</p></div></div>
          {can(role, 'loyalty.write') && (
            <form onSubmit={async e => { e.preventDefault(); await adminApi.adjustPoints(token, ptsForm); onNotify('Đã cập nhật điểm thành viên.'); setPtsForm({ phone: '', pointsDelta: 50, reason: '' }); load(); }} className="ap-form-grid">
              <label className="ap-field">SĐT khách<input className="ap-input" required value={ptsForm.phone} onChange={e => setPtsForm({ ...ptsForm, phone: e.target.value })} /></label>
              <label className="ap-field">Số điểm (+/-)<input className="ap-input" type="number" required value={ptsForm.pointsDelta} onChange={e => setPtsForm({ ...ptsForm, pointsDelta: Number(e.target.value) })} /></label>
              <label className="ap-field wide">Lý do<input className="ap-input" required value={ptsForm.reason} onChange={e => setPtsForm({ ...ptsForm, reason: e.target.value })} /></label>
              <button className="ap-btn primary ap-field wide">Ghi nhận điểm</button>
            </form>
          )}
          <div className="ap-table-wrap">
            <table className="ap-table">
              <thead><tr><th>SĐT</th><th>Điểm</th><th>Lý do</th><th>Người thực hiện</th></tr></thead>
              <tbody>{!ledger.length ? <tr><td colSpan={4}>Chưa có giao dịch điều chỉnh điểm.</td></tr> : ledger.map(l => <tr key={l.id}><td>{l.phone}</td><td><strong>{l.points_delta > 0 ? `+${l.points_delta}` : l.points_delta}</strong></td><td>{l.reason}</td><td><small>{l.actor}</small></td></tr>)}</tbody>
            </table>
          </div>
        </div>
      </div>
    );
  }

  return (
    <div className="ap-panel">
      <div className="ap-panel-head">
        <div><h2>Hồ sơ Khách hàng (Gom theo SĐT)</h2><p>Tổng hợp chi tiêu, phân hạng, tỉ lệ hủy và cảnh báo rủi ro đơn COD.</p></div>
      </div>
      <div className="ap-toolbar">
        <div className="ap-search-wrap"><MagnifyingGlass size={16} /><input className="ap-input" placeholder="Tìm tên hoặc số điện thoại…" value={q} onChange={e => setQ(e.target.value)} /></div>
        <select className="ap-select" value={risk} onChange={e => setRisk(e.target.value)}>
          <option value="all">Mọi mức độ rủi ro</option><option value="high">Rủi ro cao (hủy/lỗi nhiều)</option><option value="medium">Cần lưu ý</option><option value="low">Uy tín</option>
        </select>
      </div>
      <div className="ap-table-wrap">
        <table className="ap-table">
          <thead><tr><th>Khách hàng</th><th>Hạng & Điểm</th><th>Tổng chi tiêu</th><th>Đơn / Hủy</th><th>Rủi ro COD</th><th>Ghi chú CSKH</th><th></th></tr></thead>
          <tbody>
            {!customers.length ? <tr><td colSpan={7}>Chưa có dữ liệu khách hàng.</td></tr> : customers.map(c => (
              <tr key={c.rawPhoneHash}>
                <td><strong>{c.name}</strong><div><small>{c.phone} · {c.areas.join(', ') || 'Chưa rõ khu vực'}</small></div></td>
                <td><span className="ap-badge blue">{c.tier}</span><div><small>{c.points} điểm</small></div></td>
                <td><strong>{money(c.totalSpent)}</strong></td>
                <td>{c.orderCount} đơn ({c.cancelRate}% hủy)</td>
                <td><span className={`ap-badge ${c.riskLevel === 'high' ? 'red' : c.riskLevel === 'medium' ? 'amber' : 'green'}`}>{c.riskLevel === 'high' ? 'Rủi ro cao' : c.riskLevel === 'medium' ? 'Lưu ý' : 'Uy tín'}</span></td>
                <td><small>{c.note || c.tags.join(', ') || '—'}</small></td>
                <td>{can(role, 'customers.write') && <button className="ap-btn sm" onClick={() => { setEditCustomer(c); setNoteForm({ tags: c.tags.join(', '), note: c.note, riskOverride: '' }); }}>Ghi chú</button>}</td>
              </tr>
            ))}
          </tbody>
        </table>
      </div>
      {editCustomer && (
        <Modal title={`Hồ sơ: ${editCustomer.name}`} onClose={() => setEditCustomer(null)}>
          <form onSubmit={saveNote} style={{ display: 'flex', flexDirection: 'column', gap: 10 }}>
            <label className="ap-field">Nhãn phân nhóm (cách dấu phẩy)<input className="ap-input" value={noteForm.tags} onChange={e => setNoteForm({ ...noteForm, tags: e.target.value })} placeholder="Khách quen, Ưa giao sáng" /></label>
            <label className="ap-field">Đánh dấu mức rủi ro thủ công
              <select className="ap-select" value={noteForm.riskOverride} onChange={e => setNoteForm({ ...noteForm, riskOverride: e.target.value })}>
                <option value="">Tự động theo lịch sử</option><option value="low">Uy tín (Low)</option><option value="medium">Cần lưu ý (Medium)</option><option value="high">Rủi ro cao (High)</option>
              </select>
            </label>
            <label className="ap-field">Ghi chú nội bộ CSKH<textarea className="ap-textarea" rows={3} value={noteForm.note} onChange={e => setNoteForm({ ...noteForm, note: e.target.value })} /></label>
            <button className="ap-btn primary">Lưu hồ sơ</button>
          </form>
        </Modal>
      )}
    </div>
  );
}
