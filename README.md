# Sổ nề nếp lớp chủ nhiệm

Trang web ghi nhận nề nếp học sinh và tự tổng kết, xếp loại rèn luyện theo tuần, tháng, học kì, cả năm.
GVCN và cán bộ lớp đăng nhập bằng tên đăng nhập + mã PIN. Chạy miễn phí trên Vercel + Supabase.

## Tệp
- `index.html` – toàn bộ ứng dụng (không cần build).
- `config.js` – địa chỉ và khoá công khai của dự án Supabase.
- `supabase.sql` – tạo bảng, danh mục mặc định theo quy định chấm thi đua 2026–2027 và các hàm có kiểm tra quyền.
- `manifest.webmanifest`, `icon-*.png` – để "Thêm vào màn hình chính" trên điện thoại.

## Cài đặt
1. Supabase: tạo dự án (vùng Singapore) → SQL Editor → dán `supabase.sql` → Run.
2. Lấy Project URL và khoá công khai (anon / publishable) → điền vào `config.js`. Không dùng khoá `service_role`/`secret`.
3. Vercel: Add New → Project → chọn kho này → Deploy (không cần cài đặt gì thêm).
4. Mở trang web ngay sau khi triển khai, tạo tài khoản GVCN, nhập danh sách lớp, cấp tài khoản cho cán bộ lớp.

## Bảo mật
Mọi bảng bật RLS và không cấp quyền cho khoá công khai; trang web chỉ gọi các hàm SQL, mỗi hàm kiểm tra phiên đăng nhập và vai trò.
Mã PIN được băm bằng bcrypt. Sai PIN 5 lần thì khoá đăng nhập 10 phút.

Lưu ý: dự án Supabase miễn phí sẽ tạm dừng nếu không có ai dùng trong 7 ngày (ví dụ nghỉ Tết, nghỉ hè); vào bảng điều khiển Supabase bấm Restore là chạy lại, dữ liệu vẫn giữ nguyên.
