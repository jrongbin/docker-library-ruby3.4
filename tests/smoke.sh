#!/bin/sh
set -eu

package_manager="${1:-}"

if [ "$(ruby -e 'print RUBY_VERSION.split(".").first(2).join(".")')" != "3.4" ]; then
    echo "Expected Ruby 3.4" >&2
    exit 1
fi

if [ "$(node -p 'process.versions.node.split(".")[0]')" != "22" ]; then
    echo "Expected Node.js 22" >&2
    exit 1
fi

npm --version
openresty -t
yq --version
rg --version
fd --version
jq --version

case "${package_manager}" in
    yarn)
        yarn --version
        ;;
    pnpm)
        pnpm --version
        ;;
    *)
        echo "Expected package manager to be 'yarn' or 'pnpm'" >&2
        exit 1
        ;;
esac

for service in sshd cron openresty; do
    attempt=0
    while ! s6-svstat "/run/service/${service}" 2>/dev/null | grep -q '^up'; do
        attempt=$((attempt + 1))
        if [ "${attempt}" -ge 30 ]; then
            echo "s6 service did not become ready: ${service}" >&2
            s6-svstat "/run/service/${service}" 2>/dev/null || true
            exit 1
        fi
        sleep 1
    done
done

echo "Smoke test passed with ${package_manager}."
