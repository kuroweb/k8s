# 👀 の付いていないレビューの依頼を集め、Claude のレビューを PR に投稿する
# REPO は非公開になるため、ソース、差分、レビューの本文はログに出さない
set -euo pipefail

SCHEMA='{"type":"object","required":["body","comments"],"additionalProperties":false,"properties":{
  "body":{"type":"string","minLength":1},
  "comments":{"type":"array","items":{"type":"object","required":["path","line","side","body"],"additionalProperties":false,"properties":{
    "path":{"type":"string"},"line":{"type":"integer"},"side":{"const":"RIGHT"},
    "start_line":{"type":"integer"},"start_side":{"const":"RIGHT"},"body":{"type":"string"}}}}}}'

cd "$(mktemp -d)"

# GitHub App の秘密鍵で署名し、installation のトークンに替える
b64url() { openssl base64 -A | tr '+/' '-_' | tr -d '='; }
now=$(date +%s)
jwt=$(printf '{"alg":"RS256","typ":"JWT"}' | b64url)
jwt=$jwt.$(printf '{"iat":%d,"exp":%d,"iss":"%s"}' $((now - 60)) $((now + 540)) "$GH_APP_CLIENT_ID" | b64url)
jwt=$jwt.$(printf '%s' "$jwt" | openssl dgst -sha256 -sign <(printf '%s\n' "$GH_APP_PRIVATE_KEY") | b64url)
unset GH_APP_PRIVATE_KEY
app_api() { GH_TOKEN=$jwt gh api -H "Authorization: Bearer $jwt" "$@"; }
token_url=$(app_api "repos/$REPO/installation" --jq .access_tokens_url)
GH_TOKEN=$(app_api -X POST "$token_url" --jq .token)
export GH_TOKEN

# 「PR番号 👀 を付ける先」の形で集める
since=$(jq -nr 'now - 3 * 86400 | todate')
gh api --paginate "repos/$REPO/issues/comments?per_page=100&since=$since" --jq '.[]
  | select(.user.login == "kuroweb" and (.body | startswith("@claude review")) and (.html_url | contains("/pull/")) and .reactions.eyes == 0)
  | "\(.issue_url | split("/") | last) issues/comments/\(.id)"' > queue
gh api --paginate "repos/$REPO/issues?per_page=100&state=open&creator=dependabot%5Bbot%5D" --jq '.[]
  | select(.pull_request and (.draft | not) and .reactions.eyes == 0)
  | "\(.number) issues/\(.number)"' >> queue
echo "依頼: $(wc -l < queue) 件"
[ -s queue ] || exit 0

gh skill install kuroweb/ai-manifest skills/gh-pr-review-ci --agent claude-code --scope user > /dev/null
gh skill install kuroweb/ai-manifest skills/code-reviewing --agent claude-code --scope user > /dev/null
gh auth setup-git
gh repo clone "$REPO" repo -- --quiet --depth 1
cd repo

for pr in $(cut -d' ' -f1 ../queue | sort -un); do
  # 失敗する依頼を5分おきにやり直さないよう、先に印を付ける
  echo "PR #$pr: 👀 を付ける"
  for target in $(grep "^$pr " ../queue | cut -d' ' -f2); do
    gh api "repos/$REPO/$target/reactions" -f content=eyes --silent
  done

  echo "PR #$pr: ソースを取得する"
  git fetch --quiet --depth 1 origin "refs/pull/$pr/head"
  git checkout --quiet --force --detach FETCH_HEAD

  # PR の中身に仕込まれた指示で鍵やソースが外へ出ないよう、Claude にはファイルを読むツールだけを渡す
  # gh での取得と投稿はこのスクリプトがし、/proc にある環境変数も読ませない
  # イメージの Claude Code では opus が1つ前の版を指すため、モデルは版まで書く
  echo "PR #$pr: レビューする"
  gh pr view "$pr" --json number,url,title,body,state,isDraft,headRefName,baseRefName > ../pr.json
  gh pr diff "$pr" > ../pr.diff
  timeout 10m env -u GH_TOKEN claude -p "gh-pr-review-ci --pr $pr
先に AGENTS.md を読む。gh は使えない。Step 1 の repo は $REPO、Step 2 の結果は $(realpath ../pr.json)、Step 3 の diff は $(realpath ../pr.diff) にある。Step 6 と Step 7 では投稿しない。Step 6 の型の本文を body に、Step 7 の条件を満たす指摘を comments に入れて返す。範囲の指摘は start_line と line、1行の指摘は line だけを使う。" \
    --model claude-opus-5-6 --setting-sources user --strict-mcp-config --permission-mode dontAsk \
    --tools "Read,Grep,Glob,Skill" \
    --allowedTools "Read,Grep,Glob,Skill(gh-pr-review-ci),Skill(code-reviewing)" \
    --disallowedTools "Read(//proc/**)" \
    --output-format json --json-schema "$SCHEMA" < /dev/null > ../result.json || {
    echo "claude が終了コード $?（124 は10分の時間切れ）で失敗: $(jq -r 'select(.is_error) | .result // .subtype' ../result.json)"
    exit 1
  }

  echo "PR #$pr: 投稿する"
  jq '(.structured_output // error("structured_output がない")) + {event: "COMMENT"}' ../result.json > ../review.json
  # 行の指定が1つでも diff から外れると API は全体を断るので、そのときは本文だけを投稿する
  gh api "repos/$REPO/pulls/$pr/reviews" --input ../review.json --silent || {
    echo "PR #$pr: 本文だけを投稿し直す"
    jq 'del(.comments)' ../review.json | gh api "repos/$REPO/pulls/$pr/reviews" --input - --silent
  }
done
echo "完了"
