# AIによるPRのレビュー

price-monitoringのPRをClaudeがレビューするCronJob（[manifests/ai-pr-reviewer](../manifests/ai-pr-reviewer)）の文書。5分おきに依頼を集め、あればレビューをPRに投稿する。

依頼は次の2つで、👀 のリアクションが付いていないものを拾う。拾うと先に 👀 を付けるので、失敗した依頼は自動ではやり直さない。もう一度コメントして頼む。

- `kuroweb` がPRに書いた、`@claude review` で始まるコメント（直近3日）
- Dependabotが作った、openで下書きでないPR

## 設定を変えるときの注意

- [review.sh](../manifests/ai-pr-reviewer/review.sh) で、Claudeに `Bash` やWebのツールを渡さず、`--disallowedTools` の `/proc` を外さない。Claudeが読むPRの中身には、外から来た文章（Dependabotが載せる更新履歴など）が入り、仕込まれた指示で鍵やソースが外へ出るおそれがある。`gh pr view` だけを許しても、`--jq` で環境変数を読め、`--repo` で外部のホストへ送れる
- `review.sh` のログに、ソース、差分、レビューの本文、`gh` や `claude` の成功した応答を出さない。出すのはエラー文だけにする。price-monitoringは非公開にする
- イメージのタグを変えるときは、先に手元のAVXのないCPU（qemuの `-cpu qemu64` など）で `claude --version` が動くことを確かめる。クラスタのVMのCPUにはAVXがなく、Claude Codeには、AVXがないと起動しない版がある
- イメージの `claude` は自分では更新されない。`--model` は版まで書いているので、新しいモデルを使うときは書き換える。イメージの版が古すぎて動かなければ、タグも上げる
- Secret（`ai-pr-reviewer-secret`）の2つの鍵には期限がある。切れると、レビューが付かなくなる。通知はない。`GH_TOKEN` はfine-grainedのトークンで、対象をprice-monitoringだけにし、ContentsのRead-only、Pull requestsとIssuesのRead and writeを付ける
