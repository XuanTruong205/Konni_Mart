import { test, expect } from '@playwright/test';

test('search suggests products from Supabase without changing page and opens a chosen result', async ({ page }) => {
  await page.goto('/');
  const input = page.getByRole('combobox', { name: 'Tìm sản phẩm' });
  await input.fill('sữa tươi nguyên kem');
  const results = page.getByRole('listbox', { name: 'Sản phẩm gợi ý' });
  await expect(results).toContainText('Sữa tươi nguyên kem');
  await expect(results).toContainText('38.000');
  await expect(page).not.toHaveURL(/#\/catalog/);
  await results.getByRole('option', { name: /Sữa tươi nguyên kem/ }).click();
  await expect(page.getByRole('dialog')).toContainText('Sữa tươi nguyên kem');
  await expect(results).toHaveCount(0);
});

test('mobile suggestions handle accents, empty results, all results and keyboard navigation against Supabase', async ({
  page,
}) => {
  await page.setViewportSize({ width: 390, height: 844 });
  await page.goto('/');
  const input = page.getByRole('combobox', { name: 'Tìm sản phẩm' });
  await input.fill('ca chua');
  await expect(page.getByRole('option', { name: /Cà chua Đà Lạt/ })).toBeVisible();
  await input.press('ArrowDown');
  await input.press('Enter');
  await expect(page.getByRole('dialog')).toContainText('Cà chua Đà Lạt');
  await page.keyboard.press('Escape');

  await input.fill('khong-co-mon-nay');
  await expect(page.getByRole('listbox')).toContainText('Chưa tìm thấy sản phẩm');
  await input.press('Escape');
  await expect(page.getByRole('listbox')).toHaveCount(0);

  await input.fill('sua');
  await expect(page.getByRole('option').first()).toBeVisible();
  await page.getByRole('button', { name: /Xem tất cả .* kết quả/ }).click();
  await expect(page).toHaveURL(/#\/catalog/);
  expect(await page.locator('.product-card').count()).toBeGreaterThanOrEqual(1);

  await input.click();
  await expect(page.getByRole('listbox')).toBeVisible();
  await page.locator('.announcement').click();
  await expect(page.getByRole('listbox')).toHaveCount(0);
  expect(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth)).toBe(true);
});
