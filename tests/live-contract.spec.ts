import { test, expect } from '@playwright/test';

test('live /api/v1 mode isolates LOCAL trial orders, enforces weight/must-have checkout rules, and approves weight variance in OrderDetail', async ({
  page,
}) => {
  const postedOrders: Record<string, unknown>[] = [];
  let weightApproved = false;

  await page.addInitScript(() => {
    (window as unknown as { __KONNI_API_BASE_URL__: string }).__KONNI_API_BASE_URL__ = 'http://127.0.0.1:5180';
  });

  await page.route('**/api/v1/**', async (route) => {
    const req = route.request();
    const url = new URL(req.url());
    const p = url.pathname;

    if (p === '/api/v1/sessions/bootstrap') {
      return route.fulfill({ json: { sessionToken: 'sess-live-test-01' } });
    }
    if (p === '/api/v1/catalog') {
      return route.fulfill({
        json: {
          contractVersion: 1,
          branch: { id: 'konni-main', name: 'Konni Mart Q7', acceptingNewOrders: true, supportPhone: '0909888777' },
          categories: [{ id: 'fresh-produce', name: 'Trái cây tươi', subtitle: 'Tươi mỗi ngày', image_url: '' }],
          products: [
            {
              id: 'sku-cam-sanh-kg',
              name: 'Cam sành Vĩnh Long (Cân ký)',
              category_id: 'fresh-produce',
              price_vnd: 50000,
              compare_at_price_vnd: 55000,
              unit_label: 'Phần ~1kg',
              sale_mode: 'weight',
              price_per_kg_vnd: 50000,
              estimated_weight_grams: 1000,
              substitution_policy: 'standard',
              image_url: '/images/orange.jpg',
              origin: 'Vĩnh Long',
              tags: ['Bán theo cân'],
              online_available_qty: 10,
            },
          ],
          deliveryZones: [{ name: 'Phường Tân Phong, Quận 7' }],
        },
      });
    }
    if (p === '/api/v1/products/suggest') {
      return route.fulfill({
        json: {
          items: [
            {
              id: 'sku-cam-sanh-kg',
              name: 'Cam sành Vĩnh Long (Cân ký)',
              category_id: 'fresh-produce',
              price_vnd: 50000,
              unit_label: 'Phần ~1kg',
              sale_mode: 'weight',
              price_per_kg_vnd: 50000,
              estimated_weight_grams: 1000,
              image_url: '/images/orange.jpg',
              origin: 'Vĩnh Long',
              online_available_qty: 10,
            },
          ],
        },
      });
    }
    if (p === '/api/v1/products/sku-cam-sanh-kg/reviews') {
      return route.fulfill({
        json: {
          reviews: [
            {
              id: 'rev-1',
              displayName: 'Chị Lan',
              rating: 5,
              comment: 'Cam rất ngọt và mọng nước',
              staffReply: 'Cảm ơn chị Lan đã ủng hộ Konni Mart!',
              createdAt: new Date().toISOString(),
            },
          ],
        },
      });
    }
    if (p === '/api/v1/checkout/quote') {
      const body = req.postDataJSON();
      return route.fulfill({
        json: {
          items: [
            {
              productId: 'sku-cam-sanh-kg',
              name: 'Cam sành Vĩnh Long (Cân ký)',
              image: '/images/orange.jpg',
              unit: 'Phần ~1kg',
              quantity: 1,
              price: 50000,
              total: 50000,
              saleMode: 'weight',
              pricePerKgVnd: 50000,
              estimatedGrams: 1000,
              isMustHave: Boolean(body.items?.[0]?.isMustHave),
            },
          ],
          subtotal: 50000,
          discount: 0,
          shipping: 0,
          total: 50000,
          coupon: 'FREESHIP50K',
          freeshipQualified: true,
          fingerprint: 'fp-live-50k',
        },
      });
    }

    const buildServerOrder = () => ({
      id: 'KM261201-0001',
      version: weightApproved ? 2 : 1,
      statuses: {
        order: 'confirmed',
        fulfillment: weightApproved ? 'picking' : 'awaiting_customer',
        payment: 'unpaid',
      },
      recipient: {
        name: 'Nguyễn Minh',
        phone: '0912345678',
        address: '105 Nguyễn Đức Cảnh, Phường Tân Phong, Quận 7',
        note: '',
      },
      customerAgreements: {
        defaultOosAction: 'remove_item',
        allowUnderweightPct: 5,
        allowOverweightPct: 5,
        lineOverageCapVnd: 2500,
        orderOverageCapVnd: 5000,
        freeshipLocked: true,
        promoLocked: true,
      },
      amounts: {
        agreed: { subtotalVnd: 50000, discountVnd: 0, shippingVnd: 0, payableVnd: 50000 },
        fulfilled: {
          subtotalVnd: weightApproved ? 44500 : 50000,
          discountVnd: 0,
          shippingVnd: 0,
          payableVnd: weightApproved ? 44500 : 50000,
        },
        settlement: {
          paidVnd: 0,
          refundedVnd: 0,
          collectMoreDueVnd: weightApproved ? 44500 : 50000,
          refundDueVnd: 0,
        },
      },
      lines: [
        {
          lineId: 'line-1',
          productId: 'sku-cam-sanh-kg',
          name: 'Cam sành Vĩnh Long (Cân ký)',
          image: '/images/orange.jpg',
          unit: 'Phần ~1kg',
          saleMode: 'weight',
          isMustHave: true,
          agreed: { qty: 1, estimatedGrams: 1000, pricePerKgVnd: 50000, lineTotalVnd: 50000 },
          fulfilled: {
            qty: 1,
            actualGrams: weightApproved ? 890 : 1000,
            lineTotalVnd: weightApproved ? 44500 : 50000,
            resolution: weightApproved ? 'weight_adjusted_approved' : 'pending_resolution',
          },
        },
      ],
      pendingConfirmations: weightApproved
        ? []
        : [
            {
              id: 'conf-890g',
              confirmationType: 'weight_variance',
              status: 'pending',
              expiresAt: new Date(Date.now() + 10 * 60 * 1000).toISOString(),
              previousPayableVnd: 50000,
              proposedPayableVnd: 44500,
              priceDeltaVnd: -5500,
              proposalPayload: {
                originalProductName: 'Cam sành Vĩnh Long (Cân ký)',
                orderedGrams: 1000,
                actualGrams: 890,
                pricePerKgVnd: 50000,
              },
            },
          ],
      returns: [
        {
          id: 'RET-261201-01',
          reasonCategory: 'damaged_spoiled',
          status: 'approved',
          approvedRefundVnd: 10000,
          createdAt: new Date().toISOString(),
        },
      ],
      createdAt: new Date().toISOString(),
    });

    if (p === '/api/v1/orders' && req.method() === 'POST') {
      postedOrders.push(req.postDataJSON());
      return route.fulfill({ status: 201, json: buildServerOrder() });
    }
    if (p === '/api/v1/orders' && req.method() === 'GET') {
      return route.fulfill({ json: { orders: postedOrders.length ? [buildServerOrder()] : [] } });
    }
    if (p === '/api/v1/orders/KM261201-0001') {
      return route.fulfill({ json: buildServerOrder() });
    }
    if (p === '/api/v1/orders/KM261201-0001/support') {
      return route.fulfill({ json: { tickets: [], returns: buildServerOrder().returns } });
    }
    if (p === '/api/v1/orders/KM261201-0001/tickets' && req.method() === 'POST') {
      const body = req.postDataJSON();
      return route.fulfill({
        status: 201,
        json: {
          id: 'TKT-009',
          category: body.category,
          status: 'open',
          subject: body.subject,
          createdAt: new Date().toISOString(),
        },
      });
    }
    if (p === '/api/v1/orders/KM261201-0001/confirmations/conf-890g/respond') {
      weightApproved = true;
      return route.fulfill({ json: buildServerOrder() });
    }
    if (p === '/api/v1/orders/lookup-verify' && req.method() === 'POST') {
      return route.fulfill({ json: { order: buildServerOrder() } });
    }
    return route.fulfill({ status: 404, json: { error: { message: 'Not mocked' } } });
  });

  // Seed a pre-existing LOCAL-... trial order AND a stale trial pending intent to verify Upgrade Guard (Case #5)
  await page.goto('/');
  await page.evaluate(() => {
    localStorage.setItem(
      'konni-device-orders',
      JSON.stringify({
        'trial-old': {
          id: 'LOCAL-trial-old',
          items: [{ productId: 'sku-cam-sanh-kg', name: 'Cam thử cũ', image: '', unit: '1kg', quantity: 1, price: 45000, total: 45000 }],
          subtotal: 45000,
          discount: 0,
          shipping: 25000,
          total: 70000,
          coupon: '',
          fingerprint: 'fp-old',
          customer: { name: 'Khách thử cũ', phone: '0988888888', address: 'Địa chỉ thử cũ', note: '' },
          paymentMethod: 'cod',
          status: 'pending',
          createdAt: new Date().toISOString(),
        },
      })
    );
    localStorage.setItem(
      'vn-pending-order',
      JSON.stringify({
        key: 'LOCAL-stale-intent',
        mode: 'device_trial',
        items: [{ productId: 'sku-cam-sanh-kg', quantity: 1 }],
        customer: { name: 'Stale', phone: '0911111111', address: 'Stale address 123', note: '' },
        coupon: '',
        expectedFingerprint: 'fp-stale',
        deliveryArea: '',
        createdAt: Date.now(),
      })
    );
  });

  // Verify live /products/suggest & /products/:id/reviews
  await page.goto('/');
  const searchInput = page.getByRole('combobox', { name: 'Tìm sản phẩm' });
  await searchInput.fill('cam');
  const listbox = page.getByRole('listbox', { name: 'Sản phẩm gợi ý' });
  await expect(listbox).toContainText('Cam sành Vĩnh Long');
  await listbox.getByRole('option').first().click();

  const detailDialog = page.getByRole('dialog', { name: 'Chi tiết sản phẩm' });
  await expect(detailDialog).toContainText('Đơn giá: 50.000 ₫ / kg');
  await expect(detailDialog).toContainText('Cam rất ngọt và mọng nước');
  await detailDialog.getByRole('button', { name: /Thêm vào giỏ/ }).click();
  await detailDialog.getByRole('button', { name: /Xem giỏ hàng/ }).click();

  // Verify stale trial intent was NOT replayed to live backend
  expect(postedOrders.length).toBe(0);

  // Mark item as "Món bắt buộc" & proceed to live checkout
  await page.getByLabel('Món bắt buộc (hỏi tôi trước nếu thiếu)').check();
  await page.getByRole('button', { name: 'Tiến hành đặt hàng' }).click();

  await page.getByLabel('Họ và tên', { exact: true }).fill('Nguyễn Minh');
  await page.getByLabel('Số điện thoại', { exact: true }).fill('0912345678');
  await page.getByLabel('Địa chỉ nhận hàng', { exact: true }).fill('105 Nguyễn Đức Cảnh, Phường Tân Phong, Quận 7');
  await page.getByLabel('Khu vực giao hàng').selectOption('Phường Tân Phong, Quận 7');
  await page.getByLabel(/Cho phép cân dư tối đa 5%/).check();

  await page.getByRole('button', { name: 'Đặt đơn giao hàng', exact: true }).click();
  await expect(page.getByRole('dialog', { name: 'Cửa hàng đã nhận đơn' })).toContainText('KM261201-0001');
  expect(postedOrders.length).toBe(1);
  expect(postedOrders[0].allowOverweightPct).toBe(5);
  expect(postedOrders[0].orderOverageCapVnd).toBe(5000);

  await page.getByRole('button', { name: /Xem đơn hàng/ }).click();

  // Verify TWO distinct sections: Store orders vs Device trial orders
  await expect(page.getByRole('heading', { name: /Đơn mua tại cửa hàng \(1\)/ })).toBeVisible();
  await expect(page.getByRole('heading', { name: /Đơn thử trên thiết bị \(1\)/ })).toBeVisible();

  // Open OrderDetail, approve 890g weight variance & submit a support ticket
  await page.getByRole('button', { name: 'Xem & Duyệt ngay' }).click();
  const orderDialog = page.getByRole('dialog', { name: 'Chi tiết đơn hàng' });
  await expect(orderDialog).toContainText('thực cân tại quầy 890g');
  await expect(orderDialog).toContainText('Đã duyệt hoàn · Đang chờ chi tiền');

  await orderDialog.getByRole('button', { name: 'Đồng ý nhận lượng thực cân' }).click();
  await expect(orderDialog).toContainText('Đặt ~1000g → Thực soạn 890g');
  await expect(orderDialog).toContainText('44.500 ₫');
  await expect(orderDialog).toContainText('Đã giữ nguyên quyền lợi miễn phí giao hàng');

  await orderDialog.locator('summary', { hasText: 'Gửi phiếu hỗ trợ về đơn hàng này' }).click();
  await orderDialog.getByPlaceholder('VD: Thiếu 1 hộp sữa Meiji').fill('Nhờ giao trước 17h30');
  await orderDialog.getByRole('button', { name: 'Gửi phiếu hỗ trợ' }).click();
  await expect(orderDialog).toContainText('TKT-009');
});
