---
source: docs/runbooks/rollback.md
source_sha256: 3500e2d18daeea2ca7e2bc793f1231fa439d709a00d45eca72debd812d01cad1
---
# Hoàn tác

Dùng khi một lần apply dừng giữa chừng, hoặc khi một ruleset chặn việc bắt buộc phải làm tiếp. Hoàn tác cũng là một lần apply: nó cần chủ dự án đồng ý sau khi chủ dự án đã đọc plan. Hoàn tác không bao giờ xoá, lưu trữ hay ẩn một repo.

## Thứ tự

Với một repo, hoàn tác theo thứ tự này để không còn gì chặn bước kế tiếp:

1. Gỡ các ruleset, để push và merge lại làm được.
2. Trả lại nhánh mặc định.
3. Đưa state về khớp với GitHub và với cấu hình.

## 1. Gỡ các ruleset

`tools/review-plan.sh` từ chối mọi thao tác xoá theo thiết kế, nên plan này được đọc bằng tay. Việc xoá duy nhất được phép ở đây là hai resource ruleset của một repo.

```bash
tofu -chdir=stacks/github plan -destroy \
  -target='module.repository["<name>"].github_repository_ruleset.develop' \
  -target='module.repository["<name>"].github_repository_ruleset.main' \
  -out="<name>-rollback.tfplan"
tofu -chdir=stacks/github show "<name>-rollback.tfplan"
```

Đưa plan cho chủ dự án. Nó phải liệt kê đúng hai thao tác xoá đó và không gì khác. Sau khi chủ dự án đồng ý, apply file và kiểm tra `gh api repos/bavanchun/<name>/rulesets` trả về danh sách rỗng.

Nếu một ruleset chặn một bản sửa mà gỡ hẳn thì quá tay, trong trường hợp khẩn cấp đặt `enforcement` của ruleset thành `disabled` ngay trên trang cài đặt GitHub, rồi khôi phục cấu hình bằng một pull request. Ghi lại rằng bạn đã làm vậy.

## 2. Trả lại nhánh mặc định

Đặt `default_branch = "main"` cho repo đó trong `stacks/github/main.tf` qua một pull request, rồi apply như một thay đổi tại chỗ theo runbook áp thay đổi. Đừng dùng `gh repo edit` cho việc này: nó sẽ để state và cấu hình bất đồng với nhau.

## 3. Đối chiếu lại

- Plan lại repo. Quyết định cấu hình hay GitHub là bên đúng, và sửa cấu hình qua pull request cho tới khi plan không còn thay đổi.
- Nếu chính state bị hỏng, chỉ gỡ các địa chỉ hỏng bằng `tofu state rm '<address>'` rồi import lại như trong runbook import. `state rm` không bao giờ đụng tới GitHub.
- Nếu mất state, import lại cả bốn repo rồi plan. Việc đó không cần đổi gì trên GitHub.

## Không bao giờ làm

- `tofu destroy` mà không có `-target`.
- Xoá repo hoặc đổi chế độ hiển thị của nó để sửa một vấn đề của ruleset.
- Sửa tay object state trong bucket.
