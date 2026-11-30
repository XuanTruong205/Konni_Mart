import { test, expect } from '@playwright/test';

test('admin CMS, shipping settings, promotion and product edits reflect immediately in storefront', async ({ page, request }) => {
  const loginRes = await request.post('/api/admin/login', { data: { email: 'admin@gmail.com', password: '123456' } });
  const adminToken = (await loginRes.json()).token;
  const origSettings = await (await request.get('/api/admin/settings', { headers: { Authorization: `Bearer ${adminToken}` } })).json();
  const origCatalog = await (await request.get('/api/catalog')).json();
  const origTomato = origCatalog.products.find((p: { id: string }) => p.id === 'tomato');

  try {
    await page.setViewportSize({ width: 1440, height: 900 });
    await page.goto('/#/admin');

    await page.getByLabel('Email quản trị', { exact: true }).fill('admin@gmail.com');
    await page.getByLabel('Mật khẩu', { exact: true }).fill('123456');
    await page.getByRole('button', { name: 'Đăng nhập', exact: true }).click();
    await expect(page.getByRole('button', { name: 'Đăng xuất', exact: true })).toBeVisible();

    // 1. Update CMS Hero & publish
    await page.locator('.ap-sidebar').getByRole('button', { name: 'Nội dung Mini App', exact: true }).click();
    await page.getByLabel('Tiêu đề Hero', { exact: true }).fill('Thực phẩm tươi sống mỗi ngày');
    await page.getByRole('button', { name: 'Lưu & Xuất bản nội dung Mini App' }).click();
    await expect(page.getByText('Đã xuất bản nội dung Mini App lên API cửa hàng.')).toBeVisible();

    // 2. Update Store Announcement & Free-ship threshold
    await page.locator('.ap-sidebar').getByRole('button', { name: 'Giao hàng & Mẫu Zalo', exact: true }).click();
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

    // Verify product edit reflects in Search / Catalog
    await page.getByRole('combobox', { name: 'Tìm sản phẩm' }).fill('đồng bộ');
    await page.getByRole('combobox', { name: 'Tìm sản phẩm' }).press('Enter');
    await expect(page.locator('.product-card')).toContainText('Cà chua Nhật đồng bộ');
  } finally {
    await request.put('/api/admin/settings/cms', { headers: { Authorization: `Bearer ${adminToken}` }, data: origSettings.cms });
    await request.put('/api/admin/settings/store', { headers: { Authorization: `Bearer ${adminToken}` }, data: origSettings.store });
    if (origTomato) {
      await request.put(`/api/admin/products/${origTomato.id}`, { headers: { Authorization: `Bearer ${adminToken}` }, data: origTomato });
    }
  }
});
