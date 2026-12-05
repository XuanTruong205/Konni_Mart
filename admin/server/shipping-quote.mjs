import { DomainError } from './stock-ledger.mjs';

// Fees come exclusively from the selected, active zone of the current branch.
// Zero is a valid configured fee/threshold; missing configuration is not zero.
export function shippingQuote(zone, { subtotal, fulfillmentMethod = 'delivery', freeShipping = false, surcharge = 0 }) {
  if (fulfillmentMethod === 'counter_pickup') {
    return { zoneId: null, freeshipQualified: true, shipping: 0 };
  }
  if (!zone) {
    throw new DomainError('DELIVERY_ZONE_UNAVAILABLE', 'Chọn khu vực giao hàng đang được cửa hàng phục vụ.', 409);
  }
  for (const field of ['base_fee_vnd', 'free_ship_threshold_vnd', 'min_order_vnd']) {
    if (!Number.isSafeInteger(zone[field]) || zone[field] < 0) {
      throw new DomainError('DELIVERY_CONFIG_UNAVAILABLE', 'Phí giao khu vực này chưa được cấu hình đầy đủ. Liên hệ cửa hàng để được hỗ trợ.', 409);
    }
  }
  if (!Number.isSafeInteger(surcharge) || surcharge < 0) {
    throw new DomainError('DELIVERY_CONFIG_UNAVAILABLE', 'Phụ phí giao hàng chưa hợp lệ.', 409);
  }
  if (subtotal < zone.min_order_vnd) {
    throw new DomainError('MIN_ORDER_NOT_MET', 'Đơn giao khu vực này cần thêm ' + (zone.min_order_vnd - subtotal).toLocaleString('vi-VN') + ' ₫ tiền hàng.', 409);
  }
  const freeshipQualified = freeShipping || subtotal >= zone.free_ship_threshold_vnd;
  return { zoneId: zone.id, freeshipQualified, shipping: (freeshipQualified ? 0 : zone.base_fee_vnd) + surcharge };
}
