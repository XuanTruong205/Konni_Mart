import { z } from 'zod';
import { ApiError, DEFAULT_CHECKOUT_AGREEMENTS, normalizeServerOrder, request } from './api';
import type { CartItem, Catalog, CheckoutAgreements, Order, OrderIntent, Quote } from '../types';

const id = z.string().min(1).max(200);
const timestamp = z.iso.datetime({ offset: true });
export const selectionSchema = z.object({ areaId: id, slotId: id, verificationId: id, expiresAt: timestamp });
export type DeliverySelection = z.infer<typeof selectionSchema>;
export type DeliveryIntent = OrderIntent & { delivery?: DeliverySelection };

const areasSchema = z.object({ revision: id, areas: z.array(z.object({ id, name: z.string().min(1), active: z.boolean() })) });
const verifiedSchema = z.object({
  status: z.literal('verified'),
  verificationId: id,
  areaId: id,
  address: z.string().min(10).max(300),
  expiresAt: timestamp,
});
const verificationSchema = z.discriminatedUnion('status', [
  verifiedSchema,
  z.object({ status: z.literal('ambiguous'), candidates: z.array(z.object({ id, label: z.string().min(1) })).min(1) }),
  z.object({ status: z.literal('unsupported'), message: z.string().min(1) }),
]);
const slotsSchema = z.object({
  revision: id,
  slots: z.array(z.object({ id, startsAt: timestamp, endsAt: timestamp, cutoffAt: timestamp, available: z.boolean() })),
});
const money = z.number().int().nonnegative();
const quoteSchema = z.object({
  items: z.array(
    z.object({
      productId: id,
      name: z.string(),
      image: z.string(),
      unit: z.string(),
      quantity: z.number().int().positive(),
      price: money,
      total: money,
      saleMode: z.enum(['unit', 'weight']).optional(),
      pricePerKgVnd: z.number().nullable().optional(),
      estimatedGrams: z.number().nullable().optional(),
      isMustHave: z.boolean().optional(),
    })
  ),
  subtotal: money,
  discount: money,
  shipping: money,
  total: money,
  coupon: z.string(),
  fingerprint: id,
  expiresAt: timestamp,
  delivery: selectionSchema,
});

export type DeliveryArea = z.infer<typeof areasSchema>['areas'][number];
export type Verification = z.infer<typeof verificationSchema>;
export type VerifiedAddress = z.infer<typeof verifiedSchema>;
export type DeliverySlot = z.infer<typeof slotsSchema>['slots'][number];
export type DeliveryQuote = z.infer<typeof quoteSchema>;

export function deliveryMode(catalog: Catalog | null): 'legacy' | 'v1' | 'unsupported' {
  const delivery: unknown = catalog?.delivery;
  if (!delivery || typeof delivery !== 'object' || !('contractVersion' in delivery) || delivery.contractVersion === undefined) {
    return 'legacy';
  }
  return delivery.contractVersion === 1 ? 'v1' : 'unsupported';
}

function parse<T>(schema: z.ZodType<T>, value: unknown): T {
  const result = schema.safeParse(value);
  if (!result.success) {
    throw new ApiError('Dữ liệu giao hàng chưa hợp lệ. Vui lòng thử lại hoặc liên hệ cửa hàng.', 502, 'DELIVERY_CONTRACT_INVALID');
  }
  return result.data;
}

export function sameDelivery(a: DeliverySelection, b: DeliverySelection) {
  return a.areaId === b.areaId && a.slotId === b.slotId && a.verificationId === b.verificationId;
}

export function deliveryDate(now = new Date()) {
  const parts = new Intl.DateTimeFormat('en-CA', {
    timeZone: 'Asia/Ho_Chi_Minh',
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
  }).formatToParts(now);
  return ['year', 'month', 'day'].map((type) => parts.find((p) => p.type === type)?.value).join('-');
}

export const deliveryApi = {
  areas: async () => parse(areasSchema, await request('/delivery/areas')),
  verify: async (areaId: string, address: string, candidateId?: string) =>
    parse(
      verificationSchema,
      await request('/delivery/verify-address', {
        method: 'POST',
        body: JSON.stringify({ areaId, address, ...(candidateId ? { candidateId } : {}) }),
      })
    ),
  slots: async (areaId: string, date: string) =>
    parse(slotsSchema, await request(`/delivery/slots?${new URLSearchParams({ areaId, date })}`)),
  quote: async (
    items: CartItem[],
    coupon: string,
    delivery: DeliverySelection,
    agreements: CheckoutAgreements = DEFAULT_CHECKOUT_AGREEMENTS
  ) => {
    const quote = parse(
      quoteSchema,
      await request('/checkout/quote', {
        method: 'POST',
        body: JSON.stringify({
          items: items.map((i) => ({ ...i, qty: i.quantity, isMustHave: !!i.isMustHave })),
          coupon,
          promoCode: coupon,
          delivery,
          defaultOosAction: agreements.defaultOosAction,
          allowUnderweightPct: agreements.allowUnderweightPct,
          allowOverweightPct: agreements.allowOverweightPct,
          lineOverageCapVnd: agreements.lineOverageCapVnd,
          orderOverageCapVnd: agreements.orderOverageCapVnd,
        }),
      })
    );
    if (
      !sameDelivery(quote.delivery, delivery) ||
      Date.parse(quote.expiresAt) <= Date.now() ||
      Date.parse(quote.delivery.expiresAt) <= Date.now()
    ) {
      throw new ApiError('Báo giá không còn khớp lựa chọn giao hàng. Vui lòng kiểm tra lại.', 409, 'DELIVERY_QUOTE_INVALID');
    }
    return quote;
  },
  order: async (intent: DeliveryIntent): Promise<Order> => {
    const delivery = parse(selectionSchema, intent.delivery);
    const agreements = intent.agreements || DEFAULT_CHECKOUT_AGREEMENTS;
    const raw = await request<Record<string, unknown>>('/orders', {
      method: 'POST',
      headers: { 'Idempotency-Key': intent.key },
      body: JSON.stringify({
        items: intent.items.map((i) => ({ ...i, qty: i.quantity, isMustHave: !!i.isMustHave })),
        customer: intent.customer,
        recipient: intent.customer,
        coupon: intent.coupon,
        promoCode: intent.coupon,
        expectedFingerprint: intent.expectedFingerprint,
        quoteFingerprint: intent.expectedFingerprint,
        deliveryArea: intent.deliveryArea,
        paymentMethod: 'cod',
        delivery,
        defaultOosAction: agreements.defaultOosAction,
        allowUnderweightPct: agreements.allowUnderweightPct,
        allowOverweightPct: agreements.allowOverweightPct,
        lineOverageCapVnd: agreements.lineOverageCapVnd,
        orderOverageCapVnd: agreements.orderOverageCapVnd,
      }),
    });
    return normalizeServerOrder(raw);
  },
};

export function isDeliveryQuote(quote: Quote | null): quote is DeliveryQuote {
  return !!quote && quoteSchema.safeParse(quote).success;
}

export function readDeliverySnapshot(order: Order) {
  const result = z
    .object({
      delivery: z.object({
        areaName: z.string(),
        address: z.string(),
        startsAt: timestamp,
        endsAt: timestamp,
        verificationMethod: z.literal('store-address-list'),
      }),
    })
    .safeParse(order);
  return result.success ? result.data.delivery : null;
}
