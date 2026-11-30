import { test, expect } from '@playwright/test';

for (const width of [1440, 390]) {
  test(`admin portal full workflow at ${width}px without horizontal overflow`, async ({ page }) => {
    const errors: string[] = [];
    page.on('pageerror', err => errors.push(err.message));

    await page.setViewportSize({ width, height: 900 });
    await page.goto('/#/admin');

    await page.getByLabel('Email quản trị', { exact: true }).fill('admin@gmail.com');
    await page.getByLabel('Mật khẩu', { exact: true }).fill('123456');
    await page.getByRole('button', { name: 'Đăng nhập', exact: true }).click();

    await expect(page.getByRole('button', { name: 'Đăng xuất', exact: true })).toBeVisible();
    await expect(page.getByText('GMV (Tổng giá trị hàng hóa)')).toBeVisible();

    const openNav = async (label: string) => {
      if (width < 960) {
        const drawerBtn = page.getByRole('button', { name: 'Mở menu quản trị' });
        await drawerBtn.click();
        await page.locator('.ap-drawer').getByRole('button', { name: label, exact: true }).click();
      } else {
        await page.locator('.ap-sidebar').getByRole('button', { name: label, exact: true }).click();
      }
    };

    await openNav('Cần xử lý');
    await expect(page.getByRole('heading', { name: /Trung tâm Việc cần xử lý/ })).toBeVisible();

    await openNav('Đơn hàng');
    await expect(page.getByRole('heading', { name: 'Đơn hàng', level: 2 })).toBeVisible();

    await openNav('Đổi trả & Hoàn tiền');
    await expect(page.getByRole('heading', { name: 'Đổi trả & Hoàn tiền', level: 2 })).toBeVisible();

    await openNav('Sổ cái tồn kho');
    await expect(page.getByRole('heading', { name: 'Sổ cái tồn kho', level: 2 })).toBeVisible();

    await openNav('Lô & Hạn sử dụng');
    await expect(page.getByRole('heading', { name: 'Lô & Hạn sử dụng', level: 2 })).toBeVisible();

    await openNav('Kiểm kê kho');
    await expect(page.getByRole('heading', { name: 'Kiểm kê kho', level: 2 })).toBeVisible();

    await openNav('Chi nhánh & Điều chuyển');
    await expect(page.getByRole('heading', { name: 'Chi nhánh & Điều chuyển', level: 2 })).toBeVisible();

    await openNav('Đơn nhập hàng (PO)');
    await expect(page.getByRole('heading', { name: 'Đơn nhập hàng', level: 2 })).toBeVisible();

    await openNav('Giả lập khuyến mãi');
    await expect(page.getByRole('heading', { name: 'Giả lập giỏ khuyến mãi (Simulator)' })).toBeVisible();

    await openNav('Đối soát COD');
    await expect(page.getByRole('heading', { name: 'Đơn hoàn tất chờ đối soát COD' })).toBeVisible();

    await openNav('Trung tâm sự cố');
    await expect(page.getByRole('heading', { name: 'Trung tâm Sự cố & Sức khỏe hệ thống' })).toBeVisible();

    await openNav('Nhật ký thao tác');
    await expect(page.getByRole('heading', { name: 'Nhật ký thao tác & Truy vết hệ thống' })).toBeVisible();

    expect(errors).toEqual([]);
    expect(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth)).toBe(true);
  });
}
