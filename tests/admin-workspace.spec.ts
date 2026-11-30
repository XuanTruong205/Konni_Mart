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

    const openNav = async (label: string, tabLabel?: string) => {
      if (width < 960) {
        const drawerBtn = page.getByRole('button', { name: 'Mở menu quản trị' });
        await drawerBtn.click();
        await page.locator('.ap-drawer').getByRole('button', { name: label, exact: true }).click();
      } else {
        await page.locator('.ap-sidebar').getByRole('button', { name: label, exact: true }).click();
      }
      if (tabLabel) {
        await page.locator('.ap-module-tabs').getByRole('tab', { name: tabLabel, exact: true }).click();
      }
    };

    const checks: [string, string | undefined, RegExp | string][] = [
      ['Cần xử lý', undefined, 'Cần xử lý'],
      ['Đơn hàng', 'Đơn hàng', 'Đơn hàng'],
      ['Đơn hàng', 'Đổi trả & Hoàn tiền', 'Đổi trả & Hoàn tiền'],
      ['Sản phẩm', 'Danh mục', /Danh mục/],
      ['Kho hàng', 'Sổ cái tồn kho', 'Sổ cái tồn kho'],
      ['Kho hàng', 'Lô & Hạn sử dụng', 'Lô & Hạn sử dụng'],
      ['Kho hàng', 'Kiểm kê kho', 'Kiểm kê kho'],
      ['Kho hàng', 'Chi nhánh & Điều chuyển', 'Chi nhánh & Điều chuyển'],
      ['Nhập hàng & NCC', 'Đơn nhập hàng (PO)', 'Đơn nhập hàng'],
      ['Nhập hàng & NCC', 'Nhà cung cấp', 'Nhà cung cấp'],
      ['Khách hàng', 'Hồ sơ khách hàng', 'Hồ sơ khách hàng'],
      ['Khách hàng', 'CSKH & Khiếu nại', 'CSKH & Khiếu nại'],
      ['Khách hàng', 'Đánh giá sản phẩm', 'Đánh giá sản phẩm'],
      ['Khách hàng', 'Thành viên & Điểm', 'Thành viên & Điểm'],
      ['Ưu đãi & Mini App', 'Chương trình ưu đãi', 'Chương trình ưu đãi'],
      ['Ưu đãi & Mini App', 'Giả lập khuyến mãi', 'Giả lập khuyến mãi'],
      ['Ưu đãi & Mini App', 'Nội dung Mini App', 'Nội dung Mini App'],
      ['Ưu đãi & Mini App', 'Giao hàng & Mẫu Zalo', 'Giao hàng & Mẫu Zalo'],
      ['Tài chính & Báo cáo', 'Đối soát COD', 'Đối soát COD'],
      ['Tài chính & Báo cáo', 'Báo cáo & Xuất CSV', 'Báo cáo & Xuất CSV'],
      ['Hệ thống & Duyệt', 'Phê duyệt 2 lớp', 'Phê duyệt 2 lớp'],
      ['Hệ thống & Duyệt', 'Nhân viên & Phiên', 'Nhân viên & Phân quyền'],
      ['Hệ thống & Duyệt', 'Trung tâm sự cố', 'Sự cố & Sức khỏe'],
      ['Nhật ký thao tác', undefined, 'Nhật ký thao tác'],
    ];

    for (const [navLabel, tabLabel, heading] of checks) {
      await openNav(navLabel, tabLabel);
      await expect(page.getByRole('heading', { name: heading, level: 2 })).toBeVisible();
      expect(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth)).toBe(true);
    }

    if (width >= 960) {
      await page.getByRole('button', { name: 'Thu gọn menu', exact: true }).click();
      await expect(page.locator('.ap-sidebar.collapsed')).toBeVisible();
      await page.locator('.ap-sidebar').getByRole('button', { name: 'Đơn hàng', exact: true }).click();
      await expect(page.getByRole('heading', { name: 'Đơn hàng', level: 2 })).toBeVisible();
      await page.getByRole('button', { name: 'Mở rộng menu', exact: true }).click();
      await page.locator('.ap-sidebar-brand').click();
      await expect(page.getByText('GMV (Tổng giá trị hàng hóa)')).toBeVisible();
      expect(page.url()).toContain('#/admin');
    }

    expect(errors).toEqual([]);
  });
}
