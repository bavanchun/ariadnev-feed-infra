---
source: docs/runbooks/bootstrap-state.md
source_sha256: 7cb4d57d3e326c8ceec1584fe3c859744396444bb070341236087e2e8ae94a7a
---
# Khởi tạo backend state

Chạy một lần, trước lần `tofu init` đầu tiên. Chủ dự án làm bước 1 đến 4; agent bắt đầu từ bước 5. Không dùng state local để thay thế: nếu thiếu một thông tin xác thực, dừng lại và báo thiếu cái nào.

## Sau khi xong thì có gì

- Một bucket Cloudflare R2 private chứa object state `github/terraform.tfstate` và một object khoá nằm cạnh nó.
- Thông tin xác thực trong vault với đúng các tên dưới đây. Không giá trị nào được ghi vào file, đoạn chat hay tài liệu.

| Ref trong vault | Chứa | Bí mật |
|---|---|---|
| `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY` | Token API R2 giới hạn ở bucket state, chỉ đọc và ghi object | có |
| `TF_VAR_state_passphrase` | Mật khẩu mã hoá state và các file plan, tối thiểu 16 ký tự | có |
| `GITHUB_TOKEN` | Token cho provider GitHub | có |
| `TF_VAR_state_bucket` | Tên bucket state | không |
| `TF_VAR_state_endpoint` | `https://<account id>.r2.cloudflarestorage.com` | không |

## Bước của chủ dự án

1. Trong dashboard Cloudflare, tạo một bucket R2 cho state. Giữ private: không truy cập công khai, không domain tuỳ chỉnh.
2. Tạo một token API R2 với quyền **Object Read & Write** trên đúng bucket đó, không thêm quyền hay bucket nào khác. Không dùng token toàn tài khoản.
3. Tạo token GitHub. Ưu tiên fine-grained personal access token chỉ trên bốn repo sản phẩm, với **Administration** (đọc và ghi), **Contents** (đọc) và **Metadata** (đọc), có ngày hết hạn. Nếu bạn chọn dùng lại token của một phiên `gh` thì ghi quyết định đó vào hồ sơ quyết định.
4. Sinh mật khẩu và giữ một bản trong trình quản lý mật khẩu của riêng bạn, vì mất nó thì state không đọc được nữa:

   ```bash
   openssl rand -base64 36
   ```

   Lưu từng giá trị bằng `ak secrets set <REF>` (lệnh sẽ hỏi giá trị). Tên bucket và endpoint cũng lưu theo cách đó.

## Bước của agent

5. Kiểm tra mọi ref đều có. Lệnh này chỉ in metadata, không bao giờ in giá trị:

   ```bash
   ak secrets list --json | jq -r '.data[].ref' | grep -E '^(AWS_ACCESS_KEY_ID|AWS_SECRET_ACCESS_KEY|TF_VAR_state_passphrase|GITHUB_TOKEN|TF_VAR_state_bucket|TF_VAR_state_endpoint)$'
   ```

   Nếu thiếu một ref, dừng lại và hỏi chủ dự án.

6. Khởi tạo backend, đưa các giá trị vào đúng chương trình này:

   ```bash
   ak secrets run \
     --env AWS_ACCESS_KEY_ID=AWS_ACCESS_KEY_ID \
     --env AWS_SECRET_ACCESS_KEY=AWS_SECRET_ACCESS_KEY \
     --env TF_VAR_state_passphrase=TF_VAR_state_passphrase \
     --env TF_VAR_state_bucket=TF_VAR_state_bucket \
     --env TF_VAR_state_endpoint=TF_VAR_state_endpoint \
     -- "$(command -v tofu)" -chdir=stacks/github init -input=false
   ```

   Các lệnh sau đưa thêm `GITHUB_TOKEN`.

7. Chứng minh khoá chạy được trên R2. Chạy `tofu apply` và để nó dừng ở lời nhắc xác nhận, lúc đó nó đang giữ khoá. Ở một terminal thứ hai chạy `tofu plan -lock-timeout=0` với cùng môi trường. Lệnh này phải lỗi vì khoá state, và một object khoá (`github/terraform.tfstate.tflock`) phải thấy được trong bucket. Sau đó trả lời **no** ở lời nhắc đầu tiên. Không bao giờ xác nhận lần apply này. Ghi kết quả vào pull request, vì các hồ sơ quyết định trích dẫn nó. Nếu plan thứ hai không lỗi thì mỗi lúc chỉ một người được apply; ghi lại rủi ro đó.

8. Chứng minh state được mã hoá. Sau lần ghi state đầu tiên, tải `github/terraform.tfstate` từ bucket về và kiểm tra nó không đọc được ở dạng văn bản: không được chứa chữ `github_repository` ở dạng rõ. File chỉ có khối metadata `encryption` và dữ liệu không đọc được.

## Nếu mất gì đó

- Mất mật khẩu: không đọc được state. Xoá object state, chạy lại `tofu init` với mật khẩu mới, rồi import lại các repo như trong runbook import.
- Lộ token R2 hoặc GitHub: thu hồi nó ở nhà cung cấp, tạo token mới và chạy `ak secrets rotate <REF>`.
