// Unit tests for config/quickshell/Core/Utils/runtime_dir.js (Minflair's sockets folder) and its
// twin in config/hypr/keybinds.lua. Run: node --test tests/toile/
import { test } from "node:test";
import assert from "node:assert/strict";
import { readdirSync, readFileSync } from "node:fs";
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

// No hard-coded socket folder left anywhere in config/ (the shell, its scripts, Hyprland's binds),
// comments aside: every socket goes through runtime_dir.js (QML) or keybinds.lua's runtimeDir.
test("no_hard_coded_socket_left", () => {
    const comment = /^\s*(\/\/|--|#|\*)/;
    const offenders = [];
    const walk = (dir) => {
        for (const e of readdirSync(dir, { withFileTypes: true })) {
            const p = join(dir, e.name);
            if (e.isDirectory())
                walk(p);
            else if (/\.(qml|js|mjs|lua|sh|py|conf)$/.test(e.name))
                readFileSync(p, "utf8").split("\n").forEach((l, i) => {
                    if (!comment.test(l) && /\/tmp\/quickshell_/.test(l))
                        offenders.push(`${p}:${i + 1}`);
                });
        }
    };
    walk(join(root, "config"));
    assert.deepEqual(offenders, []);
});
