# Kế hoạch

1. Thống nhất SQL search dùng tham số và token literal; thêm GET products/search có offset/limit, dùng chung suggest. Không migration.
2. Flutter search state có debounce, generation, loading/error/empty/pagination, giữ route và scroll. Gợi ý và kết quả dùng cùng nguồn API.
3. Home giữ CMS đang hiển thị theo chi nhánh, khách chủ động áp dụng cập nhật; sản phẩm vẫn lấy bản mới.
4. So sánh SKU cùng nhóm bằng trường rõ nghĩa. Kiểm thử widget, HTTP; build và chứng cứ.

Tài liệu constitution cũ mô tả React và checkout cân ký; hiện trạng Flutter và hợp đồng hiện có được giữ, không khôi phục tính năng đã bỏ. Admin AGENTS đường dẫn cũ được hiểu là thư mục admin trong monorepo.
