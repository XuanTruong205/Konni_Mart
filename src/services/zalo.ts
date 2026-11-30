// Zalo profile is display-only. It is never trusted as backend authentication.
export async function getZaloProfile() {
  if (!import.meta.env.VITE_ZALO_APP_ID) throw new Error('Tính năng này hoạt động trong Zalo sau khi cấu hình Mini App ID. Bạn vẫn có thể đặt hàng bằng thông tin người nhận.');
  const { getUserInfo } = await import('zmp-sdk/apis');
  const { userInfo } = await getUserInfo({ autoRequestPermission: true });
  return { name: userInfo.name, avatar: userInfo.avatar };
}
