---
source: README.md
source_sha256: af6cbfa6fd2dcad9b327a0d17747c2b05037670798d57dc179e086df28d4abca
---
# Infra AriadnevFeed

Cấu hình OpenTofu cho phía GitHub của AriadnevFeed. Nó giữ bốn repo sản phẩm (`ariadnev-feed`, `ariadnev-feed-backend`, `ariadnev-feed-frontend`, `ariadnev-feed-infra`) ở chế độ công khai (public), đặt `develop` làm nhánh mặc định, bảo vệ `main` và `develop` bằng ruleset, và giới hạn GitHub Actions ở các workflow ghim bằng SHA commit đầy đủ cùng token mặc định chỉ đọc.

## Những gì được quản lý

| Thiết lập | Giá trị |
|---|---|
| Chế độ hiển thị | `public`, khai báo tường minh cho mọi repo |
| Nhánh mặc định | `develop` |
| Kiểu merge | Bật squash và merge commit; tắt rebase; nhánh đã merge được xoá |
| Ruleset `develop` | Không push thẳng, không push ép, không xoá; bắt buộc pull request với số duyệt bằng 0; cho phép squash và merge commit |
| Ruleset `main` | Giống vậy, nhưng chỉ cho merge commit |
| Check bắt buộc | Check tên `required`, khi `enforce_checks` là `true` (ban đầu là `false`) |
| Actions | Mọi action và workflow dùng lại đều ghim bằng SHA đầy đủ; token mặc định chỉ đọc; repo workspace cho phép các repo khác của chủ dự án gọi workflow dùng chung |
| An toàn | `prevent_destroy` trên mọi repo, và `archive_on_destroy` để một lệnh destroy chỉ có thể lưu trữ repo |

Luật pull request không ngăn được một pull request tự sửa workflow CI của chính nó, vì một tài khoản sở hữu mọi repo và không cần duyệt. Job `policy` dùng chung, hook của agent và cổng tuân thủ của workspace bù vào chỗ hở đó.

## Điều kiện cần

- OpenTofu đúng phiên bản trong `.opentofu-version` (`brew install opentofu`).
- `jq`, `shellcheck`, `lefthook`, `gitleaks` cho các check và hook.
- Chỉ khi plan hoặc apply: bốn thông tin xác thực bên dưới, một bucket R2 cho state, và sự đồng ý của chủ dự án. Xem [khởi tạo backend state](../runbooks/bootstrap-state.md).

| Biến môi trường | Chứa |
|---|---|
| `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY` | Token R2 giới hạn ở bucket state |
| `TF_VAR_state_passphrase` | Mật khẩu mã hoá file state và plan |
| `GITHUB_TOKEN` | Token cho provider GitHub |
| `TF_VAR_state_bucket`, `TF_VAR_state_endpoint` | Tên bucket R2 và endpoint S3 (không bí mật) |

## Lệnh hằng ngày

Các check offline, đúng những check CI chạy (không cần thông tin xác thực):

```bash
tofu fmt -check -recursive
tofu -chdir=stacks/github init -backend=false -input=false -lockfile=readonly
tofu -chdir=stacks/github validate
tofu -chdir=stacks/github test
bash tools/tests/review-plan.test.sh
```

Plan và rà soát trước mọi lần apply (thông tin xác thực nằm trong môi trường):

```bash
tofu -chdir=stacks/github init
tofu -chdir=stacks/github plan -out=changes.tfplan
tofu -chdir=stacks/github show -json changes.tfplan | bash tools/review-plan.sh
```

Đọc các thuộc tính thay đổi và lý do từ chối trước khi xin duyệt. [Hướng dẫn áp thay đổi](../runbooks/apply-changes.md) liệt kê các thay đổi mà script từ chối. Giữ file plan đã mã hoá trong thư mục repo, nơi Git bỏ qua `*.tfplan`.

## Runbook

- [Khởi tạo backend state](../runbooks/bootstrap-state.md)
- [Import các repo đang có](../runbooks/import-repositories.md)
- [Áp thay đổi](../runbooks/apply-changes.md)
- [Hoàn tác](../runbooks/rollback.md)
- [Xoay mật khẩu state](../runbooks/rotate-state-passphrase.md)

## Đóng góp

Đọc `AGENTS.md` trước. Làm trên nhánh `feature/*` hoặc `chore/*` cắt từ `develop`, dùng Conventional Commits, rồi mở pull request; CI phải xanh, gồm cả job `required`.
