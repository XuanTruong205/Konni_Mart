import { useEffect, useState } from 'react';
import type { Catalog, PublishedPolicy } from './types';
import { readContent, promoTerms } from './storefront-content';
import { money } from './components';
import { api } from './services/api';

export default function StorePolicy({
  catalog,
  kind,
  scheduled,
}: {
  catalog: Catalog | null;
  kind: 'delivery' | 'privacy';
  scheduled: boolean;
}) {
  const content = readContent(catalog);
  const [livePolicies, setLivePolicies] = useState<PublishedPolicy[]>([]);

  useEffect(() => {
    let active = true;
    if (api.isLiveMode()) {
      api.policies().then((items) => {
        if (active) setLivePolicies(items);
      });
    }
    return () => {
      active = false;
    };
  }, []);

  const relevantPolicies = livePolicies.filter((p) =>
    kind === 'delivery'
      ? ['delivery', 'weight_substitution', 'return_refund'].includes(p.policyType)
      : p.policyType === 'privacy'
  );

  return (
    <div className="policy-content">
      {kind === 'delivery' ? (
        <>
          <h3>Phí giao hàng</h3>
          <p>
            {scheduled
              ? 'Phí được máy chủ tính theo địa chỉ và khung giờ đã chọn.'
              : content.freeShipThreshold === 0
                ? 'Miễn phí giao hàng.'
                : `${money(content.shippingFee)} cho đơn dưới ${money(content.freeShipThreshold)}. Miễn phí giao hàng từ ${money(content.freeShipThreshold)}, tính trước mã giảm.`}
          </p>
          {content.deliveryPolicyNote && <p style={{ whiteSpace: 'pre-line' }}>{content.deliveryPolicyNote}</p>}
          <h3>Xác nhận đơn & thực cân</h3>
          <p>
            Đơn mới chờ cửa hàng xác nhận. Hàng bán theo cân được tính tiền theo số gram thực cân (nhẹ hơn tối đa 5% tự giảm tiền; nếu cửa hàng giao thiếu vẫn giữ nguyên quyền lợi miễn phí giao / mã giảm đã đạt).
          </p>
          <h3>Thanh toán & ưu đãi</h3>
          <p>Thanh toán khi nhận hàng (COD) hoặc nhận trực tiếp tại cửa hàng. Mã ưu đãi chỉ áp dụng khi máy chủ xác nhận đủ điều kiện.</p>
          {content.promotions.map((p) => (
            <p key={p.code}>{promoTerms(p)}</p>
          ))}
        </>
      ) : (
        <>
          <h3>Dữ liệu được sử dụng</h3>
          <p>
            Họ tên, số điện thoại, địa chỉ, ghi chú và nội dung đơn hàng được gửi tới máy chủ để xử lý đơn. Người mua được tách riêng khỏi người nhận hàng: số điện thoại người nhận không tự mở quyền xem lịch sử đơn hay điểm thưởng.
          </p>
          {content.privacyPolicyNote && <p style={{ whiteSpace: 'pre-line' }}>{content.privacyPolicyNote}</p>}
          <h3>Dữ liệu trên thiết bị</h3>
          <p>
            Ứng dụng lưu giỏ hàng, yêu thích và khóa phiên mua hàng. Nếu chọn nhớ người nhận, tên, điện thoại và địa chỉ được lưu tối đa 30 ngày; không nhớ ghi chú. Trên thiết bị dùng chung, hãy bấm Đăng xuất sau khi mua sắm.
          </p>
          <h3>Thông tin Zalo</h3>
          <p>
            Lấy tên hiển thị hoặc liên kết tài khoản khi bạn chủ động yêu cầu. Các đơn vãng lai chỉ gộp vào tài khoản khi bạn bấm xác nhận liên kết trên chính thiết bị đã đặt đơn.
          </p>
        </>
      )}

      {relevantPolicies.map((pol) => (
        <section key={`${pol.policyType}-${pol.versionNumber}`} style={{ marginTop: 14 }}>
          <h3>
            {pol.title} <small>(v{pol.versionNumber})</small>
          </h3>
          <p style={{ whiteSpace: 'pre-line' }}>{pol.contentMarkdown}</p>
        </section>
      ))}
    </div>
  );
}
