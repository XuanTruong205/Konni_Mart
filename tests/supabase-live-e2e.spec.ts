import { test, expect } from '@playwright/test';

test('real Mini App places order directly into Supabase PostgreSQL and cancels cleanly', async ({ page }) => {
  await page.goto('/#/catalog?product=tomato');
  const detailDialog = page.getByRole('dialog', { name: 'Chi tiết sản phẩm' });
  await expect(detailDialog).toContainText('Cà chua Đà Lạt');
  await detailDialog.getByRole('button', { name: /Thêm vào giỏ · 28.000/ }).click();
  await detailDialog.getByRole('button', { name: /Xem giỏ hàng · 28.000/ }).click();

  await expect(page).toHaveURL(/#\/cart$/);
  await page.getByRole('button', { name: 'Tiến hành đặt hàng' }).click();

  await page.getByLabel('Họ và tên', { exact: true }).fill('Khách Thật Supabase');
  await page.getByLabel('Số điện thoại', { exact: true }).fill('0912345678');
  await page.getByLabel('Địa chỉ nhận hàng', { exact: true }).fill('105 Nguyễn Đức Cảnh, Phường Tân Phong, Quận 7');
  await page.getByLabel('Khu vực giao hàng').selectOption('Phường Tân Phong, Quận 7');

  await page.getByRole('button', { name: 'Đặt đơn giao hàng', exact: true }).click();

  const receipt = page.getByRole('dialog', { name: 'Cửa hàng đã nhận đơn' });
  await expect(receipt).toBeVisible();
  const receiptText = await receipt.textContent();
  expect(receiptText).toMatch(/KM\d{6}-\d+/);

  await receipt.getByRole('button', { name: /Xem đơn hàng/ }).click();
  await expect(page.getByRole('heading', { name: /Đơn mua tại cửa hàng \(1\)/ })).toBeVisible();

  // Open detail and cancel so test stock is released back to Supabase cleanly
  await page.getByRole('button', { name: 'Chi tiết đơn hàng' }).first().click();
  const orderDialog = page.getByRole('dialog', { name: 'Chi tiết đơn hàng' });
  await orderDialog.getByRole('button', { name: 'Hủy đơn hàng' }).click();
  await orderDialog.getByRole('button', { name: 'Xác nhận hủy đơn' }).click();
  await expect(orderDialog.locator('.status-cancelled')).toContainText('Đã hủy');
});
