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

    const checks: [string, RegExp | string][] = [
      ['Cần xử lý', 'Cần xử lý'],
      ['Đơn hàng', 'Đơn hàng'],
      ['Đổi trả & Hoàn tiền', 'Đổi trả & Hoàn tiền'],
      ['Danh mục', /Danh mục/],
      ['Sổ cái tồn kho', 'Sổ cái tồn kho'],
      ['Lô & Hạn sử dụng', 'Lô & Hạn sử dụng'],
      ['Kiểm kê kho', 'Kiểm kê kho'],
      ['Chi nhánh & Điều chuyển', 'Chi nhánh & Điều chuyển'],
      ['Đơn nhập hàng (PO)', 'Đơn nhập hàng'],
      ['Nhà cung cấp', 'Nhà cung cấp'],
      ['Hồ sơ khách hàng', 'Hồ sơ khách hàng'],
      ['CSKH & Khiếu nại', 'CSKH & Khiếu nại'],
      ['Đánh giá sản phẩm', 'Đánh giá sản phẩm'],
      ['Thành viên & Điểm', 'Thành viên & Điểm'],
      ['Chương trình ưu đãi', 'Chương trình ưu đãi'],
      ['Giả lập khuyến mãi', 'Giả lập khuyến mãi'],
      ['Nội dung Mini App', 'Nội dung Mini App'],
      ['Giao hàng & Mẫu Zalo', 'Giao hàng & Mẫu Zalo'],
      ['Đối soát COD', 'Đối soát COD'],
      ['Báo cáo & Xuất CSV', 'Báo cáo & Xuất CSV'],
      ['Phê duyệt 2 lớp', 'Phê duyệt 2 lớp'],
      ['Nhân viên & Phiên', 'Nhân viên & Phân quyền'],
      ['Trung tâm sự cố', 'Sự cố & Sức khỏe'],
      ['Nhật ký thao tác', 'Nhật ký thao tác'],
    ];

    for (const [navLabel, heading] of checks) {
      await openNav(navLabel);
      await expect(page.getByRole('heading', { name: heading, level: 2 })).toBeVisible();
      expect(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth)).toBe(true);
    }

    if (width >= 960) {
      await page.locator('.ap-sidebar-brand').click();
      await expect(page.getByText('GMV (Tổng giá trị hàng hóa)')).toBeVisible();
      expect(page.url()).toContain('#/admin');
    }

    expect(errors).toEqual([]);
  });
}
