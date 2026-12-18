#!/bin/bash
set -euo pipefail

echo "Waiting for GitLab..."
for ((i=1; i<=120; i++)); do
    if status=$(curl --noproxy '*' -sS --max-time 5 -o /dev/null -w '%{http_code}' \
      'http://127.0.0.1:9080/-/readiness?all=1' 2>&1) && [[ "$status" == 200 ]]; then
        gitlab-rails runner /opt/training/create-users.rb
        echo "Training environment ready."
        exit 0
    fi
    if ((i == 1 || i % 6 == 0)); then echo "Readiness $i/120: $status"; fi
    sleep 10
done
echo "GitLab readiness timeout" >&2
exit 1
