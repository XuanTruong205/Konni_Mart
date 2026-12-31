export type SaleMode = 'unit' | 'weight';
export type SubstitutionPolicy = 'standard' | 'explicit_customer_approval_only' | 'no_substitution';
export type DefaultOosAction = 'remove_item' | 'substitute_preapproved' | 'ask_me';
export type FulfillmentMethod = 'delivery' | 'counter_pickup';

export interface Product {
  id: string;
  name: string;
  categoryId: string;
  price: number;
  originalPrice: number;
  unit: string;
  image: string;
  origin: string;
  tags: string[];
  stock: number;
  rating: number;
  description: string;
  active?: boolean;
  productGroupId?: string | null;
  saleMode?: SaleMode;
  pricePerKgVnd?: number | null;
  estimatedWeightGrams?: number | null;
  storageMode?: 'ambient' | 'chilled' | 'frozen';
  substitutionPolicy?: SubstitutionPolicy;
}

export interface Category { id: string; name: string; subtitle: string; image: string }
export interface Promotion { code: string; title: string; type?: 'percent' | 'fixed' | 'freeship'; percent: number; fixedAmount?: number; minimum: number; maximum: number }

export interface StorefrontCms {
  storeName?: string;
  announcement?: string;
  heroEyebrow: string;
  heroTitle: string;
  heroSubtitle: string;
  banners?: { id: string; title: string; image: string; target: string; active: boolean }[];
  blocks?: { id: string; label: string; visible: boolean; order: number }[];
  featuredProductIds?: string[];
  deliveryPolicyNote?: string;
  privacyPolicyNote?: string;
}

export interface PublishedPolicy {
  policyType: 'delivery' | 'return_refund' | 'privacy' | 'weight_substitution';
  versionNumber: number;
  title: string;
  contentMarkdown: string;
  effectiveFrom?: string;
}

export interface PublicReview {
  id: string;
  productId: string;
  displayName: string;
  rating: number;
  comment: string;
  staffReply?: string;
  createdAt: string;
}

export interface LoyaltyTier { id: string; name: string; minSpend: number; bonusRate: number }
export interface LoyaltyProfile {
  enabled: boolean;
  pointsBalance: number;
  lifetimeSpentVnd: number;
  tier: LoyaltyTier;
  nextTier: LoyaltyTier | null;
  pointValueVnd: number;
  ledger: { id: number | string; entryType: string; pointsDelta: number; reason: string; orderId?: string; createdAt: string }[];
}

export interface Catalog {
  products: Product[];
  categories: Category[];
  promotions: Promotion[];
  branchId?: string;
  delivery?: {
    contractVersion?: number;
    areas: string[];
    supportPhone: string;
    shippingFee?: number;
    freeShipThreshold?: number;
    slots?: { id: string; label: string; capacity: number; active: boolean }[];
  };
  storefront?: StorefrontCms;
}

export interface CartItem {
  productId: string;
  quantity: number;
  isMustHave?: boolean;
  preapprovedSubProductId?: string;
  preapprovedSubMaxPriceVnd?: number;
}

export interface CheckoutAgreements {
  fulfillmentMethod: FulfillmentMethod;
  defaultOosAction: DefaultOosAction;
  allowUnderweightPct: number;
  allowOverweightPct: number;
  lineOverageCapVnd: number;
  orderOverageCapVnd: number;
  redeemPoints: number;
}

export interface Customer { name: string; phone: string; address: string; note: string }

export interface QuoteLineItem {
  productId: string;
  name: string;
  image: string;
  unit: string;
  quantity: number;
  price: number;
  total: number;
  saleMode?: SaleMode;
  pricePerKgVnd?: number | null;
  estimatedGrams?: number | null;
  isMustHave?: boolean;
  preapprovedSubProductId?: string;
  preapprovedSubMaxPriceVnd?: number;
  substitutionPolicy?: SubstitutionPolicy;
}

export interface Quote {
  items: QuoteLineItem[];
  subtotal: number;
  discount: number;
  pointsRedeemed?: number;
  pointsDiscount?: number;
  shipping: number;
  total: number;
  coupon: string;
  fingerprint: string;
  fulfillmentMethod?: FulfillmentMethod;
  freeshipQualified?: boolean;
  promoQualified?: boolean;
}

export interface OrderAmountsBreakdown {
  agreed: { subtotalVnd: number; discountVnd: number; shippingVnd: number; payableVnd: number };
  fulfilled: { subtotalVnd: number; discountVnd: number; shippingVnd: number; payableVnd: number };
  settlement: { paidVnd: number; refundedVnd: number; collectMoreDueVnd: number; refundDueVnd: number };
}

export interface OrderLineDetail {
  lineId: string;
  productId: string;
  name: string;
  image: string;
  unit: string;
  saleMode: SaleMode;
  substitutionPolicy?: SubstitutionPolicy;
  isMustHave?: boolean;
  agreedQty: number;
  agreedGrams?: number | null;
  agreedUnitPriceVnd: number;
  agreedPricePerKgVnd?: number | null;
  agreedLineTotalVnd: number;
  fulfilledQty: number;
  fulfilledGrams?: number | null;
  fulfilledLineTotalVnd: number;
  netPaidCapVnd?: number;
  refundedQty?: number;
  refundedAmountVnd?: number;
  resolution?: string;
}

export interface OrderConfirmationProposal {
  id: string;
  confirmationType: 'substitution' | 'weight_variance' | 'reschedule_slot';
  orderItemId?: string | null;
  status: 'pending' | 'accepted' | 'rejected' | 'remove_item' | 'expired_escalated' | 'superseded';
  expiresAt: string;
  previousPayableVnd: number;
  proposedPayableVnd: number;
  priceDeltaVnd: number;
  proposalPayload: {
    originalProductName?: string;
    proposedProductId?: string;
    proposedProductName?: string;
    proposedUnitLabel?: string;
    proposedImageUrl?: string;
    proposedUnitPriceVnd?: number;
    proposedQty?: number;
    orderedGrams?: number;
    actualGrams?: number;
    pricePerKgVnd?: number;
    proposedSlotLabel?: string;
    note?: string;
  };
}

export interface OrderReturnMilestone {
  id: string;
  reasonCategory: string;
  returnType?: 'refund_only' | 'return_and_refund' | 'redelivery_replacement';
  status: 'pending' | 'awaiting_second_approver' | 'approved' | 'rejected' | 'completed';
  approvedRefundVnd: number;
  payoutRef?: string;
  createdAt: string;
  approvedAt?: string;
  completedAt?: string;
}

export interface SupportTicketSummary {
  id: string;
  orderId?: string;
  orderItemId?: string;
  category: 'missing_item' | 'wrong_item' | 'damaged' | 'late_delivery' | 'billing_mismatch' | 'other';
  status: 'open' | 'in_progress' | 'resolved' | 'closed';
  subject: string;
  resolutionSummary?: string;
  createdAt: string;
  updatedAt?: string;
}

export interface OrderSupportBundle {
  tickets: SupportTicketSummary[];
  returns: OrderReturnMilestone[];
}

export interface RebuyPreviewLine {
  productId: string;
  name: string;
  image: string;
  oldUnit: string;
  currentUnit: string;
  oldPriceVnd: number;
  currentPriceVnd: number;
  requestedQty: number;
  availableStock: number;
  active: boolean;
  product?: Product;
}

export interface Order extends Quote {
  id: string;
  version?: number;
  isDeviceTrial?: boolean;
  customer: Customer;
  paymentMethod: 'cod';
  status: 'pending' | 'confirmed' | 'cancel_requested' | 'shipping' | 'completed' | 'cancelled';
  fulfillmentStage?:
    | 'unassigned'
    | 'waiting_confirm'
    | 'picking'
    | 'awaiting_customer'
    | 'packed'
    | 'out_for_delivery'
    | 'delivered'
    | 'failed_attempt'
    | 'delivery_failed';
  shipperName?: string;
  shipperPhone?: string;
  deliverySlot?: string;
  pointsAwarded?: number;
  createdAt: string;
  deliveryArea?: string;
  customerAgreements?: Partial<CheckoutAgreements> & { freeshipLocked?: boolean; promoLocked?: boolean };
  amounts?: OrderAmountsBreakdown;
  lines?: OrderLineDetail[];
  pendingConfirmations?: OrderConfirmationProposal[];
  returns?: OrderReturnMilestone[];
  tickets?: SupportTicketSummary[];
  ownership?: { buyerCustomerId?: string | null; isAuthenticatedAccount?: boolean };
  history?: { status: Order['status']; at: string; actor?: string; reason?: string }[];
}

export interface OrderIntent {
  key: string;
  contractVersion?: number;
  mode?: 'live_store' | 'device_trial';
  items: CartItem[];
  customer: Customer;
  coupon: string;
  expectedFingerprint: string;
  deliveryArea: string;
  deliverySlot?: string;
  agreements?: CheckoutAgreements;
  redeemPoints?: number;
  createdAt: number;
}
