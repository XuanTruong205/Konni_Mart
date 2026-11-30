import { test, expect } from '@playwright/test';
for(const width of [1440,390])test(`toast stays above the modal backdrop and its cart action remains clickable at ${width}px`,async({page})=>{
  await page.setViewportSize({width,height:900});
  await page.goto('/#/home?product=salmon');
  const dialog=page.getByRole('dialog',{name:'Chi tiết sản phẩm'});
  await dialog.getByRole('button',{name:/Thêm vào giỏ/}).click();
  const toast=page.locator('.toast');await expect(toast).toBeVisible();
  const above=await toast.evaluate(el=>{const r=el.getBoundingClientRect();return el.contains(document.elementFromPoint(r.left+r.width/2,r.top+r.height/2));});
  expect(above,'Notification must receive pointer hits above the modal backdrop').toBe(true);
  await toast.getByRole('button',{name:'Xem giỏ',exact:true}).click();
  await expect(page).toHaveURL(/#\/cart$/);await expect(page.getByRole('dialog')).toHaveCount(0);
});

test('toast falls back inside the dialog when the Popover API is unavailable',async({page})=>{
  await page.addInitScript(()=>Object.defineProperty(HTMLElement.prototype,'showPopover',{value:undefined,configurable:true}));
  await page.setViewportSize({width:390,height:900});await page.goto('/#/home?product=salmon');
  await page.getByRole('dialog').getByRole('button',{name:/Thêm vào giỏ/}).click();
  const toast=page.locator('.toast');await expect(toast).toBeVisible();
  expect(await toast.evaluate(el=>{const r=el.getBoundingClientRect();return el.contains(document.elementFromPoint(r.left+r.width/2,r.top+r.height/2));})).toBe(true);
  await toast.getByRole('button',{name:'Xem giỏ',exact:true}).click();await expect(page).toHaveURL(/#\/cart$/);
});
