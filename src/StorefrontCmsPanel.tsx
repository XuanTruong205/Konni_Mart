import React, { useCallback, useEffect, useState } from 'react';
import { formatAdminCell, formatMoneyVnd } from './admin-format';
import './catalog.css';

interface CmsBanner {
  id: string;
  title: string;
  image: string;
  target: string;
  active: boolean;
}

interface CmsBlock {
  id: string;
  visible: boolean;
  order: number;
}

interface CmsContent {
  storeName?: string;
  announcement?: string;
  heroEyebrow?: string;
  heroTitle?: string;
  heroSubtitle?: string;
  banners?: CmsBanner[];
  blocks?: CmsBlock[];
  featuredProductIds?: string[];
  deliveryPolicyNote?: string;
  privacyPolicyNote?: string;
}

interface CmsRevision {
  id: number;
  branch_id: string | null;
  status: string;
  title_note: string;
  content_json: CmsContent;
  published_at?: string | null;
  created_at?: string;
}

interface PolicyRecord {
  id: string;
  policy_type: 'delivery' | 'weight_substitution' | 'return_refund' | 'privacy';
  version_number: number;
  status: string;
  title: string;
  content_markdown: string;
  effective_from?: string | null;
}

interface MiniAppWorkspacePayload {
  publishedCms: CmsRevision | null;
  revisions: CmsRevision[];
  policies: PolicyRecord[];
  categories: { id: string; name: string }[];
  products: { id: string; name: string; sku_code: string; image_url: string; price_vnd: number }[];
}

const DEFAULT_BANNERS: CmsBanner[] = [
  {
    id: 'hero-main',
    title: 'Rau củ tươi mỗi ngày',
    image: 'https://images.unsplash.com/photo-1542838132-92c53300491e?auto=format&fit=crop&w=1400&q=85',
    target: 'vegetables',
    active: true,
  },
  {
    id: 'side-fruit',
    title: 'Trái cây tươi theo mùa',
    image: 'https://images.unsplash.com/photo-1619566636858-adf3ef46400b?auto=format&fit=crop&w=600&q=85',
    target: 'fruits',
    active: true,
  },
];

const BLOCK_META: Record<string, { title: string; subtitle: string }> = {
  hero: { title: 'Banner mở đầu & Lời chào', subtitle: 'Khối đầu trang chủ Zalo Mini App' },
  benefits: { title: 'Thanh Cam kết dịch vụ', subtitle: '4 điểm nổi bật dưới Hero' },
  categories: { title: 'Mua sắm theo ngành hàng', subtitle: 'Lưới ngành hàng Sữa, Bỉm, Ăn dặm, Mỹ phẩm Nhật' },
  sale: { title: 'Ưu đãi Hàng nội địa Nhật', subtitle: 'Các sản phẩm có giá niêm yết gạch ngang' },
  featured: { title: 'Gợi ý Mẹ & Bé · Combo đi sinh', subtitle: 'Nhóm sản phẩm nổi bật tự chọn' },
};

const POLICY_DOMAINS: {
  type: PolicyRecord['policy_type'];
  label: string;
  defaultTitle: string;
  defaultBody: string;
}[] = [
  {
    type: 'delivery',
    label: 'Giao hàng & Phí vận chuyển',
    defaultTitle: 'Chính sách Giao hàng & Phí ship Konni Mart Cam Ranh',
    defaultBody: 'Giao nhanh tận nơi tại TP. Cam Ranh theo khung giờ khách chọn. Miễn phí giao hàng cho đơn đạt ngưỡng Freeship của từng khu vực.',
  },
  {
    type: 'weight_substitution',
    label: 'Xử lý hết hàng & Thay thế món',
    defaultTitle: 'Chính sách xử lý hết hàng & đổi món thay thế',
    defaultBody: 'Không tự ý đổi Sữa công thức, Bỉm theo size hoặc Thực phẩm chức năng khi chưa có sự xác nhận trực tiếp từ khách hàng qua Zalo 0906 50 01 04.',
  },
  {
    type: 'return_refund',
    label: 'Đổi trả & Hoàn tiền',
    defaultTitle: 'Chính sách Đổi trả & Hoàn tiền Hàng nội địa Nhật Bản',
    defaultBody: 'Hỗ trợ đổi trả trong vòng 7 ngày đối với sản phẩm nguyên seal hoặc báo lỗi móp méo/rò rỉ trong 24 giờ kể từ lúc nhận hàng kèm ảnh/clip mở hộp.',
  },
  {
    type: 'privacy',
    label: 'Bảo mật & Dữ liệu cá nhân',
    defaultTitle: 'Chính sách Bảo mật thông tin khách hàng',
    defaultBody: 'Thông tin người nhận hàng chỉ được dùng để giao đơn và hỗ trợ sau bán; số điện thoại được kiểm soát quyền truy cập.',
  },
];

function hydrateCmsContent(raw?: CmsContent | null) {
  const canonicalIds = ['hero', 'benefits', 'categories', 'sale', 'featured'];
  const rawBlocks = Array.isArray(raw?.blocks) ? raw.blocks : [];
  return {
    storeName: raw?.storeName || 'KONNI MART CAM RANH',
    announcement: raw?.announcement ?? 'Hàng nội địa Nhật Bản · Mẹ & Bé · Sữa - Bỉm - Ăn dặm · Zalo 0906 50 01 04',
    heroEyebrow: raw?.heroEyebrow ?? 'HỆ THỐNG SIÊU THỊ NHẬT BẢN',
    heroTitle: raw?.heroTitle ?? 'Hàng nội địa Nhật Bản · Đồ dùng Mẹ & Bé — Combo đi sinh',
    heroSubtitle:
      raw?.heroSubtitle ?? 'Rau củ đúng mùa, thực phẩm chọn lọc. Một giỏ tươi ngon cho cả nhà.',
    banners:
      Array.isArray(raw?.banners) && raw.banners.length > 0
        ? raw.banners.map((b) => ({ ...b }))
        : DEFAULT_BANNERS.map((b) => ({ ...b })),
    blocks: canonicalIds.map((id, order) => {
      const m = rawBlocks.find((b) => b.id === id);
      return { id, visible: m ? m.visible !== false : true, order };
    }),
    featuredProductIds: Array.isArray(raw?.featuredProductIds)
      ? [...raw.featuredProductIds]
      : ['salmon', 'milk', 'bread', 'juice'],
    deliveryPolicyNote: raw?.deliveryPolicyNote ?? '',
    privacyPolicyNote: raw?.privacyPolicyNote ?? '',
  };
}

export function StorefrontCmsPanel({
  branch,
  token,
  activeTab = 'cms',
  onExpired,
}: {
  branch: string;
  token: string;
  activeTab?: 'cms' | 'policies';
  onExpired?: () => void;
}) {
  const [data, setData] = useState<MiniAppWorkspacePayload>();
  const [loadError, setLoadError] = useState('');
  const [revision, setRevision] = useState(0);
  const [toast, setToast] = useState<{ text: string; isError?: boolean } | null>(null);

  // CMS Form State
  const [titleNote, setTitleNote] = useState('Cập nhật trang chủ Mini App');
  const [announcement, setAnnouncement] = useState('');
  const [heroEyebrow, setHeroEyebrow] = useState('');
  const [heroTitle, setHeroTitle] = useState('');
  const [heroSubtitle, setHeroSubtitle] = useState('');
  const [banners, setBanners] = useState<CmsBanner[]>(DEFAULT_BANNERS);
  const [blocks, setBlocks] = useState<CmsBlock[]>([]);
  const [featuredIds, setFeaturedIds] = useState<string[]>([]);
  const [deliveryPolicyNote, setDeliveryPolicyNote] = useState('');
  const [privacyPolicyNote, setPrivacyPolicyNote] = useState('');
  const [publishingCms, setPublishingCms] = useState(false);
  const [rollingBackId, setRollingBackId] = useState<number | null>(null);

  // Policy Editor Drawer
  const [editingPolicy, setEditingPolicy] = useState<{
    policyType: PolicyRecord['policy_type'];
    label: string;
    title: string;
    contentMarkdown: string;
  } | null>(null);
  const [savingPolicy, setSavingPolicy] = useState(false);
  const [policyErr, setPolicyErr] = useState('');

  const refresh = useCallback(() => setRevision((v) => v + 1), []);

  useEffect(() => {
    if (!token) return;
    const controller = new AbortController();
    setLoadError('');

    fetch('/api/v1/admin/miniapp/workspace?branch_id=' + encodeURIComponent(branch), {
      headers: { Authorization: 'Bearer ' + token },
      signal: controller.signal,
      cache: 'no-store',
    })
      .then(async (res) => {
        if (controller.signal.aborted) return;
        if (res.status === 401) {
          onExpired?.();
          return;
        }
        const body = await res.json().catch(() => ({}));
        if (!res.ok) {
          throw new Error(body.error?.message || 'Không tải được cấu hình Zalo Mini App.');
        }
        if (controller.signal.aborted) return;
        setData(body);
        const hydrated = hydrateCmsContent(body.publishedCms?.content_json);
        setAnnouncement(hydrated.announcement);
        setHeroEyebrow(hydrated.heroEyebrow);
        setHeroTitle(hydrated.heroTitle);
        setHeroSubtitle(hydrated.heroSubtitle);
        setBanners(hydrated.banners);
        setBlocks(hydrated.blocks);
        setFeaturedIds(hydrated.featuredProductIds);
        setDeliveryPolicyNote(hydrated.deliveryPolicyNote);
        setPrivacyPolicyNote(hydrated.privacyPolicyNote);
      })
      .catch((err) => {
        if (!controller.signal.aborted) {
          setLoadError(err instanceof Error ? err.message : 'Chưa kết nối được máy chủ.');
        }
      });

    return () => controller.abort();
  }, [branch, token, revision, onExpired]);

  useEffect(() => {
    function onKey(e: KeyboardEvent) {
      if (e.key === 'Escape') setEditingPolicy(null);
    }
    window.addEventListener('keydown', onKey);
    return () => window.removeEventListener('keydown', onKey);
  }, []);

  function toggleFeatured(id: string) {
    setFeaturedIds((prev) =>
      prev.includes(id) ? prev.filter((item) => item !== id) : [...prev, id].slice(0, 12)
    );
  }

  function updateBanner(index: number, patch: Partial<CmsBanner>) {
    setBanners((prev) => prev.map((b, i) => (i === index ? { ...b, ...patch } : b)));
  }

  function addBanner() {
    setBanners((prev) => [
      ...prev,
      {
        id: `banner-${prev.length + 1}-${Date.now().toString().slice(-3)}`,
        title: 'Ưu đãi mới tại Konni Mart',
        image: 'https://images.unsplash.com/photo-1542838132-92c53300491e?auto=format&fit=crop&w=1000&q=85',
        target: 'all',
        active: true,
      },
    ]);
  }

  function removeBanner(index: number) {
    setBanners((prev) => (prev.length > 1 ? prev.filter((_, i) => i !== index) : prev));
  }

  async function publishCms(e: React.FormEvent) {
    e.preventDefault();
    if (!token || publishingCms) return;
    setPublishingCms(true);
    setToast(null);
    try {
      const res = await fetch(
        `/api/v1/admin/miniapp/cms/publish?branch_id=${encodeURIComponent(branch)}`,
        {
          method: 'POST',
          headers: {
            Authorization: 'Bearer ' + token,
            'Content-Type': 'application/json',
          },
          body: JSON.stringify({
            titleNote: titleNote.trim() || 'Cập nhật trang chủ Mini App',
            content: {
              storeName: 'KONNI MART',
              announcement,
              heroEyebrow,
              heroTitle,
              heroSubtitle,
              banners,
              blocks,
              featuredProductIds: featuredIds,
              deliveryPolicyNote,
              privacyPolicyNote,
            },
          }),
        }
      );
      if (res.status === 401) {
        onExpired?.();
        return;
      }
      const body = await res.json().catch(() => ({}));
      if (!res.ok) throw new Error(body.error?.message || 'Chưa xuất bản được trang chủ Mini App.');
      setToast({ text: 'Đã xuất bản giao diện Trang chủ mới lên Zalo Mini App!' });
      refresh();
    } catch (err) {
      setToast({
        text: err instanceof Error ? err.message : 'Lỗi xuất bản nội dung Mini App.',
        isError: true,
      });
    } finally {
      setPublishingCms(false);
    }
  }

  async function rollbackCms(revisionId: number) {
    if (!token || rollingBackId != null) return;
    setRollingBackId(revisionId);
    setToast(null);
    try {
      const res = await fetch(
        `/api/v1/admin/miniapp/cms/rollback?branch_id=${encodeURIComponent(branch)}`,
        {
          method: 'POST',
          headers: {
            Authorization: 'Bearer ' + token,
            'Content-Type': 'application/json',
          },
          body: JSON.stringify({ revisionId }),
        }
      );
      if (res.status === 401) {
        onExpired?.();
        return;
      }
      const body = await res.json().catch(() => ({}));
      if (!res.ok) throw new Error(body.error?.message || 'Chưa khôi phục được phiên bản.');
      setToast({ text: `Đã khôi phục trang chủ Mini App về phiên bản #${revisionId}.` });
      refresh();
    } catch (err) {
      setToast({
        text: err instanceof Error ? err.message : 'Lỗi khôi phục phiên bản.',
        isError: true,
      });
    } finally {
      setRollingBackId(null);
    }
  }

  async function submitPolicyForm(e: React.FormEvent) {
    e.preventDefault();
    if (!editingPolicy || !token || savingPolicy) return;
    setSavingPolicy(true);
    setPolicyErr('');
    try {
      const res = await fetch(
        `/api/v1/admin/miniapp/policies/publish?branch_id=${encodeURIComponent(branch)}`,
        {
          method: 'POST',
          headers: {
            Authorization: 'Bearer ' + token,
            'Content-Type': 'application/json',
          },
          body: JSON.stringify({
            policyType: editingPolicy.policyType,
            title: editingPolicy.title.trim(),
            contentMarkdown: editingPolicy.contentMarkdown.trim(),
          }),
        }
      );
      if (res.status === 401) {
        onExpired?.();
        return;
      }
      const body = await res.json().catch(() => ({}));
      if (!res.ok) throw new Error(body.error?.message || 'Chưa xuất bản được chính sách.');
      setToast({
        text: `Đã xuất bản phiên bản mới (v${body.version_number}) cho "${editingPolicy.label}".`,
      });
      setEditingPolicy(null);
      refresh();
    } catch (err) {
      setPolicyErr(err instanceof Error ? err.message : 'Lỗi xuất bản chính sách.');
    } finally {
      setSavingPolicy(false);
    }
  }

  if (loadError) {
    return (
      <div className="alert-banner" role="alert">
        <span>{loadError}</span>
        <button type="button" className="button sm" onClick={refresh}>
          Thử lại
        </button>
      </div>
    );
  }

  if (!data) {
    return (
      <div className="skeleton-stack">
        <div className="skeleton-line" style={{ height: 70 }} />
        <div className="skeleton-line" style={{ height: 220 }} />
      </div>
    );
  }

  const publishedPolicyByType = new Map<string, PolicyRecord>();
  for (const p of data.policies ?? []) {
    if (p.status === 'published' && !publishedPolicyByType.has(p.policy_type)) {
      publishedPolicyByType.set(p.policy_type, p);
    }
  }

  return (
    <>
      {toast && (
        <div className={toast.isError ? 'cat-toast is-error' : 'cat-toast'} role="status">
          <span>{toast.text}</span>
          <button type="button" onClick={() => setToast(null)}>
            Đóng
          </button>
        </div>
      )}

      {activeTab === 'policies' ? (
        <div className="cms-editor-stack">
          <div className="policy-cards-grid">
            {POLICY_DOMAINS.map((dom) => {
              const current = publishedPolicyByType.get(dom.type);
              return (
                <article key={dom.type} className="policy-card">
                  <div className="policy-card-head">
                    <div>
                      <small style={{ color: 'var(--muted)', fontWeight: 600 }}>{dom.label}</small>
                      <h2 style={{ fontSize: 16, marginTop: 3 }}>
                        {current?.title || dom.defaultTitle}
                      </h2>
                    </div>
                    <span className={current ? 'status-pill emerald' : 'status-pill'}>
                      {current ? `Đang áp dụng v${current.version_number}` : 'Mặc định hệ thống'}
                    </span>
                  </div>

                  <p className="policy-card-body">
                    {current?.content_markdown || dom.defaultBody}
                  </p>

                  <div className="policy-card-foot">
                    <span>
                      {current?.effective_from
                        ? `Hiệu lực từ ${formatAdminCell('created_at', current.effective_from)}`
                        : 'Chưa xuất bản phiên bản tùy chỉnh'}
                    </span>
                    <button
                      type="button"
                      className="button sm primary"
                      onClick={() => {
                        setPolicyErr('');
                        setEditingPolicy({
                          policyType: dom.type,
                          label: dom.label,
                          title: current?.title || dom.defaultTitle,
                          contentMarkdown: current?.content_markdown || dom.defaultBody,
                        });
                      }}
                    >
                      Sửa &amp; Xuất bản bản mới
                    </button>
                  </div>
                </article>
              );
            })}
          </div>
        </div>
      ) : (
        <form onSubmit={publishCms} className="cms-editor-stack">
          {/* Publish Toolbar */}
          <div className="cms-publish-bar">
            <div className="cms-publish-note">
              <label htmlFor="cms-title-note">Ghi chú xuất bản</label>
              <input
                id="cms-title-note"
                type="text"
                placeholder="VD: Đổi banner cuối tuần"
                value={titleNote}
                onChange={(e) => setTitleNote(e.target.value)}
                required
              />
            </div>
            <div style={{ display: 'flex', gap: 8, flexWrap: 'wrap' }}>
              <button type="button" className="button subtle" onClick={refresh}>
                Khôi phục nháp đang sửa
              </button>
              <button type="submit" className="button primary" disabled={publishingCms}>
                {publishingCms ? 'Đang xuất bản…' : 'Xuất bản lên Zalo Mini App'}
              </button>
            </div>
          </div>

          {/* 1. Hero & Announcement */}
          <section className="card">
            <div className="panel-heading">
              <div>
                <h2>1. Thanh thông báo &amp; Khối chào mừng Trang chủ</h2>
                <p>Hiển thị trực tiếp ở phần đầu màn hình trang chủ Zalo Mini App</p>
              </div>
              {data.publishedCms && (
                <span className="status-pill emerald">
                  Đang chạy bản #{data.publishedCms.id}
                </span>
              )}
            </div>

            <div style={{ display: 'grid', gap: 12, marginTop: 12 }}>
              <div className="cat-grid-2">
                <label className="cat-field">
                  <span>Thanh thông báo đầu trang (Announcement)</span>
                  <input
                    type="text"
                    placeholder="VD: Tươi từ vườn · Freeship đơn từ 300.000đ"
                    value={announcement}
                    onChange={(e) => setAnnouncement(e.target.value)}
                  />
                </label>
                <label className="cat-field">
                  <span>Nhãn mở đầu ngắn (Hero Eyebrow)</span>
                  <input
                    type="text"
                    placeholder="VD: CHỌN TƯƠI. SỐNG LÀNH."
                    value={heroEyebrow}
                    onChange={(e) => setHeroEyebrow(e.target.value)}
                  />
                </label>
              </div>

              <label className="cat-field">
                <span>Tiêu đề chính Banner đầu trang (Hero Title) *</span>
                <input
                  type="text"
                  value={heroTitle}
                  onChange={(e) => setHeroTitle(e.target.value)}
                  required
                />
              </label>

              <label className="cat-field">
                <span>Mô tả phụ bên dưới tiêu đề (Hero Subtitle)</span>
                <input
                  type="text"
                  value={heroSubtitle}
                  onChange={(e) => setHeroSubtitle(e.target.value)}
                />
              </label>
            </div>
          </section>

          {/* 2. Banners */}
          <section className="card">
            <div className="panel-heading">
              <div>
                <h2>2. Banner chiến dịch Trang chủ</h2>
                <p>Banner đầu tiên làm ảnh chính (Hero); các banner tiếp theo hiện ở cột bên phải. Ảnh bắt buộc dùng link https://</p>
              </div>
              {banners.length < 6 && (
                <button type="button" className="button subtle" onClick={addBanner}>
                  + Thêm banner phụ
                </button>
              )}
            </div>

            <div className="cms-banner-list" style={{ marginTop: 12 }}>
              {banners.map((banner, idx) => (
                <div key={banner.id + idx} className="cms-banner-card">
                  <div className="cms-banner-preview">
                    {banner.image ? <img src={banner.image} alt={banner.title} /> : null}
                  </div>
                  <div className="cms-banner-fields">
                    <div className="cat-grid-2">
                      <label className="cat-field">
                        <span>Tiêu đề Banner #{idx + 1} *</span>
                        <input
                          type="text"
                          value={banner.title}
                          onChange={(e) => updateBanner(idx, { title: e.target.value })}
                          required
                        />
                      </label>
                      <label className="cat-field">
                        <span>Khi khách chạm sẽ mở</span>
                        <select
                          value={banner.target}
                          onChange={(e) => updateBanner(idx, { target: e.target.value })}
                        >
                          <option value="all">Tất cả sản phẩm</option>
                          <option value="sale">Sản phẩm đang giảm giá</option>
                          {data.categories.map((cat) => (
                            <option key={cat.id} value={cat.id}>
                              Ngành: {cat.name}
                            </option>
                          ))}
                        </select>
                      </label>
                    </div>
                    <label className="cat-field">
                      <span>Đường dẫn ảnh Banner (bắt buộc https://) *</span>
                      <input
                        type="url"
                        placeholder="https://images.unsplash.com/..."
                        value={banner.image}
                        onChange={(e) => updateBanner(idx, { image: e.target.value })}
                        required
                      />
                    </label>
                  </div>
                  <div style={{ display: 'flex', flexDirection: 'column', gap: 10, alignItems: 'flex-end' }}>
                    <div className="cat-switch-wrap">
                      <button
                        type="button"
                        role="switch"
                        aria-checked={banner.active}
                        aria-label={`Hiển thị Banner ${banner.title}`}
                        className="cat-switch"
                        onClick={() => updateBanner(idx, { active: !banner.active })}
                      >
                        <span className="cat-switch-thumb" />
                      </button>
                      <span className="cat-switch-text">{banner.active ? 'Hiện' : 'Ẩn'}</span>
                    </div>
                    {banners.length > 1 && idx > 0 && (
                      <button
                        type="button"
                        className="button sm subtle"
                        onClick={() => removeBanner(idx)}
                      >
                        Xóa
                      </button>
                    )}
                  </div>
                </div>
              ))}
            </div>
          </section>

          {/* 3. Blocks & Featured Products */}
          <section className="card">
            <div className="panel-heading">
              <div>
                <h2>3. Bố cục Khối trang chủ &amp; Sản phẩm "Gợi ý cho bếp nhà"</h2>
                <p>Bật/tắt các khối hiển thị trên trang chủ và chọn tối đa 12 sản phẩm nổi bật (đang chọn {featuredIds.length})</p>
              </div>
            </div>

            <div className="cms-blocks-grid" style={{ marginTop: 12 }}>
              {blocks.map((block) => {
                const meta = BLOCK_META[block.id] ?? { title: block.id, subtitle: '' };
                return (
                  <div key={block.id} className="cms-block-item">
                    <div>
                      <strong>{meta.title}</strong>
                      <small>{meta.subtitle}</small>
                    </div>
                    <button
                      type="button"
                      role="switch"
                      aria-checked={block.visible}
                      aria-label={`Hiển thị khối ${meta.title}`}
                      className="cat-switch"
                      onClick={() =>
                        setBlocks((prev) =>
                          prev.map((b) => (b.id === block.id ? { ...b, visible: !b.visible } : b))
                        )
                      }
                    >
                      <span className="cat-switch-thumb" />
                    </button>
                  </div>
                );
              })}
            </div>

            <div style={{ marginTop: 16 }}>
              <span className="cat-section-label" style={{ display: 'block', marginBottom: 8 }}>
                Chọn sản phẩm hiển thị trong "Gợi ý cho bếp nhà" ({featuredIds.length}/12)
              </span>
              <div className="cms-featured-grid">
                {data.products.map((prod) => {
                  const picked = featuredIds.includes(prod.id);
                  return (
                    <button
                      key={prod.id}
                      type="button"
                      className={picked ? 'cms-featured-chip is-picked' : 'cms-featured-chip'}
                      onClick={() => toggleFeatured(prod.id)}
                    >
                      <div className="cat-thumb">
                        {prod.image_url ? (
                          <img
                            src={prod.image_url}
                            alt=""
                            onError={(e) => {
                              e.currentTarget.style.display = 'none';
                            }}
                          />
                        ) : null}
                      </div>
                      <div>
                        <strong>{prod.name}</strong>
                        <small>{formatMoneyVnd(Number(prod.price_vnd || 0))}</small>
                      </div>
                    </button>
                  );
                })}
              </div>
            </div>
          </section>

          {/* 4. Revision History & Instant Rollback */}
          <section className="card">
            <div className="panel-heading">
              <div>
                <h2>Lịch sử Xuất bản Trang chủ &amp; Khôi phục nhanh</h2>
                <p>Khôi phục tức thì về bất kỳ phiên bản giao diện nào trước đây chỉ bằng 1 chạm</p>
              </div>
            </div>

            {data.revisions.length ? (
              <div className="table-scroll" style={{ marginTop: 10 }}>
                <table>
                  <thead>
                    <tr>
                      <th scope="col">Mã bản</th>
                      <th scope="col">Ghi chú phiên bản</th>
                      <th scope="col">Trạng thái</th>
                      <th scope="col">Thời điểm xuất bản</th>
                      <th scope="col">Thao tác</th>
                    </tr>
                  </thead>
                  <tbody>
                    {data.revisions.map((rev) => (
                      <tr key={rev.id}>
                        <td>
                          <span className="code-cell">#{rev.id}</span>
                        </td>
                        <td>
                          <strong>{rev.title_note || 'Phiên bản CMS'}</strong>
                        </td>
                        <td>
                          <span
                            className={
                              rev.status === 'published' ? 'status-pill emerald' : 'status-pill'
                            }
                          >
                            {formatAdminCell('status', rev.status)}
                          </span>
                        </td>
                        <td>
                          {formatAdminCell('published_at', rev.published_at || rev.created_at || '')}
                        </td>
                        <td>
                          {rev.status === 'published' ? (
                            <span style={{ fontSize: 12, color: 'var(--muted)' }}>Đang chạy trên App</span>
                          ) : (
                            <button
                              type="button"
                              className="button sm subtle"
                              disabled={rollingBackId === rev.id}
                              onClick={() => void rollbackCms(rev.id)}
                            >
                              {rollingBackId === rev.id ? 'Đang khôi phục…' : 'Khôi phục bản này'}
                            </button>
                          )}
                        </td>
                      </tr>
                    ))}
                  </tbody>
                </table>
              </div>
            ) : (
              <div className="empty-state">Chưa có lịch sử xuất bản CMS.</div>
            )}
          </section>
        </form>
      )}

      {/* Policy Edit Drawer */}
      {editingPolicy && (
        <>
          <button
            type="button"
            className="drawer-backdrop"
            aria-label="Đóng trình sửa chính sách"
            onClick={() => setEditingPolicy(null)}
          />
          <aside className="detail-drawer cat-drawer" aria-label={'Sửa ' + editingPolicy.label}>
            <div className="drawer-header">
              <div>
                <small>Xuất bản phiên bản mới sang Mini App (/api/v1/policies)</small>
                <h2>{editingPolicy.label}</h2>
              </div>
              <button
                type="button"
                className="button sm subtle"
                onClick={() => setEditingPolicy(null)}
              >
                Đóng
              </button>
            </div>

            <form className="cat-drawer-form" onSubmit={submitPolicyForm}>
              <div className="cat-drawer-scroll">
                <div className="cat-drawer-section">
                  <label className="cat-field">
                    <span>Tiêu đề chính sách hiển thị cho khách *</span>
                    <input
                      type="text"
                      value={editingPolicy.title}
                      onChange={(e) =>
                        setEditingPolicy((p) => (p ? { ...p, title: e.target.value } : p))
                      }
                      required
                    />
                  </label>
                  <label className="cat-field">
                    <span>Nội dung chính sách chi tiết *</span>
                    <textarea
                      rows={11}
                      style={{ minHeight: 240 }}
                      value={editingPolicy.contentMarkdown}
                      onChange={(e) =>
                        setEditingPolicy((p) => (p ? { ...p, contentMarkdown: e.target.value } : p))
                      }
                      required
                    />
                  </label>
                </div>

                {policyErr && (
                  <div className="alert-banner" role="alert">
                    <span>{policyErr}</span>
                  </div>
                )}
              </div>

              <div className="cat-drawer-footer">
                <span style={{ fontSize: 12, color: 'var(--muted)' }}>
                  Tự động lưu lịch sử phiên bản cũ
                </span>
                <div style={{ display: 'flex', gap: 8 }}>
                  <button
                    type="button"
                    className="button subtle"
                    onClick={() => setEditingPolicy(null)}
                  >
                    Hủy
                  </button>
                  <button type="submit" className="button primary" disabled={savingPolicy}>
                    {savingPolicy ? 'Đang xuất bản…' : 'Xuất bản phiên bản mới'}
                  </button>
                </div>
              </div>
            </form>
          </aside>
        </>
      )}
    </>
  );
}
