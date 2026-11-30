import { useCallback, useEffect, useState, type FormEvent } from 'react';
import { Plus } from '@phosphor-icons/react';
import { Modal, money } from '../components';
import { adminApi, can } from './adminApi';
import type { AdminProduct, AdminRole, PromoSimResult, PromotionAdmin, StoreSettingsAll, ZaloMessageLog } from './types';

interface Props {
  token: string;
  role: AdminRole;
  mode: 'promotions' | 'simulator' | 'cms' | 'settings';
  onNotify: (msg: string, isErr?: boolean) => void;
  onSettingsUpdated: () => void;
}

export function GrowthCmsSection({ token, role, mode, onNotify, onSettingsUpdated }: Props) {
  const [promos, setPromos] = useState<PromotionAdmin[]>([]);
  const [products, setProducts] = useState<AdminProduct[]>([]);
  const [settings, setSettings] = useState<StoreSettingsAll | null>(null);
  const [zaloLogs, setZaloLogs] = useState<ZaloMessageLog[]>([]);

  const [editPromo, setEditPromo] = useState<PromotionAdmin | null>(null);
  const [simItems, setSimItems] = useState<{ productId: string; quantity: number }[]>([]);
  const [simCoupon, setSimCoupon] = useState('VUON10');
  const [simResult, setSimResult] = useState<PromoSimResult | null>(null);

  const [areasText, setAreasText] = useState('');

  const load = useCallback(async () => {
    try {
      const [prList, cat, st] = await Promise.all([adminApi.promotions(token), adminApi.catalog(), adminApi.settings(token)]);
      setPromos(prList);
      setProducts(cat.products as AdminProduct[]);
      setSettings(st);
      setAreasText((st.store.deliveryAreas || []).join(' | '));
      if (!simItems.length && cat.products.length) {
        setSimItems([{ productId: cat.products[0].id, quantity: 3 }]);
      }
      if (mode === 'settings') setZaloLogs(await adminApi.zaloLogs(token));
    } catch (e) {
      onNotify((e as Error).message, true);
    }
  }, [token, mode, onNotify, simItems.length]);

  useEffect(() => { load(); }, [load]);

  async function savePromo(e: FormEvent) {
    e.preventDefault();
    if (!editPromo) return;
    try {
      await adminApi.savePromotion(token, editPromo);
      onNotify(`Đã lưu mã ưu đãi ${editPromo.code}.`);
      setEditPromo(null);
      await load();
    } catch (err) {
      onNotify((err as Error).message, true);
    }
  }

  async function runSimulate(e: FormEvent) {
    e.preventDefault();
    try {
      setSimResult(await adminApi.simulatePromo(token, simItems, simCoupon));
    } catch (err) {
      setSimResult(null);
      onNotify((err as Error).message, true);
    }
  }

  async function saveCms(e: FormEvent) {
    e.preventDefault();
    if (!settings) return;
    try {
      await adminApi.saveSetting(token, 'cms', settings.cms);
      onNotify('Đã xuất bản nội dung Mini App lên API cửa hàng.');
      onSettingsUpdated();
    } catch (err) {
      onNotify((err as Error).message, true);
    }
  }

  async function saveStoreConfig(e: FormEvent) {
    e.preventDefault();
    if (!settings) return;
    try {
      const deliveryAreas = areasText.split('|').map(v => v.trim()).filter(Boolean);
      const nextStore = { ...settings.store, deliveryAreas };
      await adminApi.saveSetting(token, 'store', nextStore);
      await adminApi.saveSetting(token, 'zalo_templates', settings.zalo_templates);
      onNotify('Đã lưu cấu hình giao hàng, SLA & mẫu tin Zalo.');
      onSettingsUpdated();
    } catch (err) {
      onNotify((err as Error).message, true);
    }
  }

  if (mode === 'simulator') {
    return (
      <div className="ap-grid-equal">
        <div className="ap-panel">
          <div className="ap-panel-head"><div><h3>Giả lập giỏ khuyến mãi (Simulator)</h3><p>Thử công thức tính giảm giá, phí ship và biên lãi gộp còn lại trước khi bật mã cho khách.</p></div></div>
          <form onSubmit={runSimulate} style={{ display: 'flex', flexDirection: 'column', gap: 10 }}>
            {simItems.map((line, idx) => (
              <div className="ap-toolbar" key={idx}>
                <select className="ap-select" style={{ flex: 1 }} value={line.productId} onChange={e => setSimItems(simItems.map((x, i) => i === idx ? { ...x, productId: e.target.value } : x))}>
                  {products.map(p => <option key={p.id} value={p.id}>{p.name} ({money(p.price)})</option>)}
                </select>
                <input className="ap-input" style={{ width: 80 }} type="number" min={1} max={99} value={line.quantity} onChange={e => setSimItems(simItems.map((x, i) => i === idx ? { ...x, quantity: Number(e.target.value) } : x))} />
              </div>
            ))}
            <button type="button" className="ap-btn sm" onClick={() => products[0] && setSimItems([...simItems, { productId: products[0].id, quantity: 1 }])}>+ Thêm dòng sản phẩm</button>
            <label className="ap-field">Mã ưu đãi thử nghiệm<input className="ap-input" value={simCoupon} onChange={e => setSimCoupon(e.target.value)} /></label>
            <button className="ap-btn primary">Chạy giả lập tính tiền</button>
          </form>
        </div>

        <div className="ap-panel">
          <div className="ap-panel-head"><div><h3>Kết quả tính toán từ máy chủ</h3><p>Áp dụng đúng logic `quote()` của Checkout.</p></div></div>
          {!simResult ? <p style={{ fontSize: 13, color: 'var(--text-secondary)' }}>Bấm "Chạy giả lập tính tiền" để xem chi tiết.</p> : (
            <div style={{ display: 'flex', flexDirection: 'column', gap: 8, fontSize: 14 }}>
              <div>Tạm tính giỏ hàng: <strong>{money(simResult.subtotal)}</strong></div>
              <div>Giảm giá ({simResult.coupon || 'không mã'}): <strong>−{money(simResult.discount)}</strong></div>
              <div>Phí giao hàng: <strong>{money(simResult.shipping)}</strong></div>
              <div>Tổng khách thanh toán: <strong style={{ color: 'var(--brand-primary)', fontSize: 18 }}>{money(simResult.total)}</strong></div>
              <hr style={{ border: 0, borderTop: '1px solid var(--border-color)' }} />
              <div>Giá vốn ước tính: <strong>{money(simResult.estimatedCost)}</strong></div>
              <div>Lãi gộp sau khuyến mãi: <span className={`ap-badge ${simResult.netMargin >= 0 ? 'green' : 'red'}`}>{money(simResult.netMargin)}</span></div>
            </div>
          )}
        </div>
      </div>
    );
  }

  if (mode === 'cms' && settings) {
    return (
      <div className="ap-panel">
        <div className="ap-panel-head"><div><h2>Nội dung Trang chủ & CMS Mini App</h2><p>Sắp xếp khối hiển thị, banner và sản phẩm nổi bật (đồng bộ qua `/api/catalog`).</p></div></div>
        <form onSubmit={saveCms} style={{ display: 'flex', flexDirection: 'column', gap: 14 }}>
          <div className="ap-form-grid">
            <label className="ap-field">Nhãn Hero<input className="ap-input" value={settings.cms.heroEyebrow} onChange={e => setSettings({ ...settings, cms: { ...settings.cms, heroEyebrow: e.target.value } })} /></label>
            <label className="ap-field">Tiêu đề Hero<input className="ap-input" value={settings.cms.heroTitle} onChange={e => setSettings({ ...settings, cms: { ...settings.cms, heroTitle: e.target.value } })} /></label>
            <label className="ap-field wide">Mô tả Hero<input className="ap-input" value={settings.cms.heroSubtitle} onChange={e => setSettings({ ...settings, cms: { ...settings.cms, heroSubtitle: e.target.value } })} /></label>
          </div>

          <div>
            <strong>Thứ tự các khối trên Mini App</strong>
            <div className="ap-queue-list" style={{ marginTop: 8 }}>
              {settings.cms.blocks.map((blk, idx) => (
                <div className="ap-queue-item" key={blk.id}>
                  <div><strong>{idx + 1}. {blk.label}</strong><small>{blk.visible ? 'Đang hiển thị' : 'Đang ẩn'}</small></div>
                  <div className="ap-toolbar">
                    <button type="button" className="ap-btn sm" disabled={idx === 0} onClick={() => {
                      const arr = [...settings.cms.blocks];
                      [arr[idx - 1], arr[idx]] = [arr[idx], arr[idx - 1]];
                      setSettings({ ...settings, cms: { ...settings.cms, blocks: arr.map((b, i) => ({ ...b, order: i + 1 })) } });
                    }}>↑</button>
                    <button type="button" className="ap-btn sm" onClick={() => {
                      const arr = settings.cms.blocks.map((b, i) => i === idx ? { ...b, visible: !b.visible } : b);
                      setSettings({ ...settings, cms: { ...settings.cms, blocks: arr } });
                    }}>{blk.visible ? 'Ẩn' : 'Hiện'}</button>
                  </div>
                </div>
              ))}
            </div>
          </div>

          {can(role, 'cms.write') && <button className="ap-btn primary">Lưu & Xuất bản nội dung Mini App</button>}
        </form>
      </div>
    );
  }

  if (mode === 'settings' && settings) {
    return (
      <div className="ap-grid-equal">
        <div className="ap-panel">
          <div className="ap-panel-head"><div><h3>Cấu hình Cửa hàng, Giao hàng & SLA</h3><p>Phí ship, ngưỡng freeship, khu vực phục vụ và khung giờ giao.</p></div></div>
          <form onSubmit={saveStoreConfig} className="ap-form-grid">
            <label className="ap-field">Tên cửa hàng<input className="ap-input" value={settings.store.storeName} onChange={e => setSettings({ ...settings, store: { ...settings.store, storeName: e.target.value } })} /></label>
            <label className="ap-field">Hotline hỗ trợ<input className="ap-input" value={settings.store.supportPhone} onChange={e => setSettings({ ...settings, store: { ...settings.store, supportPhone: e.target.value } })} /></label>
            <label className="ap-field">Phí giao hàng (đ)<input className="ap-input" type="number" min={0} value={settings.store.shippingFee} onChange={e => setSettings({ ...settings, store: { ...settings.store, shippingFee: Number(e.target.value) } })} /></label>
            <label className="ap-field">Ngưỡng miễn phí ship (đ)<input className="ap-input" type="number" min={0} value={settings.store.freeShipThreshold} onChange={e => setSettings({ ...settings, store: { ...settings.store, freeShipThreshold: Number(e.target.value) } })} /></label>
            <label className="ap-field">SLA xác nhận đơn (phút)<input className="ap-input" type="number" min={1} value={settings.store.slaPendingMinutes} onChange={e => setSettings({ ...settings, store: { ...settings.store, slaPendingMinutes: Number(e.target.value) } })} /></label>
            <label className="ap-field">Ngưỡng lệch kho cần duyệt (SL)<input className="ap-input" type="number" min={1} value={settings.store.approvalStockDelta} onChange={e => setSettings({ ...settings, store: { ...settings.store, approvalStockDelta: Number(e.target.value) } })} /></label>
            <label className="ap-field wide">Khu vực giao hàng (phân cách bởi `|`, bỏ trống nếu giao toàn khu vực)<input className="ap-input" value={areasText} onChange={e => setAreasText(e.target.value)} placeholder="Quận 1 | Quận 3 | Bình Thạnh" /></label>
            {can(role, 'cms.write') && <button className="ap-btn primary ap-field wide">Lưu cấu hình cửa hàng & Mẫu Zalo</button>}
          </form>
        </div>

        <div className="ap-panel">
          <div className="ap-panel-head"><div><h3>Mẫu tin nhắn Zalo OA / ZNS & Nhật ký gửi</h3><p>Tùy chỉnh nội dung thông báo gửi tự động khi chuyển trạng thái đơn.</p></div></div>
          <div style={{ display: 'flex', flexDirection: 'column', gap: 10 }}>
            {settings.zalo_templates.map((tpl, idx) => (
              <label className="ap-field" key={tpl.key}>
                {tpl.name} (<code>{tpl.key}</code>)
                <textarea className="ap-textarea" rows={2} value={tpl.template} onChange={e => {
                  const arr = settings.zalo_templates.map((t, i) => i === idx ? { ...t, template: e.target.value } : t);
                  setSettings({ ...settings, zalo_templates: arr });
                }} />
              </label>
            ))}
          </div>
          <div className="ap-table-wrap">
            <table className="ap-table">
              <thead><tr><th>Đơn</th><th>Mẫu</th><th>Nội dung đã xuất</th></tr></thead>
              <tbody>{!zaloLogs.length ? <tr><td colSpan={3}>Chưa có tin nhắn Zalo nào được xuất.</td></tr> : zaloLogs.slice(0, 6).map(l => <tr key={l.id}><td>{l.order_id}</td><td><code>{l.template_key}</code></td><td><small>{l.content}</small></td></tr>)}</tbody>
            </table>
          </div>
        </div>
      </div>
    );
  }

  return (
    <div className="ap-panel">
      <div className="ap-panel-head">
        <div><h2>Chương trình Ưu đãi & Mã giảm giá</h2><p>Hỗ trợ giảm %, giảm tiền cố định, miễn phí ship, giới hạn lượt toàn shop & theo SĐT.</p></div>
        {can(role, 'promotions.write') && (
          <button className="ap-btn primary sm" onClick={() => setEditPromo({ code: '', title: '', type: 'percent', percent: 10, fixedAmount: 0, minimum: 150000, maximum: 50000, startsAt: '', expiresAt: '', maxUses: 0, maxPerPhone: 0, categoryIds: [], active: true })}>
            <Plus size={15} /> Tạo mã ưu đãi
          </button>
        )}
      </div>
      <div className="ap-table-wrap">
        <table className="ap-table">
          <thead><tr><th>Mã</th><th>Mô tả</th><th>Loại & Mức giảm</th><th>Điều kiện</th><th>Đã dùng</th><th>Trạng thái</th><th>Thao tác</th></tr></thead>
          <tbody>
            {promos.map(p => (
              <tr key={p.code}>
                <td><strong>{p.code}</strong></td>
                <td>{p.title}</td>
                <td>{p.type === 'freeship' ? 'Miễn phí ship' : p.type === 'fixed' ? `Giảm ${money(p.fixedAmount)}` : `Giảm ${p.percent}% (tối đa ${money(p.maximum)})`}</td>
                <td>Đơn từ {money(p.minimum)}{p.maxPerPhone > 0 ? ` · ${p.maxPerPhone} lượt/SĐT` : ''}</td>
                <td>{p.usedCount ?? 0}{p.maxUses > 0 ? ` / ${p.maxUses}` : ''}</td>
                <td><span className={`ap-badge ${p.active ? 'green' : 'neutral'}`}>{p.active ? 'Đang chạy' : 'Tắt'}</span></td>
                <td>
                  {can(role, 'promotions.write') && (
                    <div className="ap-toolbar">
                      <button className="ap-btn sm" onClick={() => setEditPromo(p)}>Sửa</button>
                      {p.code !== 'VUON10' && <button className="ap-btn sm danger" onClick={async () => { await adminApi.deletePromotion(token, p.code); onNotify(`Đã xóa mã ${p.code}`); load(); }}>Xóa</button>}
                    </div>
                  )}
                </td>
              </tr>
            ))}
          </tbody>
        </table>
      </div>
      {editPromo && (
        <Modal title="Thiết lập mã ưu đãi" onClose={() => setEditPromo(null)}>
          <form onSubmit={savePromo} className="ap-form-grid">
            <label className="ap-field">Mã Code<input className="ap-input" required pattern="[A-Za-z0-9_-]{3,30}" value={editPromo.code} onChange={e => setEditPromo({ ...editPromo, code: e.target.value.toUpperCase() })} /></label>
            <label className="ap-field">Hình thức<select className="ap-select" value={editPromo.type} onChange={e => setEditPromo({ ...editPromo, type: e.target.value as PromotionAdmin['type'] })}><option value="percent">Giảm %</option><option value="fixed">Giảm tiền cố định</option><option value="freeship">Miễn phí giao hàng</option></select></label>
            <label className="ap-field wide">Tiêu đề hiển thị<input className="ap-input" required value={editPromo.title} onChange={e => setEditPromo({ ...editPromo, title: e.target.value })} /></label>
            {editPromo.type === 'percent' && <label className="ap-field">% Giảm<input className="ap-input" type="number" min={1} max={90} value={editPromo.percent} onChange={e => setEditPromo({ ...editPromo, percent: Number(e.target.value) })} /></label>}
            {editPromo.type === 'fixed' && <label className="ap-field">Số tiền giảm (đ)<input className="ap-input" type="number" min={1000} value={editPromo.fixedAmount} onChange={e => setEditPromo({ ...editPromo, fixedAmount: Number(e.target.value) })} /></label>}
            <label className="ap-field">Đơn tối thiểu (đ)<input className="ap-input" type="number" min={0} value={editPromo.minimum} onChange={e => setEditPromo({ ...editPromo, minimum: Number(e.target.value) })} /></label>
            <label className="ap-field">Giảm tối đa (0 = không giới hạn)<input className="ap-input" type="number" min={0} value={editPromo.maximum} onChange={e => setEditPromo({ ...editPromo, maximum: Number(e.target.value) })} /></label>
            <label className="ap-field">Tổng lượt tối đa (0 = vô hạn)<input className="ap-input" type="number" min={0} value={editPromo.maxUses} onChange={e => setEditPromo({ ...editPromo, maxUses: Number(e.target.value) })} /></label>
            <label className="ap-field">Lượt / SĐT (0 = vô hạn)<input className="ap-input" type="number" min={0} value={editPromo.maxPerPhone} onChange={e => setEditPromo({ ...editPromo, maxPerPhone: Number(e.target.value) })} /></label>
            <label className="ap-field wide" style={{ flexDirection: 'row', alignItems: 'center' }}><input type="checkbox" checked={editPromo.active} onChange={e => setEditPromo({ ...editPromo, active: e.target.checked })} /> Kích hoạt mã ưu đãi</label>
            <button className="ap-btn primary ap-field wide">Lưu chương trình</button>
          </form>
        </Modal>
      )}
    </div>
  );
}
