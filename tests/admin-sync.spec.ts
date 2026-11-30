import { test, expect } from '@playwright/test';

let savedAdminToken = '';
let savedSettings: { cms: unknown; store: unknown } | null = null;
let savedTomato: Record<string, unknown> | null = null;

test.afterEach(async ({ request }) => {
  if (!savedAdminToken) return;
  if (savedSettings) {
    await request.put('/api/admin/settings/cms', { headers: { Authorization: `Bearer ${savedAdminToken}` }, data: savedSettings.cms });
    await request.put('/api/admin/settings/store', { headers: { Authorization: `Bearer ${savedAdminToken}` }, data: savedSettings.store });
  }
  if (savedTomato) {
    await request.put(`/api/admin/products/${savedTomato.id}`, { headers: { Authorization: `Bearer ${savedAdminToken}` }, data: savedTomato });
  }
});

test('admin CMS, shipping settings, promotion and product edits reflect immediately in storefront', async ({ page, request }) => {
  const loginRes = await request.post('/api/admin/login', { data: { email: 'admin@gmail.com', password: '123456' } });
  savedAdminToken = (await loginRes.json()).token;
  savedSettings = await (await request.get('/api/admin/settings', { headers: { Authorization: `Bearer ${savedAdminToken}` } })).json();
  const origCatalog = await (await request.get('/api/catalog')).json();
  savedTomato = origCatalog.products.find((p: { id: string }) => p.id === 'tomato') || null;

  await page.setViewportSize({ width: 1440, height: 900 });
  await page.goto('/#/admin');

  await page.getByLabel('Email quản trị', { exact: true }).fill('admin@gmail.com');
  await page.getByLabel('Mật khẩu', { exact: true }).fill('123456');
  await page.getByRole('button', { name: 'Đăng nhập', exact: true }).click();
  await expect(page.getByRole('button', { name: 'Đăng xuất', exact: true })).toBeVisible();

  // 1. Update CMS Hero & publish
  await page.locator('.ap-sidebar').getByRole('button', { name: 'Ưu đãi & Mini App', exact: true }).click();
  await page.locator('.ap-module-tabs').getByRole('tab', { name: 'Nội dung Mini App', exact: true }).click();
  await page.getByLabel('Tiêu đề Hero', { exact: true }).fill('Thực phẩm tươi sống mỗi ngày');
  await page.getByRole('button', { name: 'Lưu & Xuất bản nội dung Mini App' }).click();
  await expect(page.getByText('Đã xuất bản nội dung Mini App lên API cửa hàng.')).toBeVisible();

  // 2. Update Store Announcement & Free-ship threshold
  await page.locator('.ap-module-tabs').getByRole('tab', { name: 'Giao hàng & Mẫu Zalo', exact: true }).click();
  await page.getByLabel('Thông báo đầu trang (Announcement Bar)', { exact: true }).fill('Mừng khai trương chi nhánh mới');
  await page.getByLabel('Ngưỡng miễn phí ship (đ)', { exact: true }).fill('220000');
  await page.getByRole('button', { name: 'Lưu cấu hình cửa hàng & Mẫu Zalo' }).click();
  await expect(page.getByText('Đã lưu cấu hình giao hàng, SLA & mẫu tin Zalo.')).toBeVisible();

  // 3. Edit a product directly
  await page.locator('.ap-sidebar').getByRole('button', { name: 'Sản phẩm', exact: true }).click();
  const tomatoRow = page.locator('.admin-products tr').filter({ hasText: 'Cà chua Đà Lạt' });
  await tomatoRow.getByRole('button', { name: /Sửa/ }).click();
  const dialog = page.getByRole('dialog');
  await dialog.getByLabel('Tên sản phẩm', { exact: true }).fill('Cà chua Nhật đồng bộ');
  await dialog.getByRole('button', { name: 'Lưu sản phẩm' }).click();
  await expect(page.getByRole('dialog')).toHaveCount(0);

  // 4. Click "Về cửa hàng" in same tab (no full reload) -> verify storefront shows all live updates!
  await page.getByRole('link', { name: /Về cửa hàng/ }).click();
  await expect(page).toHaveURL(/#\/home/);
  await expect(page.locator('.announcement')).toContainText('Mừng khai trương chi nhánh mới');
  await expect(page.locator('.announcement')).toContainText('220.000');
  await expect(page.getByRole('heading', { name: 'Thực phẩm tươi sống mỗi ngày' })).toBeVisible();

  // Verify product edit reflects in Search / Catalog (also triggers search telemetry)
  await page.getByRole('combobox', { name: 'Tìm sản phẩm' }).fill('đồng bộ');
  await page.getByRole('combobox', { name: 'Tìm sản phẩm' }).press('Enter');
  await expect(page.locator('.product-card')).toContainText('Cà chua Nhật đồng bộ');

  // 5. Place an order with a chosen delivery slot, fulfill in Admin, verify shipper + Zalo notice + loyalty points + ticket flow
  await page.getByRole('button', { name: 'Thêm Cà chua Nhật đồng bộ vào giỏ' }).click();
  await page.locator('.cart-trigger').click();
  await page.getByRole('button', { name: 'Tiến hành đặt hàng' }).click();
  await page.getByLabel('Họ và tên', { exact: true }).fill('Khách Đồng Bộ');
  await page.getByLabel('Số điện thoại', { exact: true }).fill('0933445566');
  await page.getByLabel('Địa chỉ nhận hàng', { exact: true }).fill('25 Lê Thánh Tôn, Quận 1, TP Hồ Chí Minh');
  await page.getByLabel('Khung giờ nhận hàng').selectOption('Chiều (14:00 - 17:00)');
  await page.getByRole('button', { name: 'Xác nhận đặt hàng', exact: true }).click();
  await expect(page.getByRole('heading', { name: 'Đã nhận đơn hàng', exact: true })).toBeVisible();
  await page.getByRole('button', { name: 'Xem đơn hàng', exact: true }).click();

  // Admin assigns shipper & completes order via API -> verify storefront OrderDetail & Account loyalty card!
  const guestOrders = await (await request.get('/api/admin/orders', { headers: { Authorization: `Bearer ${savedAdminToken}` } })).json();
  const placed = guestOrders.find((o: { customer: { phone: string } }) => o.customer.phone === '0933445566');
  expect(placed).toBeTruthy();
  await request.patch(`/api/admin/orders/${placed.id}/fulfillment`, {
    headers: { Authorization: `Bearer ${savedAdminToken}` },
    data: { shipperName: 'Anh Hải Shipper', shipperPhone: '0901234567' },
  });
  for (const st of ['confirmed', 'shipping', 'completed']) {
    await request.patch(`/api/admin/orders/${placed.id}/status`, {
      headers: { Authorization: `Bearer ${savedAdminToken}` },
      data: { status: st, reason: '' },
    });
  }

  await page.locator('.order-card').filter({ hasText: placed.id }).getByRole('button', { name: 'Chi tiết đơn hàng' }).click();
  const orderModal = page.getByRole('dialog', { name: 'Chi tiết đơn hàng' });
  await expect(orderModal).toContainText('Chiều (14:00 - 17:00)');
  await expect(orderModal).toContainText('Anh Hải Shipper');
  await expect(orderModal).toContainText('Thông báo từ cửa hàng');

  // Customer submits CSKH ticket directly from OrderDetail
  await orderModal.getByRole('button', { name: 'Gửi hỗ trợ CSKH' }).click();
  await orderModal.getByPlaceholder('VD: Bơ bị dập 1 quả').fill('Hỏi thêm cách bảo quản');
  await orderModal.getByPlaceholder('Mô tả để cửa hàng hỗ trợ nhanh nhất…').fill('Nhờ shop hướng dẫn bảo quản cà chua tươi lâu.');
  await orderModal.getByRole('button', { name: 'Gửi phiếu hỗ trợ' }).click();
  await expect(orderModal).toContainText('Đã gửi phiếu hỗ trợ CSKH');
  await orderModal.getByRole('button', { name: 'Đóng', exact: true }).click();

  // Check Account tab shows earned loyalty points & search analytics recorded query
  await page.getByRole('button', { name: 'Tài khoản' }).first().click();
  await expect(page.getByText(/Thành viên KONNI MART/)).toBeVisible();
  const rep = await (await request.get('/api/admin/reports', { headers: { Authorization: `Bearer ${savedAdminToken}` } })).json();
  expect(rep.searchAnalytics.topQueries.some((q: { query: string }) => q.query.includes('đồng bộ'))).toBe(true);
});
