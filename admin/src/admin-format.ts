const dateTime = new Intl.DateTimeFormat('vi-VN', {
  timeZone: 'Asia/Ho_Chi_Minh', dateStyle: 'short', timeStyle: 'short',
});
const money = new Intl.NumberFormat('vi-VN');
const vocabulary: Record<string, string> = {
  pending: 'Đang chờ', confirmed: 'Đã nhận', completed: 'Hoàn thành', cancelled: 'Đã hủy',
  cancel_requested: 'Yêu cầu hủy', picking: 'Đang soạn', packed: 'Đã đóng gói',
  out_for_delivery: 'Đang giao', awaiting_customer: 'Chờ khách xác nhận',
  delivered: 'Đã giao', unassigned: 'Chưa phân công', delivery_failed: 'Giao thất bại',
  returned_to_branch: 'Đã trả về cửa hàng', unpaid: 'Chưa thanh toán', paid: 'Đã thanh toán',
  open: 'Đang mở', in_progress: 'Đang xử lý', resolved: 'Đã xử lý', closed: 'Đã đóng',
  sellable: 'Có thể bán', expired: 'Hết hạn', quarantined: 'Cách ly', disposed: 'Đã hủy',
  missing_item: 'Thiếu hàng', wrong_item: 'Sai sản phẩm', damaged: 'Hàng hư hỏng',
  late_delivery: 'Giao chậm', billing_mismatch: 'Sai lệch thanh toán', other: 'Khác',
  low: 'Thấp', normal: 'Bình thường', high: 'Cao', urgent: 'Khẩn',
  'staff.login': 'Đăng nhập', 'staff.logout': 'Đăng xuất', staff_session: 'Phiên nhân viên',
};
const codedFields = new Set(['category', 'status', 'order_status', 'fulfillment_status',
  'payment_status', 'priority', 'action', 'target_type']);

export function formatAdminCell(key: string, value: unknown): string {
  if (value == null || value === '') return '—';
  if (key.endsWith('_at') || key === 'last_order') {
    const date = new Date(String(value));
    if (Number.isFinite(date.getTime())) return dateTime.format(date);
  }
  if (key.endsWith('_vnd') && Number.isFinite(Number(value))) return money.format(Number(value)) + ' ₫';
  const label = String(value);
  return codedFields.has(key) ? vocabulary[label] ?? label : label;
}
