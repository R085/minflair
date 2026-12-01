// Unit tests for config/quickshell/Core/Utils/runtime_dir.js (Minflair's sockets folder) and its
// twin in config/hypr/keybinds.lua. Run: node --test tests/toile/
import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { loadQmlJs } from "./load_qmljs.mjs";

const root = join(dirname(fileURLToPath(import.meta.url)), "..", "..");
const R = loadQmlJs(join(root, "config/quickshell/Core/Utils/runtime_dir.js"));

test("unset_or_bad_is_tmp", () => {
    for (const v of [undefined, null, "", 3, "relative", "/", "/tmp/", "/tmp//x", "/tmp/./x", "/tmp/../x", "/tmp/a b",
                     "/tmp/x';rm -rf ~", "/tmp/é", "/" + "a".repeat(64)])
        assert.equal(R.dir(v), "/tmp", String(v));
});

test("a_plain_absolute_dir_is_kept", () => {
    for (const v of ["/tmp/toile-e2e-abc/run", "/run/user/1000/minflair", "/a", "/tmp/a..b/.c", "/" + "a".repeat(63)])
        assert.equal(R.dir(v), v);
});

test("socket_names", () => {
    assert.equal(R.socket(undefined, "switcher"), "/tmp/quickshell_switcher", "the default, as before");
    assert.equal(R.socket("/tmp/e2e/run", "lockScreen"), "/tmp/e2e/run/quickshell_lockScreen");
    assert.equal(R.socket("/tmp/e2e/run", "minflair_keybinds"), "/tmp/e2e/run/quickshell_minflair_keybinds");
    for (const bad of ["", "a/b", "a b", "../x", null])
        assert.equal(R.socket("/tmp/e2e/run", bad), "", String(bad));
});

// No hard-coded socket folder left in the shell, its scripts or Hyprland's binds: every one goes
// through runtime_dir.js (QML) or keybinds.lua's own runtime_dir.
test("no_hard_coded_socket_left", () => {
    const files = ["config/quickshell/Core/Windows/WidgetLoader.qml", "config/quickshell/Modules/Switcher/Switcher.qml",
                   "config/quickshell/Modules/LockScreen/Components/LockScreenIpcController.qml",
                   "config/quickshell/Modules/Dashboard/DashboardContent.qml",
                   "config/quickshell/Modules/PowerMenu/PowerMenuContent.qml", "config/hypr/keybinds.lua"];
    for (const f of files) {
        const code = readFileSync(join(root, f), "utf8").split("\n").filter((l) => !/^\s*(\/\/|--)/.test(l)).join("\n");
        assert.equal(/\/tmp\/quickshell_/.test(code), false, f);
    }
});
