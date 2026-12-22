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
    pnpm)
        pnpm --version
        ;;
    *)
        echo "Expected package manager to be 'pnpm'" >&2
        exit 1
        ;;
esac

for host_key in /etc/ssh/ssh_host_*; do
    if [ -e "${host_key}" ]; then
        echo "SSH host key must not be included in the image: ${host_key}" >&2
        exit 1
    fi
done

# The image has no host keys, so sshd can only start after the test container gets its own.
ssh-keygen -A
/usr/sbin/sshd -t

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
