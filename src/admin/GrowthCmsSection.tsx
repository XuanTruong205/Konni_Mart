import { useCallback, useEffect, useMemo, useState, type FormEvent } from 'react';
import {
  ArrowDown,
  ArrowUp,
  CaretLeft,
  CaretRight,
  Calculator,
  CheckCircle,
  ChatDots,
  CurrencyCircleDollar,
  DeviceMobile,
  Eye,
  EyeSlash,
  Globe,
  Image,
  MagnifyingGlass,
  PauseCircle,
  PencilSimple,
  Plus,
  Sparkle,
  Stack,
  Tag,
  Ticket,
  Trash,
  Truck,
} from '@phosphor-icons/react';
import { Modal, money } from '../components';
import { adminApi, can } from './adminApi';
import type {
  AdminCategory,
  AdminProduct,
  AdminRole,
  DeliveryV1SettingsResponse,
  PromoSimResult,
  PromotionAdmin,
  StoreSettingsAll,
  ZaloMessageLog,
} from './types';

function localIsoPlusHours(hours: number) {
  const d = new Date(Date.now() + hours * 3600000);
  const pad = (n: number) => String(n).padStart(2, '0');
  const vn = new Date(d.getTime() + 7 * 3600000);
  return `${vn.getUTCFullYear()}-${pad(vn.getUTCMonth() + 1)}-${pad(vn.getUTCDate())}T${pad(vn.getUTCHours())}:${pad(vn.getUTCMinutes())}:00+07:00`;
}

interface Props {
  token: string;
  role: AdminRole;
  mode: 'promotions' | 'simulator' | 'cms' | 'settings';
  onNotify: (msg: string, isErr?: boolean) => void;
  onSettingsUpdated: () => void;
}

const PAGE_SIZE = 10;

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

export function GrowthCmsSection({ token, role, mode, onNotify, onSettingsUpdated }: Props) {
  const [promos, setPromos] = useState<PromotionAdmin[]>([]);
  const [products, setProducts] = useState<AdminProduct[]>([]);
  const [categories, setCategories] = useState<AdminCategory[]>([]);
  const [settings, setSettings] = useState<StoreSettingsAll | null>(null);
  const [deliveryV1, setDeliveryV1] = useState<DeliveryV1SettingsResponse | null>(null);
  const [zaloLogs, setZaloLogs] = useState<ZaloMessageLog[]>([]);

  const [promoTab, setPromoTab] = useState<'all' | 'percent' | 'fixed' | 'freeship' | 'active'>('all');
  const [promoQ, setPromoQ] = useState('');
  const [promoStatus, setPromoStatus] = useState<'all' | 'active' | 'inactive'>('all');
  const [promoPage, setPromoPage] = useState(1);
  const [editPromo, setEditPromo] = useState<PromotionAdmin | null>(null);

  const [simItems, setSimItems] = useState<{ productId: string; quantity: number }[]>([]);
  const [simCoupon, setSimCoupon] = useState('VUON10');
  const [simPhone, setSimPhone] = useState('');
  const [simPoints, setSimPoints] = useState(0);
  const [simResult, setSimResult] = useState<PromoSimResult | null>(null);

  const [areasText, setAreasText] = useState('');
  const [zaloQ, setZaloQ] = useState('');
  const [zaloPage, setZaloPage] = useState(1);

  const load = useCallback(async () => {
    try {
      const [prList, cat, st] = await Promise.all([adminApi.promotions(token), adminApi.catalog(), adminApi.settings(token)]);
      setPromos(prList);
      setProducts(cat.products as AdminProduct[]);
      setCategories(cat.categories as AdminCategory[]);
      setSettings(st);
      setAreasText((st.store.deliveryAreas || []).join(' | '));
      if (!simItems.length && cat.products.length) {
        setSimItems([{ productId: cat.products[0].id, quantity: 3 }]);
      }
      if (mode === 'settings') {
        const [logs, delCfg] = await Promise.all([
          adminApi.zaloLogs(token),
          can(role, 'cms.write') ? adminApi.deliverySettings(token).catch(() => null) : Promise.resolve(null),
        ]);
        setZaloLogs(logs);
        if (delCfg) setDeliveryV1(delCfg);
      }
    } catch (e) {
      onNotify((e as Error).message, true);
    }
  }, [token, role, mode, onNotify, simItems.length]);

  useEffect(() => {
    load();
  }, [load]);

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
      setSimResult(await adminApi.simulatePromo(token, simItems, simCoupon, simPhone.trim(), simPoints));
    } catch (err) {
      setSimResult(null);
      onNotify((err as Error).message, true);
    }
  }

  async function saveCms(e: FormEvent) {
    e.preventDefault();
    if (!settings) return;
    try {
      await adminApi.saveSetting(token, 'cms', settings.cms, settings.versions?.cms || '');
      onNotify('Đã xuất bản nội dung Mini App lên API cửa hàng.');
      await load();
      onSettingsUpdated();
    } catch (err) {
      if ((err as { status?: number }).status === 409) await load();
      onNotify((err as Error).message, true);
    }
  }

  async function saveStoreConfig(e: FormEvent) {
    e.preventDefault();
    if (!settings) return;
    try {
      const deliveryAreas = areasText.split('|').map(v => v.trim()).filter(Boolean);
      const nextStore = { ...settings.store, deliveryAreas };
      await adminApi.saveSetting(token, 'store', nextStore, settings.versions?.store || '');
      await adminApi.saveSetting(token, 'zalo_templates', settings.zalo_templates, settings.versions?.zalo_templates || '');
      onNotify('Đã lưu cấu hình giao hàng, SLA & mẫu tin Zalo.');
      await load();
      onSettingsUpdated();
    } catch (err) {
      if ((err as { status?: number }).status === 409) await load();
      onNotify((err as Error).message, true);
    }
  }

  async function saveDeliveryV1Config() {
    if (!deliveryV1) return;
    try {
      const saved = await adminApi.saveDeliverySettings(token, deliveryV1.revision, deliveryV1.settings);
      setDeliveryV1(saved);
      onNotify('Đã lưu cấu hình giao hàng V1 (vùng, địa chỉ & khung giờ).');
      onSettingsUpdated();
    } catch (err) {
      if ((err as { status?: number }).status === 409) {
        const fresh = await adminApi.deliverySettings(token).catch(() => null);
        if (fresh) setDeliveryV1(fresh);
      }
      onNotify((err as Error).message, true);
    }
  }

  const filteredPromos = useMemo(() => {
    const term = promoQ.trim().toLowerCase();
    return promos.filter(p => {
      if (promoTab === 'percent' && p.type !== 'percent') return false;
      if (promoTab === 'fixed' && p.type !== 'fixed') return false;
      if (promoTab === 'freeship' && p.type !== 'freeship') return false;
      if (promoTab === 'active' && !p.active) return false;
      if (promoStatus === 'active' && !p.active) return false;
      if (promoStatus === 'inactive' && p.active) return false;
      if (term) {
        const hay = `${p.code} ${p.title}`.toLowerCase();
        if (!hay.includes(term)) return false;
      }
      return true;
    });
  }, [promos, promoTab, promoStatus, promoQ]);

  const filteredZaloLogs = useMemo(() => {
    const term = zaloQ.trim().toLowerCase();
    if (!term) return zaloLogs;
    return zaloLogs.filter(l => `${l.order_id} ${l.template_key} ${l.content} ${l.phone}`.toLowerCase().includes(term));
  }, [zaloLogs, zaloQ]);

  if (mode === 'simulator') {
    return (
      <>
        <div className="ap-page-head">
          <div>
            <h2>Giả lập khuyến mãi</h2>
            <p>Thử công thức giảm giá, phí ship và biên lãi gộp còn lại trước khi phát hành mã cho khách.</p>
          </div>
        </div>

        <div className="ap-kpi-grid">
          <div className="ap-stat5">
            <span className="ap-stat5-icon blue"><Calculator size={18} weight="duotone" /></span>
            <div>
              <small>Tạm tính giỏ hàng</small>
              <strong>{simResult ? money(simResult.subtotal) : '—'}</strong>
              <span>{simItems.reduce((s, x) => s + x.quantity, 0)} sản phẩm đang chọn</span>
            </div>
          </div>
          <div className="ap-stat5">
            <span className="ap-stat5-icon amber"><Tag size={18} weight="duotone" /></span>
            <div>
              <small>Mức giảm áp dụng</small>
              <strong>{simResult ? `−${money(simResult.discount)}` : '—'}</strong>
              <span>Mã: {simResult?.coupon || simCoupon || 'Không áp mã'}</span>
            </div>
          </div>
          <div className="ap-stat5">
            <span className="ap-stat5-icon rose"><CurrencyCircleDollar size={18} weight="duotone" /></span>
            <div>
              <small>Tổng khách thanh toán</small>
              <strong>{simResult ? money(simResult.total) : '—'}</strong>
              <span>Phí ship: {simResult ? money(simResult.shipping) : '—'}</span>
            </div>
          </div>
          <div className="ap-stat5">
            <span className={`ap-stat5-icon ${!simResult ? 'neutral' : simResult.netMargin >= 0 ? 'mint' : 'rose'}`}>
              <CheckCircle size={18} weight="duotone" />
            </span>
            <div>
              <small>Lãi gộp sau khuyến mãi</small>
              <strong>{simResult ? money(simResult.netMargin) : '—'}</strong>
              <span>Giá vốn ước tính: {simResult ? money(simResult.estimatedCost) : '—'}</span>
            </div>
          </div>
        </div>

        <div className="ap-grid-equal">
          <div className="ap-panel">
            <div className="ap-panel-head">
              <div>
                <h3>Giỏ hàng & Mã thử nghiệm</h3>
                <p>Chọn danh sách sản phẩm và mã giảm giá muốn kiểm tra.</p>
              </div>
            </div>
            <form onSubmit={runSimulate} style={{ display: 'flex', flexDirection: 'column', gap: 12 }}>
              {simItems.map((line, idx) => (
                <div className="ap-toolbar" key={idx}>
                  <select
                    className="ap-select"
                    style={{ flex: 1 }}
                    value={line.productId}
                    onChange={e => setSimItems(simItems.map((x, i) => (i === idx ? { ...x, productId: e.target.value } : x)))}
                  >
                    {products.map(p => (
                      <option key={p.id} value={p.id}>{p.name} ({money(p.price)})</option>
                    ))}
                  </select>
                  <input
                    className="ap-input"
                    style={{ width: 84 }}
                    type="number"
                    min={1}
                    max={99}
                    value={line.quantity}
                    onChange={e => setSimItems(simItems.map((x, i) => (i === idx ? { ...x, quantity: Number(e.target.value) } : x)))}
                  />
                  {simItems.length > 1 && (
                    <button
                      type="button"
                      className="ap-btn sm danger"
                      aria-label="Xóa dòng"
                      onClick={() => setSimItems(simItems.filter((_, i) => i !== idx))}
                    >
                      <Trash size={14} />
                    </button>
                  )}
                </div>
              ))}
              <div className="ap-toolbar">
                <button
                  type="button"
                  className="ap-btn sm"
                  onClick={() => products[0] && setSimItems([...simItems, { productId: products[0].id, quantity: 1 }])}
                >
                  <Plus size={14} /> Thêm dòng sản phẩm
                </button>
              </div>

              <div className="ap-field">
                <label htmlFor="sim-coupon">Mã ưu đãi thử nghiệm</label>
                <input id="sim-coupon" className="ap-input" value={simCoupon} onChange={e => setSimCoupon(e.target.value.toUpperCase())} placeholder="VD: VUON10" />
              </div>

              <div className="ap-form-grid">
                <div className="ap-field">
                  <label htmlFor="sim-phone">SĐT khách (kiểm tra max/SĐT & điểm)</label>
                  <input id="sim-phone" className="ap-input" value={simPhone} onChange={e => setSimPhone(e.target.value)} placeholder="0912345678" />
                </div>
                <div className="ap-field">
                  <label htmlFor="sim-pts">Điểm đổi thử</label>
                  <input id="sim-pts" className="ap-input" type="number" min={0} value={simPoints} onChange={e => setSimPoints(Number(e.target.value) || 0)} />
                </div>
              </div>

              {promos.length > 0 && (
                <div style={{ display: 'flex', flexWrap: 'wrap', gap: 6 }}>
                  {promos.slice(0, 6).map(p => (
                    <button
                      key={p.code}
                      type="button"
                      className={`ap-btn sm ${simCoupon === p.code ? 'primary' : ''}`}
                      onClick={() => setSimCoupon(p.code)}
                    >
                      {p.code}
                    </button>
                  ))}
                </div>
              )}

              <button type="submit" className="ap-btn primary">
                <Calculator size={16} /> Chạy giả lập tính tiền
              </button>
            </form>
          </div>

          <div className="ap-panel">
            <div className="ap-panel-head">
              <div>
                <h3>Kết quả tính toán từ máy chủ</h3>
                <p>Áp dụng đúng logic <code>quote()</code> của Checkout Mini App.</p>
              </div>
            </div>
            {!simResult ? (
              <div className="ap-empty-box">
                <Calculator size={40} weight="duotone" />
                <strong>Chưa có kết quả giả lập</strong>
                <p>Bấm “Chạy giả lập tính tiền” ở khung bên trái để xem chi tiết chiết khấu và biên lãi.</p>
              </div>
            ) : (
              <div style={{ display: 'flex', flexDirection: 'column', gap: 12 }}>
                <div className="ap-table-wrap">
                  <table className="ap-table">
                    <thead><tr><th>Sản phẩm</th><th>SL</th><th>Đơn giá</th><th>Thành tiền</th></tr></thead>
                    <tbody>
                      {simResult.items.map(it => (
                        <tr key={it.productId}>
                          <td><strong>{it.name}</strong></td>
                          <td>×{it.quantity}</td>
                          <td>{money(it.price)}</td>
                          <td><strong>{money(it.total)}</strong></td>
                        </tr>
                      ))}
                    </tbody>
                  </table>
                </div>
                <div style={{ display: 'flex', flexDirection: 'column', gap: 8, fontSize: 13.5, padding: '12px 14px', borderRadius: 10, background: '#f9fafb', border: '1px solid #eceef2' }}>
                  <div style={{ display: 'flex', justifyContent: 'space-between' }}><span>Tạm tính giỏ hàng</span><strong>{money(simResult.subtotal)}</strong></div>
                  <div style={{ display: 'flex', justifyContent: 'space-between' }}><span>Giảm giá ({simResult.coupon || 'không mã'})</span><strong style={{ color: '#b4232c' }}>−{money(simResult.discount)}</strong></div>
                  {(simResult.pointsDiscount || 0) > 0 && (
                    <div style={{ display: 'flex', justifyContent: 'space-between' }}><span>Đổi {simResult.pointsRedeemed} điểm thành viên</span><strong style={{ color: '#b4232c' }}>−{money(simResult.pointsDiscount || 0)}</strong></div>
                  )}
                  <div style={{ display: 'flex', justifyContent: 'space-between' }}><span>Phí giao hàng</span><strong>{money(simResult.shipping)}</strong></div>
                  <div style={{ display: 'flex', justifyContent: 'space-between', borderTop: '1px solid #e5e7eb', paddingTop: 8, fontSize: 15 }}>
                    <strong>Tổng khách thanh toán</strong>
                    <strong style={{ color: '#c8102e' }}>{money(simResult.total)}</strong>
                  </div>
                  <div style={{ display: 'flex', justifyContent: 'space-between' }}>
                    <span>Giá vốn ước tính</span>
                    <strong>{money(simResult.estimatedCost)}</strong>
                  </div>
                  <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}>
                    <span>Lãi gộp sau khuyến mãi</span>
                    <span className={`ap-badge ${simResult.netMargin >= 0 ? 'green' : 'red'}`}>{money(simResult.netMargin)}</span>
                  </div>
                </div>
              </div>
            )}
          </div>
        </div>
      </>
    );
  }

  if (mode === 'cms' && settings) {
    const visibleBlocks = settings.cms.blocks.filter(b => b.visible);
    const activeBanners = settings.cms.banners?.filter(b => b.active) || [];

    return (
      <>
        <div className="ap-page-head">
          <div>
            <h2>Nội dung Mini App</h2>
            <p>Cấu hình Hero trang chủ, thứ tự khối hiển thị và xem trước trực tiếp bố cục Mini App.</p>
          </div>
          <div className="ap-toolbar">
            {can(role, 'cms.write') && (
              <button type="button" className="ap-btn primary sm" onClick={saveCms as unknown as () => void}>
                <Sparkle size={15} weight="duotone" /> Lưu & Xuất bản
              </button>
            )}
          </div>
        </div>

        <div className="ap-kpi-grid">
          <div className="ap-stat5">
            <span className="ap-stat5-icon blue"><Stack size={18} weight="duotone" /></span>
            <div>
              <small>Khối đang hiển thị</small>
              <strong>{visibleBlocks.length} / {settings.cms.blocks.length}</strong>
              <span>Đồng bộ qua /api/catalog</span>
            </div>
          </div>
          <div className="ap-stat5">
            <span className="ap-stat5-icon mint"><Image size={18} weight="duotone" /></span>
            <div>
              <small>Banner hoạt động</small>
              <strong>{activeBanners.length}</strong>
              <span>Tổng {settings.cms.banners?.length || 0} banner đã cấu hình</span>
            </div>
          </div>
          <div className="ap-stat5">
            <span className="ap-stat5-icon amber"><Sparkle size={18} weight="duotone" /></span>
            <div>
              <small>Sản phẩm nổi bật</small>
              <strong>{settings.cms.featuredProductIds?.length || 0}</strong>
              <span>Ghim tại màn hình chính</span>
            </div>
          </div>
          <div className="ap-stat5">
            <span className="ap-stat5-icon rose"><DeviceMobile size={18} weight="duotone" /></span>
            <div>
              <small>Kênh xuất bản</small>
              <strong>Zalo Mini App</strong>
              <span>Cập nhật tức thời sau lưu</span>
            </div>
          </div>
        </div>

        <div className="ap-grid-equal">
          <div className="ap-panel">
            <div className="ap-panel-head">
              <div>
                <h3>Biên tập nội dung & Thứ tự khối</h3>
                <p>Điều chỉnh thông điệp trang chủ và chính sách hiển thị cho người mua.</p>
              </div>
            </div>
            <form onSubmit={saveCms} style={{ display: 'flex', flexDirection: 'column', gap: 14 }}>
              <div className="ap-form-grid">
                <div className="ap-field">
                  <label htmlFor="cms-eyebrow">Nhãn Hero</label>
                  <input id="cms-eyebrow" className="ap-input" value={settings.cms.heroEyebrow} onChange={e => setSettings({ ...settings, cms: { ...settings.cms, heroEyebrow: e.target.value } })} />
                </div>
                <div className="ap-field">
                  <label htmlFor="cms-title">Tiêu đề Hero</label>
                  <input id="cms-title" className="ap-input" value={settings.cms.heroTitle} onChange={e => setSettings({ ...settings, cms: { ...settings.cms, heroTitle: e.target.value } })} />
                </div>
                <div className="ap-field wide">
                  <label htmlFor="cms-sub">Mô tả Hero</label>
                  <input id="cms-sub" className="ap-input" value={settings.cms.heroSubtitle} onChange={e => setSettings({ ...settings, cms: { ...settings.cms, heroSubtitle: e.target.value } })} />
                </div>
                <div className="ap-field wide">
                  <label htmlFor="cms-del">Ghi chú chính sách giao hàng</label>
                  <input id="cms-del" className="ap-input" value={settings.cms.deliveryPolicyNote || ''} onChange={e => setSettings({ ...settings, cms: { ...settings.cms, deliveryPolicyNote: e.target.value } })} />
                </div>
                <div className="ap-field wide">
                  <label htmlFor="cms-priv">Ghi chú chính sách riêng tư</label>
                  <input id="cms-priv" className="ap-input" value={settings.cms.privacyPolicyNote || ''} onChange={e => setSettings({ ...settings, cms: { ...settings.cms, privacyPolicyNote: e.target.value } })} />
                </div>
              </div>

              <div>
                <div style={{ fontSize: 13, fontWeight: 700, marginBottom: 8 }}>Sản phẩm nổi bật (Gợi ý cho bếp nhà)</div>
                <div style={{ display: 'flex', flexWrap: 'wrap', gap: 6 }}>
                  {products.filter(p => p.active !== false).slice(0, 14).map(p => {
                    const selected = (settings.cms.featuredProductIds || []).includes(p.id);
                    return (
                      <button
                        key={p.id}
                        type="button"
                        className={`ap-btn sm ${selected ? 'primary' : ''}`}
                        onClick={() => {
                          const cur = settings.cms.featuredProductIds || [];
                          const next = selected ? cur.filter(x => x !== p.id) : [...cur, p.id];
                          setSettings({ ...settings, cms: { ...settings.cms, featuredProductIds: next } });
                        }}
                      >
                        {p.name}
                      </button>
                    );
                  })}
                </div>
              </div>

              {(settings.cms.banners || []).length > 0 && (
                <div>
                  <div style={{ fontSize: 13, fontWeight: 700, marginBottom: 8 }}>Banner hình ảnh trang chủ</div>
                  <div className="ap-form-grid">
                    {(settings.cms.banners || []).map((bn, idx) => (
                      <div key={bn.id} className="ap-field wide" style={{ padding: 10, borderRadius: 10, background: '#f9fafb', border: '1px solid #eceef2', gap: 8 }}>
                        <strong style={{ fontSize: 12.5 }}>{bn.id === 'hero-main' ? 'Banner chính (Hero)' : 'Banner phụ (Side Promo)'}</strong>
                        <input
                          className="ap-input"
                          placeholder="Tiêu đề banner"
                          value={bn.title}
                          onChange={e => {
                            const arr = (settings.cms.banners || []).map((x, i) => (i === idx ? { ...x, title: e.target.value } : x));
                            setSettings({ ...settings, cms: { ...settings.cms, banners: arr } });
                          }}
                        />
                        <input
                          className="ap-input"
                          placeholder="URL ảnh HTTPS"
                          value={bn.image}
                          onChange={e => {
                            const arr = (settings.cms.banners || []).map((x, i) => (i === idx ? { ...x, image: e.target.value } : x));
                            setSettings({ ...settings, cms: { ...settings.cms, banners: arr } });
                          }}
                        />
                      </div>
                    ))}
                  </div>
                </div>
              )}

              <div>
                <div style={{ fontSize: 13, fontWeight: 700, marginBottom: 8 }}>Thứ tự các khối trên Mini App</div>
                <div className="ap-queue-list">
                  {settings.cms.blocks.map((blk, idx) => (
                    <div className="ap-queue-item" key={blk.id}>
                      <div>
                        <strong>{idx + 1}. {blk.label}</strong>
                        <small>{blk.visible ? 'Đang hiển thị trên Mini App' : 'Đang ẩn'}</small>
                      </div>
                      <div className="ap-toolbar">
                        <button
                          type="button"
                          className="ap-btn sm"
                          disabled={idx === 0}
                          aria-label="Đưa lên"
                          onClick={() => {
                            const arr = [...settings.cms.blocks];
                            [arr[idx - 1], arr[idx]] = [arr[idx], arr[idx - 1]];
                            setSettings({ ...settings, cms: { ...settings.cms, blocks: arr.map((b, i) => ({ ...b, order: i + 1 })) } });
                          }}
                        >
                          <ArrowUp size={13} />
                        </button>
                        <button
                          type="button"
                          className="ap-btn sm"
                          disabled={idx === settings.cms.blocks.length - 1}
                          aria-label="Đưa xuống"
                          onClick={() => {
                            const arr = [...settings.cms.blocks];
                            [arr[idx], arr[idx + 1]] = [arr[idx + 1], arr[idx]];
                            setSettings({ ...settings, cms: { ...settings.cms, blocks: arr.map((b, i) => ({ ...b, order: i + 1 })) } });
                          }}
                        >
                          <ArrowDown size={13} />
                        </button>
                        <button
                          type="button"
                          className="ap-btn sm"
                          onClick={() => {
                            const arr = settings.cms.blocks.map((b, i) => (i === idx ? { ...b, visible: !b.visible } : b));
                            setSettings({ ...settings, cms: { ...settings.cms, blocks: arr } });
                          }}
                        >
                          {blk.visible ? <><EyeSlash size={13} /> Ẩn</> : <><Eye size={13} /> Hiện</>}
                        </button>
                      </div>
                    </div>
                  ))}
                </div>
              </div>

              {can(role, 'cms.write') && <button type="submit" className="ap-btn primary">Lưu & Xuất bản nội dung Mini App</button>}
            </form>
          </div>

          <div className="ap-panel">
            <div className="ap-panel-head">
              <div>
                <h3>Xem trước Mini App</h3>
                <p>Mô phỏng giao diện khách hàng trên màn hình di động.</p>
              </div>
            </div>
            <div
              style={{
                maxWidth: 340,
                margin: '0 auto',
                borderRadius: 24,
                border: '6px solid #1f2937',
                background: '#f8fafc',
                overflow: 'hidden',
                boxShadow: '0 14px 30px rgba(15, 23, 42, 0.12)',
              }}
            >
              <div style={{ background: 'linear-gradient(135deg, #c8102e 0%, #9b0c23 100%)', color: '#fff', padding: '18px 16px' }}>
                <div style={{ fontSize: 10.5, fontWeight: 700, textTransform: 'uppercase', letterSpacing: 0.8, opacity: 0.9 }}>
                  {settings.cms.heroEyebrow || 'KONNI MART'}
                </div>
                <div style={{ fontSize: 16, fontWeight: 800, marginTop: 4, lineHeight: 1.25 }}>
                  {settings.cms.heroTitle || 'Thực phẩm tươi mỗi ngày'}
                </div>
                <div style={{ fontSize: 11.5, marginTop: 4, opacity: 0.9 }}>
                  {settings.cms.heroSubtitle || 'Giao nhanh trong ngày, đảm bảo nguồn gốc.'}
                </div>
              </div>
              <div style={{ padding: 12, display: 'flex', flexDirection: 'column', gap: 10 }}>
                {visibleBlocks.map(b => (
                  <div key={b.id} style={{ background: '#fff', border: '1px solid #e5e7eb', borderRadius: 10, padding: '8px 10px', fontSize: 12 }}>
                    <div style={{ fontWeight: 700, color: '#111827' }}>{b.label}</div>
                    {b.id.includes('product') || b.order === 1 ? (
                      <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: 6, marginTop: 6 }}>
                        {products.slice(0, 2).map(p => (
                          <div key={p.id} style={{ background: '#f9fafb', borderRadius: 8, padding: 6 }}>
                            <div style={{ fontWeight: 600, fontSize: 11, whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>{p.name}</div>
                            <div style={{ color: '#c8102e', fontWeight: 700, fontSize: 11 }}>{money(p.price)}</div>
                          </div>
                        ))}
                      </div>
                    ) : (
                      <div style={{ color: '#6b7280', fontSize: 11, marginTop: 2 }}>Khối hiển thị tự động</div>
                    )}
                  </div>
                ))}
              </div>
            </div>
          </div>
        </div>
      </>
    );
  }

  if (mode === 'settings' && settings) {
    const logRows = filteredZaloLogs.slice((zaloPage - 1) * PAGE_SIZE, zaloPage * PAGE_SIZE);
    return (
      <>
        <div className="ap-page-head">
          <div>
            <h2>Giao hàng & Mẫu Zalo</h2>
            <p>Thiết lập phí giao hàng, ngưỡng freeship, khu vực phục vụ, SLA và nội dung tin nhắn Zalo OA / ZNS.</p>
          </div>
          <div className="ap-toolbar">
            {can(role, 'cms.write') && (
              <button type="button" className="ap-btn primary sm" onClick={saveStoreConfig as unknown as () => void}>
                Lưu tất cả cấu hình
              </button>
            )}
          </div>
        </div>

        <div className="ap-kpi-grid">
          <div className="ap-stat5">
            <span className="ap-stat5-icon blue"><Truck size={18} weight="duotone" /></span>
            <div>
              <small>Phí giao hàng mặc định</small>
              <strong>{money(settings.store.shippingFee)}</strong>
              <span>SLA xác nhận: {settings.store.slaPendingMinutes} phút</span>
            </div>
          </div>
          <div className="ap-stat5">
            <span className="ap-stat5-icon mint"><CurrencyCircleDollar size={18} weight="duotone" /></span>
            <div>
              <small>Ngưỡng miễn phí ship</small>
              <strong>{money(settings.store.freeShipThreshold)}</strong>
              <span>Áp dụng toàn giỏ hàng</span>
            </div>
          </div>
          <div className="ap-stat5">
            <span className="ap-stat5-icon amber"><Globe size={18} weight="duotone" /></span>
            <div>
              <small>Khu vực giao hàng</small>
              <strong>{settings.store.deliveryAreas?.length || 0} khu vực</strong>
              <span>{settings.store.deliverySlots?.filter(s => s.active).length || 0} khung giờ mở</span>
            </div>
          </div>
          <div className="ap-stat5">
            <span className="ap-stat5-icon rose"><ChatDots size={18} weight="duotone" /></span>
            <div>
              <small>Mẫu Zalo OA / ZNS</small>
              <strong>{settings.zalo_templates.length} mẫu</strong>
              <span>{zaloLogs.length} tin đã ghi nhận</span>
            </div>
          </div>
        </div>

        <div className="ap-grid-equal">
          <div className="ap-panel">
            <div className="ap-panel-head">
              <div>
                <h3>Cấu hình Cửa hàng, Giao hàng & SLA</h3>
                <p>Phí ship, ngưỡng freeship, khu vực phục vụ và ngưỡng phê duyệt rủi ro.</p>
              </div>
            </div>
            <form onSubmit={saveStoreConfig} className="ap-form-grid">
              <div className="ap-field">
                <label htmlFor="st-name">Tên cửa hàng</label>
                <input id="st-name" className="ap-input" value={settings.store.storeName} onChange={e => setSettings({ ...settings, store: { ...settings.store, storeName: e.target.value } })} />
              </div>
              <div className="ap-field">
                <label htmlFor="st-phone">Hotline hỗ trợ</label>
                <input id="st-phone" className="ap-input" value={settings.store.supportPhone} onChange={e => setSettings({ ...settings, store: { ...settings.store, supportPhone: e.target.value } })} />
              </div>
              <div className="ap-field wide">
                <label htmlFor="st-announce">Thông báo đầu trang (Announcement Bar)</label>
                <input id="st-announce" className="ap-input" value={settings.store.announcement} onChange={e => setSettings({ ...settings, store: { ...settings.store, announcement: e.target.value } })} />
              </div>
              <div className="ap-field">
                <label htmlFor="st-ship">Phí giao hàng (đ)</label>
                <input id="st-ship" className="ap-input" type="number" min={0} value={settings.store.shippingFee} onChange={e => setSettings({ ...settings, store: { ...settings.store, shippingFee: Number(e.target.value) } })} />
              </div>
              <div className="ap-field">
                <label htmlFor="st-free">Ngưỡng miễn phí ship (đ)</label>
                <input id="st-free" className="ap-input" type="number" min={0} value={settings.store.freeShipThreshold} onChange={e => setSettings({ ...settings, store: { ...settings.store, freeShipThreshold: Number(e.target.value) } })} />
              </div>
              <div className="ap-field">
                <label htmlFor="st-sla">SLA xác nhận đơn (phút)</label>
                <input id="st-sla" className="ap-input" type="number" min={1} value={settings.store.slaPendingMinutes} onChange={e => setSettings({ ...settings, store: { ...settings.store, slaPendingMinutes: Number(e.target.value) } })} />
              </div>
              <div className="ap-field">
                <label htmlFor="st-delta">Ngưỡng lệch kho cần duyệt (SL)</label>
                <input id="st-delta" className="ap-input" type="number" min={1} value={settings.store.approvalStockDelta} onChange={e => setSettings({ ...settings, store: { ...settings.store, approvalStockDelta: Number(e.target.value) } })} />
              </div>
              <div className="ap-field wide">
                <label htmlFor="st-areas">Khu vực giao hàng (phân cách bởi |, bỏ trống nếu giao toàn khu vực)</label>
                <input id="st-areas" className="ap-input" value={areasText} onChange={e => setAreasText(e.target.value)} placeholder="Quận 1 | Quận 3 | Bình Thạnh" />
              </div>
              {(settings.store.deliverySlots || []).length > 0 && (
                <div className="ap-field wide">
                  <label>Khung giờ giao hàng trên Checkout</label>
                  <div style={{ display: 'flex', flexDirection: 'column', gap: 8 }}>
                    {(settings.store.deliverySlots || []).map((sl, idx) => (
                      <div key={sl.id} className="ap-toolbar" style={{ background: '#f9fafb', padding: '6px 10px', borderRadius: 8, border: '1px solid #eceef2' }}>
                        <input
                          type="checkbox"
                          checked={sl.active !== false}
                          onChange={e => {
                            const arr = (settings.store.deliverySlots || []).map((x, i) => (i === idx ? { ...x, active: e.target.checked } : x));
                            setSettings({ ...settings, store: { ...settings.store, deliverySlots: arr } });
                          }}
                        />
                        <input
                          className="ap-input"
                          style={{ flex: 1 }}
                          value={sl.label}
                          onChange={e => {
                            const arr = (settings.store.deliverySlots || []).map((x, i) => (i === idx ? { ...x, label: e.target.value } : x));
                            setSettings({ ...settings, store: { ...settings.store, deliverySlots: arr } });
                          }}
                        />
                        <input
                          className="ap-input"
                          type="number"
                          min={1}
                          style={{ width: 90 }}
                          title="Sức chứa đơn"
                          value={sl.capacity}
                          onChange={e => {
                            const arr = (settings.store.deliverySlots || []).map((x, i) => (i === idx ? { ...x, capacity: Number(e.target.value) } : x));
                            setSettings({ ...settings, store: { ...settings.store, deliverySlots: arr } });
                          }}
                        />
                      </div>
                    ))}
                  </div>
                </div>
              )}
              {can(role, 'cms.write') && <button type="submit" className="ap-btn primary ap-field wide">Lưu cấu hình cửa hàng & Mẫu Zalo</button>}
            </form>
          </div>

          <div className="ap-panel">
            <div className="ap-panel-head">
              <div>
                <h3>Mẫu tin nhắn Zalo OA / ZNS & Nhật ký gửi</h3>
                <p>Tùy chỉnh nội dung thông báo gửi tự động khi chuyển trạng thái đơn.</p>
              </div>
            </div>
            <div style={{ display: 'flex', flexDirection: 'column', gap: 10, marginBottom: 14 }}>
              {settings.zalo_templates.map((tpl, idx) => (
                <div className="ap-field" key={tpl.key}>
                  <label htmlFor={`zalo-tpl-${tpl.key}`}>
                    {tpl.name} (<code>{tpl.key}</code>)
                  </label>
                  <textarea
                    id={`zalo-tpl-${tpl.key}`}
                    className="ap-textarea"
                    rows={2}
                    value={tpl.template}
                    onChange={e => {
                      const arr = settings.zalo_templates.map((t, i) => (i === idx ? { ...t, template: e.target.value } : t));
                      setSettings({ ...settings, zalo_templates: arr });
                    }}
                  />
                </div>
              ))}
            </div>

            <div className="ap-toolbar">
              <div className="ap-search-wrap" style={{ flex: 1 }}>
                <MagnifyingGlass size={16} />
                <input className="ap-input" placeholder="Tìm mã đơn, mẫu tin, nội dung đã gửi…" value={zaloQ} onChange={e => { setZaloQ(e.target.value); setZaloPage(1); }} />
              </div>
            </div>

            <div className="ap-table-wrap">
              {!logRows.length ? (
                <div className="ap-empty-box">
                  <ChatDots size={36} weight="duotone" />
                  <strong>Chưa có nhật ký tin nhắn Zalo</strong>
                  <p>Khi đơn hàng chuyển trạng thái và xuất thông báo Zalo, lịch sử sẽ lưu tại đây.</p>
                </div>
              ) : (
                <table className="ap-table">
                  <thead><tr><th>Đơn hàng</th><th>Mẫu tin</th><th>Nội dung đã xuất</th></tr></thead>
                  <tbody>
                    {logRows.map(l => (
                      <tr key={l.id}>
                        <td><strong>{l.order_id}</strong></td>
                        <td><code>{l.template_key}</code></td>
                        <td><small>{l.content}</small></td>
                      </tr>
                    ))}
                  </tbody>
                </table>
              )}
            </div>
            <PaginationBar page={zaloPage} total={filteredZaloLogs.length} label="tin nhắn" onChange={setZaloPage} />
          </div>
        </div>

        {deliveryV1 && can(role, 'cms.write') && (
          <div className="ap-panel" style={{ marginTop: 16 }}>
            <div className="ap-panel-head">
              <div>
                <h3>Cấu hình Giao hàng Theo Vùng &amp; Khung giờ (V1)</h3>
                <p>
                  Quản lý <code>/api/admin/delivery/settings</code> (revision <code>{deliveryV1.revision.slice(0, 8)}</code>) · Cờ máy chủ{' '}
                  <code>DELIVERY_V1_ENABLED</code>: <strong>{deliveryV1.available ? 'Đang bật' : 'Đang tắt'}</strong>.
                </p>
              </div>
              <div className="ap-toolbar">
                <label style={{ display: 'inline-flex', alignItems: 'center', gap: 6, fontSize: 13 }}>
                  <input
                    type="checkbox"
                    checked={deliveryV1.settings.enabled}
                    onChange={e => setDeliveryV1({ ...deliveryV1, settings: { ...deliveryV1.settings, enabled: e.target.checked } })}
                  />
                  Kích hoạt giao theo khung giờ
                </label>
                <button
                  type="button"
                  className="ap-btn sm"
                  onClick={() => {
                    const idx = deliveryV1.settings.areas.length + 1;
                    setDeliveryV1({
                      ...deliveryV1,
                      settings: {
                        ...deliveryV1.settings,
                        areas: [
                          ...deliveryV1.settings.areas,
                          {
                            id: `area-${idx}`,
                            name: `Khu vực ${idx}`,
                            active: true,
                            fee: 25000,
                            freeAbove: 300000,
                            addresses: [{ id: `addr-${idx}-1`, label: `12 Nguyễn Huệ, Khu vực ${idx}, TP Hồ Chí Minh`, aliases: [], active: true }],
                            slots: [{
                              id: `slot-${idx}-1`,
                              startsAt: localIsoPlusHours(2),
                              endsAt: localIsoPlusHours(4),
                              cutoffAt: localIsoPlusHours(1),
                              capacity: 20,
                              surcharge: 0,
                              active: true,
                            }],
                          },
                        ],
                      },
                    });
                  }}
                >
                  <Plus size={14} /> Thêm khu vực
                </button>
                <button type="button" className="ap-btn sm primary" onClick={saveDeliveryV1Config}>
                  Lưu cấu hình V1
                </button>
              </div>
            </div>

            {!deliveryV1.settings.areas.length ? (
              <div className="ap-empty-box">
                <Globe size={36} weight="duotone" />
                <strong>Chưa có khu vực giao hàng V1 nào</strong>
                <p>Bấm “Thêm khu vực” để thiết lập vùng phục vụ, danh sách địa chỉ xác nhận và khung giờ giao hàng.</p>
              </div>
            ) : (
              <div style={{ display: 'flex', flexDirection: 'column', gap: 14 }}>
                {deliveryV1.settings.areas.map((ar, aIdx) => (
                  <div key={ar.id + aIdx} className="ap-panel" style={{ padding: 12, background: '#f9fafb' }}>
                    <div className="ap-form-grid">
                      <div className="ap-field">
                        <label>Mã khu vực</label>
                        <input
                          className="ap-input"
                          value={ar.id}
                          onChange={e => {
                            const areas = deliveryV1.settings.areas.map((x, i) => (i === aIdx ? { ...x, id: e.target.value.replace(/[^a-zA-Z0-9-]/g, '') } : x));
                            setDeliveryV1({ ...deliveryV1, settings: { ...deliveryV1.settings, areas } });
                          }}
                        />
                      </div>
                      <div className="ap-field">
                        <label>Tên khu vực</label>
                        <input
                          className="ap-input"
                          value={ar.name}
                          onChange={e => {
                            const areas = deliveryV1.settings.areas.map((x, i) => (i === aIdx ? { ...x, name: e.target.value } : x));
                            setDeliveryV1({ ...deliveryV1, settings: { ...deliveryV1.settings, areas } });
                          }}
                        />
                      </div>
                      <div className="ap-field">
                        <label>Phí vùng (đ)</label>
                        <input
                          className="ap-input"
                          type="number"
                          min={0}
                          value={ar.fee}
                          onChange={e => {
                            const areas = deliveryV1.settings.areas.map((x, i) => (i === aIdx ? { ...x, fee: Number(e.target.value) || 0 } : x));
                            setDeliveryV1({ ...deliveryV1, settings: { ...deliveryV1.settings, areas } });
                          }}
                        />
                      </div>
                      <div className="ap-field">
                        <label>Ngưỡng miễn phí cơ bản (trống = tắt)</label>
                        <input
                          className="ap-input"
                          type="number"
                          min={0}
                          value={ar.freeAbove ?? ''}
                          onChange={e => {
                            const val = e.target.value === '' ? null : Number(e.target.value);
                            const areas = deliveryV1.settings.areas.map((x, i) => (i === aIdx ? { ...x, freeAbove: val } : x));
                            setDeliveryV1({ ...deliveryV1, settings: { ...deliveryV1.settings, areas } });
                          }}
                        />
                      </div>
                    </div>
                    <div className="ap-toolbar" style={{ marginTop: 8, justifyContent: 'space-between' }}>
                      <label style={{ display: 'inline-flex', alignItems: 'center', gap: 6, fontSize: 12.5 }}>
                        <input
                          type="checkbox"
                          checked={ar.active}
                          onChange={e => {
                            const areas = deliveryV1.settings.areas.map((x, i) => (i === aIdx ? { ...x, active: e.target.checked } : x));
                            setDeliveryV1({ ...deliveryV1, settings: { ...deliveryV1.settings, areas } });
                          }}
                        />
                        Khu vực đang phục vụ
                      </label>
                      <button
                        type="button"
                        className="ap-btn sm danger"
                        onClick={() => {
                          const areas = deliveryV1.settings.areas.filter((_, i) => i !== aIdx);
                          setDeliveryV1({ ...deliveryV1, settings: { ...deliveryV1.settings, areas } });
                        }}
                      >
                        <Trash size={13} /> Xóa khu vực
                      </button>
                    </div>

                    <div style={{ marginTop: 10 }}>
                      <div className="ap-toolbar" style={{ justifyContent: 'space-between', marginBottom: 6 }}>
                        <strong style={{ fontSize: 12.5 }}>Địa chỉ được xác nhận ({ar.addresses.length})</strong>
                        <button
                          type="button"
                          className="ap-btn sm"
                          onClick={() => {
                            const nextId = `addr-${ar.id}-${ar.addresses.length + 1}`;
                            const areas = deliveryV1.settings.areas.map((x, i) =>
                              i === aIdx ? { ...x, addresses: [...x.addresses, { id: nextId, label: 'Số nhà / Đường mới dài >= 10 ký tự', aliases: [], active: true }] } : x,
                            );
                            setDeliveryV1({ ...deliveryV1, settings: { ...deliveryV1.settings, areas } });
                          }}
                        >
                          + Thêm địa chỉ
                        </button>
                      </div>
                      {ar.addresses.map((ad, adIdx) => (
                        <div key={ad.id + adIdx} className="ap-toolbar" style={{ marginBottom: 6 }}>
                          <input
                            type="checkbox"
                            checked={ad.active}
                            title="Bật/tắt địa chỉ"
                            onChange={e => {
                              const areas = deliveryV1.settings.areas.map((x, i) =>
                                i === aIdx ? { ...x, addresses: x.addresses.map((y, j) => (j === adIdx ? { ...y, active: e.target.checked } : y)) } : x,
                              );
                              setDeliveryV1({ ...deliveryV1, settings: { ...deliveryV1.settings, areas } });
                            }}
                          />
                          <input
                            className="ap-input"
                            style={{ width: 120 }}
                            value={ad.id}
                            onChange={e => {
                              const areas = deliveryV1.settings.areas.map((x, i) =>
                                i === aIdx ? { ...x, addresses: x.addresses.map((y, j) => (j === adIdx ? { ...y, id: e.target.value.replace(/[^a-zA-Z0-9-]/g, '') } : y)) } : x,
                              );
                              setDeliveryV1({ ...deliveryV1, settings: { ...deliveryV1.settings, areas } });
                            }}
                          />
                          <input
                            className="ap-input"
                            style={{ flex: 2 }}
                            value={ad.label}
                            placeholder="Địa chỉ đầy đủ (>=10 ký tự)"
                            onChange={e => {
                              const areas = deliveryV1.settings.areas.map((x, i) =>
                                i === aIdx ? { ...x, addresses: x.addresses.map((y, j) => (j === adIdx ? { ...y, label: e.target.value } : y)) } : x,
                              );
                              setDeliveryV1({ ...deliveryV1, settings: { ...deliveryV1.settings, areas } });
                            }}
                          />
                          <input
                            className="ap-input"
                            style={{ flex: 1 }}
                            value={ad.aliases.join(' | ')}
                            placeholder="Tên gọi khác (cách bởi |)"
                            onChange={e => {
                              const aliases = e.target.value.split('|').map(v => v.trim()).filter(Boolean);
                              const areas = deliveryV1.settings.areas.map((x, i) =>
                                i === aIdx ? { ...x, addresses: x.addresses.map((y, j) => (j === adIdx ? { ...y, aliases } : y)) } : x,
                              );
                              setDeliveryV1({ ...deliveryV1, settings: { ...deliveryV1.settings, areas } });
                            }}
                          />
                        </div>
                      ))}
                    </div>

                    <div style={{ marginTop: 10 }}>
                      <div className="ap-toolbar" style={{ justifyContent: 'space-between', marginBottom: 6 }}>
                        <strong style={{ fontSize: 12.5 }}>Khung giờ giao hàng ({ar.slots.length})</strong>
                        <button
                          type="button"
                          className="ap-btn sm"
                          onClick={() => {
                            const nextId = `slot-${ar.id}-${ar.slots.length + 1}`;
                            const areas = deliveryV1.settings.areas.map((x, i) =>
                              i === aIdx
                                ? {
                                    ...x,
                                    slots: [
                                      ...x.slots,
                                      {
                                        id: nextId,
                                        startsAt: localIsoPlusHours(3),
                                        endsAt: localIsoPlusHours(5),
                                        cutoffAt: localIsoPlusHours(2),
                                        capacity: 20,
                                        surcharge: 0,
                                        active: true,
                                      },
                                    ],
                                  }
                                : x,
                            );
                            setDeliveryV1({ ...deliveryV1, settings: { ...deliveryV1.settings, areas } });
                          }}
                        >
                          + Thêm khung giờ
                        </button>
                      </div>
                      {ar.slots.map((sl, slIdx) => (
                        <div key={sl.id + slIdx} className="ap-toolbar" style={{ marginBottom: 6, background: '#fff', padding: 6, borderRadius: 8, border: '1px solid #e5e7eb' }}>
                          <label style={{ display: 'inline-flex', alignItems: 'center', gap: 4, fontSize: 12 }}>
                            <input
                              type="checkbox"
                              checked={sl.active}
                              onChange={e => {
                                const areas = deliveryV1.settings.areas.map((x, i) =>
                                  i === aIdx ? { ...x, slots: x.slots.map((y, j) => (j === slIdx ? { ...y, active: e.target.checked } : y)) } : x,
                                );
                                setDeliveryV1({ ...deliveryV1, settings: { ...deliveryV1.settings, areas } });
                              }}
                            />
                            Mở
                          </label>
                          <input className="ap-input" style={{ width: 95 }} value={sl.id} title="Mã slot" onChange={e => {
                            const areas = deliveryV1.settings.areas.map((x, i) =>
                              i === aIdx ? { ...x, slots: x.slots.map((y, j) => (j === slIdx ? { ...y, id: e.target.value.replace(/[^a-zA-Z0-9-]/g, '') } : y)) } : x,
                            );
                            setDeliveryV1({ ...deliveryV1, settings: { ...deliveryV1.settings, areas } });
                          }} />
                          <input className="ap-input" style={{ flex: 1, minWidth: 165 }} value={sl.startsAt} title="Bắt đầu (ISO +07:00)" onChange={e => {
                            const areas = deliveryV1.settings.areas.map((x, i) =>
                              i === aIdx ? { ...x, slots: x.slots.map((y, j) => (j === slIdx ? { ...y, startsAt: e.target.value } : y)) } : x,
                            );
                            setDeliveryV1({ ...deliveryV1, settings: { ...deliveryV1.settings, areas } });
                          }} />
                          <input className="ap-input" style={{ flex: 1, minWidth: 165 }} value={sl.endsAt} title="Kết thúc (ISO +07:00)" onChange={e => {
                            const areas = deliveryV1.settings.areas.map((x, i) =>
                              i === aIdx ? { ...x, slots: x.slots.map((y, j) => (j === slIdx ? { ...y, endsAt: e.target.value } : y)) } : x,
                            );
                            setDeliveryV1({ ...deliveryV1, settings: { ...deliveryV1.settings, areas } });
                          }} />
                          <input className="ap-input" style={{ flex: 1, minWidth: 165 }} value={sl.cutoffAt} title="Giờ chốt (ISO +07:00)" onChange={e => {
                            const areas = deliveryV1.settings.areas.map((x, i) =>
                              i === aIdx ? { ...x, slots: x.slots.map((y, j) => (j === slIdx ? { ...y, cutoffAt: e.target.value } : y)) } : x,
                            );
                            setDeliveryV1({ ...deliveryV1, settings: { ...deliveryV1.settings, areas } });
                          }} />
                          <input className="ap-input" style={{ width: 65 }} type="number" min={0} value={sl.capacity} title="Sức chứa" onChange={e => {
                            const areas = deliveryV1.settings.areas.map((x, i) =>
                              i === aIdx ? { ...x, slots: x.slots.map((y, j) => (j === slIdx ? { ...y, capacity: Number(e.target.value) || 0 } : y)) } : x,
                            );
                            setDeliveryV1({ ...deliveryV1, settings: { ...deliveryV1.settings, areas } });
                          }} />
                          <input className="ap-input" style={{ width: 80 }} type="number" min={0} value={sl.surcharge} title="Phụ phí (đ)" onChange={e => {
                            const areas = deliveryV1.settings.areas.map((x, i) =>
                              i === aIdx ? { ...x, slots: x.slots.map((y, j) => (j === slIdx ? { ...y, surcharge: Number(e.target.value) || 0 } : y)) } : x,
                            );
                            setDeliveryV1({ ...deliveryV1, settings: { ...deliveryV1.settings, areas } });
                          }} />
                        </div>
                      ))}
                    </div>
                  </div>
                ))}
              </div>
            )}
          </div>
        )}
      </>
    );
  }

  const activeCount = promos.filter(p => p.active).length;
  const inactiveCount = promos.filter(p => !p.active).length;
  const totalUses = promos.reduce((s, p) => s + (p.usedCount ?? 0), 0);
  const promoRows = filteredPromos.slice((promoPage - 1) * PAGE_SIZE, promoPage * PAGE_SIZE);

  return (
    <>
      <div className="ap-page-head">
        <div>
          <h2>Chương trình ưu đãi</h2>
          <p>Quản lý mã giảm %, giảm tiền cố định, miễn phí giao hàng và giới hạn lượt dùng theo SĐT.</p>
        </div>
        <div className="ap-toolbar">
          {can(role, 'promotions.write') && (
            <button
              type="button"
              className="ap-btn primary sm"
              onClick={() =>
                setEditPromo({
                  code: '',
                  title: '',
                  type: 'percent',
                  percent: 10,
                  fixedAmount: 0,
                  minimum: 150000,
                  maximum: 50000,
                  startsAt: '',
                  expiresAt: '',
                  maxUses: 0,
                  maxPerPhone: 0,
                  categoryIds: [],
                  active: true,
                })
              }
            >
              <Plus size={15} weight="bold" /> Tạo mã ưu đãi
            </button>
          )}
        </div>
      </div>

      <div className="ap-kpi-grid">
        <div className="ap-stat5">
          <span className="ap-stat5-icon blue"><Ticket size={18} weight="duotone" /></span>
          <div>
            <small>Tổng mã ưu đãi</small>
            <strong>{promos.length}</strong>
            <span>Đang lưu trong hệ thống</span>
          </div>
        </div>
        <div className="ap-stat5">
          <span className="ap-stat5-icon mint"><CheckCircle size={18} weight="duotone" /></span>
          <div>
            <small>Đang chạy</small>
            <strong>{activeCount}</strong>
            <span>Khách hàng có thể áp dụng</span>
          </div>
        </div>
        <div className="ap-stat5">
          <span className="ap-stat5-icon neutral"><PauseCircle size={18} weight="duotone" /></span>
          <div>
            <small>Đang tạm tắt</small>
            <strong>{inactiveCount}</strong>
            <span>Chờ lịch kích hoạt</span>
          </div>
        </div>
        <div className="ap-stat5">
          <span className="ap-stat5-icon amber"><Tag size={18} weight="duotone" /></span>
          <div>
            <small>Tổng lượt đã dùng</small>
            <strong>{totalUses}</strong>
            <span>Lượt áp mã trên đơn hàng</span>
          </div>
        </div>
      </div>

      <div className="ap-panel">
        <div className="ap-underline-tabs">
          <button type="button" className={promoTab === 'all' ? 'active' : ''} onClick={() => { setPromoTab('all'); setPromoPage(1); }}>Tất cả ({promos.length})</button>
          <button type="button" className={promoTab === 'percent' ? 'active' : ''} onClick={() => { setPromoTab('percent'); setPromoPage(1); }}>Giảm % ({promos.filter(p => p.type === 'percent').length})</button>
          <button type="button" className={promoTab === 'fixed' ? 'active' : ''} onClick={() => { setPromoTab('fixed'); setPromoPage(1); }}>Giảm tiền ({promos.filter(p => p.type === 'fixed').length})</button>
          <button type="button" className={promoTab === 'freeship' ? 'active' : ''} onClick={() => { setPromoTab('freeship'); setPromoPage(1); }}>Freeship ({promos.filter(p => p.type === 'freeship').length})</button>
          <button type="button" className={promoTab === 'active' ? 'active' : ''} onClick={() => { setPromoTab('active'); setPromoPage(1); }}>Đang chạy ({activeCount})</button>
        </div>

        <div className="ap-toolbar" style={{ marginTop: 14 }}>
          <div className="ap-search-wrap" style={{ flex: 1 }}>
            <MagnifyingGlass size={16} />
            <input className="ap-input" placeholder="Tìm mã giảm giá hoặc tiêu đề chương trình…" value={promoQ} onChange={e => { setPromoQ(e.target.value); setPromoPage(1); }} />
          </div>
          <select className="ap-select" value={promoStatus} onChange={e => { setPromoStatus(e.target.value as typeof promoStatus); setPromoPage(1); }}>
            <option value="all">Mọi trạng thái</option>
            <option value="active">Đang chạy</option>
            <option value="inactive">Đang tắt</option>
          </select>
        </div>

        <div className="ap-table-wrap">
          {!promoRows.length ? (
            <div className="ap-empty-box">
              <Ticket size={40} weight="duotone" />
              <strong>Chưa có mã ưu đãi phù hợp</strong>
              <p>Tạo mã giảm giá mới hoặc điều chỉnh bộ lọc để xem các chương trình đang cấu hình.</p>
            </div>
          ) : (
            <table className="ap-table">
              <thead>
                <tr>
                  <th>Mã ưu đãi</th>
                  <th>Tiêu đề chương trình</th>
                  <th>Loại & Mức giảm</th>
                  <th>Điều kiện áp dụng</th>
                  <th>Đã dùng</th>
                  <th>Trạng thái</th>
                  <th>Thao tác</th>
                </tr>
              </thead>
              <tbody>
                {promoRows.map(p => (
                  <tr key={p.code}>
                    <td><strong>{p.code}</strong></td>
                    <td>{p.title}</td>
                    <td>
                      {p.type === 'freeship'
                        ? 'Miễn phí ship'
                        : p.type === 'fixed'
                          ? `Giảm ${money(p.fixedAmount)}`
                          : `Giảm ${p.percent}% (tối đa ${money(p.maximum)})`}
                    </td>
                    <td>
                      Đơn từ {money(p.minimum)}
                      {p.maxPerPhone > 0 ? ` · ${p.maxPerPhone} lượt/SĐT` : ''}
                    </td>
                    <td>{p.usedCount ?? 0}{p.maxUses > 0 ? ` / ${p.maxUses}` : ''}</td>
                    <td>
                      <span className={`ap-badge ${p.active ? 'green' : 'neutral'}`}>
                        {p.active ? 'Đang chạy' : 'Tắt'}
                      </span>
                    </td>
                    <td>
                      {can(role, 'promotions.write') && (
                        <div className="ap-toolbar">
                          <button type="button" className="ap-btn sm" onClick={() => setEditPromo(p)}>
                            <PencilSimple size={13} /> Sửa
                          </button>
                          {p.code !== 'VUON10' && (
                            <button
                              type="button"
                              className="ap-btn sm danger"
                              onClick={async () => {
                                await adminApi.deletePromotion(token, p.code);
                                onNotify(`Đã xóa mã ${p.code}`);
                                await load();
                              }}
                            >
                              Xóa
                            </button>
                          )}
                        </div>
                      )}
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          )}
        </div>

        <PaginationBar page={promoPage} total={filteredPromos.length} label="chương trình" onChange={setPromoPage} />
      </div>

      {editPromo && (
        <Modal title="Thiết lập mã ưu đãi" onClose={() => setEditPromo(null)}>
          <form onSubmit={savePromo} className="ap-form-grid">
            <div className="ap-field">
              <label htmlFor="pr-code">Mã Code</label>
              <input id="pr-code" className="ap-input" required pattern="[A-Za-z0-9_-]{3,30}" value={editPromo.code} onChange={e => setEditPromo({ ...editPromo, code: e.target.value.toUpperCase() })} />
            </div>
            <div className="ap-field">
              <label htmlFor="pr-type">Hình thức</label>
              <select id="pr-type" className="ap-select" value={editPromo.type} onChange={e => setEditPromo({ ...editPromo, type: e.target.value as PromotionAdmin['type'] })}>
                <option value="percent">Giảm %</option>
                <option value="fixed">Giảm tiền cố định</option>
                <option value="freeship">Miễn phí giao hàng</option>
              </select>
            </div>
            <div className="ap-field wide">
              <label htmlFor="pr-title">Tiêu đề hiển thị</label>
              <input id="pr-title" className="ap-input" required value={editPromo.title} onChange={e => setEditPromo({ ...editPromo, title: e.target.value })} />
            </div>
            {editPromo.type === 'percent' && (
              <div className="ap-field">
                <label htmlFor="pr-pct">% Giảm</label>
                <input id="pr-pct" className="ap-input" type="number" min={1} max={90} value={editPromo.percent} onChange={e => setEditPromo({ ...editPromo, percent: Number(e.target.value) })} />
              </div>
            )}
            {editPromo.type === 'fixed' && (
              <div className="ap-field">
                <label htmlFor="pr-fixed">Số tiền giảm (đ)</label>
                <input id="pr-fixed" className="ap-input" type="number" min={1000} value={editPromo.fixedAmount} onChange={e => setEditPromo({ ...editPromo, fixedAmount: Number(e.target.value) })} />
              </div>
            )}
            <div className="ap-field">
              <label htmlFor="pr-min">Đơn tối thiểu (đ)</label>
              <input id="pr-min" className="ap-input" type="number" min={0} value={editPromo.minimum} onChange={e => setEditPromo({ ...editPromo, minimum: Number(e.target.value) })} />
            </div>
            <div className="ap-field">
              <label htmlFor="pr-max">Giảm tối đa (0 = không giới hạn)</label>
              <input id="pr-max" className="ap-input" type="number" min={0} value={editPromo.maximum} onChange={e => setEditPromo({ ...editPromo, maximum: Number(e.target.value) })} />
            </div>
            <div className="ap-field">
              <label htmlFor="pr-uses">Tổng lượt tối đa (0 = vô hạn)</label>
              <input id="pr-uses" className="ap-input" type="number" min={0} value={editPromo.maxUses} onChange={e => setEditPromo({ ...editPromo, maxUses: Number(e.target.value) })} />
            </div>
            <div className="ap-field">
              <label htmlFor="pr-phone">Lượt / SĐT (0 = vô hạn)</label>
              <input id="pr-phone" className="ap-input" type="number" min={0} value={editPromo.maxPerPhone} onChange={e => setEditPromo({ ...editPromo, maxPerPhone: Number(e.target.value) })} />
            </div>
            <div className="ap-field">
              <label htmlFor="pr-start">Bắt đầu áp dụng (ISO, trống = ngay)</label>
              <input id="pr-start" className="ap-input" value={editPromo.startsAt} onChange={e => setEditPromo({ ...editPromo, startsAt: e.target.value })} placeholder="2026-12-01T00:00:00+07:00" />
            </div>
            <div className="ap-field">
              <label htmlFor="pr-end">Kết thúc áp dụng (ISO, trống = vô hạn)</label>
              <input id="pr-end" className="ap-input" value={editPromo.expiresAt} onChange={e => setEditPromo({ ...editPromo, expiresAt: e.target.value })} placeholder="2026-12-31T23:59:59+07:00" />
            </div>
            {categories.length > 0 && (
              <div className="ap-field wide">
                <label>Nhóm hàng áp dụng (không chọn = toàn cửa hàng)</label>
                <div style={{ display: 'flex', flexWrap: 'wrap', gap: 6 }}>
                  {categories.map(c => {
                    const checked = (editPromo.categoryIds || []).includes(c.id);
                    return (
                      <button
                        key={c.id}
                        type="button"
                        className={`ap-btn sm ${checked ? 'primary' : ''}`}
                        onClick={() => {
                          const cur = editPromo.categoryIds || [];
                          const next = checked ? cur.filter(x => x !== c.id) : [...cur, c.id];
                          setEditPromo({ ...editPromo, categoryIds: next });
                        }}
                      >
                        {c.name}
                      </button>
                    );
                  })}
                </div>
              </div>
            )}
            <label className="ap-field wide" style={{ flexDirection: 'row', alignItems: 'center', gap: 8 }}>
              <input type="checkbox" checked={editPromo.active} onChange={e => setEditPromo({ ...editPromo, active: e.target.checked })} />
              Kích hoạt mã ưu đãi
            </label>
            <button type="submit" className="ap-btn primary ap-field wide">Lưu chương trình</button>
          </form>
        </Modal>
      )}
    </>
  );
}
