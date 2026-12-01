import React, { useEffect, useMemo, useState } from 'react';
import {
  adminFieldLabels,
  formatAdminCell,
  formatMoneyVnd,
  getStatusTone,
  isCodeField,
  isNumericField,
} from './admin-format';

type RowRecord = Record<string, string | number | null>;

interface ModuleBlueprint {
  path: string;
  roles: string[];
  guardrail: string;
  primaryAction?: string;
  actionFields?: string[];
  computeKpis?: (items: RowRecord[]) => {
    label: string;
    value: string;
    tone?: 'emerald' | 'amber' | 'danger';
  }[];
}

const numFmt = new Intl.NumberFormat('vi-VN');
const sumCol = (items: RowRecord[], key: string) =>
  items.reduce((s, r) => s + Number(r[key] || 0), 0);

const MODULE_BLUEPRINTS: Record<string, ModuleBlueprint> = {
  'Trung tâm SLA & Cảnh báo': {
    path: 'sla-queue',
    roles: ['Owner', 'QL Chi nhánh', 'Soạn hàng', 'CSKH', 'Thủ kho'],
    guardrail: 'Đơn COD chờ > 10 phút được đẩy lên ưu tiên đỏ; hệ thống tuyệt đối không tự hủy đơn của khách.',
    primaryAction: 'Quy trình xử lý SLA',
    actionFields: [
      'Bước 1: Kiểm tra tồn thực tế và xác nhận đơn COD trong 10 phút đầu',
      'Bước 2: Nếu cân ký vượt dung sai -5% hoặc thiếu món must_have, gửi yêu cầu xác nhận khách',
      'Bước 3: Sau 10 phút khách chưa phản hồi món nhạy cảm, giữ nguyên trạng thái chờ CSKH gọi điện',
    ],
    computeKpis: (items) => [
      { label: 'Đơn trong hàng đợi SLA', value: numFmt.format(items.length), tone: items.length ? 'amber' : 'emerald' },
      { label: 'Đang chờ tiếp nhận', value: numFmt.format(items.filter((r) => r.order_status === 'pending').length), tone: 'amber' },
      { label: 'Chờ khách xác nhận', value: numFmt.format(items.filter((r) => r.fulfillment_status === 'awaiting_customer').length) },
      { label: 'Yêu cầu hủy chờ duyệt', value: numFmt.format(items.filter((r) => r.order_status === 'cancel_requested').length), tone: 'danger' },
    ],
  },
  'Bán hàng tại quầy (POS)': {
    path: 'pos-orders',
    roles: ['Owner', 'QL Chi nhánh', 'Thu ngân POS', 'Kế toán'],
    guardrail: 'Đơn POS khóa trực tiếp branch_products theo thứ tự product_id ASC chống âm kho khi đụng đơn Online.',
    primaryAction: 'Tạo đơn POS mới',
    actionFields: [
      'Quét mã vạch SKU hoặc chọn sản phẩm cân ký trực tiếp tại quầy',
      'Chọn phương thức thu: Tiền mặt tại quầy / VietQR chuyển khoản',
      'Trừ tức thì tồn vật lý (on_hand_qty) kèm Idempotency-Key chống tạo trùng',
    ],
    computeKpis: (items) => [
      { label: 'Đơn POS hiển thị', value: numFmt.format(items.length) },
      { label: 'Đã hoàn tất thu tiền', value: numFmt.format(items.filter((r) => r.payment_status === 'paid').length), tone: 'emerald' },
      { label: 'Tổng giá trị đơn POS', value: formatMoneyVnd(sumCol(items, 'agreed_payable_vnd')), tone: 'emerald' },
      { label: 'Đơn đã hủy', value: numFmt.format(items.filter((r) => r.order_status === 'cancelled').length) },
    ],
  },
  'Đơn hàng': {
    path: 'orders',
    roles: ['Owner', 'QL Chi nhánh', 'Soạn hàng', 'CSKH', 'Kế toán'],
    guardrail: 'Mỗi đơn lưu độc lập 5 trục trạng thái và 3 con số: Giá trị đặt · Giá trị thực giao · Thực thu.',
    primaryAction: 'Quy tắc 5 trục đơn hàng',
    actionFields: [
      'Trục 1 (order_status): pending -> confirmed -> completed / cancelled',
      'Trục 2 (fulfillment_status): unassigned -> picking -> packed -> out_for_delivery -> delivered',
      'Trục 3 (payment_status): unpaid -> authorized -> paid -> partially_refunded / refunded',
      'Kiểm soát đồng thời bằng expectedVersion (trả 409 VERSION_CONFLICT nếu lệch phiên bản)',
    ],
    computeKpis: (items) => [
      { label: 'Tổng đơn trên trang', value: numFmt.format(items.length) },
      { label: 'Đơn chờ xử lý / đang soạn', value: numFmt.format(items.filter((r) => ['pending', 'confirmed'].includes(String(r.order_status))).length), tone: 'amber' },
      { label: 'Đơn đã thanh toán', value: numFmt.format(items.filter((r) => r.payment_status === 'paid').length), tone: 'emerald' },
      { label: 'Tổng giá trị đặt', value: formatMoneyVnd(sumCol(items, 'agreed_payable_vnd')) },
    ],
  },
  'Soạn hàng & Cân ký': {
    path: 'picking-queue',
    roles: ['Owner', 'QL Chi nhánh', 'Soạn hàng', 'Thủ kho'],
    guardrail: 'Hàng cân ký nhẹ hơn <= 5% tự tính theo gram thực tế; vượt trần phụ thu 10.000 ₫ phải chờ khách xác nhận.',
    primaryAction: 'Quy chuẩn cân ký & thay món',
    actionFields: [
      'Ưu tiên nhặt lô có hạn dùng gần nhất còn đủ điều kiện bán (FEFO)',
      'Nhập khối lượng gram thực cân cho các dòng hàng sale_mode = weight',
      'Chặn chuyển sang Đã đóng gói (packed) khi còn dòng pending_resolution',
    ],
    computeKpis: (items) => [
      { label: 'Đơn trong luồng kho', value: numFmt.format(items.length) },
      { label: 'Đang nhặt hàng', value: numFmt.format(items.filter((r) => r.fulfillment_status === 'picking').length), tone: 'amber' },
      { label: 'Chờ khách xác nhận', value: numFmt.format(items.filter((r) => r.fulfillment_status === 'awaiting_customer').length), tone: 'danger' },
      { label: 'Đã đóng gói chờ giao', value: numFmt.format(items.filter((r) => r.fulfillment_status === 'packed').length), tone: 'emerald' },
    ],
  },
  'Giao vận': {
    path: 'shipments',
    roles: ['Owner', 'QL Chi nhánh', 'Thủ kho', 'Shipper'],
    guardrail: 'Đơn hàng mát/đông lạnh giao thất bại hoàn về kho tự động chuyển vào ngăn cách ly (quarantined_qty).',
    primaryAction: 'Điều phối chuyến giao',
    actionFields: [
      'Gán nhân viên giao nhận (Shipper) cho các đơn đã đóng gói hoàn tất',
      'Ghi nhận loại chuyến: Giao đi (forward), Giao lại (redelivery), Thu hồi đổi trả (return_pickup)',
      'Theo dõi số tiền COD phải thu trên từng vận đơn để kết chuyển sang ca đối soát',
    ],
    computeKpis: (items) => [
      { label: 'Tổng chuyến giao', value: numFmt.format(items.length) },
      { label: 'Chuyến giao đi', value: numFmt.format(items.filter((r) => r.shipment_type === 'forward').length), tone: 'emerald' },
      { label: 'Chuyến giao lại / thu hồi', value: numFmt.format(items.filter((r) => r.shipment_type !== 'forward').length), tone: 'amber' },
      { label: 'Tổng COD phải thu', value: formatMoneyVnd(sumCol(items, 'cod_expected_vnd')) },
    ],
  },
  'Ngành hàng & Nhóm SP': {
    path: 'categories-list',
    roles: ['Owner', 'QL Chi nhánh', 'Thủ kho', 'Biên tập Mini App'],
    guardrail: 'Mỗi ngành hàng quy định khung giờ tiếp nhận khiếu nại độ tươi sống (fresh_claim_window_hours) riêng.',
    primaryAction: 'Thêm ngành hàng mới',
    actionFields: [
      'Mã ngành hàng định danh & Tên hiển thị trên thanh danh mục Mini App',
      'Thời hạn khiếu nại hàng tươi sống (Mặc định 24h với rau củ/thịt cá, 48–72h với đồ khô)',
      'Thứ tự ưu tiên hiển thị (sort_order) và trạng thái mở bán',
    ],
    computeKpis: (items) => [
      { label: 'Tổng ngành hàng', value: numFmt.format(items.length) },
      { label: 'Đang hiển thị Mini App', value: numFmt.format(items.filter((r) => r.status === 'active').length), tone: 'emerald' },
      { label: 'Tổng SKU trực thuộc', value: numFmt.format(sumCol(items, 'product_count')) },
      { label: 'Cam kết tươi sống ngắn nhất', value: `${Math.min(...items.map((r) => Number(r.fresh_claim_window_hours || 24)), 24)} giờ` },
    ],
  },
  'Bảng giá & Lịch giá': {
    path: 'pricing-list',
    roles: ['Owner', 'QL Chi nhánh', 'Kế toán', 'Biên tập Mini App'],
    guardrail: 'Mỗi lần đổi giá tự động tăng price_version để bảo vệ báo giá giỏ hàng (checkout_quotes) của khách.',
    primaryAction: 'Lên lịch đổi giá chi nhánh',
    actionFields: [
      'Chọn SKU và chi nhánh áp dụng giá bán riêng hoặc giá khuyến mại theo khung giờ',
      'Thiết lập thời điểm bắt đầu (starts_at) và kết thúc (ends_at)',
      'Nhập lý do điều chỉnh giá để lưu vào lịch sử kiểm toán',
    ],
    computeKpis: (items) => [
      { label: 'SKU trong bảng giá', value: numFmt.format(items.length) },
      { label: 'Đang chạy giá KM', value: numFmt.format(items.filter((r) => Number(r.promo_price_vnd || 0) > 0).length), tone: 'amber' },
      { label: 'Hàng cân ký', value: numFmt.format(items.filter((r) => r.sale_mode === 'weight').length) },
      { label: 'Đang mở bán', value: numFmt.format(items.filter((r) => r.status === 'active').length), tone: 'emerald' },
    ],
  },
  'Sổ cái tồn kho': {
    path: 'stock-ledger',
    roles: ['Owner', 'QL Chi nhánh', 'Thủ kho', 'Soạn hàng', 'Kế toán'],
    guardrail: 'Sổ cái bất biến (append-only): on_hand_qty luôn >= reserved_qty + quarantined_qty trên mọi giao dịch.',
    computeKpis: (items) => [
      { label: 'Bút toán biến động', value: numFmt.format(items.length) },
      { label: 'Bút toán giữ tồn đơn', value: numFmt.format(items.filter((r) => r.bucket === 'reserved').length), tone: 'amber' },
      { label: 'Bút toán xuất/nhập vật lý', value: numFmt.format(items.filter((r) => r.bucket === 'on_hand').length), tone: 'emerald' },
      { label: 'Bút toán cách ly hàng lạnh', value: numFmt.format(items.filter((r) => r.bucket === 'quarantined').length), tone: 'danger' },
    ],
  },
  'Lô và hạn sử dụng': {
    path: 'batches',
    roles: ['Owner', 'QL Chi nhánh', 'Thủ kho'],
    guardrail: 'Áp dụng chuẩn xuất kho FEFO (Hết hạn trước - Xuất trước) và khóa tự động lô hết hạn.',
    primaryAction: 'Nhập lô hàng mới',
    actionFields: [
      'Mã lô nhà cung cấp (batch_code), Sản phẩm SKU và Điều kiện bảo quản (Mát / Đông / Thường)',
      'Ngày hết hạn sử dụng (expires_at) và số ngày cảnh báo cận date',
      'Số lượng nhập ban đầu và giá vốn đơn vị (unit_cost_vnd)',
    ],
    computeKpis: (items) => [
      { label: 'Tổng số lô theo dõi', value: numFmt.format(items.length) },
      { label: 'Lô đủ chuẩn bán', value: numFmt.format(items.filter((r) => r.status === 'sellable').length), tone: 'emerald' },
      { label: 'Lô cách ly / hết hạn', value: numFmt.format(items.filter((r) => r.status !== 'sellable').length), tone: 'danger' },
      { label: 'Tổng đơn vị còn trong lô', value: numFmt.format(sumCol(items, 'remaining_qty')) },
    ],
  },
  'Đơn mua hàng (PO)': {
    path: 'purchase-orders',
    roles: ['Owner', 'QL Chi nhánh', 'Thủ kho', 'Kế toán'],
    guardrail: 'Đơn PO trên hạn mức cần Quản lý chi nhánh duyệt trước khi gửi nhà cung cấp và đối chiếu phiếu nhập.',
    primaryAction: 'Tạo đơn đặt hàng PO',
    actionFields: [
      'Chọn Nhà cung cấp đã duyệt và Chi nhánh nhận hàng',
      'Khai báo danh sách SKU, số lượng đặt mua, đơn giá nhập và ngày dự kiến giao',
      'Khi hàng về kho, lập Phiếu nhập kho liên kết PO để ghi nhận thực nhận & hàng lỗi trả lại',
    ],
    computeKpis: (items) => [
      { label: 'Tổng đơn PO', value: numFmt.format(items.length) },
      { label: 'Đang chờ nhận hàng', value: numFmt.format(items.filter((r) => ['ordered', 'partially_received'].includes(String(r.status))).length), tone: 'amber' },
      { label: 'Tổng giá trị đặt mua', value: formatMoneyVnd(sumCol(items, 'total_cost_vnd')) },
      { label: 'Đã thanh toán NCC', value: formatMoneyVnd(sumCol(items, 'paid_amount_vnd')), tone: 'emerald' },
    ],
  },
  'Phiếu kho': {
    path: 'documents',
    roles: ['Owner', 'QL Chi nhánh', 'Thủ kho'],
    guardrail: 'Phiếu kiểm kê ghi nhận cả biến động đơn hàng đồng thời (concurrent_order_delta) trong lúc đếm kệ.',
    primaryAction: 'Lập chứng từ kho',
    actionFields: [
      'Chọn loại chứng từ: Nhập kho, Xuất hủy hao hụt, Điều chuyển chi nhánh, Kiểm kê định kỳ',
      'Đính kèm hình ảnh biên bản / chứng từ gốc và lý do thực hiện',
      'Trình Quản lý chi nhánh phê duyệt để hạch toán chính thức (posted) vào sổ tồn',
    ],
    computeKpis: (items) => [
      { label: 'Tổng chứng từ kho', value: numFmt.format(items.length) },
      { label: 'Đã ghi sổ (Posted)', value: numFmt.format(items.filter((r) => r.status === 'posted').length), tone: 'emerald' },
      { label: 'Chờ duyệt / Nháp', value: numFmt.format(items.filter((r) => r.status !== 'posted' && r.status !== 'cancelled').length), tone: 'amber' },
      { label: 'Phiếu kiểm kê & hủy', value: numFmt.format(items.filter((r) => ['stocktake', 'disposal'].includes(String(r.doc_type))).length) },
    ],
  },
  'Nhà cung cấp': {
    path: 'suppliers',
    roles: ['Owner', 'QL Chi nhánh', 'Thủ kho', 'Kế toán'],
    guardrail: 'Chỉ các nhà cung cấp đang hoạt động mới được phép tạo đơn đặt mua PO hoặc nhập lô mới.',
    primaryAction: 'Thêm nhà cung cấp',
    actionFields: [
      'Mã đối tác, Tên pháp nhân nhà cung cấp và Mã số thuế',
      'Đầu mối liên hệ, Số điện thoại và Điều khoản thanh toán công nợ (COD, Net 7, Net 30)',
    ],
  },
  'Khách hàng': {
    path: 'customers',
    roles: ['Owner', 'QL Chi nhánh', 'CSKH'],
    guardrail: 'Bảo vệ dữ liệu cá nhân: Tra cứu SĐT đầy đủ yêu cầu cờ can_search_customer_phone và ghi lý do vào Audit Log.',
    primaryAction: 'Tra cứu SĐT có kiểm soát',
    actionFields: [
      'Chỉ nhân sự có cờ can_search_customer_phone = true mới được gọi API tra cứu SĐT',
      'Bắt buộc nhập lý do nghiệp vụ (VD: Xác minh đơn giao thất bại) — tự động ghi vào audit_logs',
    ],
    computeKpis: (items) => [
      { label: 'Khách hàng có đơn tại CN', value: numFmt.format(items.length) },
      { label: 'Khách mua lặp lại (>= 2 đơn)', value: numFmt.format(items.filter((r) => Number(r.order_count || 0) >= 2).length), tone: 'emerald' },
      { label: 'Tổng số đơn tích lũy', value: numFmt.format(sumCol(items, 'order_count')) },
      { label: 'Chế độ bảo vệ SĐT', value: 'Bật kiểm toán PII', tone: 'emerald' },
    ],
  },
  'Hỗ trợ & đổi trả': {
    path: 'tickets',
    roles: ['Owner', 'QL Chi nhánh', 'CSKH'],
    guardrail: 'Mọi phản hồi trao đổi với khách được lưu tách biệt với ghi chú nội bộ (is_internal_note) của nhân sự.',
    primaryAction: 'Tạo phiếu hỗ trợ CSKH',
    actionFields: [
      'Liên kết Mã đơn hàng / Dòng sản phẩm gặp sự cố',
      'Phân loại: Thiếu hàng, Sai món, Hư hỏng/Kém tươi, Giao trễ, Lệch thanh toán',
      'Gán mức độ ưu tiên (Thấp / Bình thường / Cao / Khẩn cấp) và nhân viên phụ trách',
    ],
    computeKpis: (items) => [
      { label: 'Tổng phiếu hỗ trợ', value: numFmt.format(items.length) },
      { label: 'Đang mở / Đang xử lý', value: numFmt.format(items.filter((r) => ['open', 'in_progress'].includes(String(r.status))).length), tone: 'amber' },
      { label: 'Ưu tiên Cao / Khẩn', value: numFmt.format(items.filter((r) => ['high', 'urgent'].includes(String(r.priority))).length), tone: 'danger' },
      { label: 'Đã giải quyết', value: numFmt.format(items.filter((r) => ['resolved', 'closed'].includes(String(r.status))).length), tone: 'emerald' },
    ],
  },
  'Yêu cầu hoàn & Duyệt kép': {
    path: 'returns',
    roles: ['Owner', 'QL Chi nhánh', 'CSKH', 'Kế toán', 'Thủ kho'],
    guardrail: 'Kiểm soát phê duyệt kép (Dual-Control): Khoản hoàn > 500.000 ₫ bắt buộc 2 người duyệt khác nhau (QL Chi nhánh + Owner).',
    primaryAction: 'Quy trình phê duyệt kép',
    actionFields: [
      'CSKH lập hồ sơ yêu cầu hoàn kèm ảnh minh chứng và phân loại nguyên nhân',
      'Cấp 1 (Quản lý chi nhánh): Duyệt hoàn trực tiếp nếu <= 500.000 ₫',
      'Cấp 2 (Owner): Bắt buộc phê duyệt độc lập (second_approver_id <> first_approver_id) nếu > 500.000 ₫',
    ],
    computeKpis: (items) => [
      { label: 'Tổng hồ sơ đổi trả', value: numFmt.format(items.length) },
      { label: 'Chờ phê duyệt', value: numFmt.format(items.filter((r) => ['pending', 'awaiting_second_approver'].includes(String(r.status))).length), tone: 'amber' },
      { label: 'Diện duyệt kép 2 lớp', value: numFmt.format(items.filter((r) => r.approval_tier === 'dual_control').length), tone: 'danger' },
      { label: 'Tổng tiền duyệt hoàn', value: formatMoneyVnd(sumCol(items, 'approved_refund_vnd')) },
    ],
  },
  'Đánh giá sản phẩm': {
    path: 'reviews',
    roles: ['Owner', 'QL Chi nhánh', 'CSKH'],
    guardrail: 'Mỗi khách hàng chỉ được đánh giá 1 lần trên từng sản phẩm thuộc đơn hàng đã giao hoàn tất.',
    computeKpis: (items) => [
      { label: 'Tổng lượt đánh giá', value: numFmt.format(items.length) },
      { label: 'Chờ kiểm duyệt', value: numFmt.format(items.filter((r) => r.status === 'pending').length), tone: 'amber' },
      { label: 'Đã hiển thị công khai', value: numFmt.format(items.filter((r) => r.status === 'approved').length), tone: 'emerald' },
      { label: 'Điểm trung bình', value: items.length ? (sumCol(items, 'rating') / items.length).toFixed(1) + ' / 5' : '—' },
    ],
  },
  'Khuyến mại': {
    path: 'promotions',
    roles: ['Owner', 'QL Chi nhánh', 'Biên tập Mini App'],
    guardrail: 'Tự động khóa mã khi chạm trần ngân sách (budget_cap_vnd); giữ nguyên ưu đãi cho khách nếu kho giao thiếu hàng.',
    primaryAction: 'Tạo mã khuyến mại',
    actionFields: [
      'Mã code in hoa (VD: VUON10), Hình thức giảm (% / Tiền mặt / Freeship)',
      'Đơn tối thiểu, Mức giảm tối đa, Trần tổng ngân sách chiến dịch và Số lượt dùng/khách',
      'Phạm vi chi nhánh và nhóm ngành hàng áp dụng',
    ],
  },
  'Hạng thành viên & Điểm': {
    path: 'loyalty',
    roles: ['Owner', 'QL Chi nhánh', 'CSKH', 'Biên tập Mini App'],
    guardrail: 'Điểm thưởng chỉ cộng khi đơn hoàn tất và tự động thu hồi/hoàn trả chính xác khi phát sinh đổi trả.',
  },
  'Nội dung Mini App': {
    path: 'cms',
    roles: ['Owner', 'QL Chi nhánh', 'Biên tập Mini App'],
    guardrail: 'Tại mỗi thời điểm chỉ có duy nhất 1 bản xuất bản (published) hiệu lực; hỗ trợ khôi phục bản cũ trong 1 chạm.',
    primaryAction: 'Tạo bản nháp CMS mới',
    actionFields: [
      'Cấu hình tiêu đề chiến dịch trang chủ, thông điệp thanh thông báo và khối banner nổi bật',
      'Lưu bản nháp (draft) để kiểm tra trước khi Quản lý / Owner bấm Xuất bản (published)',
    ],
  },
  'Chính sách & Thông báo Zalo': {
    path: 'policies',
    roles: ['Owner', 'QL Chi nhánh', 'Biên tập Mini App', 'CSKH'],
    guardrail: 'Mỗi đơn hàng lưu cứng policy_version_id tại thời điểm đặt để đảm bảo minh bạch khi giải quyết khiếu nại.',
  },
  'Giao dịch': {
    path: 'payments',
    roles: ['Owner', 'QL Chi nhánh', 'Kế toán'],
    guardrail: 'Xác thực chữ ký điện tử Webhook; nếu tiền về sau khi đơn hết hạn giữ chỗ sẽ gắn cờ late_succeeded_needs_review.',
    computeKpis: (items) => [
      { label: 'Tổng giao dịch ghi nhận', value: numFmt.format(items.length) },
      { label: 'Thu thành công', value: numFmt.format(items.filter((r) => r.status === 'succeeded').length), tone: 'emerald' },
      { label: 'Cần rà soát / Thất bại', value: numFmt.format(items.filter((r) => ['failed', 'late_succeeded_needs_review'].includes(String(r.status))).length), tone: 'danger' },
      { label: 'Tổng giá trị giao dịch', value: formatMoneyVnd(sumCol(items, 'amount_vnd')), tone: 'emerald' },
    ],
  },
  'Đối soát COD': {
    path: 'reconciliations',
    roles: ['Owner', 'QL Chi nhánh', 'Kế toán'],
    guardrail: 'Biên bản lệch tiền (variance_vnd <> 0) tự động chuyển trạng thái variance_open và bắt buộc gán người chịu trách nhiệm.',
    primaryAction: 'Tạo biên bản đối soát ca',
    actionFields: [
      'Chọn Shipper bàn giao cuối ca và tổng hợp toàn bộ vận đơn COD đã giao thành công',
      'Nhập số tiền mặt thực nhận tại két; hệ thống tự tính chênh lệch (handed_over - expected)',
    ],
    computeKpis: (items) => [
      { label: 'Số ca đối soát', value: numFmt.format(items.length) },
      { label: 'Tổng COD phải nộp', value: formatMoneyVnd(sumCol(items, 'expected_total_vnd')) },
      { label: 'Thực tế đã nộp', value: formatMoneyVnd(sumCol(items, 'handed_over_total_vnd')), tone: 'emerald' },
      { label: 'Ca đang lệch tiền', value: numFmt.format(items.filter((r) => Number(r.variance_vnd || 0) !== 0).length), tone: 'danger' },
    ],
  },
  'Phiếu hoàn tiền': {
    path: 'refunds',
    roles: ['Owner', 'QL Chi nhánh', 'Kế toán'],
    guardrail: 'Mọi lệnh chi hoàn tiền đều gắn Idempotency-Key và mã tham chiếu ngân hàng / cổng thanh toán chống chi trùng.',
    computeKpis: (items) => [
      { label: 'Tổng phiếu chi hoàn', value: numFmt.format(items.length) },
      { label: 'Đã hoàn thành công', value: numFmt.format(items.filter((r) => r.status === 'succeeded').length), tone: 'emerald' },
      { label: 'Đang chờ chuyển tiền', value: numFmt.format(items.filter((r) => r.status === 'pending').length), tone: 'amber' },
      { label: 'Tổng tiền chi hoàn', value: formatMoneyVnd(sumCol(items, 'amount_vnd')) },
    ],
  },
  'Kỳ kế toán & Khóa sổ': {
    path: 'accounting-periods',
    roles: ['Owner', 'Kế toán'],
    guardrail: 'Sau khi khóa kỳ kế toán (locked), mọi giao dịch và điều chỉnh thuộc khoảng ngày đó bị khóa sửa đổi.',
    primaryAction: 'Mở / Khóa kỳ kế toán',
    actionFields: [
      'Chọn ngày bắt đầu và ngày kết thúc chu kỳ đối soát tháng/quý',
      'Kiểm tra toàn bộ ca COD và phiếu hoàn tiền đã tất toán trước khi bấm Khóa sổ (locked)',
    ],
  },
  'Nhân viên & quyền': {
    path: 'staff',
    roles: ['Owner', 'QL Chi nhánh'],
    guardrail: 'Phân quyền đa vai trò theo từng chi nhánh; thu hồi phiên đăng nhập tức thì qua cơ chế tăng session_version.',
    primaryAction: 'Cấp tài khoản & Gán vai trò',
    actionFields: [
      'Khai báo Họ tên, Email công vụ và Mật khẩu khởi tạo băm chuẩn scrypt',
      'Chọn Chi nhánh làm việc và gán 1 hoặc nhiều vai trò trong 9 vai trò chuẩn hóa',
      'Bật/tắt riêng quyền nhạy cảm: Cho phép tra cứu SĐT khách hàng (can_search_customer_phone)',
    ],
    computeKpis: (items) => [
      { label: 'Bản ghi gán quyền CN', value: numFmt.format(items.length) },
      { label: 'Đang hoạt động', value: numFmt.format(items.filter((r) => r.status === 'active').length), tone: 'emerald' },
      { label: 'Được phép tra SĐT (PII)', value: numFmt.format(items.filter((r) => r.phone_lookup === 'allowed').length), tone: 'amber' },
      { label: 'Vai trò khác nhau', value: numFmt.format(new Set(items.map((r) => r.role)).size) },
    ],
  },
  'Nhật ký hoạt động': {
    path: 'logs',
    roles: ['Owner', 'QL Chi nhánh', 'Kế toán'],
    guardrail: 'Lưu trữ bất biến toàn bộ sự kiện đăng nhập, tra cứu SĐT khách hàng, duyệt hoàn tiền và thay đổi cấu hình.',
  },
};

const primaryFilterFields = [
  'order_status',
  'status',
  'payment_status',
  'fulfillment_status',
  'role',
  'approval_tier',
  'bucket',
  'promo_type',
  'doc_type',
  'shipment_type',
  'policy_type',
];

const normalizeText = (text: string) =>
  text
    .toLocaleLowerCase('vi')
    .normalize('NFD')
    .replace(/\p{M}/gu, '')
    .replace(/đ/g, 'd');

export function AdminList({
  page,
  token,
  branch,
  onExpired,
  onOpenRbac,
  canClaimOrders = false,
}: {
  page: string;
  token: string;
  branch: string;
  onExpired: () => void;
  onOpenRbac?: () => void;
  canClaimOrders?: boolean;
}) {
  const blueprint = MODULE_BLUEPRINTS[page];
  const endpointPath = blueprint?.path ?? 'orders';
  const isOrderClaimableView =
    endpointPath === 'orders' ||
    endpointPath === 'sla-queue' ||
    endpointPath === 'picking-queue';

  const [offset, setOffset] = useState(0);
  const [reload, setReload] = useState(0);
  const [search, setSearch] = useState('');
  const [statusFilter, setStatusFilter] = useState('all');
  const [selectedIndex, setSelectedIndex] = useState<number | null>(null);
  const [workflowOpen, setWorkflowOpen] = useState(false);
  const [claimingId, setClaimingId] = useState<string>();
  const [claimError, setClaimError] = useState('');
  const [actionMsg, setActionMsg] = useState('');
  const [actionNote, setActionNote] = useState('');
  const [actionAmount, setActionAmount] = useState('');
  const [orderDetail, setOrderDetail] = useState<Record<string, unknown> | null>(null);

  // Promo & CMS creation form states
  const [promoCode, setPromoCode] = useState('');
  const [promoTitle, setPromoTitle] = useState('');
  const [promoType, setPromoType] = useState<'percent' | 'fixed' | 'freeship'>('percent');
  const [promoValue, setPromoValue] = useState('10');
  const [promoMin, setPromoMin] = useState('100000');
  const [cmsTitle, setCmsTitle] = useState('');
  const [cmsAnnouncement, setCmsAnnouncement] = useState('');
  const [result, setResult] = useState<{
    items: RowRecord[];
    nextOffset: number | null;
  }>();
  const [error, setError] = useState('');

  useEffect(() => {
    const controller = new AbortController();
    let fetching = false;
    setResult(undefined);
    setError('');
    setSelectedIndex(null);

    async function load(background = false) {
      if (fetching || controller.signal.aborted || (background && document.hidden)) {
        return;
      }
      fetching = true;
      try {
        const res = await fetch(
          '/api/v1/admin/' +
            endpointPath +
            '?branch_id=' +
            encodeURIComponent(branch) +
            '&offset=' +
            offset,
          {
            headers: { Authorization: 'Bearer ' + token },
            signal: controller.signal,
          }
        );
        if (controller.signal.aborted) return;
        if (res.status === 401) {
          onExpired();
          return;
        }
        if (!res.ok) {
          throw new Error(
            res.status === 403
              ? 'Tài khoản hiện tại không thuộc nhóm vai trò được phép mở phân hệ này tại chi nhánh đã chọn.'
              : 'Không tải được dữ liệu phân hệ từ máy chủ.'
          );
        }
        const data = await res.json();
        if (!controller.signal.aborted) {
          setResult(data);
          setError('');
        }
      } catch (e) {
        if (!controller.signal.aborted && !background) {
          setError(e instanceof Error ? e.message : 'Không tải được dữ liệu.');
        }
      } finally {
        fetching = false;
      }
    }

    void load();
    const refresh = () => void load(true);
    const watchLiveOrders = isOrderClaimableView && offset === 0;
    const timer = watchLiveOrders ? window.setInterval(refresh, 15_000) : undefined;
    if (watchLiveOrders) document.addEventListener('visibilitychange', refresh);

    return () => {
      controller.abort();
      window.clearInterval(timer);
      if (watchLiveOrders) document.removeEventListener('visibilitychange', refresh);
    };
  }, [endpointPath, branch, token, offset, reload, isOrderClaimableView, onExpired]);

  async function runOrderAction(
    row: RowRecord,
    actionSlug: 'claim' | 'start-picking' | 'pack' | 'dispatch' | 'complete' | 'cancel',
    extraBody: Record<string, unknown> = {}
  ) {
    const id = String(row.id);
    if (claimingId) return;
    setClaimingId(id);
    setClaimError('');
    setActionMsg('');
    try {
      const response = await fetch(
        `/api/v1/admin/orders/${encodeURIComponent(id)}/${actionSlug}?branch_id=${encodeURIComponent(branch)}`,
        {
          method: 'POST',
          headers: {
            Authorization: 'Bearer ' + token,
            'Content-Type': 'application/json',
          },
          body: JSON.stringify({
            branch_id: branch,
            expectedVersion: typeof row.version === 'number' ? row.version : undefined,
            ...extraBody,
          }),
        }
      );
      if (response.status === 401) {
        onExpired();
        return;
      }
      const data = await response.json().catch(() => ({}));
      const current: RowRecord | undefined = response.ok
        ? data
        : data.error?.details?.current;
      if (current) {
        setResult((previous) =>
          previous
            ? {
                ...previous,
                items: previous.items.map((item) =>
                  item.id === id ? { ...item, ...current } : item
                ),
              }
            : previous
        );
      }
      if (!response.ok) {
        setClaimError(data.error?.message || 'Chưa cập nhật được trạng thái đơn.');
      } else {
        setActionMsg('Đã cập nhật trạng thái đơn và đồng bộ sang App.');
        setReload((v) => v + 1);
      }
    } catch {
      setClaimError('Chưa xác nhận được kết quả. Vui lòng làm mới danh sách.');
    } finally {
      setClaimingId(undefined);
    }
  }

  async function runModuleMutation(
    url: string,
    payload: Record<string, unknown>,
    successText: string
  ) {
    if (claimingId) return;
    setClaimingId('mutating');
    setClaimError('');
    setActionMsg('');
    try {
      const res = await fetch(
        `${url}${url.includes('?') ? '&' : '?'}branch_id=${encodeURIComponent(branch)}`,
        {
          method: 'POST',
          headers: {
            Authorization: 'Bearer ' + token,
            'Content-Type': 'application/json',
          },
          body: JSON.stringify({ branch_id: branch, ...payload }),
        }
      );
      if (res.status === 401) {
        onExpired();
        return;
      }
      const body = await res.json().catch(() => ({}));
      if (!res.ok) {
        setClaimError(body.error?.message || 'Thao tác chưa thành công.');
        return;
      }
      setActionMsg(successText);
      setActionNote('');
      setReload((v) => v + 1);
    } catch {
      setClaimError('Không kết nối được máy chủ.');
    } finally {
      setClaimingId(undefined);
    }
  }

  useEffect(() => {
    if (selectedIndex == null && !workflowOpen) return;
    function onKey(e: KeyboardEvent) {
      if (e.key === 'Escape') {
        setSelectedIndex(null);
        setWorkflowOpen(false);
      }
    }
    window.addEventListener('keydown', onKey);
    return () => window.removeEventListener('keydown', onKey);
  }, [selectedIndex, workflowOpen]);

  const items = result?.items ?? [];
  const sampleRow = items[0];
  const filterKey = sampleRow
    ? primaryFilterFields.find((field) => field in sampleRow)
    : undefined;

  const filterGroups = useMemo(() => {
    if (!filterKey || !items.length) return [];
    const counts = new Map<string, number>();
    for (const row of items) {
      const val = row[filterKey];
      if (val != null && val !== '') {
        const key = String(val);
        counts.set(key, (counts.get(key) ?? 0) + 1);
      }
    }
    return [...counts.entries()];
  }, [items, filterKey]);

  const q = normalizeText(search.trim());
  const filteredItems = items.filter((row) => {
    if (
      statusFilter !== 'all' &&
      filterKey &&
      String(row[filterKey] ?? '') !== statusFilter
    ) {
      return false;
    }
    if (!q) return true;
    const text = Object.entries(row)
      .map(([k, v]) => `${v ?? ''} ${formatAdminCell(k, v)}`)
      .join(' ');
    return normalizeText(text).includes(q);
  });

  const selectedRow =
    selectedIndex != null ? filteredItems[selectedIndex] ?? null : null;

  useEffect(() => {
    setActionMsg('');
    setActionNote('');
    setOrderDetail(null);
    if (!selectedRow) return;
    if (selectedRow.approved_refund_vnd != null) {
      setActionAmount(String(selectedRow.approved_refund_vnd || 0));
    }
    if (isOrderClaimableView && selectedRow.id) {
      const controller = new AbortController();
      fetch(
        `/api/v1/admin/orders/${encodeURIComponent(String(selectedRow.id))}/detail?branch_id=${encodeURIComponent(branch)}`,
        { headers: { Authorization: 'Bearer ' + token }, signal: controller.signal }
      )
        .then((r) => (r.ok ? r.json() : null))
        .then((d) => {
          if (!controller.signal.aborted && d) setOrderDetail(d);
        })
        .catch(() => {});
      return () => controller.abort();
    }
  }, [selectedIndex, selectedRow?.id, isOrderClaimableView, branch, token]);

  function getNextOrderStep(row: RowRecord): {
    label: string;
    slug: 'claim' | 'start-picking' | 'pack' | 'dispatch' | 'complete' | 'cancel';
  } | null {
    const os = String(row.order_status ?? '');
    const fs = String(row.fulfillment_status ?? '');
    if (os === 'pending') return { label: 'Nhận đơn', slug: 'claim' };
    if (os === 'cancel_requested') return { label: 'Duyệt hủy', slug: 'cancel' };
    if (os === 'confirmed') {
      if (fs === 'unassigned') return { label: 'Bắt đầu soạn', slug: 'start-picking' };
      if (fs === 'picking') return { label: 'Đóng gói', slug: 'pack' };
      if (fs === 'packed') return { label: 'Xuất giao', slug: 'dispatch' };
      if (fs === 'out_for_delivery') return { label: 'Hoàn tất & Thu', slug: 'complete' };
    }
    return null;
  }

  const kpiTiles = useMemo(
    () => (result && blueprint?.computeKpis ? blueprint.computeKpis(items) : null),
    [result, blueprint, items]
  );

  return (
    <>
      {blueprint && (
        <div className="module-rbac-bar">
          <div className="module-rbac-roles">
            <span className="module-rbac-tag">Quyền truy cập RBAC:</span>
            {blueprint.roles.map((r) => (
              <span key={r} className="status-pill">
                {r}
              </span>
            ))}
            {onOpenRbac && (
              <button
                type="button"
                className="text-button"
                style={{ fontSize: 12 }}
                onClick={onOpenRbac}
              >
                Xem ma trận quyền
              </button>
            )}
          </div>
          <p className="module-guardrail">{blueprint.guardrail}</p>
        </div>
      )}

      {kpiTiles && (
        <div className="summary-strip" aria-label={'Chỉ số tóm tắt ' + page}>
          {kpiTiles.map((tile) => (
            <div
              key={tile.label}
              className={
                tile.tone ? `summary-tile ${tile.tone}` : 'summary-tile'
              }
            >
              <span>{tile.label}</span>
              <strong>{tile.value}</strong>
            </div>
          ))}
        </div>
      )}

      <section className="card">
        <div className="list-toolbar">
          <div className="list-search-group">
            <input
              type="search"
              className="list-search-input"
              aria-label={'Tìm kiếm trong ' + page}
              placeholder="Tìm nhanh theo mã, tên hoặc trạng thái…"
              value={search}
              onChange={(e) => {
                setSearch(e.target.value);
                setSelectedIndex(null);
              }}
            />
          </div>

          <div style={{ display: 'flex', gap: 8, flexWrap: 'wrap' }}>
            <button
              type="button"
              className="button subtle"
              onClick={() => setReload((v) => v + 1)}
            >
              Làm mới dữ liệu
            </button>
            {blueprint?.primaryAction && (
              <button
                type="button"
                className="button primary"
                onClick={() => setWorkflowOpen(true)}
              >
                {blueprint.primaryAction}
              </button>
            )}
          </div>
        </div>

        {filterGroups.length > 0 && filterKey && (
          <div className="filter-pills" role="group" aria-label="Bộ lọc trạng thái nhanh">
            <button
              type="button"
              className={
                statusFilter === 'all' ? 'filter-pill is-active' : 'filter-pill'
              }
              onClick={() => {
                setStatusFilter('all');
                setSelectedIndex(null);
              }}
            >
              Tất cả <span>({items.length})</span>
            </button>
            {filterGroups.map(([rawVal, count]) => (
              <button
                type="button"
                key={rawVal}
                className={
                  statusFilter === rawVal
                    ? 'filter-pill is-active'
                    : 'filter-pill'
                }
                onClick={() => {
                  setStatusFilter(rawVal);
                  setSelectedIndex(null);
                }}
              >
                {formatAdminCell(filterKey, rawVal)} <span>({count})</span>
              </button>
            ))}
          </div>
        )}

        {claimError && (
          <div className="alert-banner" role="alert" style={{ marginTop: 12 }}>
            <span>{claimError}</span>
            <button
              type="button"
              className="button sm"
              onClick={() => setClaimError('')}
            >
              Đóng
            </button>
          </div>
        )}

        {error ? (
          <div className="alert-banner" role="alert" style={{ marginTop: 12 }}>
            <span>{error}</span>
            <button
              type="button"
              className="button sm"
              onClick={() => setReload((v) => v + 1)}
            >
              Thử lại
            </button>
          </div>
        ) : !result ? (
          <div className="skeleton-stack">
            <div className="skeleton-line" />
            <div className="skeleton-line" />
            <div className="skeleton-line" />
            <div className="skeleton-line" />
          </div>
        ) : !items.length ? (
          <div className="empty-state">
            Chưa phát sinh bản ghi nào trong phân hệ{' '}
            <strong>{page.toLocaleLowerCase('vi')}</strong> tại chi nhánh đang chọn.
          </div>
        ) : !filteredItems.length ? (
          <div className="empty-state">
            Không tìm thấy bản ghi khớp từ khóa hoặc bộ lọc đang chọn.
          </div>
        ) : (
          <div className="table-scroll">
            <table>
              <thead>
                <tr>
                  {Object.keys(items[0])
                    .filter((k) => k !== 'version')
                    .map((k) => (
                      <th
                        key={k}
                        scope="col"
                        className={
                          isNumericField(k, items[0][k]) ? 'numeric' : undefined
                        }
                      >
                        {adminFieldLabels[k] || k}
                      </th>
                    ))}
                  {isOrderClaimableView && canClaimOrders && (
                    <th scope="col">Thao tác</th>
                  )}
                </tr>
              </thead>
              <tbody>
                {filteredItems.map((row, idx) => (
                  <tr
                    key={isOrderClaimableView ? String(row.id) : idx}
                    className={
                      selectedIndex === idx
                        ? 'clickable-row is-selected'
                        : 'clickable-row'
                    }
                    onClick={() => setSelectedIndex(idx)}
                  >
                    {Object.entries(row)
                      .filter(([k]) => k !== 'version')
                      .map(([k, v]) => {
                        const tone = getStatusTone(k, v);
                        const formatted = formatAdminCell(k, v);
                        const numeric = isNumericField(k, v);
                        const isVarianceAlert =
                          k === 'variance_vnd' && Number(v || 0) !== 0;

                        return (
                          <td key={k} className={numeric ? 'numeric' : undefined}>
                            {tone ? (
                              <span className={`status-pill ${tone}`}>
                                {formatted}
                              </span>
                            ) : isCodeField(k) ? (
                              <span className="code-cell">{formatted}</span>
                            ) : isVarianceAlert ? (
                              <strong style={{ color: 'var(--danger)' }}>
                                {formatted}
                              </strong>
                            ) : numeric && k.endsWith('_vnd') ? (
                              <strong>{formatted}</strong>
                            ) : (
                              formatted
                            )}
                          </td>
                        );
                      })}
                    {isOrderClaimableView && canClaimOrders && (
                      <td onClick={(e) => e.stopPropagation()}>
                        {(() => {
                          const step = getNextOrderStep(row);
                          if (!step || typeof row.version !== 'number') {
                            return (
                              <span style={{ color: 'var(--subtle)', fontSize: 12 }}>
                                —
                              </span>
                            );
                          }
                          return (
                            <button
                              type="button"
                              className="button sm primary"
                              disabled={claimingId !== undefined}
                              onClick={() => void runOrderAction(row, step.slug)}
                            >
                              {claimingId === String(row.id)
                                ? 'Đang xử lý…'
                                : step.label}
                            </button>
                          );
                        })()}
                      </td>
                    )}
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )}

        {result && items.length > 0 && (
          <div className="list-pagination">
            <span>
              Đang hiển thị {filteredItems.length} bản ghi (Vị trí {offset + 1} –{' '}
              {offset + items.length}) · Chạm vào dòng bất kỳ để mở ngăn chi tiết
            </span>
            <div className="pagination-actions">
              {offset > 0 && (
                <button
                  type="button"
                  className="button sm"
                  onClick={() => {
                    setOffset(Math.max(0, offset - 50));
                    setSelectedIndex(null);
                  }}
                >
                  Trang trước
                </button>
              )}
              {result.nextOffset != null && (
                <button
                  type="button"
                  className="button sm"
                  onClick={() => {
                    setOffset(result.nextOffset!);
                    setSelectedIndex(null);
                  }}
                >
                  Trang tiếp theo
                </button>
              )}
            </div>
          </div>
        )}
      </section>

      {selectedRow && (
        <>
          <button
            type="button"
            className="drawer-backdrop"
            aria-label="Đóng ngăn xem chi tiết"
            onClick={() => setSelectedIndex(null)}
          />
          <aside className="detail-drawer" aria-label={'Chi tiết bản ghi ' + page}>
            <div className="drawer-header">
              <div>
                <small>{page}</small>
                <h2>
                  {String(
                    selectedRow.id ??
                      selectedRow.sku_code ??
                      selectedRow.batch_code ??
                      selectedRow.code ??
                      selectedRow.full_name ??
                      selectedRow.name ??
                      'Chi tiết bản ghi'
                  )}
                </h2>
              </div>
              <button
                type="button"
                className="button sm subtle"
                onClick={() => setSelectedIndex(null)}
              >
                Đóng
              </button>
            </div>
            <dl className="drawer-body">
              {Object.entries(selectedRow)
                .filter(([k]) => k !== 'version')
                .map(([k, v]) => {
                  const tone = getStatusTone(k, v);
                  const formatted = formatAdminCell(k, v);
                  return (
                    <div className="drawer-field" key={k}>
                      <dt>{adminFieldLabels[k] || k}</dt>
                      <dd>
                        {tone ? (
                          <span className={`status-pill ${tone}`}>{formatted}</span>
                        ) : isCodeField(k) ? (
                          <span className="code-cell">{formatted}</span>
                        ) : (
                          formatted
                        )}
                      </dd>
                    </div>
                  );
                })}

              {orderDetail && Array.isArray((orderDetail as { lines?: unknown[] }).lines) && (
                <div style={{ marginTop: 12, paddingTop: 12, borderTop: '1px solid var(--border)', display: 'grid', gap: 6 }}>
                  <strong style={{ fontSize: 12.5 }}>Danh sách sản phẩm trong đơn:</strong>
                  {((orderDetail as { lines: { lineId: string; name: string; agreed?: { qty?: number; lineTotalVnd?: number }; fulfilled?: { qty?: number; lineTotalVnd?: number } }[] }).lines).map((it) => (
                    <div key={String(it.lineId)} style={{ display: 'flex', justifyContent: 'space-between', fontSize: 12.5, padding: '6px 8px', background: 'var(--surface-subtle)', borderRadius: 8 }}>
                      <span>{it.name} × {it.fulfilled?.qty ?? it.agreed?.qty ?? 1}</span>
                      <strong>{formatMoneyVnd(Number(it.fulfilled?.lineTotalVnd ?? it.agreed?.lineTotalVnd ?? 0))}</strong>
                    </div>
                  ))}
                </div>
              )}

              {actionMsg && (
                <p role="status" style={{ marginTop: 10, color: 'var(--emerald)', fontWeight: 600, fontSize: 12.5 }}>
                  {actionMsg}
                </p>
              )}

              {isOrderClaimableView && canClaimOrders && (
                <div style={{ marginTop: 14, paddingTop: 14, borderTop: '1px solid var(--border)', display: 'flex', flexWrap: 'wrap', gap: 8 }}>
                  {(() => {
                    const step = getNextOrderStep(selectedRow);
                    return step ? (
                      <button
                        type="button"
                        className="button primary"
                        disabled={claimingId !== undefined}
                        onClick={() => void runOrderAction(selectedRow, step.slug)}
                      >
                        {step.label}
                      </button>
                    ) : null;
                  })()}
                  {!['cancelled', 'completed'].includes(String(selectedRow.order_status)) && (
                    <button
                      type="button"
                      className="button subtle"
                      disabled={claimingId !== undefined}
                      onClick={() =>
                        void runOrderAction(selectedRow, 'cancel', {
                          reason: 'Cửa hàng hủy đơn theo yêu cầu vận hành',
                        })
                      }
                    >
                      Hủy đơn &amp; Hoàn tồn
                    </button>
                  )}
                </div>
              )}

              {endpointPath === 'tickets' && selectedRow.id && (
                <div style={{ marginTop: 14, paddingTop: 14, borderTop: '1px solid var(--border)', display: 'grid', gap: 8 }}>
                  <strong style={{ fontSize: 12.5 }}>Xử lý &amp; phản hồi sang App khách hàng</strong>
                  <input
                    type="text"
                    placeholder="Nhập kết quả giải quyết gửi khách..."
                    value={actionNote}
                    onChange={(e) => setActionNote(e.target.value)}
                  />
                  <div style={{ display: 'flex', gap: 8 }}>
                    <button
                      type="button"
                      className="button subtle"
                      disabled={claimingId !== undefined}
                      onClick={() =>
                        void runModuleMutation(
                          `/api/v1/admin/tickets/${encodeURIComponent(String(selectedRow.id))}/status`,
                          { status: 'in_progress', resolutionSummary: actionNote },
                          'Đã nhận xử lý phiếu hỗ trợ.'
                        )
                      }
                    >
                      Đang xử lý
                    </button>
                    <button
                      type="button"
                      className="button primary"
                      disabled={claimingId !== undefined}
                      onClick={() =>
                        void runModuleMutation(
                          `/api/v1/admin/tickets/${encodeURIComponent(String(selectedRow.id))}/status`,
                          { status: 'resolved', resolutionSummary: actionNote || 'Cửa hàng đã hỗ trợ giải quyết hoàn tất.' },
                          'Đã giải quyết & đồng bộ sang App.'
                        )
                      }
                    >
                      Đánh dấu Đã giải quyết
                    </button>
                  </div>
                </div>
              )}

              {endpointPath === 'returns' && selectedRow.id && !['approved', 'rejected', 'completed'].includes(String(selectedRow.status)) && (
                <div style={{ marginTop: 14, paddingTop: 14, borderTop: '1px solid var(--border)', display: 'grid', gap: 8 }}>
                  <strong style={{ fontSize: 12.5 }}>Phê duyệt đổi trả / hoàn tiền (Hỗ trợ duyệt kép)</strong>
                  <input
                    type="number"
                    min={0}
                    step={1000}
                    placeholder="Số tiền duyệt hoàn (VND)"
                    value={actionAmount}
                    onChange={(e) => setActionAmount(e.target.value)}
                  />
                  <input
                    type="text"
                    placeholder="Ghi chú duyệt / lý do từ chối..."
                    value={actionNote}
                    onChange={(e) => setActionNote(e.target.value)}
                  />
                  <div style={{ display: 'flex', gap: 8 }}>
                    <button
                      type="button"
                      className="button primary"
                      disabled={claimingId !== undefined}
                      onClick={() =>
                        void runModuleMutation(
                          `/api/v1/admin/returns/${encodeURIComponent(String(selectedRow.id))}/review`,
                          { decision: 'approve', approvedRefundVnd: Number(actionAmount || 0), note: actionNote },
                          'Đã ghi nhận phê duyệt yêu cầu hoàn.'
                        )
                      }
                    >
                      Phê duyệt hoàn
                    </button>
                    <button
                      type="button"
                      className="button subtle"
                      disabled={claimingId !== undefined}
                      onClick={() =>
                        void runModuleMutation(
                          `/api/v1/admin/returns/${encodeURIComponent(String(selectedRow.id))}/review`,
                          { decision: 'reject', note: actionNote },
                          'Đã từ chối yêu cầu đổi trả.'
                        )
                      }
                    >
                      Từ chối
                    </button>
                  </div>
                </div>
              )}

              {endpointPath === 'refunds' && selectedRow.id && selectedRow.status !== 'succeeded' && (
                <div style={{ marginTop: 14, paddingTop: 14, borderTop: '1px solid var(--border)', display: 'grid', gap: 8 }}>
                  <strong style={{ fontSize: 12.5 }}>Xác nhận lệnh chi hoàn tiền</strong>
                  <input
                    type="text"
                    placeholder="Mã giao dịch chuyển khoản / tham chiếu..."
                    value={actionNote}
                    onChange={(e) => setActionNote(e.target.value)}
                  />
                  <button
                    type="button"
                    className="button primary"
                    disabled={claimingId !== undefined}
                    onClick={() =>
                      void runModuleMutation(
                        `/api/v1/admin/refunds/${encodeURIComponent(String(selectedRow.id))}/execute`,
                        { bankRef: actionNote || `BANK-${Date.now()}` },
                        'Đã tất toán phiếu hoàn tiền & cập nhật đơn khách.'
                      )
                    }
                  >
                    Xác nhận Đã chi hoàn
                  </button>
                </div>
              )}

              {endpointPath === 'reviews' && selectedRow.id && (
                <div style={{ marginTop: 14, paddingTop: 14, borderTop: '1px solid var(--border)', display: 'grid', gap: 8 }}>
                  <strong style={{ fontSize: 12.5 }}>Kiểm duyệt &amp; Phản hồi đánh giá trên App</strong>
                  <input
                    type="text"
                    placeholder="Nhập phản hồi của cửa hàng..."
                    value={actionNote}
                    onChange={(e) => setActionNote(e.target.value)}
                  />
                  <div style={{ display: 'flex', gap: 8 }}>
                    <button
                      type="button"
                      className="button primary"
                      disabled={claimingId !== undefined}
                      onClick={() =>
                        void runModuleMutation(
                          `/api/v1/admin/reviews/${encodeURIComponent(String(selectedRow.id))}/moderate`,
                          { status: 'approved', staffReply: actionNote },
                          'Đã duyệt hiển thị đánh giá lên Mini App.'
                        )
                      }
                    >
                      Duyệt hiển thị
                    </button>
                    <button
                      type="button"
                      className="button subtle"
                      disabled={claimingId !== undefined}
                      onClick={() =>
                        void runModuleMutation(
                          `/api/v1/admin/reviews/${encodeURIComponent(String(selectedRow.id))}/moderate`,
                          { status: 'hidden', staffReply: actionNote },
                          'Đã ẩn đánh giá.'
                        )
                      }
                    >
                      Ẩn đánh giá
                    </button>
                  </div>
                </div>
              )}
            </dl>
          </aside>
        </>
      )}

      {workflowOpen && blueprint && (
        <>
          <button
            type="button"
            className="drawer-backdrop"
            aria-label="Đóng hướng dẫn nghiệp vụ"
            onClick={() => setWorkflowOpen(false)}
          />
          <aside className="detail-drawer" aria-label={blueprint.primaryAction}>
            <div className="drawer-header">
              <div>
                <small>Quy chuẩn Nghiệp vụ &amp; Kiểm soát Nội bộ</small>
                <h2>{blueprint.primaryAction}</h2>
              </div>
              <button
                type="button"
                className="button sm subtle"
                onClick={() => setWorkflowOpen(false)}
              >
                Đóng
              </button>
            </div>
            <div className="drawer-body">
              <p style={{ color: 'var(--ink-2)', fontSize: 13 }}>
                {blueprint.guardrail}
              </p>
              <div style={{ display: 'grid', gap: 8, marginTop: 6 }}>
                <strong style={{ fontSize: 12.5 }}>Vai trò được phép thực hiện:</strong>
                <div style={{ display: 'flex', flexWrap: 'wrap', gap: 6 }}>
                  {blueprint.roles.map((r) => (
                    <span key={r} className="status-pill brand">
                      {r}
                    </span>
                  ))}
                </div>
              </div>
              {blueprint.actionFields && (
                <div style={{ display: 'grid', gap: 8, marginTop: 10 }}>
                  <strong style={{ fontSize: 12.5 }}>Các bước &amp; kiểm soát bắt buộc:</strong>
                  {blueprint.actionFields.map((step, i) => (
                    <div
                      key={i}
                      style={{
                        padding: '10px 12px',
                        borderRadius: 10,
                        background: 'var(--surface-subtle)',
                        border: '1px solid var(--border)',
                        fontSize: 12.5,
                      }}
                    >
                      {step}
                    </div>
                  ))}
                </div>
              )}
              {endpointPath === 'promotions' && (
                <form
                  onSubmit={(e) => {
                    e.preventDefault();
                    void runModuleMutation(
                      '/api/v1/admin/promotions/upsert',
                      {
                        code: promoCode,
                        title: promoTitle,
                        promoType,
                        percentOff: promoType === 'percent' ? Number(promoValue) : 0,
                        fixedAmountVnd: promoType === 'fixed' ? Number(promoValue) : 0,
                        minSubtotalVnd: Number(promoMin || 0),
                        active: true,
                      },
                      'Đã lưu & kích hoạt mã khuyến mại trên App!'
                    );
                  }}
                  style={{ display: 'grid', gap: 10, marginTop: 10, paddingTop: 10, borderTop: '1px solid var(--border)' }}
                >
                  <strong style={{ fontSize: 13 }}>Tạo / Cập nhật Mã Khuyến Mại trực tiếp</strong>
                  <input placeholder="Mã ưu đãi (VD: KONNI20)" value={promoCode} onChange={(e) => setPromoCode(e.target.value.toUpperCase())} required />
                  <input placeholder="Tên chương trình hiển thị trên App" value={promoTitle} onChange={(e) => setPromoTitle(e.target.value)} required />
                  <select value={promoType} onChange={(e) => setPromoType(e.target.value as 'percent' | 'fixed' | 'freeship')}>
                    <option value="percent">Giảm theo phần trăm (%)</option>
                    <option value="fixed">Giảm tiền mặt (VND)</option>
                    <option value="freeship">Miễn phí giao hàng</option>
                  </select>
                  {promoType !== 'freeship' && (
                    <input type="number" min={1} placeholder={promoType === 'percent' ? 'Mức giảm (%)' : 'Số tiền giảm (VND)'} value={promoValue} onChange={(e) => setPromoValue(e.target.value)} required />
                  )}
                  <input type="number" min={0} step={1000} placeholder="Đơn tối thiểu (VND)" value={promoMin} onChange={(e) => setPromoMin(e.target.value)} />
                  {actionMsg && <p style={{ fontSize: 12, color: 'var(--emerald)', fontWeight: 600 }}>{actionMsg}</p>}
                  <button type="submit" className="button primary" disabled={claimingId !== undefined}>Lưu &amp; Phát hành lên App</button>
                </form>
              )}

              {endpointPath === 'cms' && (
                <form
                  onSubmit={(e) => {
                    e.preventDefault();
                    void runModuleMutation(
                      '/api/v1/admin/cms/publish',
                      { titleNote: cmsTitle, announcement: cmsAnnouncement },
                      'Đã xuất bản nội dung mới lên Zalo Mini App!'
                    );
                  }}
                  style={{ display: 'grid', gap: 10, marginTop: 10, paddingTop: 10, borderTop: '1px solid var(--border)' }}
                >
                  <strong style={{ fontSize: 13 }}>Xuất bản Thông báo &amp; Banner Mini App</strong>
                  <input placeholder="Tiêu đề phiên bản CMS (VD: Khuyến mại cuối tuần)" value={cmsTitle} onChange={(e) => setCmsTitle(e.target.value)} required />
                  <input placeholder="Nội dung thanh thông báo đầu trang Mini App..." value={cmsAnnouncement} onChange={(e) => setCmsAnnouncement(e.target.value)} required />
                  {actionMsg && <p style={{ fontSize: 12, color: 'var(--emerald)', fontWeight: 600 }}>{actionMsg}</p>}
                  <button type="submit" className="button primary" disabled={claimingId !== undefined}>Xuất bản ngay lên Mini App</button>
                </form>
              )}
            </div>
          </aside>
        </>
      )}
    </>
  );
}
