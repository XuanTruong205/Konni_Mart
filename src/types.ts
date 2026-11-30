export interface Product { id: string; name: string; categoryId: string; price: number; originalPrice: number; unit: string; image: string; origin: string; tags: string[]; stock: number; rating: number; description: string; active?: boolean }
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
export interface PublicReview { id: string; product_id: string; customer_name: string; rating: number; comment: string; reply: string; created_at: string }
export interface Catalog {
  products: Product[];
  categories: Category[];
  promotions: Promotion[];
  delivery?: { areas: string[]; supportPhone: string; shippingFee?: number; freeShipThreshold?: number; slots?: { id: string; label: string; capacity: number; active: boolean }[] };
  storefront?: StorefrontCms;
}
export interface CartItem { productId: string; quantity: number }
export interface Customer { name: string; phone: string; address: string; note: string }
export interface Quote { items: { productId: string; name: string; image: string; unit: string; quantity: number; price: number; total: number }[]; subtotal: number; discount: number; shipping: number; total: number; coupon: string; fingerprint: string }
export interface Order extends Quote { id: string; customer: Customer; paymentMethod: 'cod'; status: 'pending' | 'confirmed' | 'shipping' | 'completed' | 'cancelled'; createdAt: string; deliveryArea?: string; history?: { status: Order['status']; at: string; actor?: string; reason?: string }[] }
export interface OrderIntent { key: string; items: CartItem[]; customer: Customer; coupon: string; expectedFingerprint: string; deliveryArea: string; createdAt: number }
