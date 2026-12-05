export type BadgeTone = 'neutral' | 'emerald' | 'amber' | 'indigo' | 'danger' | 'brand';

const dateTime = new Intl.DateTimeFormat('vi-VN', {
  timeZone: 'Asia/Ho_Chi_Minh',
  day: '2-digit',
  month: '2-digit',
  year: 'numeric',
  hour: '2-digit',
  minute: '2-digit',
});

const dateOnly = new Intl.DateTimeFormat('vi-VN', {
  timeZone: 'Asia/Ho_Chi_Minh',
  day: '2-digit',
  month: '2-digit',
  year: 'numeric',
});

const moneyFormatter = new Intl.NumberFormat('vi-VN');

export const vocabulary: Record<string, string> = {
  pending: 'Chờ xử lý',
  confirmed: 'Đã tiếp nhận',
  completed: 'Hoàn thành',
  cancelled: 'Đã hủy',
  cancel_requested: 'Yêu cầu hủy',
  picking: 'Đang soạn hàng',
  packed: 'Đã đóng gói',
  out_for_delivery: 'Đang giao',
  awaiting_customer: 'Chờ khách xác nhận',
  awaiting_second_approver: 'Chờ duyệt cấp 2 (Owner)',
  delivered: 'Đã giao',
  unassigned: 'Chưa phân công',
  assigned: 'Đã phân công',
  delivery_failed: 'Giao thất bại',
  returned_to_branch: 'Hoàn về cửa hàng',
  unpaid: 'Chưa thu',
  authorized: 'Tạm giữ tiền',
  paid: 'Đã thanh toán',
  partially_refunded: 'Hoàn một phần',
  refunded: 'Đã hoàn tiền',
  initiated: 'Mới khởi tạo',
  pending_webhook: 'Chờ xác nhận cổng TT',
  late_succeeded_needs_review: 'Tiền về trễ (Cần rà soát)',
  succeeded: 'Thành công',
  failed: 'Thất bại',
  active: 'Đang hoạt động',
  inactive: 'Tạm ngưng',
  suspended: 'Tạm khóa',
  draft: 'Bản nháp',
  ordered: 'Đã đặt NCC',
  partially_received: 'Nhập một phần',
  received: 'Đã nhập đủ',
  in_transit: 'Đang điều chuyển',
  pending_reconcile: 'Chờ đối chiếu',
  pending_approval: 'Chờ phê duyệt',
  posted: 'Đã ghi sổ kho',
  published: 'Đang áp dụng',
  archived: 'Lưu trữ',
  approved: 'Đã duyệt',
  rejected: 'Từ chối',
  reconciled: 'Đã đối soát',
  variance_open: 'Đang lệch COD',
  locked: 'Đã khóa sổ',
  discrepancy: 'Lệch số liệu',
  open: 'Đang mở',
  in_progress: 'Đang xử lý',
  resolved: 'Đã giải quyết',
  closed: 'Đã đóng',
  sellable: 'Có thể bán',
  expired: 'Hết hạn',
  quarantined: 'Cách ly hàng lạnh',
  disposed: 'Đã tiêu hủy',
  depleted: 'Đã xuất hết',
  missing_item: 'Thiếu hàng',
  wrong_item: 'Sai sản phẩm',
  damaged: 'Hư hỏng',
  damaged_spoiled: 'Hư hỏng / Kém tươi',
  weight_shortage: 'Thiếu khối lượng cân',
  cancelled_paid_order: 'Đơn hủy đã thanh toán',
  changed_mind: 'Khách đổi ý',
  late_delivery: 'Giao trễ',
  billing_mismatch: 'Lệch thanh toán',
  other: 'Khác',
  refund_only: 'Chỉ hoàn tiền',
  return_and_refund: 'Thu hồi & Hoàn tiền',
  redelivery_replacement: 'Giao bù sản phẩm',
  dual_control: 'Duyệt kép 2 lớp',
  single_level: 'Duyệt cấp Quản lý',
  allowed: 'Được cấp quyền',
  restricted: 'Bị giới hạn',
  low: 'Thấp',
  normal: 'Bình thường',
  high: 'Cao',
  urgent: 'Khẩn cấp',
  owner: 'Quản trị tối cao (Owner)',
  branch_manager: 'Quản lý chi nhánh',
  picker: 'Nhân viên soạn hàng',
  warehouse: 'Thủ kho',
  shipper: 'Giao nhận (Shipper)',
  cskh: 'Chăm sóc khách hàng',
  accountant: 'Kế toán đối soát',
  content_editor: 'Biên tập Mini App',
  cashier: 'Thu ngân POS',
  cod: 'COD (Tiền mặt)',
  vietqr_sepay: 'VietQR SePay',
  sepay_vietqr: 'VietQR SePay',
  zalopay: 'ZaloPay',
  momo: 'MoMo',
  bank_transfer: 'Chuyển khoản NH',
  gateway_reversal: 'Hoàn qua cổng TT',
  cash: 'Tiền mặt',
  store_credit: 'Ví điểm cửa hàng',
  counter_cash: 'Tiền mặt tại quầy',
  counter_transfer: 'Chuyển khoản tại quầy',
  delivery: 'Chính sách giao hàng',
  return_refund: 'Chính sách đổi trả & hoàn tiền',
  privacy: 'Bảo mật dữ liệu cá nhân',
  weight_substitution: 'Quy tắc đổi món & hết hàng',
  pickup: 'Nhận tại quầy',
  forward: 'Chuyến giao đi',
  return_pickup: 'Thu hồi đổi trả',
  redelivery: 'Chuyến giao lại',
  percent: 'Giảm theo %',
  percentage: 'Giảm theo %',
  fixed: 'Giảm tiền mặt',
  fixed_amount: 'Giảm tiền mặt',
  freeship: 'Miễn phí giao',
  free_shipping: 'Miễn phí giao',
  receipt: 'Phiếu nhập kho',
  issue: 'Phiếu xuất kho',
  adjustment: 'Phiếu điều chỉnh',
  wastage: 'Phiếu hủy hao hụt',
  disposal: 'Phiếu tiêu hủy',
  transfer: 'Phiếu điều chuyển',
  transfer_out: 'Xuất điều chuyển',
  transfer_in: 'Nhập điều chuyển',
  channel_pool_transfer: 'Phân bổ tồn Online/POS',
  stocktake: 'Phiếu kiểm kê',
  unit: 'Theo đơn vị',
  weight: 'Hàng cân ký',
  fixed_pack: 'Đóng gói sẵn',
  variable_weight: 'Hàng cân ký',
  ambient: 'Nhiệt độ thường',
  chilled: 'Bảo quản mát',
  frozen: 'Đông lạnh',
  standard: 'Thay thế tiêu chuẩn',
  explicit_customer_approval_only: 'Bắt buộc khách xác nhận',
  no_substitution: 'Không thay thế',
  contact_customer: 'Gọi/nhắn khách xác nhận',
  allow_equivalent: 'Cho phép đổi món tương đương',
  remove_item: 'Bỏ món thiếu & trừ tiền',
  cancel_order: 'Hủy toàn bộ đơn',
  on_hand: 'Tồn vật lý',
  reserved: 'Giữ cho đơn Online',
  damaged_bucket: 'Hàng lỗi/hỏng',
  online_pool: 'Quỹ tồn Online',
  reserve_online: 'Giữ tồn đơn mới',
  order_reserve: 'Giữ tồn khi đặt đơn',
  release_cancel: 'Nhả tồn đơn hủy',
  order_release: 'Nhả tồn khi hủy đơn',
  handover_out: 'Xuất kho bàn giao',
  quarantine_hold: 'Cách ly chờ kiểm định',
  pos_sale: 'Bán trực tiếp POS',
  customer_cancel: 'Khách tự hủy đơn',
  'staff.login': 'Đăng nhập hệ thống',
  'staff.logout': 'Đăng xuất hệ thống',
  'customer.search_by_phone': 'Tra cứu SĐT khách hàng',
  staff_session: 'Phiên nhân viên',
  customer: 'Hồ sơ khách hàng',
  order: 'Đơn hàng',
  product: 'Sản phẩm',
  inventory: 'Tồn kho',
  picked_full: 'Đã nhặt đủ',
  picked_partial: 'Nhặt thiếu một phần',
  substituted: 'Đã đổi món thay thế',
  removed: 'Đã bỏ món',
  ticket_open: 'Đang mở khiếu nại',
  return_pending: 'Chờ duyệt hoàn',
  approved_awaiting_payout: 'Chờ chi hoàn tiền',
};

export const adminFieldLabels: Record<string, string> = {
  id: 'Mã định danh',
  order_id: 'Mã đơn hàng',
  reference_id: 'Mã tham chiếu',
  batch_code: 'Mã lô hàng',
  code: 'Mã ưu đãi',
  sku_code: 'Mã SKU',
  product_id: 'Mã sản phẩm',
  name: 'Tên hiển thị',
  supplier_name: 'Nhà cung cấp',
  shipper_name: 'Nhân viên giao',
  full_name: 'Họ và tên',
  email: 'Email tài khoản',
  title: 'Tên chương trình / Chính sách',
  title_note: 'Ghi chú phiên bản',
  subject: 'Nội dung yêu cầu',
  comment: 'Nhận xét khách hàng',
  order_status: 'Trạng thái đơn',
  fulfillment_status: 'Soạn & giao',
  payment_status: 'Thanh toán',
  payment_method: 'Phương thức TT',
  default_oos_action: 'Xử lý khi thiếu hàng',
  status: 'Trạng thái',
  priority: 'Mức ưu tiên',
  category: 'Phân loại',
  role: 'Vai trò đảm nhiệm',
  phone_lookup: 'Quyền tra SĐT',
  approval_tier: 'Cấp phê duyệt',
  return_type: 'Hình thức xử lý',
  reason_category: 'Lý do đổi trả',
  policy_type: 'Nhóm chính sách',
  version_number: 'Phiên bản',
  doc_type: 'Loại chứng từ',
  shipment_type: 'Loại chuyến',
  promo_type: 'Loại ưu đãi',
  sale_mode: 'Hình thức bán',
  bucket: 'Ngăn sổ tồn',
  movement_type: 'Nghiệp vụ kho',
  provider: 'Kênh thanh toán',
  payout_method: 'Phương thức hoàn',
  payment_terms: 'Điều khoản TT',
  actor_label: 'Người thực hiện',
  action: 'Thao tác',
  target_type: 'Đối tượng tác động',
  order_count: 'Tổng số đơn',
  product_count: 'Số SKU',
  member_count: 'Số hội viên',
  used_count: 'Lượt đã dùng',
  fresh_claim_window_hours: 'Hạn khiếu nại tươi (giờ)',
  earn_multiplier: 'Hệ số tích điểm',
  remaining_qty: 'Tồn lô còn lại',
  qty_delta: 'Biến động SL',
  available_after: 'Khả dụng sau GD',
  rating: 'Điểm đánh giá',
  amount_vnd: 'Số tiền',
  regular_price_vnd: 'Giá bán thường',
  promo_price_vnd: 'Giá khuyến mại',
  min_subtotal_vnd: 'Đơn tối thiểu',
  min_lifetime_spend_vnd: 'Chi tiêu tích lũy tối thiểu',
  total_cost_vnd: 'Tổng tiền nhập',
  paid_amount_vnd: 'Đã thanh toán NCC',
  approved_refund_vnd: 'Tiền duyệt hoàn',
  cod_expected_vnd: 'COD phải thu',
  expected_total_vnd: 'Tổng phải nộp',
  handed_over_total_vnd: 'Thực tế đã nộp',
  variance_vnd: 'Chênh lệch',
  agreed_payable_vnd: 'Giá trị đặt',
  price_vnd: 'Giá bán',
  compare_at_price_vnd: 'Giá niêm yết',
  stock: 'Tồn khả dụng',
  period_start: 'Từ ngày',
  period_end: 'Đến ngày',
  expires_at: 'Hạn sử dụng',
  expected_at: 'Dự kiến nhận',
  effective_from: 'Hiệu lực từ',
  locked_at: 'Thời điểm khóa sổ',
  paid_at: 'Thời điểm thu',
  published_at: 'Ngày xuất bản',
  last_order: 'Đơn gần nhất',
  created_at: 'Thời gian tạo',
};

const codedFields = new Set([
  'category',
  'status',
  'order_status',
  'fulfillment_status',
  'payment_status',
  'payment_method',
  'default_oos_action',
  'priority',
  'action',
  'target_type',
  'role',
  'phone_lookup',
  'approval_tier',
  'return_type',
  'reason_category',
  'policy_type',
  'provider',
  'payout_method',
  'shipment_type',
  'promo_type',
  'doc_type',
  'sale_mode',
  'storage_mode',
  'bucket',
  'movement_type',
]);

const statusPillFields = new Set([
  'status',
  'order_status',
  'fulfillment_status',
  'payment_status',
  'line_status',
  'aftersales_status',
  'priority',
  'phone_lookup',
  'approval_tier',
]);

const emeraldValues = new Set([
  'completed',
  'delivered',
  'paid',
  'picked_full',
  'succeeded',
  'resolved',
  'sellable',
  'active',
  'published',
  'approved',
  'reconciled',
  'posted',
  'received',
  'allowed',
  'locked',
]);

const amberValues = new Set([
  'pending',
  'awaiting_customer',
  'awaiting_second_approver',
  'unpaid',
  'authorized',
  'partially_refunded',
  'partially_received',
  'pending_webhook',
  'pending_reconcile',
  'pending_approval',
  'variance_open',
  'open',
  'draft',
  'ordered',
  'high',
  'unassigned',
  'quarantined',
  'dual_control',
]);

const indigoValues = new Set([
  'confirmed',
  'picking',
  'packed',
  'out_for_delivery',
  'in_transit',
  'assigned',
  'in_progress',
  'refunded',
  'single_level',
]);

const dangerValues = new Set([
  'cancelled',
  'cancel_requested',
  'delivery_failed',
  'failed',
  'late_succeeded_needs_review',
  'expired',
  'disposed',
  'rejected',
  'discrepancy',
  'urgent',
  'suspended',
  'restricted',
]);

export function getStatusTone(key: string, value: unknown): BadgeTone | null {
  if (value == null || value === '' || !statusPillFields.has(key)) return null;
  const raw = String(value);
  if (emeraldValues.has(raw)) return 'emerald';
  if (amberValues.has(raw)) return 'amber';
  if (indigoValues.has(raw)) return 'indigo';
  if (dangerValues.has(raw)) return 'danger';
  return 'neutral';
}

export function isCodeField(key: string): boolean {
  return (
    key === 'id' ||
    key === 'order_id' ||
    key === 'reference_id' ||
    key === 'batch_code' ||
    key === 'code' ||
    key === 'sku_code' ||
    key === 'product_id'
  );
}

export function isNumericField(key: string, value: unknown): boolean {
  if (
    key.endsWith('_vnd') ||
    key.endsWith('_qty') ||
    key.endsWith('_count') ||
    key === 'qty_delta' ||
    key === 'available_after' ||
    key === 'fresh_claim_window_hours' ||
    key === 'earn_multiplier' ||
    key === 'version_number' ||
    key === 'rating' ||
    key === 'stock'
  ) {
    return true;
  }
  return typeof value === 'number' && !isCodeField(key);
}

export function formatMoneyVnd(value: number): string {
  return moneyFormatter.format(Math.round(value)) + ' ₫';
}

export function formatRoleLabel(role?: string): string {
  if (!role) return 'Nhân sự vận hành';
  return vocabulary[role] ?? role;
}

export function formatAdminCell(key: string, value: unknown): string {
  if (value == null || value === '') return '—';
  if (key === 'expires_at' || key === 'period_start' || key === 'period_end') {
    const raw = String(value);
    if (/^\d{4}-\d{2}-\d{2}$/.test(raw)) {
      const [y, m, d] = raw.split('-');
      return `${d}/${m}/${y}`;
    }
    const date = new Date(raw);
    if (Number.isFinite(date.getTime())) return dateOnly.format(date);
  }
  if (key.endsWith('_at') || key === 'last_order' || key === 'effective_from') {
    const date = new Date(String(value));
    if (Number.isFinite(date.getTime())) return dateTime.format(date);
  }
  if (key.endsWith('_vnd') && Number.isFinite(Number(value))) {
    return moneyFormatter.format(Number(value)) + ' ₫';
  }
  if (key === 'rating' && Number.isFinite(Number(value))) {
    return `${Number(value)} / 5`;
  }
  if (key === 'earn_multiplier' && Number.isFinite(Number(value))) {
    return `x${Number(value).toFixed(2)}`;
  }
  if (key === 'version_number' && Number.isFinite(Number(value))) {
    return `v${Number(value)}`;
  }
  if (key === 'qty_delta' && Number.isFinite(Number(value))) {
    const n = Number(value);
    return (n > 0 ? '+' : '') + moneyFormatter.format(n);
  }
  if (
    (key.endsWith('_qty') || key.endsWith('_count') || key === 'available_after') &&
    Number.isFinite(Number(value))
  ) {
    return moneyFormatter.format(Number(value));
  }
  const label = String(value);
  return codedFields.has(key) ? vocabulary[label] ?? label : label;
}

/**
 * Exports clean, plain multi-column CSV encoded in UTF-16LE with BOM + Tab (\t) delimiter.
 * Microsoft Excel on BOTH Vietnamese Windows (sList=';') and English Windows (sList=',')
 * opens UTF-16LE + Tab CSV files directly into separate columns A..Z with 100% Vietnamese
 * diacritics, zero surrounding quote clutter, and genuine numeric cells.
 */
export function downloadExcelCsv(
  filename: string,
  headers: string[],
  rows: (string | number | null | undefined)[][]
): void {
  const formatCell = (cell: string | number | null | undefined): string => {
    if (cell == null) return '';
    if (typeof cell === 'number') {
      return Number.isFinite(cell) ? String(cell) : '';
    }
    let clean = String(cell).replace(/[\r\n\t]+/g, ' ').trim();
    if (/^[=+@]/.test(clean)) {
      clean = `'${clean}`;
    }
    if (clean.includes('"')) {
      return `"${clean.replace(/"/g, '""')}"`;
    }
    return clean;
  };

  const tsv = [
    headers.map(formatCell).join('\t'),
    ...rows.map((row) => row.map(formatCell).join('\t')),
  ].join('\r\n');

  const buffer = new ArrayBuffer(2 + tsv.length * 2);
  const view = new DataView(buffer);
  view.setUint8(0, 0xff);
  view.setUint8(1, 0xfe);
  for (let i = 0; i < tsv.length; i++) {
    view.setUint16(2 + i * 2, tsv.charCodeAt(i), true);
  }

  const blob = new Blob([buffer], { type: 'text/csv;charset=utf-16le;' });
  const url = URL.createObjectURL(blob);
  const link = document.createElement('a');
  link.href = url;
  link.download = filename;
  link.click();
  window.setTimeout(() => URL.revokeObjectURL(url), 1000);
}
