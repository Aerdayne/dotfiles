#!/bin/sh
set -eu

usage() {
  echo 'usage: pr-feedback.sh threads <pr> | reply <thread-id> <body-file> | resolve <thread-id>... | wait <pr> [minutes]' >&2
  exit 2
}

[ "$#" -ge 2 ] || usage
command=$1
shift

case $command in
threads)
  gh api graphql --paginate -F owner='{owner}' -F name='{repo}' -F number="$1" -f query='
query($owner: String!, $name: String!, $number: Int!, $endCursor: String) {
  repository(owner: $owner, name: $name) {
    pullRequest(number: $number) {
      reviewThreads(first: 100, after: $endCursor) {
        pageInfo { hasNextPage endCursor }
        nodes {
          id isResolved isOutdated path line
          opening: comments(first: 1) { totalCount nodes { author { login } url body } }
          latest: comments(last: 1) { nodes { author { login } } }
        }
      }
    }
  }
}' --jq '.data.repository.pullRequest.reviewThreads.nodes[] | select(.isResolved | not)
  | {id, path, line, outdated: .isOutdated, comments: .opening.totalCount,
     author: .opening.nodes[0].author.login, lastAuthor: .latest.nodes[0].author.login,
     url: .opening.nodes[0].url, body: .opening.nodes[0].body}'
  ;;
reply)
  [ "$#" -eq 2 ] || usage
  gh api graphql -F thread="$1" -F body=@"$2" -f query='
mutation($thread: ID!, $body: String!) {
  addPullRequestReviewThreadReply(input: {pullRequestReviewThreadId: $thread, body: $body}) { comment { url } }
}' --jq '.data.addPullRequestReviewThreadReply.comment.url'
  ;;
resolve)
  for thread in "$@"; do
    gh api graphql -F thread="$thread" -f query='
mutation($thread: ID!) {
  resolveReviewThread(input: {threadId: $thread}) { thread { id isResolved } }
}' --jq '.data.resolveReviewThread.thread | "\(.id) resolved=\(.isResolved)"'
  done
  ;;
wait)
  tries=$((${2:-30} * 2))
  errors=$(mktemp)
  trap 'rm -f "$errors"' EXIT
  while :; do
    status=0
    state=$(gh pr checks "$1" --json bucket --jq 'if length == 0 then "pending"
      elif any(.[]; .bucket == "fail" or .bucket == "cancel") then "failed"
      elif any(.[]; .bucket == "pending") then "pending" else "passed" end' 2>"$errors") || status=$?
    if [ "$status" -eq 8 ] || grep -q 'no checks reported' "$errors"; then
      state=pending
    elif [ "$status" -ne 0 ]; then
      cat "$errors" >&2
      exit 1
    fi
    case $state in failed | passed) break ;; esac
    tries=$((tries - 1))
    [ "$tries" -gt 0 ] || { state=timeout; break; }
    sleep 30
  done
  echo "$state head=$(gh pr view "$1" --json headRefOid --jq .headRefOid)"
  gh pr checks "$1" --json name,bucket,link --jq '.[] | "\(.bucket) \(.name) \(.link)"' || true
  ;;
*)
  usage
  ;;
esac
