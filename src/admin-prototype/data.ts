// UI PROTOTYPE — synthetic data only; never sent to the production API.
export const groups = [
  {name:'ĐIỀU HÀNH',items:[['overview','Tổng quan'],['tasks','Cần xử lý']]},
  {name:'BÁN HÀNG',items:[['orders','Đơn hàng'],['order-detail','Chi tiết đơn'],['fulfillment','Soạn hàng'],['packing','Đóng gói'],['delivery','Lịch giao hàng'],['failed-delivery','Giao không thành công'],['returns','Đổi trả']]},
  {name:'HÀNG HÓA',items:[['products','Sản phẩm'],['product-edit','Thêm / sửa sản phẩm'],['categories','Danh mục'],['inventory','Tồn kho'],['batches','Lô & hạn sử dụng'],['stocktake','Kiểm kê'],['stock-alerts','Hàng cần xử lý']]},
  {name:'MUA HÀNG',items:[['suppliers','Nhà cung cấp'],['purchase-requests','Đề nghị nhập hàng'],['purchase-orders','Đơn mua hàng'],['receiving','Nhận hàng'],['purchase-prices','Giá nhập']]},
  {name:'KHÁCH HÀNG',items:[['customers','Danh sách khách'],['customer-detail','Hồ sơ khách hàng'],['segments','Nhóm khách hàng'],['support','Chăm sóc & hỗ trợ'],['reviews','Đánh giá'],['membership','Thành viên'],['points','Điểm thưởng']]},
  {name:'TĂNG TRƯỞNG',items:[['promotions','Chương trình ưu đãi'],['promotion-edit','Tạo chương trình'],['simulator','Thử giỏ khuyến mãi']]},
  {name:'NỘI DUNG MINI APP',items:[['homepage','Bố cục trang chủ'],['banners','Banner'],['collections','Bộ sưu tập'],['announcements','Thông báo'],['content-pages','Trang thông tin'],['branding','Nhận diện thương hiệu'],['app-structure','Cấu trúc Mini App']]},
  {name:'BÁO CÁO & TÀI CHÍNH',items:[['revenue','Doanh thu'],['product-report','Hiệu quả sản phẩm'],['customer-report','Khách hàng'],['inventory-report','Biến động kho'],['funnel','Phễu mua hàng'],['search-report','Tìm kiếm'],['abandoned','Giỏ bỏ dở'],['banner-report','Hiệu quả banner'],['checkout-errors','Lỗi checkout'],['cod','Đối soát COD'],['refunds','Hoàn tiền'],['shipping-costs','Chi phí giao hàng']]},
  {name:'CẤU HÌNH & HỆ THỐNG',items:[['store','Cửa hàng'],['shipping','Giao hàng'],['payments','Thanh toán'],['zalo','Kết nối Zalo'],['branches','Chi nhánh & kho'],['staff','Tài khoản nhân viên'],['roles','Phân quyền'],['approvals','Phê duyệt'],['audit','Nhật ký hoạt động'],['incidents','Trung tâm sự cố'],['login','Đăng nhập']]},
];
export const screens=groups.flatMap(g=>g.items.map(([id,title])=>({id,title,group:g.name})));
export const customers=['Nguyễn Minh Anh','Trần Hoàng Nam','Lê Thảo Nguyên','Phạm Ngọc Hà','Võ Thành Đạt','Đỗ Mai Phương'];
export const orders=customers.map((name,i)=>({id:`KN-${1028-i}`,name,phone:`090 *** ${412+i}`,items:[4,7,3,5,2,6][i],total:[368000,524000,189000,456000,275000,612000][i],status:['Chờ xác nhận','Đang soạn','Đang giao','Hoàn tất','Chờ xác nhận','Hoàn tất'][i],time:`${10-i}:2${i}`,area:['Quận 1','Bình Thạnh','Thủ Đức','Quận 3','Quận 7','Tân Bình'][i]}));
export const productRows=[
  ['Cà chua Đà Lạt','Rau củ','28.000đ','42','VietGAP','photo-1546094096-0df4bcaaa337'],
  ['Bông cải xanh','Rau củ','39.000đ','18','Đang bán','photo-1459411621453-7b03977f4bfc'],
  ['Cà rốt hữu cơ','Rau củ','24.000đ','36','Đang bán','photo-1447175008436-054170c2e979'],
  ['Bơ sáp Đắk Lắk','Trái cây','59.000đ','7','Sắp hết','photo-1523049673857-eb18f1d7b578'],
  ['Dâu tây Đà Lạt','Trái cây','89.000đ','0','Hết hàng','photo-1464965911861-746a04b4bca6'],
  ['Sữa tươi nguyên kem','Sữa & trứng','38.000đ','64','Đang bán','photo-1563636619-e9143da7973b'],
];
export const descriptions:Record<string,string>={overview:'Một góc nhìn rõ ràng cho mọi hoạt động của cửa hàng.',tasks:'Ưu tiên đúng việc, để mỗi đơn hàng đến khách đúng hẹn.',orders:'Theo dõi và xử lý đơn hàng trong một không gian.',products:'Chăm chút danh mục hàng hóa của KONNI MART.',inventory:'Biết chính xác hàng đang có, đang giữ và có thể bán.',homepage:'Sắp xếp trải nghiệm đi chợ theo cách của bạn.',cod:'Tách bạch giá trị đơn, khoản phải thu và tiền đã nhận.',roles:'Đúng người, đúng quyền, có thể truy vết.'};
