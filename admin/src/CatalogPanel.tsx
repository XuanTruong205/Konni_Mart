import React, { useCallback, useEffect, useId, useState } from 'react';
import { formatAdminCell, formatMoneyVnd } from './admin-format';
import './catalog.css';

export interface CatalogCategory {
  id: string;
  name: string;
  subtitle?: string;
  image_url?: string;
  fresh_claim_window_hours: number;
  sort_order: number;
  active: boolean;
  product_count: number;
  selling_count: number;
}

export interface CatalogProduct {
  id: string;
  sku_code: string;
  category_id: string;
  name: string;
  brand?: string | null;
  origin?: string | null;
  unit_label: string;
  sale_mode: 'unit' | 'weight' | string;
  price_per_kg_vnd?: number | null;
  estimated_weight_grams?: number | null;
  storage_mode: 'ambient' | 'chilled' | 'frozen' | string;
  substitution_policy: string;
  base_price_vnd: number;
  regular_price_vnd: number;
  promo_price_vnd?: number | null;
  price_vnd: number;
  compare_at_price_vnd?: number | null;
  image_url?: string;
  description?: string | null;
  tags?: string[] | null;
  on_hand_qty: number;
  reserved_qty: number;
  quarantined_qty: number;
  stock: number;
  reorder_point: number;
  active: boolean;
  is_selling: boolean;
}

interface WorkspacePayload {
  branch: { id: string; name: string };
  categories: CatalogCategory[];
  products: CatalogProduct[];
}

type ProductFilter = 'all' | 'selling' | 'paused' | 'low_stock' | 'out_of_stock';

interface ProductFormState {
  mode: 'create' | 'edit';
  id: string;
  skuCode: string;
  name: string;
  categoryId: string;
  unitLabel: string;
  origin: string;
  brand: string;
  saleMode: 'unit' | 'weight';
  pricePerKgVnd: string;
  estimatedWeightGrams: string;
  regularPriceVnd: string;
  compareAtPriceVnd: string;
  storageMode: 'ambient' | 'chilled' | 'frozen';
  substitutionPolicy: 'standard' | 'explicit_customer_approval_only' | 'no_substitution';
  imageUrl: string;
  description: string;
  tagsText: string;
  initialStock: string;
  stockDelta: string;
  reorderPoint: string;
  isSelling: boolean;
}

interface CategoryFormState {
  mode: 'create' | 'edit';
  id: string;
  name: string;
  subtitle: string;
  imageUrl: string;
  freshClaimWindowHours: string;
  sortOrder: string;
  active: boolean;
}

const numberFmt = new Intl.NumberFormat('vi-VN');

const normalizeText = (text: string) =>
  text
    .toLocaleLowerCase('vi')
    .normalize('NFD')
    .replace(/\p{M}/gu, '')
    .replace(/đ/g, 'd');

function slugPreview(text: string): string {
  return normalizeText(text)
    .replace(/[^a-z0-9]+/g, '-')
    .replace(/^-+|-+$/g, '')
    .slice(0, 48);
}

async function compressImageFile(file: File): Promise<string> {
  if (!file.type.startsWith('image/')) {
    throw new Error('Vui lòng chọn tệp hình ảnh (JPG, PNG, WebP).');
  }
  const objectUrl = URL.createObjectURL(file);
  try {
    const img = await new Promise<HTMLImageElement>((resolve, reject) => {
      const el = new Image();
      el.onload = () => resolve(el);
      el.onerror = () => reject(new Error('Không đọc được tệp ảnh này.'));
      el.src = objectUrl;
    });

    const encodeAt = (maxDim: number, quality: number, mime: 'image/webp' | 'image/jpeg') => {
      const ratio = Math.min(1, maxDim / Math.max(img.width || 1, img.height || 1));
      const w = Math.max(1, Math.round(img.width * ratio));
      const h = Math.max(1, Math.round(img.height * ratio));
      const canvas = document.createElement('canvas');
      canvas.width = w;
      canvas.height = h;
      const ctx = canvas.getContext('2d');
      if (!ctx) throw new Error('Trình duyệt không hỗ trợ xử lý ảnh.');
      if (mime === 'image/jpeg') {
        ctx.fillStyle = '#ffffff';
        ctx.fillRect(0, 0, w, h);
      }
      ctx.drawImage(img, 0, 0, w, h);
      return canvas.toDataURL(mime, quality);
    };

    let dataUrl = encodeAt(640, 0.82, 'image/webp');
    if (!dataUrl.startsWith('data:image/webp')) {
      dataUrl = encodeAt(640, 0.82, 'image/jpeg');
    }
    if (dataUrl.length > 260_000) {
      dataUrl = encodeAt(480, 0.72, 'image/jpeg');
    }
    if (dataUrl.length > 380_000) {
      throw new Error('Ảnh vẫn quá nặng sau khi nén. Vui lòng chọn ảnh khác dưới 5 MB.');
    }
    return dataUrl;
  } finally {
    URL.revokeObjectURL(objectUrl);
  }
}

function ImagePlaceholderIcon() {
  return (
    <svg viewBox="0 0 24 24" aria-hidden="true">
      <rect x="3.5" y="4.5" width="17" height="15" rx="2.4" />
      <circle cx="9" cy="10" r="1.6" />
      <path d="m20.5 16.5-4.8-4.8a1.4 1.4 0 0 0-2 0l-6.2 6.2" />
    </svg>
  );
}

function CatalogThumb({ src, className = 'cat-thumb' }: { src?: string | null; className?: string }) {
  const [failed, setFailed] = useState(false);

  useEffect(() => {
    setFailed(false);
  }, [src]);

  return (
    <div className={className}>
      {src && !failed ? (
        <img src={src} alt="" onError={() => setFailed(true)} />
      ) : (
        <ImagePlaceholderIcon />
      )}
    </div>
  );
}

function ImageUploader({
  imageUrl,
  onChange,
  onError,
  label,
}: {
  imageUrl: string;
  onChange: (nextUrl: string) => void;
  onError: (msg: string) => void;
  label: string;
}) {
  const inputId = useId();
  const [compressing, setCompressing] = useState(false);

  async function handleFileChange(e: React.ChangeEvent<HTMLInputElement>) {
    const file = e.target.files?.[0];
    e.target.value = '';
    if (!file) return;
    setCompressing(true);
    onError('');
    try {
      const compactUrl = await compressImageFile(file);
      onChange(compactUrl);
    } catch (err) {
      onError(err instanceof Error ? err.message : 'Không xử lý được tệp ảnh.');
    } finally {
      setCompressing(false);
    }
  }

  return (
    <div className="cat-img-upload-box">
      <CatalogThumb src={imageUrl} className="cat-img-preview" />
      <div className="cat-img-controls">
        <div className="cat-img-actions">
          <label htmlFor={inputId} className="cat-file-btn">
            {compressing ? 'Đang nén ảnh…' : 'Chọn ảnh từ máy'}
          </label>
          <input
            id={inputId}
            type="file"
            accept="image/*"
            style={{ display: 'none' }}
            disabled={compressing}
            onChange={handleFileChange}
          />
          {imageUrl && (
            <button
              type="button"
              className="button sm subtle"
              onClick={() => onChange('')}
            >
              Xóa ảnh
            </button>
          )}
        </div>
        <div className="cat-field">
          <input
            type="text"
            aria-label={'Đường dẫn ảnh ' + label}
            placeholder="Hoặc dán link ảnh https://..."
            value={imageUrl.startsWith('data:image/') ? '' : imageUrl}
            onChange={(e) => onChange(e.target.value)}
          />
          <small>
            {imageUrl.startsWith('data:image/')
              ? 'Đã đính kèm ảnh nén từ máy — sẵn sàng đồng bộ lên Zalo Mini App.'
              : 'Hỗ trợ tải ảnh trực tiếp từ máy (tự nén nhẹ) hoặc dán đường dẫn https://.'}
          </small>
        </div>
      </div>
    </div>
  );
}

export function CatalogPanel({
  branch,
  token,
  activeTab = 'products',
  onExpired,
}: {
  branch: string;
  token?: string;
  activeTab?: 'products' | 'categories';
  onExpired?: () => void;
}) {
  const [data, setData] = useState<WorkspacePayload>();
  const [loadError, setLoadError] = useState('');
  const [revision, setRevision] = useState(0);

  // Filters
  const [search, setSearch] = useState('');
  const [catSearch, setCatSearch] = useState('');
  const [categoryId, setCategoryId] = useState('all');
  const [productFilter, setProductFilter] = useState<ProductFilter>('all');

  // Toast & toggling states
  const [toast, setToast] = useState<{ text: string; isError?: boolean } | null>(null);
  const [togglingId, setTogglingId] = useState<string | null>(null);

  // Product drawer
  const [productForm, setProductForm] = useState<ProductFormState | null>(null);
  const [editingSnapshot, setEditingSnapshot] = useState<CatalogProduct | null>(null);
  const [savingProduct, setSavingProduct] = useState(false);
  const [productFormErr, setProductFormErr] = useState('');

  // Category drawer
  const [categoryForm, setCategoryForm] = useState<CategoryFormState | null>(null);
  const [savingCategory, setSavingCategory] = useState(false);
  const [categoryFormErr, setCategoryFormErr] = useState('');

  const refresh = useCallback(() => setRevision((v) => v + 1), []);

  useEffect(() => {
    if (!token) return;
    const controller = new AbortController();
    setLoadError('');

    fetch('/api/v1/admin/catalog/workspace?branch_id=' + encodeURIComponent(branch), {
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
          throw new Error(body.error?.message || 'Không tải được dữ liệu sản phẩm chi nhánh.');
        }
        if (!controller.signal.aborted) {
          setData(body);
        }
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
      if (e.key === 'Escape') {
        setProductForm(null);
        setEditingSnapshot(null);
        setCategoryForm(null);
      }
    }
    window.addEventListener('keydown', onKey);
    return () => window.removeEventListener('keydown', onKey);
  }, []);

  const categories = data?.categories ?? [];
  const products = data?.products ?? [];
  const categoryMap = new Map(categories.map((c) => [c.id, c]));

  function openCreateProduct() {
    setProductFormErr('');
    setEditingSnapshot(null);
    setProductForm({
      mode: 'create',
      id: '',
      skuCode: '',
      name: '',
      categoryId: categories.find((c) => c.active)?.id ?? categories[0]?.id ?? '',
      unitLabel: '500g',
      origin: '',
      brand: '',
      saleMode: 'unit',
      pricePerKgVnd: '50000',
      estimatedWeightGrams: '500',
      regularPriceVnd: '',
      compareAtPriceVnd: '',
      storageMode: 'ambient',
      substitutionPolicy: 'standard',
      imageUrl: '',
      description: '',
      tagsText: '',
      initialStock: '20',
      stockDelta: '0',
      reorderPoint: '5',
      isSelling: true,
    });
  }

  function openEditProduct(p: CatalogProduct) {
    const effective = Number(p.regular_price_vnd ?? p.price_vnd ?? p.base_price_vnd ?? 0);
    const compare = Number(p.compare_at_price_vnd || 0);
    setProductFormErr('');
    setEditingSnapshot(p);
    setProductForm({
      mode: 'edit',
      id: p.id,
      skuCode: p.sku_code || '',
      name: p.name || '',
      categoryId: p.category_id || categories[0]?.id || '',
      unitLabel: p.unit_label || 'Phần',
      origin: p.origin || '',
      brand: p.brand || '',
      saleMode: p.sale_mode === 'weight' ? 'weight' : 'unit',
      pricePerKgVnd: p.price_per_kg_vnd ? String(p.price_per_kg_vnd) : '50000',
      estimatedWeightGrams: p.estimated_weight_grams ? String(p.estimated_weight_grams) : '500',
      regularPriceVnd: String(effective),
      compareAtPriceVnd: compare > effective ? String(compare) : '',
      storageMode: (p.storage_mode === 'chilled' || p.storage_mode === 'frozen'
        ? p.storage_mode
        : 'ambient') as 'ambient' | 'chilled' | 'frozen',
      substitutionPolicy: (['standard', 'explicit_customer_approval_only', 'no_substitution'].includes(
        p.substitution_policy
      )
        ? p.substitution_policy
        : 'standard') as 'standard' | 'explicit_customer_approval_only' | 'no_substitution',
      imageUrl: p.image_url || '',
      description: p.description || '',
      tagsText: Array.isArray(p.tags) ? p.tags.join(', ') : '',
      initialStock: String(p.stock || 0),
      stockDelta: '0',
      reorderPoint: String(p.reorder_point ?? 5),
      isSelling: Boolean(p.is_selling),
    });
  }

  function openCreateCategory() {
    setCategoryFormErr('');
    const maxSort = categories.reduce((m, c) => Math.max(m, Number(c.sort_order || 0)), 10);
    setCategoryForm({
      mode: 'create',
      id: '',
      name: '',
      subtitle: '',
      imageUrl: '',
      freshClaimWindowHours: '24',
      sortOrder: String(maxSort + 1),
      active: true,
    });
  }

  function openEditCategory(cat: CatalogCategory) {
    setCategoryFormErr('');
    setCategoryForm({
      mode: 'edit',
      id: cat.id,
      name: cat.name,
      subtitle: cat.subtitle || '',
      imageUrl: cat.image_url || '',
      freshClaimWindowHours: String(cat.fresh_claim_window_hours || 24),
      sortOrder: String(cat.sort_order ?? 10),
      active: Boolean(cat.active),
    });
  }

  async function toggleProductSelling(p: CatalogProduct) {
    if (!token || togglingId) return;
    const nextSelling = !p.is_selling;
    setTogglingId('prod:' + p.id);
    setToast(null);
    try {
      const res = await fetch(
        `/api/v1/admin/catalog/products/toggle-selling?branch_id=${encodeURIComponent(branch)}`,
        {
          method: 'POST',
          headers: {
            Authorization: 'Bearer ' + token,
            'Content-Type': 'application/json',
          },
          body: JSON.stringify({ productId: p.id, isSelling: nextSelling }),
        }
      );
      if (res.status === 401) {
        onExpired?.();
        return;
      }
      const body = await res.json().catch(() => ({}));
      if (!res.ok) throw new Error(body.error?.message || 'Chưa cập nhật được trạng thái mở bán.');
      setData((prev) =>
        prev
          ? {
              ...prev,
              products: prev.products.map((item) =>
                item.id === p.id ? { ...item, is_selling: nextSelling, active: true } : item
              ),
            }
          : prev
      );
      setToast({
        text: nextSelling
          ? `Đã bật mở bán "${p.name}" trên Zalo Mini App.`
          : `Đã tạm ẩn "${p.name}" khỏi Zalo Mini App.`,
      });
    } catch (err) {
      setToast({
        text: err instanceof Error ? err.message : 'Lỗi cập nhật mở bán.',
        isError: true,
      });
    } finally {
      setTogglingId(null);
    }
  }

  async function toggleCategoryActive(cat: CatalogCategory) {
    if (!token || togglingId) return;
    const nextActive = !cat.active;
    setTogglingId('cat:' + cat.id);
    setToast(null);
    try {
      const res = await fetch(
        `/api/v1/admin/catalog/categories/toggle?branch_id=${encodeURIComponent(branch)}`,
        {
          method: 'POST',
          headers: {
            Authorization: 'Bearer ' + token,
            'Content-Type': 'application/json',
          },
          body: JSON.stringify({ categoryId: cat.id, active: nextActive }),
        }
      );
      if (res.status === 401) {
        onExpired?.();
        return;
      }
      const body = await res.json().catch(() => ({}));
      if (!res.ok) throw new Error(body.error?.message || 'Chưa cập nhật được ngành hàng.');
      setData((prev) =>
        prev
          ? {
              ...prev,
              categories: prev.categories.map((c) =>
                c.id === cat.id ? { ...c, active: nextActive } : c
              ),
            }
          : prev
      );
      setToast({
        text: nextActive
          ? `Đã bật hiển thị ngành hàng "${cat.name}" trên Mini App.`
          : `Đã ẩn ngành hàng "${cat.name}" khỏi Mini App.`,
      });
    } catch (err) {
      setToast({
        text: err instanceof Error ? err.message : 'Lỗi cập nhật ngành hàng.',
        isError: true,
      });
    } finally {
      setTogglingId(null);
    }
  }

  async function deleteProduct(p: CatalogProduct) {
    if (!token || togglingId) return;
    if (!window.confirm(`Xóa vĩnh viễn sản phẩm "${p.name}"? (Nếu sản phẩm đã có đơn hàng, hệ thống sẽ chặn xóa và gợi ý Tắt bán.)`)) return;
    setTogglingId('del-prod:' + p.id);
    setToast(null);
    try {
      const res = await fetch(`/api/v1/admin/catalog/products/delete?branch_id=${encodeURIComponent(branch)}`, {
        method: 'POST',
        headers: { Authorization: 'Bearer ' + token, 'Content-Type': 'application/json' },
        body: JSON.stringify({ id: p.id }),
      });
      if (res.status === 401) { onExpired?.(); return; }
      const body = await res.json().catch(() => ({}));
      if (!res.ok) throw new Error(body.error?.message || 'Không thể xóa sản phẩm.');
      setToast({ text: `Đã xóa sản phẩm "${p.name}".` });
      refresh();
    } catch (err) {
      setToast({ text: err instanceof Error ? err.message : 'Lỗi xóa sản phẩm.', isError: true });
    } finally {
      setTogglingId(null);
    }
  }

  async function deleteCategory(cat: CatalogCategory) {
    if (!token || togglingId) return;
    if (!window.confirm(`Xóa vĩnh viễn ngành hàng "${cat.name}"?`)) return;
    setTogglingId('del-cat:' + cat.id);
    setToast(null);
    try {
      const res = await fetch(`/api/v1/admin/catalog/categories/delete?branch_id=${encodeURIComponent(branch)}`, {
        method: 'POST',
        headers: { Authorization: 'Bearer ' + token, 'Content-Type': 'application/json' },
        body: JSON.stringify({ id: cat.id }),
      });
      if (res.status === 401) { onExpired?.(); return; }
      const body = await res.json().catch(() => ({}));
      if (!res.ok) throw new Error(body.error?.message || 'Không thể xóa ngành hàng.');
      setToast({ text: `Đã xóa ngành hàng "${cat.name}".` });
      refresh();
    } catch (err) {
      setToast({ text: err instanceof Error ? err.message : 'Lỗi xóa ngành hàng.', isError: true });
    } finally {
      setTogglingId(null);
    }
  }

  async function submitProductForm(e: React.FormEvent) {
    e.preventDefault();
    if (!productForm || !token || savingProduct) return;
    setSavingProduct(true);
    setProductFormErr('');
    try {
      const isWeight = productForm.saleMode === 'weight';
      const pricePerKg = isWeight ? Math.round(Number(productForm.pricePerKgVnd || 0)) : null;
      const grams = isWeight ? Math.round(Number(productForm.estimatedWeightGrams || 0)) : null;
      const autoWeightPack =
        isWeight && pricePerKg && grams ? Math.round((pricePerKg * grams) / 1000) : 0;

      const payload: Record<string, unknown> = {
        mode: productForm.mode,
        id: productForm.mode === 'edit' ? productForm.id : undefined,
        skuCode: productForm.skuCode.trim(),
        name: productForm.name.trim(),
        categoryId: productForm.categoryId,
        unitLabel: productForm.unitLabel.trim(),
        origin: productForm.origin.trim(),
        brand: productForm.brand.trim(),
        saleMode: productForm.saleMode,
        pricePerKgVnd: pricePerKg,
        estimatedWeightGrams: grams,
        regularPriceVnd: isWeight
          ? autoWeightPack
          : Math.round(Number(productForm.regularPriceVnd || 0)),
        compareAtPriceVnd: productForm.compareAtPriceVnd.trim()
          ? Math.round(Number(productForm.compareAtPriceVnd))
          : 0,
        storageMode: productForm.storageMode,
        substitutionPolicy: productForm.substitutionPolicy,
        imageUrl: productForm.imageUrl.trim(),
        description: productForm.description.trim(),
        tags: productForm.tagsText,
        reorderPoint: Number(productForm.reorderPoint || 5),
        isSelling: productForm.isSelling,
      };

      if (productForm.mode === 'create') {
        payload.initialStock = Math.max(0, Math.trunc(Number(productForm.initialStock || 0)));
      } else {
        payload.stockDelta = Math.trunc(Number(productForm.stockDelta || 0));
      }

      const res = await fetch(
        `/api/v1/admin/catalog/products/upsert?branch_id=${encodeURIComponent(branch)}`,
        {
          method: 'POST',
          headers: {
            Authorization: 'Bearer ' + token,
            'Content-Type': 'application/json',
          },
          body: JSON.stringify(payload),
        }
      );
      if (res.status === 401) {
        onExpired?.();
        return;
      }
      const body = await res.json().catch(() => ({}));
      if (!res.ok) {
        throw new Error(body.error?.message || 'Chưa lưu được sản phẩm.');
      }
      setToast({
        text:
          productForm.mode === 'create'
            ? `Đã tạo sản phẩm "${productForm.name.trim()}" và đồng bộ sang Mini App.`
            : `Đã cập nhật "${productForm.name.trim()}" và đồng bộ sang Mini App.`,
      });
      setProductForm(null);
      setEditingSnapshot(null);
      refresh();
    } catch (err) {
      setProductFormErr(err instanceof Error ? err.message : 'Lỗi lưu sản phẩm.');
    } finally {
      setSavingProduct(false);
    }
  }

  async function submitCategoryForm(e: React.FormEvent) {
    e.preventDefault();
    if (!categoryForm || !token || savingCategory) return;
    setSavingCategory(true);
    setCategoryFormErr('');
    try {
      const res = await fetch(
        `/api/v1/admin/catalog/categories/upsert?branch_id=${encodeURIComponent(branch)}`,
        {
          method: 'POST',
          headers: {
            Authorization: 'Bearer ' + token,
            'Content-Type': 'application/json',
          },
          body: JSON.stringify({
            mode: categoryForm.mode,
            id: categoryForm.id.trim() || undefined,
            name: categoryForm.name.trim(),
            subtitle: categoryForm.subtitle.trim(),
            imageUrl: categoryForm.imageUrl.trim(),
            freshClaimWindowHours: Number(categoryForm.freshClaimWindowHours || 24),
            sortOrder: Number(categoryForm.sortOrder || 10),
            active: categoryForm.active,
          }),
        }
      );
      if (res.status === 401) {
        onExpired?.();
        return;
      }
      const body = await res.json().catch(() => ({}));
      if (!res.ok) {
        throw new Error(body.error?.message || 'Chưa lưu được ngành hàng.');
      }
      setToast({
        text:
          categoryForm.mode === 'create'
            ? `Đã thêm ngành hàng "${categoryForm.name.trim()}" lên Mini App.`
            : `Đã cập nhật ngành hàng "${categoryForm.name.trim()}".`,
      });
      setCategoryForm(null);
      refresh();
    } catch (err) {
      setCategoryFormErr(err instanceof Error ? err.message : 'Lỗi lưu ngành hàng.');
    } finally {
      setSavingCategory(false);
    }
  }

  // Product counts & filtering
  const sellingCount = products.filter((p) => p.is_selling).length;
  const pausedCount = products.filter((p) => !p.is_selling).length;
  const totalUnits = products.reduce((sum, p) => sum + Number(p.stock || 0), 0);
  const lowCount = products.filter((p) => {
    const s = Number(p.stock || 0);
    const rp = Number(p.reorder_point ?? 5);
    return p.is_selling && s > 0 && s <= rp;
  }).length;
  const outCount = products.filter((p) => Number(p.stock || 0) <= 0).length;

  const qProd = normalizeText(search.trim());
  const filteredProducts = products.filter((p) => {
    const s = Number(p.stock || 0);
    const rp = Number(p.reorder_point ?? 5);
    if (categoryId !== 'all' && p.category_id !== categoryId) return false;
    if (productFilter === 'selling' && !p.is_selling) return false;
    if (productFilter === 'paused' && p.is_selling) return false;
    if (productFilter === 'low_stock' && (s <= 0 || s > rp)) return false;
    if (productFilter === 'out_of_stock' && s > 0) return false;
    if (!qProd) return true;
    const haystack = normalizeText(
      [p.name, p.sku_code, p.id, p.origin, p.brand, categoryMap.get(p.category_id)?.name]
        .filter(Boolean)
        .join(' ')
    );
    return haystack.includes(qProd);
  });

  // Category counts & filtering
  const activeCatCount = categories.filter((c) => c.active).length;
  const totalCatProducts = categories.reduce((sum, c) => sum + Number(c.product_count || 0), 0);
  const qCat = normalizeText(catSearch.trim());
  const filteredCategories = categories.filter((c) => {
    if (!qCat) return true;
    return normalizeText([c.name, c.subtitle, c.id].filter(Boolean).join(' ')).includes(qCat);
  });

  const weightPreviewVnd =
    productForm?.saleMode === 'weight'
      ? Math.round(
          (Number(productForm.pricePerKgVnd || 0) * Number(productForm.estimatedWeightGrams || 0)) /
            1000
        )
      : 0;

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

      {activeTab === 'categories' ? (
        <>
          <div className="summary-strip" aria-label="Tổng quan ngành hàng Mini App">
            <div className="summary-tile">
              <span>Tổng ngành hàng</span>
              <strong>{data ? numberFmt.format(categories.length) : '—'}</strong>
            </div>
            <div className="summary-tile emerald">
              <span>Đang hiển thị trên App</span>
              <strong>{data ? numberFmt.format(activeCatCount) : '—'}</strong>
            </div>
            <div className="summary-tile">
              <span>Sản phẩm trực thuộc</span>
              <strong>{data ? numberFmt.format(totalCatProducts) : '—'}</strong>
            </div>
          </div>

          <section className="card">
            <div className="list-toolbar">
              <div className="list-search-group">
                <input
                  type="search"
                  className="list-search-input"
                  aria-label="Tìm ngành hàng"
                  placeholder="Tìm tên ngành hàng, mã hoặc mô tả…"
                  value={catSearch}
                  onChange={(e) => setCatSearch(e.target.value)}
                />
              </div>
              <div style={{ display: 'flex', gap: 8, flexWrap: 'wrap' }}>
                <button type="button" className="button subtle" onClick={refresh}>
                  Làm mới
                </button>
                <button type="button" className="button primary" onClick={openCreateCategory}>
                  + Thêm ngành hàng
                </button>
              </div>
            </div>

            {loadError && (
              <div className="alert-banner" role="alert" style={{ marginTop: 12 }}>
                <span>{loadError}</span>
                <button type="button" className="button sm" onClick={refresh}>
                  Thử lại
                </button>
              </div>
            )}

            {!data && !loadError && (
              <div className="skeleton-stack">
                <div className="skeleton-line" />
                <div className="skeleton-line" />
                <div className="skeleton-line" />
              </div>
            )}

            {data &&
              (filteredCategories.length ? (
                <div className="table-scroll">
                  <table>
                    <thead>
                      <tr>
                        <th scope="col">Thứ tự</th>
                        <th scope="col">Ngành hàng</th>
                        <th scope="col" className="numeric">
                          Sản phẩm
                        </th>
                        <th scope="col" className="numeric">
                          Hạn khiếu nại tươi
                        </th>
                        <th scope="col">Hiển thị App</th>
                        <th scope="col">Thao tác</th>
                      </tr>
                    </thead>
                    <tbody>
                      {filteredCategories.map((cat) => (
                        <tr
                          key={cat.id}
                          className="clickable-row"
                          onClick={() => openEditCategory(cat)}
                        >
                          <td>
                            <span className="code-cell">{cat.sort_order}</span>
                          </td>
                          <td>
                            <div className="cat-product-cell">
                              <CatalogThumb src={cat.image_url} />
                              <div>
                                <div className="cat-product-title">{cat.name}</div>
                                <div className="cat-product-sub">
                                  <span className="code-cell">{cat.id}</span>
                                  {cat.subtitle && <span>· {cat.subtitle}</span>}
                                </div>
                              </div>
                            </div>
                          </td>
                          <td className="numeric">
                            <strong>{cat.selling_count}</strong> / {cat.product_count} SP
                          </td>
                          <td className="numeric">{cat.fresh_claim_window_hours} giờ</td>
                          <td onClick={(e) => e.stopPropagation()}>
                            <div className="cat-switch-wrap">
                              <button
                                type="button"
                                role="switch"
                                aria-checked={cat.active}
                                aria-label={`Hiển thị ngành hàng ${cat.name} trên App`}
                                className="cat-switch"
                                disabled={togglingId === 'cat:' + cat.id}
                                onClick={() => void toggleCategoryActive(cat)}
                              >
                                <span className="cat-switch-thumb" />
                              </button>
                              <span
                                className={
                                  cat.active ? 'cat-switch-text' : 'cat-switch-text is-off'
                                }
                              >
                                {cat.active ? 'Đang hiện' : 'Đang ẩn'}
                              </span>
                            </div>
                          </td>
                          <td onClick={(e) => e.stopPropagation()}>
                            <button
                              type="button"
                              className="button sm subtle"
                              onClick={() => openEditCategory(cat)}
                            >
                              Sửa
                            </button>{' '}
                            <button
                              type="button"
                              className="button sm subtle"
                              style={{ color: 'var(--danger)' }}
                              disabled={togglingId === 'del-cat:' + cat.id}
                              onClick={() => void deleteCategory(cat)}
                            >
                              Xóa
                            </button>
                          </td>
                        </tr>
                      ))}
                    </tbody>
                  </table>
                </div>
              ) : (
                <div className="empty-state">Chưa có ngành hàng nào khớp từ khóa tìm kiếm.</div>
              ))}
          </section>
        </>
      ) : (
        <>
          <div className="summary-strip" aria-label="Tổng quan sản phẩm chi nhánh">
            <div className="summary-tile emerald">
              <span>Đang mở bán Mini App</span>
              <strong>{data ? numberFmt.format(sellingCount) : '—'}</strong>
            </div>
            <div className="summary-tile">
              <span>Tổng đơn vị sẵn bán</span>
              <strong>{data ? numberFmt.format(totalUnits) : '—'}</strong>
            </div>
            <div className="summary-tile amber">
              <span>Sắp hết hàng</span>
              <strong>{data ? numberFmt.format(lowCount) : '—'}</strong>
            </div>
            <div className="summary-tile danger">
              <span>Tạm tắt / Hết tồn</span>
              <strong>{data ? numberFmt.format(pausedCount + outCount) : '—'}</strong>
            </div>
          </div>

          <section className="card">
            <div className="list-toolbar">
              <div className="list-search-group">
                <input
                  type="search"
                  className="list-search-input"
                  aria-label="Tìm kiếm sản phẩm"
                  placeholder="Tìm tên sản phẩm, mã SKU, xuất xứ…"
                  value={search}
                  onChange={(e) => setSearch(e.target.value)}
                />
                {categories.length > 0 && (
                  <select
                    aria-label="Lọc theo ngành hàng"
                    value={categoryId}
                    onChange={(e) => setCategoryId(e.target.value)}
                  >
                    <option value="all">Tất cả ngành hàng</option>
                    {categories.map((cat) => (
                      <option key={cat.id} value={cat.id}>
                        {cat.name}
                      </option>
                    ))}
                  </select>
                )}
              </div>

              <div style={{ display: 'flex', gap: 8, flexWrap: 'wrap' }}>
                <button type="button" className="button subtle" onClick={refresh}>
                  Làm mới
                </button>
                <button type="button" className="button primary" onClick={openCreateProduct}>
                  + Thêm sản phẩm
                </button>
              </div>
            </div>

            <div className="filter-pills" role="group" aria-label="Lọc theo trạng thái bán">
              <button
                type="button"
                className={productFilter === 'all' ? 'filter-pill is-active' : 'filter-pill'}
                onClick={() => setProductFilter('all')}
              >
                Tất cả <span>({products.length})</span>
              </button>
              <button
                type="button"
                className={productFilter === 'selling' ? 'filter-pill is-active' : 'filter-pill'}
                onClick={() => setProductFilter('selling')}
              >
                Đang mở bán <span>({sellingCount})</span>
              </button>
              <button
                type="button"
                className={productFilter === 'paused' ? 'filter-pill is-active' : 'filter-pill'}
                onClick={() => setProductFilter('paused')}
              >
                Tạm tắt bán <span>({pausedCount})</span>
              </button>
              <button
                type="button"
                className={
                  productFilter === 'low_stock' ? 'filter-pill is-active' : 'filter-pill'
                }
                onClick={() => setProductFilter('low_stock')}
              >
                Sắp hết <span>({lowCount})</span>
              </button>
              <button
                type="button"
                className={
                  productFilter === 'out_of_stock' ? 'filter-pill is-active' : 'filter-pill'
                }
                onClick={() => setProductFilter('out_of_stock')}
              >
                Hết tồn <span>({outCount})</span>
              </button>
            </div>

            {loadError && (
              <div className="alert-banner" role="alert" style={{ marginTop: 12 }}>
                <span>{loadError}</span>
                <button type="button" className="button sm" onClick={refresh}>
                  Thử lại
                </button>
              </div>
            )}

            {!data && !loadError && (
              <div className="skeleton-stack">
                <div className="skeleton-line" />
                <div className="skeleton-line" />
                <div className="skeleton-line" />
                <div className="skeleton-line" />
              </div>
            )}

            {data &&
              (filteredProducts.length ? (
                <div className="table-scroll">
                  <table>
                    <thead>
                      <tr>
                        <th scope="col">Sản phẩm</th>
                        <th scope="col">Ngành hàng</th>
                        <th scope="col" className="numeric">
                          Giá bán Mini App
                        </th>
                        <th scope="col" className="numeric">
                          Tồn khả dụng
                        </th>
                        <th scope="col">Mở bán App</th>
                        <th scope="col">Thao tác</th>
                      </tr>
                    </thead>
                    <tbody>
                      {filteredProducts.map((p) => {
                        const stockNum = Number(p.stock || 0);
                        const rp = Number(p.reorder_point ?? 5);
                        const stockTone =
                          stockNum <= 0 ? 'danger' : stockNum <= rp ? 'amber' : 'emerald';
                        const storageLabel =
                          p.storage_mode === 'chilled' || p.storage_mode === 'frozen'
                            ? formatAdminCell('storage_mode', p.storage_mode)
                            : '';
                        const currentPrice = Number(p.price_vnd || 0);
                        const comparePrice = Number(p.compare_at_price_vnd || 0);
                        const catName = categoryMap.get(p.category_id)?.name ?? p.category_id;

                        return (
                          <tr
                            key={p.id}
                            className={
                              editingSnapshot?.id === p.id
                                ? 'clickable-row is-selected'
                                : 'clickable-row'
                            }
                            onClick={() => openEditProduct(p)}
                          >
                            <td>
                              <div className="cat-product-cell">
                                <CatalogThumb src={p.image_url} />
                                <div>
                                  <div className="cat-product-title">{p.name}</div>
                                  <div className="cat-product-sub">
                                    <span className="code-cell">{p.sku_code || p.id}</span>
                                    {p.unit_label && <span>· {p.unit_label}</span>}
                                    {p.origin && <span>· {p.origin}</span>}
                                    {storageLabel && <span>· {storageLabel}</span>}
                                  </div>
                                </div>
                              </div>
                            </td>
                            <td>{catName || '—'}</td>
                            <td className="numeric">
                              <div className="cat-price-cell">
                                <strong>{formatMoneyVnd(currentPrice)}</strong>
                                {comparePrice > currentPrice && (
                                  <span className="cat-price-old">
                                    {formatMoneyVnd(comparePrice)}
                                  </span>
                                )}
                                {p.sale_mode === 'weight' && p.price_per_kg_vnd && (
                                  <span className="cat-price-unit">
                                    {formatMoneyVnd(Number(p.price_per_kg_vnd))}/kg
                                  </span>
                                )}
                              </div>
                            </td>
                            <td className="numeric">
                              <span className={`status-pill ${stockTone}`}>
                                {stockNum <= 0
                                  ? 'Hết (0)'
                                  : `${numberFmt.format(stockNum)} ${p.unit_label || 'đv'}`}
                              </span>
                              {Number(p.reserved_qty || 0) > 0 && (
                                <div>
                                  <small style={{ color: 'var(--muted)' }}>
                                    Đang giữ {p.reserved_qty}
                                  </small>
                                </div>
                              )}
                            </td>
                            <td onClick={(e) => e.stopPropagation()}>
                              <div className="cat-switch-wrap">
                                <button
                                  type="button"
                                  role="switch"
                                  aria-checked={p.is_selling}
                                  aria-label={`Mở bán ${p.name} trên Mini App`}
                                  className="cat-switch"
                                  disabled={togglingId === 'prod:' + p.id}
                                  onClick={() => void toggleProductSelling(p)}
                                >
                                  <span className="cat-switch-thumb" />
                                </button>
                                <span
                                  className={
                                    p.is_selling ? 'cat-switch-text' : 'cat-switch-text is-off'
                                  }
                                >
                                  {p.is_selling ? 'Đang bán' : 'Tạm tắt'}
                                </span>
                              </div>
                            </td>
                            <td onClick={(e) => e.stopPropagation()} style={{ whiteSpace: 'nowrap' }}>
                              <button
                                type="button"
                                className="button sm subtle"
                                onClick={() => openEditProduct(p)}
                              >
                                Sửa
                              </button>{' '}
                              <button
                                type="button"
                                className="button sm subtle"
                                style={{ color: 'var(--danger)' }}
                                disabled={togglingId === 'del-prod:' + p.id}
                                onClick={() => void deleteProduct(p)}
                              >
                                Xóa
                              </button>
                            </td>
                          </tr>
                        );
                      })}
                    </tbody>
                  </table>
                </div>
              ) : (
                <div className="empty-state">
                  Không có sản phẩm nào khớp bộ lọc hiện tại.
                </div>
              ))}

            {data && (
              <div className="list-pagination">
                <span>
                  Hiển thị {filteredProducts.length} / {products.length} sản phẩm tại{' '}
                  {data.branch.name} · Bấm vào dòng hoặc nút Sửa để chỉnh chi tiết &amp; ảnh sản phẩm
                </span>
              </div>
            )}
          </section>
        </>
      )}

      {/* Product Create / Edit Drawer */}
      {productForm && (
        <>
          <button
            type="button"
            className="drawer-backdrop"
            aria-label="Đóng biểu mẫu sản phẩm"
            onClick={() => {
              setProductForm(null);
              setEditingSnapshot(null);
            }}
          />
          <aside
            className="detail-drawer cat-drawer"
            aria-label={
              productForm.mode === 'create'
                ? 'Thêm sản phẩm mới'
                : 'Chỉnh sửa sản phẩm ' + productForm.name
            }
          >
            <div className="drawer-header">
              <div>
                <small>
                  {productForm.mode === 'create'
                    ? 'Đăng sản phẩm mới lên Zalo Mini App'
                    : `Cập nhật SKU ${productForm.skuCode || productForm.id}`}
                </small>
                <h2>
                  {productForm.mode === 'create'
                    ? 'Thêm sản phẩm mới'
                    : productForm.name || 'Sửa sản phẩm'}
                </h2>
              </div>
              <button
                type="button"
                className="button sm subtle"
                onClick={() => {
                  setProductForm(null);
                  setEditingSnapshot(null);
                }}
              >
                Đóng
              </button>
            </div>

            <form className="cat-drawer-form" onSubmit={submitProductForm}>
              <div className="cat-drawer-scroll">
                <div className="cat-drawer-section">
                  <span className="cat-section-label">1. Hình ảnh &amp; Định danh sản phẩm</span>
                  <ImageUploader
                    imageUrl={productForm.imageUrl}
                    onChange={(nextUrl) =>
                      setProductForm((prev) => (prev ? { ...prev, imageUrl: nextUrl } : prev))
                    }
                    onError={(msg) => setProductFormErr(msg)}
                    label={productForm.name || 'sản phẩm'}
                  />

                  <label className="cat-field">
                    <span>Tên sản phẩm hiển thị trên Mini App *</span>
                    <input
                      type="text"
                      placeholder="VD: Cà chua bi hữu cơ Đà Lạt"
                      value={productForm.name}
                      onChange={(e) =>
                        setProductForm((prev) => (prev ? { ...prev, name: e.target.value } : prev))
                      }
                      required
                    />
                  </label>

                  <div className="cat-grid-2">
                    <label className="cat-field">
                      <span>Ngành hàng *</span>
                      <select
                        value={productForm.categoryId}
                        onChange={(e) =>
                          setProductForm((prev) =>
                            prev ? { ...prev, categoryId: e.target.value } : prev
                          )
                        }
                        required
                      >
                        {categories.map((cat) => (
                          <option key={cat.id} value={cat.id}>
                            {cat.name}
                            {!cat.active ? ' (Đang ẩn)' : ''}
                          </option>
                        ))}
                      </select>
                    </label>

                    <label className="cat-field">
                      <span>Mã SKU</span>
                      <input
                        type="text"
                        placeholder={
                          productForm.name
                            ? 'Tự sinh: KM-' + slugPreview(productForm.name).toUpperCase().slice(0, 10)
                            : 'Tự sinh nếu bỏ trống'
                        }
                        value={productForm.skuCode}
                        onChange={(e) =>
                          setProductForm((prev) =>
                            prev ? { ...prev, skuCode: e.target.value.toUpperCase() } : prev
                          )
                        }
                      />
                    </label>
                  </div>

                  <div className="cat-grid-2">
                    <label className="cat-field">
                      <span>Quy cách đóng gói *</span>
                      <input
                        type="text"
                        placeholder="VD: 500g, 1kg, Hộp 6 quả"
                        value={productForm.unitLabel}
                        onChange={(e) =>
                          setProductForm((prev) =>
                            prev ? { ...prev, unitLabel: e.target.value } : prev
                          )
                        }
                        required
                      />
                    </label>

                    <label className="cat-field">
                      <span>Xuất xứ / Nguồn gốc</span>
                      <input
                        type="text"
                        placeholder="VD: Đà Lạt, Nhật Bản, Vĩnh Long"
                        value={productForm.origin}
                        onChange={(e) =>
                          setProductForm((prev) =>
                            prev ? { ...prev, origin: e.target.value } : prev
                          )
                        }
                      />
                    </label>
                  </div>
                </div>

                <div className="cat-drawer-section">
                  <span className="cat-section-label">2. Hình thức bán &amp; Giá bán Mini App</span>

                  <div className="cat-grid-2">
                    <label className="cat-field">
                      <span>Giá bán chính thức trên Mini App (VND) *</span>
                      <input
                        type="number"
                        min={0}
                        step={500}
                        placeholder="VD: 395000"
                        value={productForm.regularPriceVnd}
                        onChange={(e) =>
                          setProductForm((prev) =>
                            prev ? { ...prev, regularPriceVnd: e.target.value, saleMode: 'unit' } : prev
                          )
                        }
                        required
                      />
                    </label>

                    <label className="cat-field">
                      <span>Giá niêm yết gốc (gạch ngang, VND)</span>
                      <input
                        type="number"
                        min={0}
                        step={500}
                        placeholder="Để trống nếu không giảm giá"
                        value={productForm.compareAtPriceVnd}
                        onChange={(e) =>
                          setProductForm((prev) =>
                            prev ? { ...prev, compareAtPriceVnd: e.target.value } : prev
                          )
                        }
                      />
                    </label>
                  </div>
                </div>

                <div className="cat-drawer-section">
                  <span className="cat-section-label">3. Tồn kho, Bảo quản &amp; Mô tả</span>

                  <div className="cat-grid-2">
                    {productForm.mode === 'create' ? (
                      <label className="cat-field">
                        <span>Tồn kho ban đầu</span>
                        <input
                          type="number"
                          min={0}
                          step={1}
                          value={productForm.initialStock}
                          onChange={(e) =>
                            setProductForm((prev) =>
                              prev ? { ...prev, initialStock: e.target.value } : prev
                            )
                          }
                        />
                      </label>
                    ) : (
                      <label className="cat-field">
                        <span>
                          Điều chỉnh tồn (+/-){' '}
                          {editingSnapshot ? `(Sẵn bán: ${editingSnapshot.stock})` : ''}
                        </span>
                        <input
                          type="number"
                          step={1}
                          value={productForm.stockDelta}
                          onChange={(e) =>
                            setProductForm((prev) =>
                              prev ? { ...prev, stockDelta: e.target.value } : prev
                            )
                          }
                        />
                      </label>
                    )}

                    <label className="cat-field">
                      <span>Ngưỡng cảnh báo sắp hết</span>
                      <input
                        type="number"
                        min={0}
                        step={1}
                        value={productForm.reorderPoint}
                        onChange={(e) =>
                          setProductForm((prev) =>
                            prev ? { ...prev, reorderPoint: e.target.value } : prev
                          )
                        }
                      />
                    </label>
                  </div>

                  <div className="cat-grid-2">
                    <label className="cat-field">
                      <span>Điều kiện bảo quản</span>
                      <select
                        value={productForm.storageMode}
                        onChange={(e) =>
                          setProductForm((prev) =>
                            prev
                              ? {
                                  ...prev,
                                  storageMode: e.target.value as 'ambient' | 'chilled' | 'frozen',
                                }
                              : prev
                          )
                        }
                      >
                        <option value="ambient">Kệ tiêu chuẩn (Nhiệt độ phòng)</option>
                        <option value="chilled">Bảo quản mát (Sữa / Hàng nhạy nhiệt)</option>
                      </select>
                    </label>

                    <label className="cat-field">
                      <span>Quy tắc thay thế khi thiếu hàng</span>
                      <select
                        value={productForm.substitutionPolicy}
                        onChange={(e) =>
                          setProductForm((prev) =>
                            prev
                              ? {
                                  ...prev,
                                  substitutionPolicy: e.target.value as
                                    | 'standard'
                                    | 'explicit_customer_approval_only'
                                    | 'no_substitution',
                                }
                              : prev
                          )
                        }
                      >
                        <option value="standard">Thay cùng nhóm tiêu chuẩn</option>
                        <option value="explicit_customer_approval_only">
                          Hỏi khách duyệt đích danh
                        </option>
                        <option value="no_substitution">Không thay thế</option>
                      </select>
                    </label>
                  </div>

                  <label className="cat-field">
                    <span>Nhãn nổi bật (ngăn cách bởi dấu phẩy)</span>
                    <input
                      type="text"
                      placeholder="VD: VietGAP, Tươi mỗi ngày"
                      value={productForm.tagsText}
                      onChange={(e) =>
                        setProductForm((prev) =>
                          prev ? { ...prev, tagsText: e.target.value } : prev
                        )
                      }
                    />
                  </label>

                  <label className="cat-field">
                    <span>Mô tả chi tiết trên trang sản phẩm Mini App</span>
                    <textarea
                      placeholder="Mô tả ngắn gọn xuất xứ, độ tươi, cách đóng gói..."
                      value={productForm.description}
                      onChange={(e) =>
                        setProductForm((prev) =>
                          prev ? { ...prev, description: e.target.value } : prev
                        )
                      }
                    />
                  </label>
                </div>

                {productFormErr && (
                  <div className="alert-banner" role="alert">
                    <span>{productFormErr}</span>
                  </div>
                )}
              </div>

              <div className="cat-drawer-footer">
                <label className="cat-check-inline">
                  <input
                    type="checkbox"
                    checked={productForm.isSelling}
                    onChange={(e) =>
                      setProductForm((prev) =>
                        prev ? { ...prev, isSelling: e.target.checked } : prev
                      )
                    }
                  />
                  <span>Mở bán trên Mini App</span>
                </label>

                <div style={{ display: 'flex', gap: 8 }}>
                  <button
                    type="button"
                    className="button subtle"
                    onClick={() => {
                      setProductForm(null);
                      setEditingSnapshot(null);
                    }}
                  >
                    Hủy
                  </button>
                  <button type="submit" className="button primary" disabled={savingProduct}>
                    {savingProduct
                      ? 'Đang lưu…'
                      : productForm.mode === 'create'
                        ? 'Tạo sản phẩm'
                        : 'Lưu thay đổi'}
                  </button>
                </div>
              </div>
            </form>
          </aside>
        </>
      )}

      {/* Category Create / Edit Drawer */}
      {categoryForm && (
        <>
          <button
            type="button"
            className="drawer-backdrop"
            aria-label="Đóng biểu mẫu ngành hàng"
            onClick={() => setCategoryForm(null)}
          />
          <aside
            className="detail-drawer cat-drawer"
            aria-label={
              categoryForm.mode === 'create'
                ? 'Thêm ngành hàng mới'
                : 'Chỉnh sửa ngành hàng ' + categoryForm.name
            }
          >
            <div className="drawer-header">
              <div>
                <small>
                  {categoryForm.mode === 'create'
                    ? 'Tạo danh mục hiển thị trên trang chủ Mini App'
                    : `Cập nhật ngành hàng ${categoryForm.id}`}
                </small>
                <h2>
                  {categoryForm.mode === 'create'
                    ? 'Thêm ngành hàng mới'
                    : categoryForm.name || 'Sửa ngành hàng'}
                </h2>
              </div>
              <button
                type="button"
                className="button sm subtle"
                onClick={() => setCategoryForm(null)}
              >
                Đóng
              </button>
            </div>

            <form className="cat-drawer-form" onSubmit={submitCategoryForm}>
              <div className="cat-drawer-scroll">
                <div className="cat-drawer-section">
                  <span className="cat-section-label">Hình ảnh &amp; Thông tin ngành hàng</span>
                  <ImageUploader
                    imageUrl={categoryForm.imageUrl}
                    onChange={(nextUrl) =>
                      setCategoryForm((prev) => (prev ? { ...prev, imageUrl: nextUrl } : prev))
                    }
                    onError={(msg) => setCategoryFormErr(msg)}
                    label={categoryForm.name || 'ngành hàng'}
                  />

                  <label className="cat-field">
                    <span>Tên ngành hàng hiển thị trên Mini App *</span>
                    <input
                      type="text"
                      placeholder="VD: Thực phẩm Hữu cơ"
                      value={categoryForm.name}
                      onChange={(e) =>
                        setCategoryForm((prev) => (prev ? { ...prev, name: e.target.value } : prev))
                      }
                      required
                    />
                  </label>

                  <label className="cat-field">
                    <span>Dòng mô tả ngắn (Subtitle)</span>
                    <input
                      type="text"
                      placeholder="VD: Chọn lọc tươi ngon mỗi sáng"
                      value={categoryForm.subtitle}
                      onChange={(e) =>
                        setCategoryForm((prev) =>
                          prev ? { ...prev, subtitle: e.target.value } : prev
                        )
                      }
                    />
                  </label>

                  <div className="cat-grid-2">
                    <label className="cat-field">
                      <span>Mã định danh (Slug)</span>
                      <input
                        type="text"
                        placeholder={
                          categoryForm.name ? slugPreview(categoryForm.name) : 'tu-sinh-theo-ten'
                        }
                        value={categoryForm.id}
                        disabled={categoryForm.mode === 'edit'}
                        onChange={(e) =>
                          setCategoryForm((prev) =>
                            prev ? { ...prev, id: slugPreview(e.target.value) } : prev
                          )
                        }
                      />
                    </label>

                    <label className="cat-field">
                      <span>Thứ tự hiển thị</span>
                      <input
                        type="number"
                        min={0}
                        step={1}
                        value={categoryForm.sortOrder}
                        onChange={(e) =>
                          setCategoryForm((prev) =>
                            prev ? { ...prev, sortOrder: e.target.value } : prev
                          )
                        }
                      />
                    </label>
                  </div>

                  <label className="cat-field">
                    <span>Thời hạn khiếu nại hàng tươi sống (giờ)</span>
                    <input
                      type="number"
                      min={1}
                      max={720}
                      step={1}
                      value={categoryForm.freshClaimWindowHours}
                      onChange={(e) =>
                        setCategoryForm((prev) =>
                          prev ? { ...prev, freshClaimWindowHours: e.target.value } : prev
                        )
                      }
                    />
                    <small>Mặc định 12–24 giờ cho rau củ/thịt cá, 48–72 giờ cho đồ khô.</small>
                  </label>
                </div>

                {categoryFormErr && (
                  <div className="alert-banner" role="alert">
                    <span>{categoryFormErr}</span>
                  </div>
                )}
              </div>

              <div className="cat-drawer-footer">
                <label className="cat-check-inline">
                  <input
                    type="checkbox"
                    checked={categoryForm.active}
                    onChange={(e) =>
                      setCategoryForm((prev) =>
                        prev ? { ...prev, active: e.target.checked } : prev
                      )
                    }
                  />
                  <span>Hiển thị trên Mini App</span>
                </label>

                <div style={{ display: 'flex', gap: 8 }}>
                  <button
                    type="button"
                    className="button subtle"
                    onClick={() => setCategoryForm(null)}
                  >
                    Hủy
                  </button>
                  <button type="submit" className="button primary" disabled={savingCategory}>
                    {savingCategory
                      ? 'Đang lưu…'
                      : categoryForm.mode === 'create'
                        ? 'Tạo ngành hàng'
                        : 'Lưu ngành hàng'}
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
