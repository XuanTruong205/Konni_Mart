import type { Category, Order, Product } from '../types';

export type AdminRole = 'owner' | 'manager' | 'staff_orders' | 'staff_warehouse';

export interface AdminSession {
  token: string;
  email: string;
  name: string;
  role: AdminRole;
  expiresAt: number;
}

export interface AdminProduct extends Product {
  costPrice?: number;
  lowStockThreshold?: number;
  barcode?: string;
  storageMode?: 'ambient' | 'chilled' | 'frozen';
  supplierId?: string;
}

export interface AdminCategory extends Category {
  sortOrder: number;
  active: boolean;
}

export interface AdminOrder extends Order {
  fulfillmentStage?: 'waiting_confirm' | 'picking' | 'packed' | 'out_for_delivery' | 'failed_attempt';
  shipperName?: string;
  shipperPhone?: string;
  deliverySlot?: string;
  failedReason?: string;
  failedAttempts?: number;
  updatedAt?: string;
  updatedBy?: string;
  codReconciled?: boolean;
  riskFlag?: string;
  internalNotes?: { at: string; by: string; note: string }[];
  returns?: ReturnItem[];
  zaloLogs?: ZaloMessageLog[];
}

export interface OverviewData {
  periodDays: number;
  granularity?: 'day' | 'week' | 'month';
  financials: {
    gmv: number;
    prevGmv?: number;
    completedRevenue: number;
    prevCompletedRevenue: number;
    reconciledCodTotal: number;
    prevReconciledCodTotal?: number;
    unreconciledCod: number;
    discountTotal: number;
    shippingTotal: number;
    refundTotal: number;
    wasteLoss: number;
  };
  statusCounts: Record<string, number>;
  inventorySummary: {
    totalSkus: number;
    activeSkus: number;
    lowStockCount: number;
    outOfStockCount: number;
    expiringBatchesCount: number;
  };
  storeSummary?: {
    branchCount: number;
    staffCount: number;
  };
  series: { label: string; revenue: number; orders: number; prevRevenue: number }[];
  categoryBreakdown: { id: string; name: string; revenue: number; prevRevenue?: number; qty: number }[];
  topProducts: { id: string; name: string; image?: string; qty: number; revenue: number; prevRevenue?: number }[];
  attentionProducts?: { id: string; name: string; stock: number; status: string; tone: string; expiresAt: string; daysLeft: number | null }[];
  recentOrders?: { id: string; customerName: string; total: number; status: AdminOrder['status']; createdAt: string }[];
  taskItems?: { id: string; category: string; title: string; refId: string; detail: string; priority: 'high' | 'medium' | 'low'; slaText: string; statusText: string; target: string }[];
  actionQueue: { id: string; severity: 'high' | 'medium' | 'low'; title: string; detail: string; target: string }[];
}

export interface OrderQueryResult {
  items: AdminOrder[];
  total: number;
  page: number;
  limit: number;
  statusCounts: Record<string, number>;
}

export interface ReturnItem {
  id: string;
  order_id: string;
  customer_name?: string;
  customer_phone?: string;
  type: 'refund' | 'exchange' | 'partial_refund' | 'return_goods' | 'compensate';
  items: { productId: string; name: string; quantity: number }[];
  refund_amount: number;
  restock: boolean;
  reason: string;
  status: 'pending' | 'approved' | 'rejected';
  created_by: string;
  resolved_by: string;
  created_at: string;
}

export interface StockMovement {
  id: number;
  product_id: string;
  branch_id: string;
  type: string;
  delta: number;
  before_stock: number;
  after_stock: number;
  unit_cost: number;
  reference_type: string;
  reference_id: string;
  reason: string;
  actor: string;
  created_at: string;
}

export interface InventoryBatch {
  id: string;
  product_id: string;
  branch_id: string;
  batch_code: string;
  storage_mode: 'ambient' | 'chilled' | 'frozen';
  received_at: string;
  expires_at: string;
  initial_qty: number;
  remaining_qty: number;
  cost_price: number;
  supplier_id: string;
  note: string;
  created_at: string;
}

export interface StocktakeItem {
  id: string;
  branch_id: string;
  title: string;
  status: 'draft' | 'finalized';
  items: { productId: string; name: string; systemQty: number; countedQty: number; variance: number }[];
  total_variance: number;
  variance_value: number;
  note: string;
  created_by: string;
  approved_by: string;
  created_at: string;
  finalized_at: string;
}

export interface BranchItem {
  id: string;
  name: string;
  address: string;
  phone: string;
  areas: string[];
  isDefault: boolean;
  active: boolean;
}

export interface TransferItem {
  id: string;
  from_branch: string;
  to_branch: string;
  status: 'in_transit' | 'completed';
  items: { productId: string; quantity: number }[];
  note: string;
  created_by: string;
  created_at: string;
  completed_at: string;
}

export interface SupplierItem {
  id: string;
  name: string;
  contact_name: string;
  phone: string;
  email: string;
  address: string;
  payment_terms: string;
  rating: number;
  active: boolean;
  note: string;
}

export interface PurchaseOrder {
  id: string;
  supplier_id: string;
  branch_id: string;
  status: 'ordered' | 'partial' | 'received';
  items: { productId: string; name: string; orderedQty: number; receivedQty: number; unitCost: number }[];
  total_cost: number;
  paid_amount: number;
  note: string;
  created_by: string;
  created_at: string;
  received_at: string;
}

export interface ReorderSuggestion {
  productId: string;
  name: string;
  stock: number;
  threshold: number;
  sold14Days: number;
  daysOfSupply: number | null;
  suggestedQty: number;
}

export interface CustomerCrm {
  phone: string;
  rawPhoneHash: string;
  name: string;
  areas: string[];
  latestAddress: string;
  orderCount: number;
  completedCount: number;
  cancelledCount: number;
  failedCount: number;
  cancelRate: number;
  totalSpent: number;
  lastOrderAt: string;
  riskLevel: 'low' | 'medium' | 'high';
  points: number;
  tier: string;
  tags: string[];
  note: string;
  recentOrders: { id: string; total: number; status: string; createdAt: string }[];
}

export interface SupportTicket {
  id: string;
  order_id: string;
  customer_phone: string;
  customer_name: string;
  category: string;
  priority: string;
  status: 'open' | 'in_progress' | 'resolved' | 'closed';
  subject: string;
  description: string;
  assignee: string;
  resolution: string;
  created_at: string;
  updated_at: string;
}

export interface ProductReview {
  id: string;
  product_id: string;
  customer_name: string;
  rating: number;
  comment: string;
  status: 'approved' | 'hidden';
  reply: string;
  replied_by: string;
  created_at: string;
}

export interface LoyaltyConfig {
  enabled: boolean;
  earnPerAmount: number;
  pointValue: number;
  tiers: { id: string; name: string; minSpend: number; bonusRate: number }[];
}

export interface PromotionAdmin {
  code: string;
  title: string;
  type: 'percent' | 'fixed' | 'freeship';
  percent: number;
  fixedAmount: number;
  minimum: number;
  maximum: number;
  startsAt: string;
  expiresAt: string;
  maxUses: number;
  maxPerPhone: number;
  categoryIds: string[];
  active: boolean;
  usedCount?: number;
}

export interface PromoSimResult {
  items: { productId: string; name: string; quantity: number; price: number; total: number }[];
  subtotal: number;
  discount: number;
  pointsRedeemed?: number;
  pointsDiscount?: number;
  shipping: number;
  total: number;
  coupon: string;
  estimatedCost: number;
  netMargin: number;
}

export interface DeliveryAddressConfig {
  id: string;
  label: string;
  aliases: string[];
  active: boolean;
}

export interface DeliverySlotConfig {
  id: string;
  startsAt: string;
  endsAt: string;
  cutoffAt: string;
  capacity: number;
  surcharge: number;
  active: boolean;
}

export interface DeliveryAreaConfig {
  id: string;
  name: string;
  active: boolean;
  fee: number;
  freeAbove: number | null;
  addresses: DeliveryAddressConfig[];
  slots: DeliverySlotConfig[];
}

export interface DeliveryV1SettingsPayload {
  enabled: boolean;
  areas: DeliveryAreaConfig[];
}

export interface DeliveryV1SettingsResponse {
  revision: string;
  available: boolean;
  settings: DeliveryV1SettingsPayload;
}

export interface StoreSettingsAll {
  store: {
    storeName: string;
    announcement: string;
    supportPhone: string;
    shippingFee: number;
    freeShipThreshold: number;
    deliveryAreas: string[];
    deliverySlots: { id: string; label: string; capacity: number; active: boolean }[];
    slaPendingMinutes: number;
    slaDeliveryHours: number;
    approvalThresholdAmount: number;
    approvalStockDelta: number;
  };
  cms: {
    heroEyebrow: string;
    heroTitle: string;
    heroSubtitle: string;
    banners: { id: string; title: string; image: string; target: string; active: boolean }[];
    blocks: { id: string; label: string; visible: boolean; order: number }[];
    featuredProductIds: string[];
    deliveryPolicyNote: string;
    privacyPolicyNote: string;
  };
  loyalty: LoyaltyConfig;
  zalo_templates: { key: string; name: string; template: string; active: boolean }[];
  versions?: Record<string, string>;
}

export interface ZaloMessageLog {
  id: number;
  order_id: string;
  phone: string;
  template_key: string;
  content: string;
  status: string;
  actor: string;
  created_at: string;
}

export interface CodReconciliation {
  id: string;
  shipper_name: string;
  orderIds: string[];
  expected_amount: number;
  actual_amount: number;
  variance: number;
  note: string;
  actor: string;
  created_at: string;
}

export interface ReportsData {
  profitLoss: {
    completedGross: number;
    totalDiscounts: number;
    approvedRefunds: number;
    netRevenue: number;
    estimatedCogs: number;
    wasteValue: number;
    totalShippingCollected: number;
    grossProfit: number;
    marginPercent: number;
  };
  inventoryValuation: number;
  promotionPerformance: { code: string; title: string; uses: number; discountSum: number; revenueSum: number }[];
  searchAnalytics: {
    topQueries: { query: string; hits: number; minResults: number; lastAt: string }[];
    zeroResultQueries: { query: string; hits: number; lastAt: string }[];
  };
  incidents: { id: string; severity: 'high' | 'medium' | 'low'; area: string; title: string; target: string }[];
  health: { sqliteWal: string; totalOrders: number; totalProducts: number; totalMovements: number; checkedAt: string };
}

export interface AdminUserItem {
  email: string;
  name: string;
  role: AdminRole;
  active: boolean;
  createdAt: string;
}

export interface AdminSessionItem {
  sessionId: string;
  email: string;
  name: string;
  role: AdminRole;
  createdAt: number;
  expiresAt: number;
  userAgent: string;
}

export interface ApprovalItem {
  id: string;
  action_type: string;
  title: string;
  payload: Record<string, unknown>;
  impact_amount: number;
  status: 'pending' | 'approved' | 'rejected';
  requested_by: string;
  reviewed_by: string;
  review_note: string;
  created_at: string;
  reviewed_at: string;
}

export interface AuditEntry {
  id: number;
  actor: string;
  action: string;
  target: string;
  detail: Record<string, unknown>;
  created_at: string;
}

export type AdminScreenId =
  | 'overview'
  | 'tasks'
  | 'orders'
  | 'returns'
  | 'products'
  | 'categories'
  | 'inventory'
  | 'batches'
  | 'stocktakes'
  | 'branches'
  | 'purchasing'
  | 'suppliers'
  | 'customers'
  | 'tickets'
  | 'reviews'
  | 'loyalty'
  | 'promotions'
  | 'simulator'
  | 'cms'
  | 'settings'
  | 'cod'
  | 'reports'
  | 'approvals'
  | 'users'
  | 'audit'
  | 'incidents';
