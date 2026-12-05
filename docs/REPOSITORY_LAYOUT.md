# Mã nguồn App và Admin trên cùng nhánh codex

Kho GitHub: https://github.com/XuanTruong205/Konni_Mart, nhánh `codex`.

## Bố trí chính thức

- `flutter_app/`: ứng dụng Flutter, bản web được mở trong Expo Go qua WebView khi xem thử.
- `src/`: mã Storefront React hiện có; các thay đổi chưa commit của công việc khác được giữ nguyên.
- `admin/`: toàn bộ Admin web và backend Express `/api/v1`, migration và kiểm thử PostgreSQL.
- `docs/`, `specs/brand-alignment/`: định vị, hợp đồng nghiệm thu và kết quả đồng bộ.

Hai checkout `D:/MyProjects/Konni_Mart` và `D:/MyProjects/Konni_Mart_Admin` từng có cây thư mục gốc khác nhau nhưng cùng remote/nhánh `origin codex`. Vì vậy push trực tiếp từ checkout Admin bị từ chối sau khi App đã có commit mới. Lịch sử Admin `4ca1874` được hợp nhất làm cha của commit tích hợp; nội dung của nó được giữ ở `admin/`, không đặt đè vào gốc App.

Trước tích hợp, 44 file có sẵn trong `admin/` được đối chiếu với blob Git HEAD và sao lưu; 32 file mới được thêm từ commit Admin đã chốt. Không xóa file, không copy `.env`, dữ liệu, `node_modules` hoặc thư mục build. Các thay đổi trong checkout cũ ngoài commit được giữ riêng.

## Thao tác tiếp theo

1. Làm việc và commit/push từ `D:/MyProjects/Konni_Mart` trên `codex`. Thay đổi backend/Admin đặt trong `admin/`.
2. Không push cây Admin làm gốc lên cùng nhánh này. Checkout `D:/MyProjects/Konni_Mart_Admin` vẫn được giữ trên máy để không mất cấu hình và công việc đang có; cần đối chiếu trước khi tiếp tục dùng nó.
3. Chạy `npm ci`, `npm run check`, `npm test`, `npm run build` tại `admin/`. Biến kết nối backend chỉ đặt ở môi trường server hoặc `.env` bị Git bỏ qua.
4. Với Vercel `konni-mart-admin`, triển khai từ thư mục `admin/`. Tại thời điểm kiểm tra, project triển khai bằng CLI và chưa liên kết Git. Nếu kết nối Git sau này, đặt Root Directory là `admin`, build `npm run build`, output `dist`.
5. Không triển khai từ gốc repository cho dự án Admin vì gốc chứa cấu hình Storefront.

## Kết quả vận hành đợt đồng bộ

Xem [CAM_RANH_SYNC.md](CAM_RANH_SYNC.md). Tên trên app là **KONNI MART**; địa chỉ và vùng phục vụ vẫn có Cam Ranh. Dữ liệu hàng mẫu đã được lưu trữ, hàng thật cần nhập từ Admin. Đợt tích hợp Git không chạy lại script ghi database và không đổi schema.
