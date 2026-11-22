---
source: docs/runbooks/import-repositories.md
source_sha256: 2a97fb6e0b7c00abc02970a7de98e05066a288aea0601cba738b58f9be049476
---
# Import các repo đang có

Bốn repo đã tồn tại và đang private. Chúng chỉ được import vào state: không tạo lại, không xoá, không đổi sang chế độ hiển thị khác. Import ghi vào state đã mã hoá và không đổi gì trên GitHub.

Chạy một lần, sau khi backend state đã khởi tạo và `GITHUB_TOKEN` đã có trong vault. Mọi lệnh chạy từ thư mục gốc của repo, với thông tin xác thực chỉ đưa vào đúng một tiến trình `tofu`, như trong runbook khởi tạo (`ak secrets run --env ... -- "$(command -v tofu)" ...`).

## Các resource cần import

Với mỗi repo `<name>`, stack có các resource sau. Id import là tên repo trần cho tất cả.

| Địa chỉ (bên trong `module.repository["<name>"]`) | Id import |
|---|---|
| `github_repository.this` | `<name>` |
| `github_branch_default.this` | `<name>` |
| `github_actions_repository_permissions.this` | `<name>` |
| `github_workflow_repository_permissions.this` | `<name>` |
| `github_actions_repository_access_level.this[0]` (chỉ `ariadnev-feed`) | `ariadnev-feed` |

Hai ruleset chưa tồn tại. Chúng được tạo ở lần apply đầu tiên, từng repo một.

## Lệnh

```bash
stack=stacks/github
for name in ariadnev-feed ariadnev-feed-backend ariadnev-feed-frontend ariadnev-feed-infra; do
  for resource in github_repository.this github_branch_default.this \
    github_actions_repository_permissions.this github_workflow_repository_permissions.this; do
    tofu -chdir="$stack" import "module.repository[\"$name\"].$resource" "$name"
  done
done
tofu -chdir="$stack" import 'module.repository["ariadnev-feed"].github_actions_repository_access_level.this[0]' ariadnev-feed
```

`import` ghi state, nên hook của agent có thể hỏi. Điều đó là bình thường.

## Kiểm tra sau khi import

1. `tofu -chdir=stacks/github plan -out=changes.tfplan`
2. `tofu -chdir=stacks/github show -json changes.tfplan | bash tools/review-plan.sh`

Bước rà soát phải thoát mã 0. Thay đổi mong đợi sau import: nhánh mặc định chuyển từ `main` sang `develop`, cấu hình repo được chỉnh cho khớp module (tắt rebase merge, xoá nhánh đã merge), quyền Actions bắt buộc ghim SHA, và mỗi repo được tạo hai ruleset. Nếu plan muốn thay thế một repo hoặc đổi `visibility` hay `archived`, bước rà soát thoát mã 1: sửa cấu hình cho khớp repo thật, tuyệt đối không apply.

## Nếu import lỗi

- `Cannot import non-existent remote object`: kiểm tra tên repo và token có thấy repo đó không.
- Resource đã có trong state: chạy `tofu state list` và bỏ qua nó.
- Import nhầm: `tofu state rm '<address>'` chỉ gỡ khỏi state; GitHub không bị đụng tới.
