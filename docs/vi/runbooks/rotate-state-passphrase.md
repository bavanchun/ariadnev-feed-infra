---
source: docs/runbooks/rotate-state-passphrase.md
source_sha256: 040972b4f0dcef1a50d1b2341e0611560d99e23d5c84b9bbcc0e1923465773e6
---
# Lưu và xoay mật khẩu state

Mật khẩu mã hoá state và mọi file plan ở phía client, nên bucket chỉ chứa dữ liệu đã mã hoá. Nó được lưu ở hai nơi: vault AgentKit với tên `TF_VAR_state_passphrase`, và một bản trong trình quản lý mật khẩu của chính chủ dự án. Mất cả hai là mất state; khi đó có thể import lại các repo, không mất gì trên GitHub.

## Lưu

1. Sinh một mật khẩu tối thiểu 16 ký tự. Stack từ chối mật khẩu ngắn hơn.

   ```bash
   openssl rand -base64 36
   ```

2. Chủ dự án lưu bằng `ak secrets set TF_VAR_state_passphrase` (lệnh sẽ hỏi, nên giá trị không bao giờ nằm trên dòng lệnh) và giữ một bản trong trình quản lý mật khẩu.

## Xoay

Xoay theo lịch chủ dự án chọn, và ngay lập tức khi nghi bị lộ. Khi có `fallback`, OpenTofu đọc state bằng khoá cũ và ghi bằng khoá mới. Chỉnh sửa dưới đây là tạm thời và chỉ ở máy: không commit.

1. Lưu mật khẩu mới dưới một ref mới, `TF_VAR_state_passphrase_next`, bằng `ak secrets set`.
2. Sửa cục bộ `stacks/github/versions.tf` và `stacks/github/variables.tf` để khoá hiện tại thành fallback:

   - thêm biến `state_passphrase_next` (sensitive);
   - thêm một key provider và method thứ hai dùng `var.state_passphrase_next`, đặt tên `next`;
   - trong các khối `state` và `plan`, đặt `method` thành method `next` và thêm khối `fallback { method = method.aes_gcm.state }`.

   Không đổi tên provider hay method đang có: metadata đã lưu gọi chúng theo tên.
3. Chạy `tofu plan` với cả hai mật khẩu được đưa vào, rồi với sự đồng ý của chủ dự án chạy `tofu apply -refresh-only` để ghi lại state bằng khoá mới.
4. Đổi vai trò trong vault: `ak secrets rotate TF_VAR_state_passphrase` với giá trị mới, rồi xoá `TF_VAR_state_passphrase_next`.
5. Hoàn lại chỉnh sửa cục bộ bằng `git checkout -- stacks/github`, chạy `tofu init` và `tofu plan`. Plan phải báo không có thay đổi chỉ với mật khẩu mới.
6. Xoá các file plan cũ: `rm -f stacks/github/*.tfplan`.

## Kiểm tra

- `tofu plan` chạy được chỉ với mật khẩu mới.
- Plan tạo trước lần xoay không còn apply được nữa; hãy tạo plan mới.
