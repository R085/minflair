"""No QML method of Minflair is named after a property of the JavaScript global object.

QML refuses such a method when it compiles the file ("Illegal method name": `function escape()`,
`eval`, `print`, `isNaN`, `parseInt`...), and the file does not load: a method of
DashboardContent.qml named `escape` kept the whole shell from starting, while the offscreen tests,
which never load that file (it needs Quickshell), passed.

The names are every `function NAME(` of config/quickshell's QML files (methods, and functions inside
them: a local function named after a global is refused here too, it would shadow it). Which names
QML refuses is asked to QML itself: qmltestrunner compiles one object per name (skipped when
qmltestrunner is missing). The test also checks that `escape` is refused, so it cannot pass by
checking nothing."""

import os
import re
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

CONFIG = Path(__file__).resolve().parents[1] / "config" / "quickshell"
RUNNER = os.environ.get("QMLTESTRUNNER", "/usr/lib/qt6/bin/qmltestrunner")

TEST_QML = """import QtQuick
import QtTest

TestCase {
    name: "MethodNames"

    function test_names() {
        let names = %s;
        let refused = [];
        for (let n of names) {
            try {
                let o = Qt.createQmlObject("import QtQml; QtObject { function " + n + "() {} }", this, "names");
                o.destroy();
            } catch (e) {
                refused.push(n + ": " + String(e.message || e).replace(/\\n/g, " "));
            }
        }
        console.log("REFUSED " + JSON.stringify(refused));
    }
}
"""


def method_names():
    names = {}
    for path in sorted(CONFIG.rglob("*.qml")):
        for i, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
            m = re.match(r"\s*function\s+([A-Za-z_$][\w$]*)\s*\(", line)
            if m:
                names.setdefault(m.group(1), f"{path.relative_to(CONFIG)}:{i}")
    return names


def refused_by_qml(names):
    with tempfile.TemporaryDirectory() as tmp:
        test = Path(tmp) / "tst_names.qml"
        test.write_text(TEST_QML % repr(sorted(names)).replace("'", '"'))
        env = dict(os.environ, QT_QPA_PLATFORM="offscreen")
        r = subprocess.run([RUNNER, "-platform", "offscreen", "-input", str(test)], capture_output=True, text=True,
                           env=env, timeout=120)
    out = r.stdout + r.stderr
    m = re.search(r"REFUSED (\[.*\])", out)
    if m is None:
        raise AssertionError(f"qmltestrunner gave no answer:\n{out}")
    import json
    return json.loads(m.group(1))


@unittest.skipUnless(shutil.which(RUNNER) or os.access(RUNNER, os.X_OK), "qmltestrunner not found")
class QmlMethodNameTests(unittest.TestCase):
    def test_qml_refuses_methods_named_after_js_globals(self):
        refused = refused_by_qml(["escape", "print", "eval", "escapePressed", "close"])
        self.assertEqual(sorted(r.split(":")[0] for r in refused), ["escape", "eval", "print"], refused)
        self.assertIn("Illegal method name", refused[0])

    def test_no_minflair_method_is_refused(self):
        names = method_names()
        self.assertGreater(len(names), 100)
        refused = refused_by_qml(names)
        where = [f"{r.split(':')[0]} ({names[r.split(':')[0]]})" for r in refused]
        self.assertEqual(where, [], "QML methods named after a JavaScript global: the file would not load")


if __name__ == "__main__":
    unittest.main()
