---
source: AGENTS.md
source_sha256: 46c059597f59eb878e3392b58de6376e6d4b4ed19a48a9286c251b138982d181
---
# Infra AriadnevFeed

Hạ tầng dưới dạng code cho AriadnevFeed, một feed công khai song ngữ Việt/Anh dành cho dev. Repo này (`bavanchun/ariadnev-feed-infra`) chứa cấu hình OpenTofu quản lý bốn repo GitHub của sản phẩm: cấu hình repo, ruleset nhánh `main` và `develop`, và quyền của Actions. State nằm trong một bucket Cloudflare R2 do chủ dự án tạo. AI agent viết code; chủ dự án review và đồng ý từng lần apply.

## Bản đồ repo

| Đường dẫn | Là gì |
|---|---|
| `AGENTS.md`, `CLAUDE.md` | Hướng dẫn cho agent (file này; `CLAUDE.md` import nó) |
| `README.md` | Cài đặt và các lệnh hằng ngày |
| `.opentofu-version` | Phiên bản OpenTofu được ghim |
| `modules/github-repository/` | Cấu hình và ruleset cho một repo |
| `stacks/github/` | Gọi module một lần cho mỗi repo; backend R2; state và plan được mã hoá |
| `stacks/github/settings.auto.tfvars` | Tham số không bí mật, có commit; chứa `enforce_checks` |
| `tools/review-plan.sh` | Từ chối plan xoá bất cứ thứ gì, tạo repo, hoặc đổi chế độ hiển thị hay trạng thái lưu trữ |
| `docs/runbooks/` | Khởi tạo, import, áp thay đổi, hoàn tác, xoay mật khẩu |
| `docs/vi/` | Bản dịch tiếng Việt của mọi thứ dưới `docs/` và của `README.md`, `AGENTS.md` (`docs/vi/_root/`) |
| `.policy/` | Gói policy dùng chung. Do `policy/sync.sh` ở repo workspace sinh ra; không bao giờ sửa tay |

## Đọc trước khi đổi bất cứ thứ gì

1. File này.
2. `.policy/core.md` (mười sáu luật lõi).
3. Các luật theo chủ đề mà việc của bạn chạm tới. Chúng nằm ở repo workspace, thư mục `docs/rules/`; với repo này thì liên quan là `git-workflow.md`, `security.md` và `dependencies-and-licences.md`.
4. Runbook của thao tác bạn sắp chạy.

## Những luật quan trọng nhất ở đây

- Không chạy `tofu apply` hay `tofu destroy` khi chủ dự án chưa đồng ý trong phiên làm việc, và chỉ sau khi chủ dự án đã đọc plan đã được rà soát. Hook của agent sẽ hỏi ở cả hai lệnh.
- Không tạo, xoá, lưu trữ hay đổi chế độ hiển thị của repo. Plan làm vậy sẽ bị `tools/review-plan.sh` từ chối; đừng apply.
- Thông tin xác thực chỉ là tên biến môi trường: `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY` (token R2 cho bucket state), `TF_VAR_state_passphrase` và `GITHUB_TOKEN`. Đọc chúng từ vault vào đúng một lệnh cần dùng. Không in ra, không ghi vào file, không dán vào tài liệu.
- Giữ nguyên `enforce_checks` trừ khi chủ dự án yêu cầu đổi; thay đổi đó đi qua một pull request và một lần apply đã được rà soát.
- Ghim phiên bản chính xác: OpenTofu trong `.opentofu-version` và `required_version`, provider trong `versions.tf` và `.terraform.lock.hcl`, action ghim bằng SHA commit đầy đủ.
- Không dùng Terraform: giấy phép của nó không được phép (CORE-01).
- Không sửa `.policy/`, workflow đã có hay cấu hình ruleset khi chưa có đồng ý của chủ dự án (CORE-15, CORE-16).

## Trước khi kết thúc

```bash
tofu fmt -check -recursive
tofu -chdir=stacks/github init -backend=false -input=false -lockfile=readonly
tofu -chdir=stacks/github validate
tofu -chdir=stacks/github test
bash tools/tests/review-plan.test.sh
bash .policy/check-docs-parity.sh .
bash .policy/hooks/check-ci-contract.sh .github/workflows/ci.yml opentofu
lefthook run pre-commit
```

Mọi tài liệu tiếng Anh dưới `docs/`, cùng `README.md` và `AGENTS.md`, cần có bản dịch tiếng Việt còn mới (CORE-07).

## Skill

| Việc | Skill |
|---|---|
| Tài liệu OpenTofu và provider, trước khi viết hay ghim bất cứ thứ gì | `ak-docs-seeker` |
| Hạ tầng và CI | `ak-devops` |
| Cấu hình repo GitHub và Actions | `ak-github` |
| Đọc thông tin xác thực | `ak-vault` |
| Review bảo mật | `ak-security` |
| Lỗi chưa rõ nguyên nhân | `ak-debug`, sau đó `ak-fix` |
| Commit và pull request | `ak-git` |

## Khi bị chặn

Dừng lại và báo: bạn đã thử gì, cái gì hỏng, bạn cần gì. Không lách luật, không lách thông tin xác thực còn thiếu hay một check đã đỏ (AGENT-03). Cải tiến ngoài phạm vi việc của bạn thì báo dưới dạng gợi ý (AGENT-04).
