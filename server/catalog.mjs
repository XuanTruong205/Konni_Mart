// Original Vietnamese demo catalogue, independent of the WordPress package.
// Photography: Unsplash. Replace with your licensed product photography before launch.
const photo = (id) => `https://images.unsplash.com/${id}?auto=format&fit=crop&w=600&q=85`;
export const categories = [
  { id: 'vegetables', name: 'Rau củ', subtitle: 'Tươi từ nông trại', image: photo('photo-1518843875459-f738682238a6') },
  { id: 'fruits', name: 'Trái cây', subtitle: 'Ngọt lành tự nhiên', image: photo('photo-1619566636858-adf3ef46400b') },
  { id: 'seafood', name: 'Hải sản', subtitle: 'Tươi ngon mỗi ngày', image: photo('photo-1510130387422-82bed34b37e9') },
  { id: 'dairy', name: 'Sữa & trứng', subtitle: 'Dinh dưỡng mỗi sáng', image: photo('photo-1563636619-e9143da7973b') },
  { id: 'bakery', name: 'Bánh mì', subtitle: 'Thơm từ lò bánh', image: photo('photo-1509440159596-0249088772ff') },
  { id: 'drinks', name: 'Đồ uống', subtitle: 'Một chút tươi mát', image: photo('photo-1613478223719-2ab802602423') },
];
const rows = [
  ['tomato', 'Cà chua Đà Lạt', 'vegetables', 28000, 35000, '500g', 'photo-1546094096-0df4bcaaa337', 'Đà Lạt', ['VietGAP', 'Tươi mỗi ngày']],
  ['broccoli', 'Bông cải xanh', 'vegetables', 39000, 49000, '500g', 'photo-1459411621453-7b03977f4bfc', 'Lâm Đồng', ['VietGAP']],
  ['carrot', 'Cà rốt hữu cơ', 'vegetables', 24000, 30000, '500g', 'photo-1447175008436-054170c2e979', 'Đà Lạt', ['Hữu cơ']],
  ['avocado', 'Bơ sáp Đắk Lắk', 'fruits', 59000, 75000, '1kg', 'photo-1523049673857-eb18f1d7b578', 'Đắk Lắk', ['Theo mùa']],
  ['strawberry', 'Dâu tây Đà Lạt', 'fruits', 89000, 109000, '250g', 'photo-1464965911861-746a04b4bca6', 'Đà Lạt', ['Tươi mỗi ngày']],
  ['orange', 'Cam vàng mọng nước', 'fruits', 45000, 0, '1kg', 'photo-1547514701-42782101795e', 'Vĩnh Long', ['Theo mùa']],
  ['salmon', 'Cá biển tươi', 'seafood', 189000, 219000, '500g', 'photo-1510130387422-82bed34b37e9', 'Khánh Hòa', ['Bảo quản lạnh']],
  ['shrimp', 'Tôm sú tươi', 'seafood', 149000, 0, '500g', 'photo-1565680018434-b513d5e5fd47', 'Cà Mau', ['Bảo quản lạnh']],
  ['milk', 'Sữa tươi nguyên kem', 'dairy', 38000, 45000, '1 lít', 'photo-1563636619-e9143da7973b', 'Việt Nam', ['Bảo quản lạnh']],
  ['eggs', 'Trứng gà thả vườn', 'dairy', 35000, 0, '6 quả', 'photo-1506976785307-8732e854ad03', 'Đồng Nai', ['Tươi mỗi ngày']],
  ['bread', 'Bánh mì sourdough', 'bakery', 65000, 79000, 'ổ 400g', 'photo-1509440159596-0249088772ff', 'Bếp Vườn Nhà', ['Nướng trong ngày']],
  ['croissant', 'Bánh croissant bơ', 'bakery', 29000, 0, '1 chiếc', 'photo-1555507036-ab1f4038808a', 'Bếp Vườn Nhà', ['Nướng trong ngày']],
  ['juice', 'Nước cam nguyên chất', 'drinks', 32000, 40000, '300ml', 'photo-1613478223719-2ab802602423', 'Bếp Vườn Nhà', ['Không thêm đường']],
  ['apple', 'Táo đỏ giòn ngọt', 'fruits', 69000, 0, '1kg', 'photo-1560806887-1e4cd0b6cbd6', 'New Zealand', ['Nhập khẩu']],
];
export const products = rows.map(([id, name, categoryId, price, originalPrice, unit, image, origin, tags], i) => ({
  id, name, categoryId, price, originalPrice, unit, image: photo(image), origin, tags,
  stock: 30 + i * 3, rating: i % 3 === 0 ? 4.9 : 4.8,
  description: `${name} được chọn lọc kỹ, đóng gói theo phần ${unit}, phù hợp cho bữa ăn gia đình. Bảo quản đúng hướng dẫn trên bao bì và sử dụng sớm để giữ hương vị tươi ngon.`,
}));
export const promotions = [{ code: 'VUON10', title: 'Giảm 10% cho giỏ từ 150.000đ', minimum: 150000, percent: 10, maximum: 50000 }];
