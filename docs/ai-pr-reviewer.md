# AIによるPRのレビュー

price-monitoringのPRをClaudeがレビューするCronJob（[manifests/ai-pr-reviewer](../manifests/ai-pr-reviewer)）の文書。5分おきに依頼を集め、あればレビューをPRに投稿する。GitHubにはGitHub Appとしてつなぐので、投稿者は `<Appの名前>[bot]` になる。

依頼は次の2つで、👀 のリアクションが付いていないものを拾う。拾うと先に 👀 を付けるので、失敗した依頼は自動ではやり直さない。もう一度コメントして頼む。

- `kuroweb` がPRに書いた、`@claude review` で始まるコメント（直近3日）
- Dependabotが作った、openで下書きでないPR

## 設定を変えるときの注意

- [review.sh](../manifests/ai-pr-reviewer/review.sh) で、Claudeに `Bash` やWebのツールを渡さず、`--disallowedTools` の `/proc` を外さない。`/proc` からは、GitHub Appの秘密鍵を含む環境変数を読める。秘密鍵をファイルでマウントしない。Claudeの `Read` で読めてしまう。Claudeが読むPRの中身には、外から来た文章（Dependabotが載せる更新履歴など）が入り、仕込まれた指示で鍵やソースが外へ出るおそれがある。`gh pr view` だけを許しても、`--jq` で環境変数を読め、`--repo` で外部のホストへ送れる
- `review.sh` のログに、ソース、差分、レビューの本文、`gh` や `claude` の成功した応答を出さない。出すのはエラー文だけにする。price-monitoringは非公開にする
- イメージのタグを変えるときは、先に手元のAVXのないCPU（qemuの `-cpu qemu64` など）で `claude --version` が動くことを確かめる。クラスタのVMのCPUにはAVXがなく、Claude Codeには、AVXがないと起動しない版がある
- イメージの `claude` は自分では更新されない。`--model` は版まで書いているので、新しいモデルを使うときは書き換える。イメージの版が古すぎて動かなければ、タグも上げる
- [cronjob.yaml](../manifests/ai-pr-reviewer/cronjob.yaml) の `activeDeadlineSeconds` を3600より延ばさない。Jobの最初に作るGitHubのトークンは1時間で切れる
- GitHub Appの権限は、ContentsのRead-only、Pull requestsとIssuesのRead and writeだけにし、price-monitoringだけにインストールする。Appの権限を変えたときは、インストール先での承認も要る
- Secret（`ai-pr-reviewer-secret`）のキーは次の3つ。どれが使えなくなっても通知はない
  - `GH_APP_CLIENT_ID` と `GH_APP_PRIVATE_KEY`: 期限はない。鍵を消したりAppを外したりすると、👀 も付かず、Jobが失敗し続ける
  - `CLAUDE_CODE_OAUTH_TOKEN`: 1年で切れる。切れると、👀 だけが付いてレビューが付かない
