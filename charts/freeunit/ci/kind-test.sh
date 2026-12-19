#!/bin/sh
#
# Install the chart into the current cluster and check what the read-only
# recipe promises (pkg/docker/README.md, "Read-only root file system"):
#
#   - the pod serves through its Service (helm test);
#   - unitd runs as 999 and cannot write to / or to /var/lib/unit;
#   - the stored configuration loaded, with no [alert] in the log;
#   - a body larger than body_buffer_size is served (/var/tmp is writable);
#   - a change through the control API answers 500: it cannot be stored.
#
# The helm options pick the checks that apply (FreeUnit 1.38 and later):
#   unitd.configMode=file  the API is GET-only: a PUT answers 405, not 500;
#   unitd.control=none     there is no control socket: its absence is checked
#                          and the API checks are skipped;
#   unitd.pid=none         no pid file is written.
#
# Usage:
#   ci/kind-test.sh RELEASE [EXPECT [helm install options...]]
#
# EXPECT is a string the body of GET / must contain; empty skips the check.
# Needs helm and kubectl pointed at a disposable cluster (kind in CI).

set -eu

die() { echo "kind-test.sh: $*" >&2; exit 1; }

[ $# -ge 1 ] || die "usage: $0 RELEASE [EXPECT [helm options...]]"
REL=$1
shift
EXPECT=
if [ $# -ge 1 ]; then
    EXPECT=$1
    shift
fi

CHART=$(cd "$(dirname "$0")/.." && pwd)

helm install "$REL" "$CHART" --wait --timeout 5m "$@"
helm test "$REL" --logs

# The completed helm test pod carries the same labels.
POD=$(kubectl get pod -l "app.kubernetes.io/instance=$REL" \
          --field-selector=status.phase=Running \
          -o jsonpath='{.items[0].metadata.name}')
[ -n "$POD" ] || die "$REL: no pod"

# What the helm options ask for.
FILE=0 NOCTL=0 NOPID=0
for opt in "$@"; do
    case $opt in
        unitd.configMode=file) FILE=1 ;;
        unitd.control=none) NOCTL=1 ;;
        unitd.pid=none) NOPID=1 ;;
    esac
done

x() { kubectl exec "$POD" -c unit -- "$@"; }

uid=$(x id -u)
[ "$uid" = 999 ] || die "$REL: unitd runs as uid $uid, not 999"

# With --config the chart mounts an empty, writable /var/lib/unit and unitd
# does not use it: check that it stays empty instead of read-only.
ro="/probe /var/lib/unit/probe"
[ $FILE = 1 ] && ro=/probe
for f in $ro; do
    if out=$(x touch "$f" 2>&1); then
        die "$REL: $f is writable"
    fi
    case $out in
        *"Read-only file system"*) ;;
        *) die "$REL: touch $f failed for another reason: $out" ;;
    esac
done
echo "$REL: / and /var/lib/unit are read-only, unitd runs as $uid"
if [ $FILE = 1 ]; then
    left=$(x ls -A /var/lib/unit)
    [ -z "$left" ] || die "$REL: --config mode wrote to /var/lib/unit: $left"
    echo "$REL: /var/lib/unit is unused, as documented"
fi

if kubectl logs "$POD" -c unit | grep -F '[alert]'; then
    die "$REL: [alert] in the log"
fi
echo "$REL: no [alert] in the log"

sock=/var/run/control.unit.sock
if [ $NOCTL = 1 ]; then
    if x test -e "$sock"; then
        die "$REL: $sock exists with unitd.control=none"
    fi
    echo "$REL: no control socket, as asked"
else
    x curl -fsS --unix-socket "$sock" http://localhost/config/listeners \
        | grep -q '8080' || die "$REL: the control API does not show the listener"
fi

if [ $NOPID = 1 ]; then
    if x test -e /var/run/unit.pid; then
        die "$REL: /var/run/unit.pid exists with unitd.pid=none"
    fi
    echo "$REL: no pid file, as asked"
fi

if [ -n "$EXPECT" ]; then
    body=$(x curl -fsS http://127.0.0.1:8080/)
    case $body in
        *"$EXPECT"*) echo "$REL: GET / answered: $body" ;;
        *) die "$REL: GET / answered '$body', expected '$EXPECT'" ;;
    esac
fi

# 64 KiB is over the 16 KiB default body_buffer_size: the router writes
# the body to --tmpdir, which is the /var/tmp emptyDir.
code=$(x sh -c 'head -c 65536 /dev/zero | curl -s -o /dev/null \
                    -w "%{http_code}" --data-binary @- http://127.0.0.1:8080/')
[ "$code" = 200 ] || die "$REL: a 64 KiB body got $code"
echo "$REL: a 64 KiB request body was served"

if [ $NOCTL = 0 ]; then
    # /config/settings does not exist in the chart's configuration, so the
    # PUT goes to it as a whole: a PUT below a missing object answers 404.
    # With --config the API is GET-only and answers 405 before that.
    want=500
    [ $FILE = 1 ] && want=405
    code=$(x curl -s -o /dev/null -w '%{http_code}' -X PUT \
               -d '{"http":{"idle_timeout":60}}' \
               --unix-socket "$sock" http://localhost/config/settings)
    [ "$code" = $want ] || die "$REL: a PUT to the read-only state got $code, not $want"
    echo "$REL: a PUT through the control API answers $want, as documented"
fi

echo "$REL: ok"
