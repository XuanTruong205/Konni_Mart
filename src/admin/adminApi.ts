import { adminLogin, adminRequest, api } from '../services/api';
import type {
  AdminCategory,
  AdminOrder,
  AdminProduct,
  AdminRole,
  AdminSession,
  AdminSessionItem,
  AdminUserItem,
  ApprovalItem,
  AuditEntry,
  BranchItem,
  CodReconciliation,
  CustomerCrm,
  DeliveryV1SettingsPayload,
  DeliveryV1SettingsResponse,
  InventoryBatch,
  LoyaltyConfig,
  OrderQueryResult,
  OverviewData,
  ProductReview,
  PromoSimResult,
  PromotionAdmin,
  PurchaseOrder,
  ReorderSuggestion,
  ReportsData,
  ReturnItem,
  StockMovement,
  StocktakeItem,
  StoreSettingsAll,
  SupplierItem,
  SupportTicket,
  TransferItem,
  ZaloMessageLog,
} from './types';

const base = (import.meta.env.VITE_API_URL || '').replace(/\/$/, '');

export function broadcastCatalogSync() {
  try {
    window.dispatchEvent(new Event('km-catalog-updated'));
    localStorage.setItem('km-catalog-sync-ts', String(Date.now()));
    if (typeof BroadcastChannel !== 'undefined') {
      const ch = new BroadcastChannel('konni-mart-catalog');
      ch.postMessage(Date.now());
      ch.close();
    }
  } catch {
    /* Ignore restricted browser storage/channel errors */
  }
}

async function mutateCatalog<T>(promise: Promise<T>): Promise<T> {
  const res = await promise;
  broadcastCatalogSync();
  return res;
}

const ROLE_PERMS: Record<AdminRole, string[]> = {
  owner: ['*'],
  manager: [
    'overview.read', 'orders.read', 'orders.write', 'orders.fulfill', 'returns.read', 'returns.write',
    'products.read', 'products.write', 'categories.write', 'inventory.read', 'inventory.write',
    'batches.read', 'batches.write', 'stocktakes.read', 'stocktakes.write', 'branches.read', 'branches.write',
    'purchasing.read', 'purchasing.write', 'customers.read', 'customers.write',
    'tickets.read', 'tickets.write', 'reviews.write', 'loyalty.write',
    'promotions.read', 'promotions.write', 'cms.write', 'cod.read', 'cod.write',
    'reports.read', 'audit.read', 'approvals.read', 'approvals.request', 'approvals.review',
    'users.read', 'sessions.read', 'incidents.read', 'zalo.write',
  ],
  staff_orders: [
    'overview.read', 'orders.read', 'orders.write', 'orders.fulfill', 'returns.read', 'returns.write',
    'products.read', 'customers.read', 'customers.write', 'tickets.read', 'tickets.write',
    'reviews.write', 'promotions.read', 'approvals.read', 'approvals.request', 'zalo.write',
  ],
  staff_warehouse: [
    'overview.read', 'orders.read', 'orders.fulfill',
    'products.read', 'inventory.read', 'inventory.write',
    'batches.read', 'batches.write', 'stocktakes.read', 'stocktakes.write', 'branches.read',
    'purchasing.read', 'purchasing.write', 'approvals.read', 'approvals.request',
  ],
};

export function can(role: AdminRole | undefined, perm: string): boolean {
  if (!role) return false;
  const list = ROLE_PERMS[role] || [];
  return list.includes('*') || list.includes(perm);
}

export async function loginAdminPortal(email: string, password: string): Promise<AdminSession> {
  const res = await adminLogin(email, password) as AdminSession;
  return { ...res, name: res.name || 'Quản trị viên', role: res.role || 'owner' };
}

export async function downloadAdminFile(token: string, path: string, filename: string) {
  const res = await fetch(`${base}/api/admin${path}`, {
    headers: { Authorization: `Bearer ${token}` },
  });
  if (!res.ok) {
    const err = await res.json().catch(() => null);
    if (res.status === 401) {
      window.dispatchEvent(new CustomEvent('km-admin-session-expired', { detail: err?.error || 'Phiên quản trị không hợp lệ hoặc đã hết hạn. Vui lòng đăng nhập lại.' }));
    }
    throw new Error(err?.error || 'Không thể tải tệp xuất dữ liệu.');
  }
  const blob = await res.blob();
  const url = URL.createObjectURL(blob);
  const a = document.createElement('a');
  a.href = url;
  a.download = filename;
  document.body.appendChild(a);
  a.click();
  a.remove();
  URL.revokeObjectURL(url);
}

export const adminApi = {
  logout: (t: string) => adminRequest(t, '/logout', { method: 'POST' }),
  changePassword: (t: string, currentPassword: string, newPassword: string) =>
    adminRequest<AdminSession>(t, '/change-password', { method: 'POST', body: JSON.stringify({ currentPassword, newPassword }) }),
  catalog: () => api.catalog(),
  overview: (t: string, days = 30, granularity = 'day') => adminRequest<OverviewData>(t, `/overview?days=${days}&granularity=${granularity}`),

  // Orders & Returns
  queryOrders: (t: string, params: Record<string, string | number>, options?: { signal?: AbortSignal }) => {
    const qs = new URLSearchParams(Object.entries(params).map(([k, v]) => [k, String(v)])).toString();
    return adminRequest<OrderQueryResult>(t, `/orders/query?${qs}`, options?.signal ? { signal: options.signal } : {});
  },
  orderDetail: (t: string, id: string) => adminRequest<AdminOrder>(t, `/orders/${encodeURIComponent(id)}`),
  orderStatus: (t: string, id: string, status: string, reason: string) =>
    adminRequest<AdminOrder>(t, `/orders/${encodeURIComponent(id)}/status`, { method: 'PATCH', body: JSON.stringify({ status, reason }) }),
  orderFulfillment: (t: string, id: string, payload: Record<string, unknown>) =>
    adminRequest<AdminOrder>(t, `/orders/${encodeURIComponent(id)}/fulfillment`, { method: 'PATCH', body: JSON.stringify(payload) }),
  bulkOrderStatus: (t: string, orderIds: string[], status: string, reason: string) =>
    adminRequest<{ updated: string[]; failed: { id: string; error: string }[] }>(t, '/orders/bulk-status', { method: 'POST', body: JSON.stringify({ orderIds, status, reason }) }),
  returns: (t: string) => adminRequest<ReturnItem[]>(t, '/returns'),
  createReturn: (t: string, body: Record<string, unknown>) => adminRequest<{ id: string; status: string; needsApproval: boolean }>(t, '/returns', { method: 'POST', body: JSON.stringify(body) }),
  reviewReturnsBulk: (t: string, returnIds: string[], decision: 'approved' | 'rejected') =>
    adminRequest<{ updated: string[] }>(t, '/returns/bulk-review', { method: 'POST', body: JSON.stringify({ returnIds, decision }) }),

  // Products, Categories, Inventory, Batches, Stocktakes, Branches
  saveProduct: (t: string, p: AdminProduct, expectedUpdatedAt = '') =>
    mutateCatalog(adminRequest<AdminProduct>(t, `/products/${encodeURIComponent(p.id)}`, {
      method: 'PUT',
      ...(expectedUpdatedAt ? { headers: { 'X-Expected-Updated-At': expectedUpdatedAt } } : {}),
      body: JSON.stringify(p),
    })),
  adjustStock: (t: string, body: { productId: string; branchId?: string; type: string; delta: number; reason: string }) =>
    adminRequest<{ approvalRequired?: boolean; approvalId?: string; message?: string; product?: AdminProduct }>(t, '/inventory/adjust', { method: 'POST', body: JSON.stringify(body) }),
  movements: (t: string, productId = '', type = '') => {
    const qs = new URLSearchParams({ ...(productId ? { productId } : {}), ...(type ? { type } : {}) }).toString();
    return adminRequest<StockMovement[]>(t, `/inventory/movements${qs ? `?${qs}` : ''}`);
  },
  categories: (t: string) => adminRequest<AdminCategory[]>(t, '/categories'),
  saveCategory: (t: string, c: AdminCategory) => mutateCatalog(adminRequest<AdminCategory>(t, `/categories/${encodeURIComponent(c.id)}`, { method: 'PUT', body: JSON.stringify(c) })),
  deleteCategory: (t: string, id: string) => mutateCatalog(adminRequest(t, `/categories/${encodeURIComponent(id)}`, { method: 'DELETE' })),
  batches: (t: string) => adminRequest<InventoryBatch[]>(t, '/batches'),
  createBatch: (t: string, body: Record<string, unknown>) => adminRequest<{ id: string }>(t, '/batches', { method: 'POST', body: JSON.stringify(body) }),
  disposeBatch: (t: string, id: string, reason: string) => adminRequest(t, `/batches/${encodeURIComponent(id)}/dispose`, { method: 'POST', body: JSON.stringify({ reason }) }),
  markdownBatch: (t: string, id: string, discountPercent: number) => adminRequest<{ warningBelowCost: boolean }>(t, `/batches/${encodeURIComponent(id)}/markdown`, { method: 'POST', body: JSON.stringify({ discountPercent }) }),
  stocktakes: (t: string) => adminRequest<StocktakeItem[]>(t, '/stocktakes'),
  createStocktake: (t: string, body: Record<string, unknown>) => adminRequest<{ id: string }>(t, '/stocktakes', { method: 'POST', body: JSON.stringify(body) }),
  finalizeStocktake: (t: string, id: string) => adminRequest(t, `/stocktakes/${encodeURIComponent(id)}/finalize`, { method: 'POST' }),
  branches: (t: string) => adminRequest<BranchItem[]>(t, '/branches'),
  saveBranch: (t: string, b: Omit<BranchItem, 'isDefault'>) => adminRequest(t, `/branches/${encodeURIComponent(b.id)}`, { method: 'PUT', body: JSON.stringify(b) }),
  transfers: (t: string) => adminRequest<TransferItem[]>(t, '/transfers'),
  createTransfer: (t: string, body: Record<string, unknown>) => adminRequest<{ id: string }>(t, '/transfers', { method: 'POST', body: JSON.stringify(body) }),
  completeTransfer: (t: string, id: string) => adminRequest(t, `/transfers/${encodeURIComponent(id)}/complete`, { method: 'POST' }),

  // Purchasing
  suppliers: (t: string) => adminRequest<SupplierItem[]>(t, '/suppliers'),
  saveSupplier: (t: string, s: Record<string, unknown>) => adminRequest(t, `/suppliers/${encodeURIComponent(String(s.id))}`, { method: 'PUT', body: JSON.stringify(s) }),
  purchaseOrders: (t: string) => adminRequest<PurchaseOrder[]>(t, '/purchase-orders'),
  createPO: (t: string, body: Record<string, unknown>) => adminRequest<{ id: string }>(t, '/purchase-orders', { method: 'POST', body: JSON.stringify(body) }),
  receivePO: (t: string, id: string, receivedItems: { productId: string; qty: number; expiresAt: string }[]) =>
    adminRequest(t, `/purchase-orders/${encodeURIComponent(id)}/receive`, { method: 'POST', body: JSON.stringify({ receivedItems }) }),
  payPO: (t: string, id: string, amount: number) => adminRequest(t, `/purchase-orders/${encodeURIComponent(id)}/pay`, { method: 'POST', body: JSON.stringify({ amount }) }),
  reorderSuggestions: (t: string) => adminRequest<ReorderSuggestion[]>(t, '/reorder-suggestions'),

  // CRM, Tickets, Reviews, Loyalty
  customers: (t: string, q = '', risk = 'all') => adminRequest<CustomerCrm[]>(t, `/customers?q=${encodeURIComponent(q)}&risk=${risk}`),
  saveCustomerNote: (t: string, phone: string, body: { tags: string[]; note: string; riskOverride: string }) =>
    adminRequest(t, `/customers/${encodeURIComponent(phone)}/note`, { method: 'PUT', body: JSON.stringify(body) }),
  tickets: (t: string) => adminRequest<SupportTicket[]>(t, '/tickets'),
  createTicket: (t: string, body: Record<string, unknown>) => adminRequest<{ id: string }>(t, '/tickets', { method: 'POST', body: JSON.stringify(body) }),
  updateTicket: (t: string, id: string, body: Record<string, unknown>) => adminRequest(t, `/tickets/${encodeURIComponent(id)}`, { method: 'PATCH', body: JSON.stringify(body) }),
  reviews: (t: string) => adminRequest<ProductReview[]>(t, '/reviews'),
  createReview: (t: string, body: Record<string, unknown>) => mutateCatalog(adminRequest(t, '/reviews', { method: 'POST', body: JSON.stringify(body) })),
  moderateReview: (t: string, id: string, body: { status?: string; reply?: string }) =>
    mutateCatalog(adminRequest(t, `/reviews/${encodeURIComponent(id)}`, { method: 'PATCH', body: JSON.stringify(body) })),
  loyalty: (t: string) => adminRequest<{ config: LoyaltyConfig; ledger: { id: number; phone: string; points_delta: number; reason: string; actor: string; created_at: string }[] }>(t, '/loyalty'),
  saveLoyaltyConfig: (t: string, cfg: LoyaltyConfig) => adminRequest(t, '/loyalty/config', { method: 'PUT', body: JSON.stringify(cfg) }),
  adjustPoints: (t: string, body: { phone: string; pointsDelta: number; reason: string }) => adminRequest(t, '/loyalty/adjust', { method: 'POST', body: JSON.stringify(body) }),

  // Growth & CMS
  promotions: (t: string) => adminRequest<PromotionAdmin[]>(t, '/promotions'),
  savePromotion: (t: string, p: PromotionAdmin) => mutateCatalog(adminRequest(t, `/promotions/${encodeURIComponent(p.code)}`, { method: 'PUT', body: JSON.stringify(p) })),
  deletePromotion: (t: string, code: string) => mutateCatalog(adminRequest(t, `/promotions/${encodeURIComponent(code)}`, { method: 'DELETE' })),
  simulatePromo: (t: string, items: { productId: string; quantity: number }[], coupon: string, customerPhone = '', redeemPoints = 0) =>
    adminRequest<PromoSimResult>(t, '/promotions/simulate', {
      method: 'POST',
      body: JSON.stringify({
        items,
        coupon,
        ...(customerPhone ? { customerPhone } : {}),
        ...(redeemPoints > 0 ? { redeemPoints } : {}),
      }),
    }),
  settings: (t: string) => adminRequest<StoreSettingsAll>(t, '/settings'),
  saveSetting: (t: string, key: 'store' | 'cms' | 'zalo_templates', value: unknown, expectedUpdatedAt = '') =>
    mutateCatalog(adminRequest(t, `/settings/${key}`, {
      method: 'PUT',
      ...(expectedUpdatedAt ? { headers: { 'X-Expected-Updated-At': expectedUpdatedAt } } : {}),
      body: JSON.stringify(value),
    })),
  deliverySettings: (t: string) => adminRequest<DeliveryV1SettingsResponse>(t, '/delivery/settings'),
  saveDeliverySettings: (t: string, expectedRevision: string, settings: DeliveryV1SettingsPayload) =>
    mutateCatalog(adminRequest<DeliveryV1SettingsResponse>(t, '/delivery/settings', {
      method: 'PUT',
      body: JSON.stringify({ expectedRevision, settings }),
    })),
  zaloLogs: (t: string) => adminRequest<ZaloMessageLog[]>(t, '/zalo/logs'),
  sendZaloTest: (t: string, orderId: string, templateKey: string) =>
    adminRequest<{ content: string }>(t, '/zalo/send-test', { method: 'POST', body: JSON.stringify({ orderId, templateKey }) }),

  // COD, Reports, System
  cod: (t: string) => adminRequest<{ unreconciledOrders: AdminOrder[]; reconciliations: CodReconciliation[] }>(t, '/cod'),
  reconcileCod: (t: string, body: { orderIds: string[]; shipperName: string; actualAmount: number; note: string }) =>
    adminRequest(t, '/cod/reconcile', { method: 'POST', body: JSON.stringify(body) }),
  reports: (t: string) => adminRequest<ReportsData>(t, '/reports'),
  users: (t: string) => adminRequest<AdminUserItem[]>(t, '/users'),
  createUser: (t: string, body: Record<string, unknown>) => adminRequest(t, '/users', { method: 'POST', body: JSON.stringify(body) }),
  updateUser: (t: string, email: string, body: Record<string, unknown>) => adminRequest(t, `/users/${encodeURIComponent(email)}`, { method: 'PATCH', body: JSON.stringify(body) }),
  sessions: (t: string) => adminRequest<AdminSessionItem[]>(t, '/sessions'),
  revokeSession: (t: string, prefix: string) => adminRequest(t, `/sessions/${encodeURIComponent(prefix)}`, { method: 'DELETE' }),
  approvals: (t: string) => adminRequest<ApprovalItem[]>(t, '/approvals'),
  reviewApproval: (t: string, id: string, decision: 'approved' | 'rejected', note: string) =>
    adminRequest(t, `/approvals/${encodeURIComponent(id)}/review`, { method: 'POST', body: JSON.stringify({ decision, note }) }),
  auditQuery: (t: string, params: Record<string, string | number>) => {
    const qs = new URLSearchParams(Object.entries(params).map(([k, v]) => [k, String(v)])).toString();
    return adminRequest<{ items: AuditEntry[]; total: number; page: number; limit: number }>(t, `/audit/query?${qs}`);
  },
  incidents: (t: string) => adminRequest<{ incidents: ReportsData['incidents']; health: ReportsData['health'] }>(t, '/incidents'),
};
