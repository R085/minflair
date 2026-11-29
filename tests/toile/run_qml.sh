#!/bin/sh
# Runs the QML tests of tests/toile/qml (components that import only QtQuick and relative .js, or
# the few qs.Core singletons stood in for by tests/toile/qml_stubs) with Qt 6's qmltestrunner, off
# screen. Propagates its exit code; skips (exit 0) when it is missing.
set -eu
here=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
runner=${QMLTESTRUNNER:-/usr/lib/qt6/bin/qmltestrunner}
if [ ! -x "$runner" ]; then
    echo "run_qml.sh : $runner introuvable, tests QML sautés" >&2
    exit 0
fi
exec "$runner" -platform offscreen -import "$here/qml_stubs" -input "$here/qml"
