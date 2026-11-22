---
source: docs/runbooks/apply-changes.md
source_sha256: e5518de085329082558c975a5f29207a69a2762b79401270c6f337b4f1552364
---
# Áp thay đổi

Mỗi lần `tofu apply` đổi cấu hình thật trên GitHub. Nó cần chủ dự án đồng ý trong phiên làm việc, sau khi chủ dự án đã đọc plan đã được rà soát. Hook của agent hỏi ở `tofu apply`; lời nhắc đó không thay cho sự đồng ý của chủ dự án. Mỗi lúc chỉ một người apply: object khoá bảo vệ state, nhưng không có gì điều phối hai người plan từ hai nhánh khác nhau.

## Quy tắc

- Apply từng repo một bằng `-target`, bắt đầu với `ariadnev-feed-infra`. Nếu ruleset của repo đầu tiên bị từ chối (ví dụ vì tài khoản chưa ở gói cưỡng chế ruleset trên repo private) thì việc dừng lại trước khi ba repo kia bị đụng tới.
- Apply file plan đã lưu, không bao giờ chạy `tofu apply` trần: chủ dự án đã đọc gì thì đúng cái đó được chạy.
- Lúc apply không dùng được `-target` cùng với file plan đã lưu, nên đưa target cho `plan` rồi apply file.
- Không apply plan mà `tools/review-plan.sh` từ chối.
- Giữ `enforce_checks` là `false` cho tới khi check tên `required` đã chạy một lần ở mọi repo. Việc đổi sang `true` là một pull request vào repo này, theo sau là một lần apply đã được rà soát.

## Các bước cho một repo `<name>`

1. Plan riêng repo đó và lưu file plan đã mã hoá. File plan bị git bỏ qua; không bao giờ chép vào repo hay vào báo cáo.

   ```bash
   tofu -chdir=stacks/github plan -target='module.repository["<name>"]' -out="<name>.tfplan"
   ```

2. Rà soát. Script thoát mã khác 0 nếu có xoá, thay thế, tạo repo hoặc đổi `visibility` hay `archived`, còn lại thì in các thay đổi tại chỗ:

   ```bash
   tofu -chdir=stacks/github show -json "<name>.tfplan" | bash tools/review-plan.sh
   ```

3. Đưa cho chủ dự án repo đích, đầu ra của script và danh sách thay đổi tại chỗ. Chờ chủ dự án đồng ý cho đúng repo này.
4. Apply file:

   ```bash
   tofu -chdir=stacks/github apply "<name>.tfplan"
   ```

5. Kiểm tra điều GitHub báo lại:

   ```bash
   gh repo view bavanchun/<name> --json defaultBranchRef,visibility
   gh api repos/bavanchun/<name>/rulesets --jq '.[].name'
   gh api repos/bavanchun/<name>/rules/branches/develop --jq '.[].type'
   ```

   Nhánh mặc định là `develop`, chế độ hiển thị là `PRIVATE`, cả hai ruleset đều được liệt kê, và các luật trên `develop` có `non_fast_forward` và `deletion`.
6. Plan lại cùng target: phải báo không có thay đổi.
7. Nếu lần apply dừng giữa chừng, làm theo runbook hoàn tác cho repo đó trước khi sang repo kế.

## Sau repo cuối cùng

Chạy plan cho toàn stack. Nó phải báo không có thay đổi. Xoá các file plan:

```bash
tofu -chdir=stacks/github plan -detailed-exitcode
rm -f stacks/github/*.tfplan
```

Mã thoát 0 nghĩa là không có thay đổi; 2 nghĩa là còn thay đổi cần rà soát.
