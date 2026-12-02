// Unit tests for config/quickshell/Core/Utils/toile_proto.js, the pure half of ToileService.
// Run: node --test tests/toile/
import { test } from "node:test";
import assert from "node:assert/strict";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { loadQmlJs } from "./load_qmljs.mjs";

const root = join(dirname(fileURLToPath(import.meta.url)), "..", "..");
const P = loadQmlJs(join(root, "config/quickshell/Core/Utils/toile_proto.js"));

// Objects made inside the vm context have another Object.prototype: compare plain copies.
const plain = (v) => (v === null || v === undefined ? v : JSON.parse(JSON.stringify(v)));
const same = (actual, expected, msg) => assert.deepStrictEqual(plain(actual), expected, msg);

test("ready_maximized_overview_events", () => {
    same(P.parseEvent("ready,1"), { kind: "ready", on: true });
    same(P.parseEvent("ready,0"), { kind: "ready", on: false });
    same(P.parseEvent("maximized,1"), { kind: "maximized", on: true });
    same(P.parseEvent("maximized,0"), { kind: "maximized", on: false });
    same(P.parseEvent("overview,1"), { kind: "overview", on: true });
    same(P.parseEvent("overview,0"), { kind: "overview", on: false });
    for (const bad of ["ready", "ready,", "ready,2", "ready,01", "ready,1,", "ready,1 ", " ready,1", "ready,true",
                       "READY,1", "maximized,-1", "overview,", "overview,1,0"])
        assert.equal(P.parseEvent(bad), null, bad);
});

test("place_event", () => {
    same(P.parseEvent("place,3,5"), { kind: "place", current: 3, mask: 5 });
    same(P.parseEvent("place,0,0"), { kind: "place", current: 0, mask: 0 });
    same(P.parseEvent("place,9,511"), { kind: "place", current: 9, mask: 511 });
    for (const bad of ["place,3", "place,10,0", "place,-1,0", "place,3,512", "place,3,5,1", "place,a,5", "place,3,0x5",
                       "place,3,+5", "place,3.0,5", "place,,5", "place,3,"])
        assert.equal(P.parseEvent(bad), null, bad);
});

test("notice_event_splits_on_first_three_commas_only", () => {
    same(P.parseEvent("notice,info,3000,a,b,c"), { kind: "notice", level: "info", ms: 3000, text: "a,b,c" });
    same(P.parseEvent("notice,warn,1000,Aucun lieu enregistré"),
         { kind: "notice", level: "warn", ms: 1000, text: "Aucun lieu enregistré" });
    same(P.parseEvent("notice,error,600000,<b>&amp;</b>"),
         { kind: "notice", level: "error", ms: 600000, text: "<b>&amp;</b>" });
    // Out-of-range durations are clamped to toile's own bounds, never refused.
    same(P.parseEvent("notice,info,5,x"), { kind: "notice", level: "info", ms: 1000, text: "x" });
    same(P.parseEvent("notice,info,9999999,x"), { kind: "notice", level: "info", ms: 600000, text: "x" });
    for (const bad of ["notice,info,3000", "notice,info,3000,", "notice,debug,3000,x", "notice,INFO,3000,x",
                       "notice,info,,x", "notice,info,3e3,x", "notice,info,-5,x", "notice,info,1.5,x",
                       "notice,info,99999999,x", "notice", "notice,info"])
        assert.equal(P.parseEvent(bad), null, bad);
    assert.equal(P.parseEvent("notice,info,3000," + "x".repeat(1100)), null, "over-long line");
});

test("view_event", () => {
    same(P.parseEvent("view,-12.3,5.1,0.5000,1920,1080,0"),
         { kind: "view", x: -12.3, y: 5.1, zoom: 0.5, w: 1920, h: 1080, rest: false });
    same(P.parseEvent("view,0,0,1,0,0,1"), { kind: "view", x: 0, y: 0, zoom: 1, w: 0, h: 0, rest: true });
    same(P.parseEvent("view,-10000000.0,10000000.0,0.0500,1,1,1"),
         { kind: "view", x: -10000000, y: 10000000, zoom: 0.05, w: 1, h: 1, rest: true });
    for (const bad of ["view,1,2,0.5,1920,1080", "view,1,2,0.5,1920,1080,0,0", "view,1,2,0.5,1920,1080,2",
                       "view,1e3,2,0.5,1920,1080,0", "view,+1,2,0.5,1920,1080,0", "view,0x10,2,0.5,1920,1080,0",
                       "view,1,2,-0.5,1920,1080,0", "view,1,2,0.5,-1,1080,0", "view,10000000.1,2,0.5,1,1,0",
                       "view,1,2,0.5,1920.5,1080,0", "view,NaN,2,0.5,1,1,0", "view,1.,2,0.5,1,1,0",
                       "view,.5,2,0.5,1,1,0", "view,,2,0.5,1,1,0"])
        assert.equal(P.parseEvent(bad), null, bad);
});

test("scene_and_hud_events", () => {
    same(P.parseEvent("scene,42"), { kind: "scene", serial: 42 });
    same(P.parseEvent("scene,0"), { kind: "scene", serial: 0 });
    same(P.parseEvent("hud,minimap"), { kind: "hud", what: "minimap" });
    for (const bad of ["scene", "scene,", "scene,-1", "scene,1.5", "scene,x", "scene,1,2", "scene," + "9".repeat(21),
                       "hud,", "hud,other", "hud,minimap,1", "hud,MINIMAP", "hud"])
        assert.equal(P.parseEvent(bad), null, bad);
});

test("unknown_or_bad_input_is_null", () => {
    for (const bad of [null, undefined, 42, {}, "", "nothing", "openwindow,abc", "toile>>ready,1", ",", ",,,"])
        assert.equal(P.parseEvent(bad), null, String(bad));
});

test("parseLine_takes_only_toile_lines", () => {
    same(P.parseLine("toile>>ready,1"), { kind: "ready", on: true });
    same(P.parseLine("toile>>notice,info,3000,a,b"), { kind: "notice", level: "info", ms: 3000, text: "a,b" });
    assert.equal(P.parseLine("workspace>>1"), null);
    assert.equal(P.parseLine("toilex>>ready,1"), null);
    assert.equal(P.parseLine("toile>ready,1"), null);
    assert.equal(P.parseLine(""), null);
    assert.equal(P.parseLine(null), null);
});

const HELLO = '{"proto":1,"active":true,"maximized":1,"overview":0,"place":3,"places":5,"monitor":"HDMI-A-2"}';

test("parseHello_applies_state", () => {
    const h = P.parseHello(HELLO + "\n");
    same(h, { proto: 1, active: true, maximized: true, overview: false, fullscreen: false, place: 3, places: 5, monitor: "HDMI-A-2",
              build: "", features: [] });
    // A HUD that restarts gets the whole state at once, without waiting for a change.
    const s = P.applyHello(P.initialState(), h);
    assert.equal(s.available, true);
    assert.equal(s.active, true);
    assert.equal(s.maximized, true);
    assert.equal(s.overview, false);
    assert.equal(s.currentPlace, 3);
    assert.equal(s.placesMask, 5);
    assert.equal(s.monitor, "HDMI-A-2");
    // An empty monitor (no canvas view) is valid.
    const off = P.parseHello('{"proto":1,"active":false,"maximized":0,"overview":0,"place":0,"places":0,"monitor":""}');
    same(off, { proto: 1, active: false, maximized: false, overview: false, fullscreen: false, place: 0, places: 0, monitor: "",
                build: "", features: [] });
});

// retours-5 patch: toile's build and features, as toile 071a2ba says hello (hud_proto.hpp).
const FEATURES = ["forget", "fullscreen", "save", "presses", "overview_pick", "settings", "binds", "windows", "show"];
const HELLO_NEW = '{"proto":1,"active":true,"maximized":0,"overview":0,"fullscreen":0,"place":0,"places":0,'
    + '"monitor":"HDMI-A-2","build":"0.0.1+071a2ba-dirty","features":' + JSON.stringify(FEATURES) + '}';

test("parseHello_build_and_features", () => {
    const h = P.parseHello(HELLO_NEW + "\n");
    assert.equal(h.build, "0.0.1+071a2ba-dirty");
    same(h.features, FEATURES);
    assert.ok(HELLO_NEW.length < P.HELLO_MAX);
    const s = P.applyHello(P.initialState(), h);
    assert.equal(s.build, "0.0.1+071a2ba-dirty");
    same(s.features, FEATURES);
    for (const f of FEATURES)
        assert.equal(P.hasFeature(s.features, f), true, f);
    assert.equal(P.hasFeature(s.features, "teleport"), false);
    assert.equal(P.hasFeature(s.features, null), false);
    assert.equal(P.hasFeature(null, "show"), false);
    // A hello without them: an older toile, the base only.
    const old = P.applyHello(P.initialState(), P.parseHello(HELLO));
    assert.equal(old.build, "");
    same(old.features, []);
    assert.equal(P.hasFeature(old.features, "show"), false);
    // Unknown names are kept (a newer toile), malformed ones dropped, none twice, at most 32.
    const odd = P.parseHello(HELLO.replace("}", ',"features":["show","teleport","Show","a b","",7,null,"show","'
        + "x".repeat(33) + '"]}'));
    same(odd.features, ["show", "teleport"]);
    const many = Array.from({ length: 40 }, (_, i) => "f_" + String.fromCharCode(97 + (i % 26), 97 + Math.floor(i / 26)));
    assert.equal(P.parseHello(HELLO.replace("}", ',"features":' + JSON.stringify(many) + "}")).features.length, P.FEATURES_MAX);
    // A features that is not an array, or a bad build: absent, never a refused hello.
    same(P.parseHello(HELLO.replace("}", ',"features":"show"}')).features, []);
    same(P.parseHello(HELLO.replace("}", ',"features":{"show":1}}')).features, []);
    assert.equal(P.parseHello(HELLO.replace("}", ',"build":"a\\"b"}')).build, "");
    assert.equal(P.parseHello(HELLO.replace("}", ',"build":"' + "1".repeat(65) + '"}')).build, "");
    assert.equal(P.parseHello(HELLO.replace("}", ',"build":7}')).build, "");
    assert.equal(P.parseHello(HELLO.replace("}", ',"build":"0.0.1+abc def"}')).build, "");
});

test("features_forgotten_with_toile", () => {
    let s = P.applyHello(P.initialState(), P.parseHello(HELLO_NEW));
    s = P.applyEvent(s, P.parseEvent("ready,0"));
    assert.equal(s.build, "");
    same(s.features, []);
    s = P.applyHello(P.applyHello(P.initialState(), P.parseHello(HELLO_NEW)), null);
    assert.equal(s.available, false);
    same(s.features, []);
    // An older toile reloaded in place of a newer one: its hello replaces the features.
    s = P.applyHello(P.applyHello(P.initialState(), P.parseHello(HELLO_NEW)), P.parseHello(HELLO));
    same(s.features, []);
    // A copy, never the hello's own array.
    const h = P.parseHello(HELLO_NEW);
    s = P.applyHello(P.initialState(), h);
    h.features.push("teleport");
    assert.equal(P.hasFeature(s.features, "teleport"), false);
});

// Fix round 1 (review I1): ToileService copies a state field by field, and QML runs a change
// handler inside the assignment. OverviewPlaces' handler of `available && overview` calls need():
// on a hello with overview 1 from a current toile, it must see that toile's features, never the
// previous state's (none before the first hello, or after ready,0), else a false "toile n'est pas
// à jour". A service that runs such a handler at each assignment, as QML does:
function fakeService() {
    const svc = { announced: [], values: {} };
    const init = P.initialState();
    for (const name of P.SERVICE_FIELDS)
        svc.values[name] = init[name];
    for (const name of P.SERVICE_FIELDS) {
        Object.defineProperty(svc, name, {
            get: () => svc.values[name],
            set: (v) => {
                const was = svc.values.available && svc.values.overview;
                svc.values[name] = v;
                // OverviewPlaces.onWantedChanged -> ToileService.need("overview_pick")
                if (!was && svc.values.available && svc.values.overview && !P.hasFeature(svc.values.features, "overview_pick"))
                    svc.announced.push("overview_pick");
            }
        });
    }
    svc.apply = (state) => {
        for (const u of P.serviceUpdates(svc, state))
            svc[u.name] = u.value;
    };
    return svc;
}

test("hello_in_overview_never_misfires_against_a_current_toile", () => {
    const helloOverview = HELLO_NEW.replace('"overview":0', '"overview":1');
    const svc = fakeService();
    svc.apply(P.applyHello(P.initialState(), P.parseHello(helloOverview)));
    assert.equal(svc.overview, true);
    assert.equal(svc.available, true);
    same(svc.announced, [], "a current toile: nothing said");
    // toile reloaded during its overview: ready,0 then a new hello, still in the overview.
    let st = P.applyEvent(P.applyHello(P.initialState(), P.parseHello(helloOverview)), P.parseEvent("ready,0"));
    svc.apply(st);
    assert.equal(svc.available, false);
    svc.apply(P.applyHello(st, P.parseHello(helloOverview)));
    same(svc.announced, [], "after a reload either");
    // An older toile (no features) in its overview: told, rightly.
    const old = fakeService();
    old.apply(P.applyHello(P.initialState(), P.parseHello(HELLO.replace('"overview":0', '"overview":1'))));
    same(old.announced, ["overview_pick"]);
});

test("service_updates_order_and_changes_only", () => {
    assert.equal(P.SERVICE_FIELDS.indexOf("features") < P.SERVICE_FIELDS.indexOf("available"), true);
    assert.equal(P.SERVICE_FIELDS.indexOf("build") < P.SERVICE_FIELDS.indexOf("available"), true);
    assert.equal(P.SERVICE_FIELDS.indexOf("features") < P.SERVICE_FIELDS.indexOf("overview"), true);
    assert.equal(P.SERVICE_FIELDS.indexOf("fullscreenMs") < P.SERVICE_FIELDS.indexOf("fullscreen"), true);
    const s0 = P.initialState();
    same(P.serviceUpdates(s0, s0), [], "nothing changed: nothing assigned");
    const s1 = P.applyHello(s0, P.parseHello(HELLO_NEW));
    const names = P.serviceUpdates(s0, s1).map((u) => u.name);
    same(names, ["build", "features", "available", "active", "monitor"]);
    // A view or a list equal in value is not assigned again; a new one is a copy.
    const s2 = P.applyEvent(s1, P.parseEvent("view,1,2,0.5000,1920,1080,1"));
    const ups = P.serviceUpdates(s1, s2);
    same(ups.map((u) => u.name), ["view"]);
    assert.notEqual(ups[0].value, s2.view);
    same(P.serviceUpdates(s2, P.applyEvent(s2, P.parseEvent("view,1,2,0.5000,1920,1080,1"))), []);
    assert.notEqual(P.serviceUpdates(s0, s1)[1].value, s1.features);
});

test("same_features", () => {
    assert.equal(P.sameFeatures([], []), true);
    assert.equal(P.sameFeatures(["save", "show"], ["save", "show"]), true);
    assert.equal(P.sameFeatures(["save", "show"], ["show", "save"]), false);
    assert.equal(P.sameFeatures(["save"], ["save", "show"]), false);
    assert.equal(P.sameFeatures(null, []), false);
    assert.equal(P.sameFeatures([], undefined), false);
});

test("command_feature", () => {
    assert.equal(P.commandFeature(P.cmdSave(1, 0, 0)), "save");
    assert.equal(P.commandFeature(P.cmdForget(2)), "forget");
    assert.equal(P.commandFeature(P.cmdShow("0xabc")), "show");
    assert.equal(P.commandFeature(P.cmdWindows()), "windows");
    assert.equal(P.commandFeature(P.cmdPresses(true)), "presses");
    assert.equal(P.commandFeature("toile settings"), "settings");
    assert.equal(P.commandFeature("toile set glide_ms 300"), "settings");
    assert.equal(P.commandFeature("toile binds"), "binds");
    for (const base of [P.cmdHello(), P.cmdWatch(true), P.cmdScene(), P.cmdCenter(1, 2, true), P.cmdZoom(2, 0, 0),
                        P.cmdGoto(1), P.cmdPlace(1, 0, 0)])
        assert.equal(P.commandFeature(base), "", base);
    for (const odd of [null, undefined, 7, "", "save 1 0 0", "toile", "toile toString", "toile __proto__", "toile hasOwnProperty"])
        assert.equal(P.commandFeature(odd), "", String(odd));
    assert.equal(P.OUTDATED_TEXT, "toile n'est pas à jour : relancez la session bêta pour cette fonction.");
});

test("parseHello_rejects", () => {
    const bad = [
        null, "", "unknown request", "ok", "error: bad request", "nan", "[]", "1",
        HELLO.replace('"proto":1', '"proto":2'),
        HELLO.replace('"proto":1', '"proto":"1"'),
        HELLO.replace('"active":true', '"active":1'),
        HELLO.replace('"maximized":1', '"maximized":2'),
        HELLO.replace('"maximized":1', '"maximized":true'),
        HELLO.replace('"place":3', '"place":10'),
        HELLO.replace('"place":3', '"place":1.5'),
        HELLO.replace('"places":5', '"places":512'),
        HELLO.replace('"monitor":"HDMI-A-2"', '"monitor":5'),
        HELLO.replace('"monitor":"HDMI-A-2"', '"monitor":"' + "M".repeat(65) + '"'),
        HELLO.replace('"monitor":"HDMI-A-2"', '"monitor":"a\\u0007b"'),
        HELLO.replace(',"monitor":"HDMI-A-2"', ""),
        HELLO + " ".repeat(600),
    ];
    for (const b of bad)
        assert.equal(P.parseHello(b), null, String(b));
});

test("ready0_resets_service", () => {
    let s = P.applyHello(P.initialState(), P.parseHello(HELLO));
    s = P.applyEvent(s, P.parseEvent("view,1,2,0.5000,1920,1080,1"));
    s = P.applyEvent(s, P.parseEvent("scene,7"));
    assert.equal(s.available, true);
    assert.equal(s.maximized, true);
    s = P.applyEvent(s, P.parseEvent("ready,0"));
    assert.equal(s.available, false);
    assert.equal(s.maximized, false);
    assert.equal(s.overview, false);
    assert.equal(s.currentPlace, 0);
    assert.equal(s.placesMask, 0);
    assert.equal(s.monitor, "");
    assert.equal(s.sceneSerial, 0);
    same(s.view, plain(P.initialState().view));
});

test("applyEvent_reduces_each_kind", () => {
    const s0 = P.initialState();
    assert.equal(s0.available, false);
    const s1 = P.applyEvent(s0, P.parseEvent("maximized,1"));
    assert.equal(s1.maximized, true);
    assert.equal(s0.maximized, false, "the reducer is pure");
    assert.equal(P.applyEvent(s1, P.parseEvent("overview,1")).overview, true);
    const sp = P.applyEvent(s0, P.parseEvent("place,4,9"));
    assert.equal(sp.currentPlace, 4);
    assert.equal(sp.placesMask, 9);
    const sv = P.applyEvent(s0, P.parseEvent("view,-1.5,2,0.2500,800,600,0"));
    same(sv.view, { x: -1.5, y: 2, zoom: 0.25, w: 800, h: 600 });
    assert.equal(P.applyEvent(s0, P.parseEvent("scene,9")).sceneSerial, 9);
    // ready,1 alone does not make toile available: the hello reply does.
    assert.equal(P.applyEvent(s0, P.parseEvent("ready,1")).available, false);
    // Notices and HUD commands carry no state.
    same(P.applyEvent(s0, P.parseEvent("notice,info,3000,x")), plain(s0));
    same(P.applyEvent(s0, P.parseEvent("hud,minimap")), plain(s0));
    same(P.applyEvent(s0, null), plain(s0));
});

const SCENE = '{"serial":42,"view":{"x":-10.5,"y":20,"zoom":0.5,"w":1920,"h":1080},' +
    '"target":{"x":1,"y":2,"zoom":1},"current":2,"places":[{"n":2,"x":3,"y":4,"zoom":0.75}],' +
    '"windows":[{"x":1e+3,"y":-5,"w":800,"h":600,"f":1,"m":0}]}';

test("parseScene_accepts_toile_reply", () => {
    same(P.parseScene(SCENE + "\n"), {
        serial: 42,
        view: { x: -10.5, y: 20, zoom: 0.5, w: 1920, h: 1080 },
        target: { x: 1, y: 2, zoom: 1 },
        current: 2,
        places: [{ n: 2, x: 3, y: 4, zoom: 0.75, name: "" }],
        windows: [{ x: 1000, y: -5, w: 800, h: 600, f: true, m: false, a: "" }],
    });
});

// r9: each window's address (toile's "a", as `hyprctl clients` prints it). An older toile sends
// none: "" (matched by order). Anything but "0x" and 1 to 16 lowercase hex digits is no address,
// and never refuses the scene.
test("parseScene_window_address", () => {
    const withA = SCENE.replace('"m":0}', '"m":0,"a":"0x55d3c0a1b2c0"}');
    same(P.parseScene(withA).windows, [{ x: 1000, y: -5, w: 800, h: 600, f: true, m: false, a: "0x55d3c0a1b2c0" }]);
    assert.equal(P.parseScene(SCENE.replace('"m":0}', '"m":0,"a":"0xffffffffffffffff"}')).windows[0].a, "0xffffffffffffffff");
    assert.equal(P.parseScene(SCENE.replace('"m":0}', '"m":0,"a":"0x1"}')).windows[0].a, "0x1");
    assert.equal(P.parseScene(SCENE).windows[0].a, "", "an older toile: no address");
    for (const bad of ['"0X1"', '"0xABC"', '"0x"', '"0x10000000000000000"', '"1234"', '"0x12 "', '" 0x12"',
                       '"0x12\\n"', '"0xg1"', '""', "12", "null", "true", '["0x1"]', '{"a":"0x1"}']) {
        const sc = P.parseScene(SCENE.replace('"m":0}', '"m":0,"a":' + bad + "}"));
        assert.ok(sc !== null, "a bad address does not refuse the scene: " + bad);
        assert.equal(sc.windows[0].a, "", "no address: " + bad);
    }
    // Unknown keys are ignored, a window's as the scene's (a newer toile may add some).
    const more = SCENE.replace('"m":0}', '"m":0,"a":"0x2","z":[1,{"q":2}]}').replace('"serial":42', '"serial":42,"later":true');
    same(P.parseScene(more).windows, [{ x: 1000, y: -5, w: 800, h: 600, f: true, m: false, a: "0x2" }]);
});

// retours-7: the workspaces' names (feature `names`).
test("parseScene_names", () => {
    const named = SCENE.replace('"zoom":0.75}', '"zoom":0.75,"name":"Mails \\u202eperso"}');
    same(P.parseScene(named).places, [{ n: 2, x: 3, y: 4, zoom: 0.75, name: "Mails perso" }], "a bidi override dropped");
    const long = SCENE.replace('"zoom":0.75}', '"zoom":0.75,"name":"' + "é".repeat(40) + '"}');
    assert.equal(P.parseScene(long).places[0].name, "é".repeat(32), "cut to 32 characters");
    for (const v of ["1", "null", "{}", "[]", "true"]) {
        const odd = SCENE.replace('"zoom":0.75}', '"zoom":0.75,"name":' + v + "}");
        assert.equal(P.parseScene(odd).places[0].name, "", "a name that is not a string: none (" + v + ")");
    }
    same(plain(P.placeNames(P.parseScene(named))), ["", "Mails perso", "", "", "", "", "", "", ""]);
    same(plain(P.placeNames(null)), ["", "", "", "", "", "", "", "", ""]);
});

test("cleanName", () => {
    assert.equal(P.cleanName("  Mails   perso  "), "Mails perso");
    assert.equal(P.cleanName("a\tb\nc\u0085d"), "a b c d", "controls become spaces");
    assert.equal(P.cleanName("a\u200bb\u200dc\u2066d\u2069\u202ee\ufefff\u00adg"), "abcdefg", "invisible and bidi go");
    assert.equal(P.cleanName("x\ud800y\udc00z"), "xyz", "lone surrogates go");
    assert.equal(P.cleanName("😀 ok"), "😀 ok", "a pair stays");
    assert.equal(P.cleanName("a\udb40\udc41b"), "ab", "a tag goes");
    // As toile's cleanPlaceName: space separators become spaces, a variation selector stays only
    // after a kept character, noncharacters go.
    assert.equal(P.cleanName("a\u00a0b\u3000c\u2003d"), "a b c d");
    assert.equal(P.cleanName("\u2764\ufe0f ok"), "\u2764\ufe0f ok", "an emoji's selector stays");
    assert.equal(P.cleanName("\ufe0fa \ufe0fb"), "a b", "a selector after nothing or a space goes");
    assert.equal(P.cleanName("a\ufdd0b\uffffc\ud83f\udffed"), "abcd", "noncharacters go");
    assert.equal(P.cleanName("a\ud834\udd73b"), "ab", "a musical invisible goes");
    assert.equal(P.cleanName(null), "");
    assert.equal(P.cleanName(3), "");
    assert.equal(P.nameLength("😀é"), 2);
    assert.equal(P.nameText("😀".repeat(40)), "😀".repeat(32));
});

test("cmdName", () => {
    assert.equal(P.cmdName(3, "Mails"), "toile name 3 Mails");
    assert.equal(P.cmdName(3, "  Mon  espace \u202e "), "toile name 3 Mon espace");
    assert.equal(P.cmdName(3, ""), "toile name 3", "empty: clears");
    assert.equal(P.cmdName(3, "   \u200b "), "toile name 3", "nothing left: clears");
    assert.equal(P.cmdName(3), "toile name 3");
    assert.equal(P.cmdName(9, "x".repeat(32)), "toile name 9 " + "x".repeat(32));
    assert.equal(P.cmdName(9, "x".repeat(33)), null, "too long");
    assert.equal(P.cmdName(9, "😀".repeat(32)), "toile name 9 " + "😀".repeat(32), "32 characters, 64 code units");
    for (const n of [0, 10, -1, 1.5, "3", null])
        assert.equal(P.cmdName(n, "a"), null, String(n));
    assert.equal(P.cmdName(3, 42), null);
    assert.equal(P.commandFeature("toile name 3 Mails"), "names");
    assert.equal(P.commandFeature("toile name 3"), "names");
});

test("isNameCommand", () => {
    for (const ok of ["toile name 3", "toile name 3 Mails", "toile name 9 Écran · 2 😀", "toile name 1 " + "x".repeat(32)])
        assert.equal(P.isNameCommand(ok), true, ok);
    for (const bad of ["toile name 0 a", "toile name 10 a", "toile name 3 ", "toile name 3  a", "toile name 3 a ",
                       "toile name 3 a\nb", "toile name 3 a\u202eb", "toile name 1 " + "x".repeat(33),
                       "toile names 3 a", "toile name", "toile name 3a", "xtoile name 3 a", null, 3])
        assert.equal(P.isNameCommand(bad), false, String(bad));
    // What cmdName builds always passes.
    for (const text of ["Mails", " a  b ", "😀", "\u202e", "é".repeat(32)])
        assert.equal(P.isNameCommand(P.cmdName(4, text)), true, text);
});

test("namesInMask", () => {
    const names = ["a", "b", "c", "", "", "", "", "", "i"];
    same(plain(P.namesInMask(names, 0b100000101)), ["a", "", "c", "", "", "", "", "", "i"]);
    same(plain(P.namesInMask(names, -1)), ["", "", "", "", "", "", "", "", ""], "malformed: none");
    same(plain(P.namesInMask(null, 511)), ["", "", "", "", "", "", "", "", ""]);
});

test("cutName_and_nameRefusal", () => {
    assert.equal(P.cutName("x".repeat(40)), "x".repeat(32));
    assert.equal(P.cutName("😀".repeat(40)), "😀".repeat(32), "32 characters, never a split pair");
    assert.equal(P.cutName("  a  "), "  a  ", "not cleaned");
    assert.equal(P.cutName(null), "");
    assert.equal(P.cutName("abcdef", 3), "abc");
    assert.equal(P.nameRefusal("error: empty place", "fr"), "Espace vide : rien à nommer");
    assert.equal(P.nameRefusal("error: bad name", "en"), "Name refused");
    assert.equal(P.nameRefusal(null, "fr"), "Renommage impossible");
});

test("placeLabel", () => {
    assert.equal(P.placeLabel(3, "Mails", "fr"), "3 · Mails");
    assert.equal(P.placeLabel(3, "", "fr"), "Espace 3");
    assert.equal(P.placeLabel(3, "", "en"), "Workspace 3");
    assert.equal(P.placeLabel(3, undefined, "en"), "Workspace 3");
    assert.equal(P.placeTitle(7, "fr"), "Espace 7");
});

test("parseScene_rejects", () => {
    const padded = SCENE + " ".repeat(65537 - SCENE.length);
    assert.equal(padded.length, 65537);
    assert.equal(P.parseScene(padded), null, "65 537 characters");
    assert.equal(P.parseScene('{"windows":"x"}'), null);
    assert.equal(P.parseScene("nan"), null);
    assert.equal(P.parseScene(null), null);
    assert.equal(P.parseScene(""), null);
    assert.equal(P.parseScene("error: canvas off"), null);
    const bad = [
        SCENE.replace('"serial":42', '"serial":"42"'),
        SCENE.replace('"x":-10.5', '"x":"a"'),
        SCENE.replace('"x":-10.5', '"x":1e400'),
        SCENE.replace('"current":2', '"current":10'),
        SCENE.replace('"n":2', '"n":0'),
        SCENE.replace('"f":1', '"f":2'),
        SCENE.replace('"w":800', '"w":null'),
        SCENE.replace(',"target":{"x":1,"y":2,"zoom":1}', ""),
        SCENE.replace('"places":[', '"places":{'),
    ];
    for (const b of bad)
        assert.equal(P.parseScene(b), null, b);
    // 65 536 characters is still accepted.
    assert.notEqual(P.parseScene(SCENE + " ".repeat(65536 - SCENE.length)), null);
});

test("parseScene_caps_lists", () => {
    const win = '{"x":0,"y":0,"w":1,"h":1,"f":0,"m":0}';
    const many = SCENE.replace(/"windows":\[.*\]/, '"windows":[' + Array(257).fill(win).join(",") + "]");
    assert.equal(P.parseScene(many), null, "more than 256 windows");
    const ok = SCENE.replace(/"windows":\[.*\]/, '"windows":[' + Array(256).fill(win).join(",") + "]");
    assert.equal(P.parseScene(ok).windows.length, 256);
});

test("escapeMarkup", () => {
    assert.equal(P.escapeMarkup("<b>&"), "&lt;b&gt;&amp;");
    assert.equal(P.escapeMarkup("&amp;"), "&amp;amp;");
    assert.equal(P.escapeMarkup('<img src="x">'), '&lt;img src="x"&gt;');
    assert.equal(P.escapeMarkup("Aucun lieu"), "Aucun lieu");
    assert.equal(P.escapeMarkup(null), "");
});

test("isCoord", () => {
    for (const ok of [0, -0, 1.5, -1e7, 1e7, 12345.678])
        assert.equal(P.isCoord(ok), true, String(ok));
    for (const bad of [NaN, Infinity, -Infinity, 1e7 + 1, -1e7 - 0.5, "1", null, undefined, true, [1]])
        assert.equal(P.isCoord(bad), false, String(bad));
});

test("pushNotice_drops_the_oldest", () => {
    let q = [];
    for (let i = 1; i <= 4; i++)
        q = P.pushNotice(q, { text: "n" + i, ms: 3000 });
    assert.equal(q.length, 4);
    const before = q;
    q = P.pushNotice(q, { text: "n5", ms: 3000 });
    same(q.map((x) => x.text), ["n2", "n3", "n4", "n5"]);
    assert.equal(before.length, 4, "the input queue is not changed");
    same(P.pushNotice(["a", "b", "c"], "d", 2), ["c", "d"]);
    same(P.pushNotice(null, "a"), ["a"]);
});

test("appliesToScreen", () => {
    assert.equal(P.appliesToScreen("HDMI-A-2", "HDMI-A-2"), true);
    assert.equal(P.appliesToScreen("DP-1", "HDMI-A-2"), false);
    assert.equal(P.appliesToScreen("x", ""), false);
    assert.equal(P.appliesToScreen("", ""), false);
    assert.equal(P.appliesToScreen("", "x"), false);
    assert.equal(P.appliesToScreen(null, "x"), false);
    assert.equal(P.appliesToScreen(undefined, undefined), false);
});

test("noticeMs_bounds_the_capsule", () => {
    assert.equal(P.noticeMs(3000), 3000);
    assert.equal(P.noticeMs(1000), 1500);
    assert.equal(P.noticeMs(600000), 8000);
    assert.equal(P.noticeMs(NaN), 3000);
    assert.equal(P.noticeMs("x"), 3000);
    assert.equal(P.noticeMs(2500.6), 2501);
});

test("commands_are_fixed_words_and_strict_decimals", () => {
    assert.equal(P.cmdHello(), "toile hello 1");
    assert.equal(P.cmdWatch(true), "toile watch 1");
    assert.equal(P.cmdWatch(false), "toile watch 0");
    assert.equal(P.cmdScene(), "toile scene");
    assert.equal(P.cmdCenter(10, -20.25, true), "toile center 10.000 -20.250 1");
    assert.equal(P.cmdCenter(-0, 1e-9, false), "toile center 0.000 0.000 0");
    assert.equal(P.cmdCenter(-0.0001, 0, false), "toile center 0.000 0.000 0");
    assert.equal(P.cmdCenter(1e-7, -1e7, false), "toile center 0.000 -10000000.000 0");
    assert.equal(P.cmdZoom(1.25, 3, 4), "toile zoom 1.2500 3.000 4.000");
    assert.equal(P.cmdZoom(0.25, 0, 0), "toile zoom 0.2500 0.000 0.000");
    assert.equal(P.cmdZoom(4, 0, 0), "toile zoom 4.0000 0.000 0.000");
    assert.equal(P.cmdGoto(1), "toile goto 1");
    assert.equal(P.cmdGoto(9), "toile goto 9");
    assert.equal(P.cmdPlace(2, 100.5, -3), "toile place 2 100.500 -3.000");
    assert.equal(P.cmdForget(1), "toile forget 1");
    assert.equal(P.cmdSave(1, 100.5, -3), "toile save 1 100.500 -3.000");
    assert.equal(P.cmdSave(9, -1e7, 1e7), "toile save 9 -10000000.000 10000000.000");
    for (const bad of [P.cmdSave(0, 0, 0), P.cmdSave(10, 0, 0), P.cmdSave(1.5, 0, 0), P.cmdSave("1", 0, 0),
                       P.cmdSave(1, NaN, 0), P.cmdSave(1, 0, Infinity), P.cmdSave(1, 1e7 + 1, 0), P.cmdSave(1, "0", 0)])
        assert.equal(bad, null);
    assert.match(P.cmdSave(9, -9999999.9996, 1e7), /^toile save [0-9]( -?[0-9]+\.[0-9]+){2}$/);
    assert.ok(P.cmdSave(9, -9999999.9996, 1e7).length <= 128);
    assert.equal(P.cmdPresses(true), "toile presses 1");
    assert.equal(P.cmdPresses(false), "toile presses 0");
    assert.equal(P.cmdPresses("yes"), "toile presses 0", "only true leases");
    assert.equal(P.cmdForget(9), "toile forget 9");
    // Refused before anything is sent.
    for (const bad of [P.cmdCenter(NaN, 0, true), P.cmdCenter(0, Infinity, true), P.cmdCenter(1e7 + 1, 0, true),
                       P.cmdCenter("1", 0, true), P.cmdCenter(0, 0, "yes"),
                       P.cmdZoom(0.2, 0, 0), P.cmdZoom(4.01, 0, 0), P.cmdZoom(NaN, 0, 0), P.cmdZoom(1, NaN, 0),
                       P.cmdGoto(0), P.cmdGoto(10), P.cmdGoto(1.5), P.cmdGoto("1"), P.cmdGoto(NaN),
                       P.cmdPlace(0, 0, 0), P.cmdPlace(1, NaN, 0), P.cmdPlace(1, 0, -1e8),
                       P.cmdForget(0), P.cmdForget(10), P.cmdForget(2.5), P.cmdForget("3"), P.cmdForget(NaN),
                       P.cmdForget(-1), P.cmdForget(null)])
        assert.equal(bad, null);
    // Every command is printable ASCII, single-spaced, within toile's 128 bytes, with no '+', 'e', 'x' or ','.
    for (const c of [P.cmdCenter(-1e7, -1e7, true), P.cmdPlace(9, -9999999.9996, 1e7), P.cmdZoom(0.25, -1e7, -1e7)]) {
        assert.ok(c.length <= 128, c);
        assert.match(c, /^toile [a-z]+( -?[0-9]+(\.[0-9]+)?)+$/, c);
    }
});

test("isBetaShell", () => {
    assert.equal(P.isBetaShell("/home/r/.config/quickshell", "/home/r"), false);
    assert.equal(P.isBetaShell("/home/r/.config/quickshell/", "/home/r/"), false);
    assert.equal(P.isBetaShell("/home/r/Projets/minflair-beta/config/quickshell", "/home/r"), true);
    assert.equal(P.isBetaShell("/home/r/.config/quickshell", ""), false, "no HOME: say nothing");
    assert.equal(P.isBetaShell("", "/home/r"), false);
});

test("view_accepts_the_wire_maximum_size", () => {
    same(P.parseEvent("view,0,0,1,10000000,10000000,0"),
         { kind: "view", x: 0, y: 0, zoom: 1, w: 10000000, h: 10000000, rest: false });
    assert.equal(P.parseEvent("view,0,0,1,10000001,1,0"), null);
    assert.equal(P.parseEvent("view,0,0,1,100000000,1,0"), null);
});

test("held_events_replay_over_the_hello_reply", () => {
    const reply = P.parseHello(HELLO); // maximized 1, place 3, mask 5
    // A newer event, read before the reply, wins.
    let held = P.holdEvent([], P.parseEvent("maximized,0"));
    held = P.holdEvent(held, P.parseEvent("place,7,69"));
    let s = P.replayHello(P.initialState(), reply, held);
    assert.equal(s.available, true);
    assert.equal(s.maximized, false);
    assert.equal(s.currentPlace, 7);
    assert.equal(s.placesMask, 69);
    assert.equal(s.monitor, "HDMI-A-2");
    // An older event ends on the reply's own value (the reply includes it).
    s = P.replayHello(P.initialState(), reply, [P.parseEvent("maximized,1")]);
    assert.equal(s.maximized, true);
    // The plugin unloaded while the reply was on its way.
    s = P.replayHello(P.initialState(), reply, [P.parseEvent("ready,0")]);
    assert.equal(s.available, false);
    assert.equal(s.maximized, false);
    // No toile at all.
    s = P.replayHello(P.initialState(), null, []);
    assert.equal(s.available, false);
    // The buffer is bounded: 32, the oldest drops.
    let many = [];
    for (let i = 0; i < 40; i++)
        many = P.holdEvent(many, P.parseEvent("place," + (i % 10) + ",0"));
    assert.equal(many.length, 32);
    assert.equal(many[0].current, 8);
});

test("info_drain_one_at_a_time", () => {
    let q = P.queueInfo([], "a", 1000);
    q = P.queueInfo(q, "b", 600000);
    same(q, [{ text: "a", ms: 1500 }, { text: "b", ms: 8000 }]);
    // OSD busy: nothing is shown, nothing is lost.
    let r = P.drainInfo(q, true);
    assert.equal(r.item, null);
    assert.equal(r.queue.length, 2);
    // OSD free: the oldest is shown, one only.
    r = P.drainInfo(q, false);
    same(r.item, { text: "a", ms: 1500 });
    same(r.queue, [{ text: "b", ms: 8000 }]);
    assert.equal(q.length, 2, "the input queue is not changed");
    r = P.drainInfo(r.queue, false);
    assert.equal(r.item.text, "b");
    r = P.drainInfo(r.queue, false);
    assert.equal(r.item, null);
    same(r.queue, []);
    // Five while busy: the first one drops.
    let q5 = [];
    for (const t of ["1", "2", "3", "4", "5"])
        q5 = P.queueInfo(q5, t, 3000);
    same(q5.map((x) => x.text), ["2", "3", "4", "5"]);
});

test("scene_refresh_is_single_flight", () => {
    let f = P.sceneIdle();
    let a = P.sceneAsk(f);
    assert.equal(a.send, true);
    // Asked twice more while in flight: no send, one refresh afterwards.
    let b = P.sceneAsk(a.flight);
    assert.equal(b.send, false);
    let c = P.sceneAsk(b.flight);
    assert.equal(c.send, false);
    let d = P.sceneDone(c.flight);
    assert.equal(d.again, true);
    same(d.flight, { busy: false, dirty: false });
    // Not asked again while in flight: done for good.
    const e = P.sceneDone(P.sceneAsk(P.sceneIdle()).flight);
    assert.equal(e.again, false);
});

test("watch_lease_renewal", () => {
    // Nobody watches: no timer at all.
    assert.equal(P.watchRenewDelay(0, true), null);
    assert.equal(P.watchRenewDelay(0, false), null);
    // Watched: renew well within toile's 60 s; retry sooner after a failure.
    assert.equal(P.watchRenewDelay(1, true), 45000);
    assert.equal(P.watchRenewDelay(2, false), 5000);
    assert.ok(P.watchRenewDelay(1, true) + P.watchRenewDelay(1, false) < 60000);
    // Event-driven renewal: only when watched, not pending, and the last ok is over 30 s old.
    assert.equal(P.watchNeedsRenew(1, 100000, 0, false), true);
    assert.equal(P.watchNeedsRenew(1, 100000, 80000, false), false);
    assert.equal(P.watchNeedsRenew(1, 100000, 60000, false), true);
    assert.equal(P.watchNeedsRenew(1, 100000, 0, true), false, "one renewal at a time");
    assert.equal(P.watchNeedsRenew(0, 100000, 0, false), false);
    assert.equal(P.watchNeedsRenew(1, 100000, NaN, false), true);
});

test("bounded_backoff_and_retry_reasons", () => {
    same([0, 1, 2, 3, 4, 5, 6, 7].map(P.backoffMs), [250, 500, 1000, 2000, 4000, 8000, 16000, 16000]);
    assert.equal(P.backoffMs(8), null);
    assert.equal(P.backoffMs(-1), null);
    assert.equal(P.backoffMs(NaN), null);
    // Accept-then-close keeps counting; a connection that stayed up 5 s starts afresh.
    assert.equal(P.reconnectTries(5, 10), 5);
    assert.equal(P.reconnectTries(5, 4999), 5);
    assert.equal(P.reconnectTries(5, 5000), 0);
    assert.equal(P.reconnectTries(5, NaN), 5);
    for (const r of ["busy", "timeout", "error"])
        assert.equal(P.isTransient(r), true, r);
    for (const r of ["closed", "refused", "", null, undefined])
        assert.equal(P.isTransient(r), false, String(r));
});

test("placesPills", () => {
    const p = plain(P.placesPills(5, 3));
    assert.equal(p.length, 9);
    assert.deepStrictEqual(p.map((x) => x.n), [1, 2, 3, 4, 5, 6, 7, 8, 9]);
    assert.deepStrictEqual(p.filter((x) => x.saved).map((x) => x.n), [1, 3]);
    assert.deepStrictEqual(p.filter((x) => x.current).map((x) => x.n), [3]);
    assert.equal(p[1].saved, false);
    assert.equal(plain(P.placesPills(511, 9))[8].saved, true);
    // Malformed input fails closed: nothing saved, nothing current.
    for (const [m, c] of [[-1, 10], [512, 0], [1.5, 0], ["5", "3"], [NaN, 10], [null, undefined]]) {
        const q = plain(P.placesPills(m, c));
        assert.equal(q.length, 9);
        assert.equal(q.some((x) => x.saved || x.current), false, String([m, c]));
    }
});

test("placesPills_invalid_current_keeps_mask", () => {
    for (const c of [-1, 0, 10, 1.5, NaN, "3", null, undefined]) {
        const q = plain(P.placesPills(5, c));
        assert.deepStrictEqual(q.filter((x) => x.saved).map((x) => x.n), [1, 3], String(c));
        assert.equal(q.some((x) => x.current), false, String(c));
    }
});

test("placeDots_saved_places_then_here", () => {
    const d = plain(P.placeDots(5, 3));
    assert.equal(d.length, 10);
    assert.deepStrictEqual(d.filter((x) => x.shown).map((x) => x.n), [1, 3]);
    assert.deepStrictEqual(d.filter((x) => x.current).map((x) => x.n), [3]);
    assert.equal(d[9].here, true);
    assert.equal(d[9].shown, false, "on a place: no 'here' dot");
    assert.equal(d[1].shown, false, "an unsaved place keeps its slot, hidden");
});

test("placeDots_here_when_on_no_place", () => {
    const d = plain(P.placeDots(5, 0));
    assert.deepStrictEqual(d.filter((x) => x.shown).map((x) => x.n), [1, 3, 0]);
    assert.deepStrictEqual(d.filter((x) => x.current).map((x) => x.n), [0]);
    const none = plain(P.placeDots(0, 0));
    assert.deepStrictEqual(none.filter((x) => x.shown).map((x) => x.n), [0], "no place: only 'here'");
    assert.equal(none[9].current, true);
});

test("placeDots_follows_the_current_place_live", () => {
    const seq = [[3, 1], [3, 0], [3, 2], [7, 3]].map(([m, c]) => plain(P.placeDots(m, c)).filter((x) => x.current).map((x) => x.n));
    assert.deepStrictEqual(seq, [[1], [0], [2], [3]]);
});

test("placeDots_overview_is_not_a_place", () => {
    for (const c of [0, 3, 1]) {
        const d = plain(P.placeDots(5, c, true));
        assert.equal(d.length, 10, "every slot kept, to morph");
        assert.deepStrictEqual(d.filter((x) => x.shown).map((x) => x.n), [1, 3], "saved places only, no 'here'");
        assert.equal(d.some((x) => x.current), false, "none accented");
    }
    assert.deepStrictEqual(plain(P.placeDots(0, 0, true)).filter((x) => x.shown), [], "no place: nothing");
    // Out of the overview: as before (only `true` means the overview).
    for (const o of [false, undefined, 1, "1", null]) {
        assert.deepStrictEqual(plain(P.placeDots(5, 3, o)), plain(P.placeDots(5, 3)), String(o));
        assert.deepStrictEqual(plain(P.placeDots(5, 0, o)).filter((x) => x.current).map((x) => x.n), [0], String(o));
    }
});

test("placeDots_fail_closed", () => {
    for (const [m, c] of [[-1, 2], [NaN, 2], [1 << 20, 0], ["5", 1], [5, 99], [5, 2], [5, -1]]) {
        const d = plain(P.placeDots(m, c));
        assert.equal(d.length, 10);
        assert.deepStrictEqual(d.filter((x) => x.current).map((x) => x.n), [0], String([m, c]));
        assert.equal(d[9].shown, true);
        assert.equal(d.filter((x) => x.current).length, 1);
    }
});

test("fullscreen_event_reads_fields_one_and_two", () => {
    same(P.parseEvent("fullscreen,1,400"), { kind: "fullscreen", on: true, ms: 400 });
    same(P.parseEvent("fullscreen,0,0"), { kind: "fullscreen", on: false, ms: 0 });
    same(P.parseLine("toile>>fullscreen,1,10000"), { kind: "fullscreen", on: true, ms: 10000 });
    // A newer toile's extra field is ignored, never a reason to drop the event.
    same(P.parseEvent("fullscreen,1,250,ease"), { kind: "fullscreen", on: true, ms: 250 });
    for (const bad of ["fullscreen,1", "fullscreen,2,400", "fullscreen,1,-5", "fullscreen,1,10001",
                       "fullscreen,1,4.5", "fullscreen,,400", "fullscreen,1,", "fullscreen,yes,400"])
        assert.equal(P.parseEvent(bad), null, bad);
});

test("fullscreen_state_from_events_and_hello", () => {
    let s = P.applyHello(P.initialState(), P.parseHello(HELLO));
    assert.equal(s.fullscreen, false, "an older toile's hello: not in a fullscreen");
    s = P.applyEvent(s, P.parseEvent("fullscreen,1,320"));
    assert.equal(s.fullscreen, true);
    assert.equal(s.fullscreenMs, 320);
    s = P.applyEvent(s, P.parseEvent("fullscreen,0,0"));
    assert.equal(s.fullscreen, false);
    assert.equal(s.fullscreenMs, 0, "a closed fullscreen window: at once");
    // hello's "fullscreen": a snapshot, landing at once.
    const h = P.parseHello(HELLO.replace('"overview":0', '"overview":0,"fullscreen":1'));
    assert.equal(h.fullscreen, true);
    s = P.applyHello(s, h);
    assert.equal(s.fullscreen, true);
    assert.equal(s.fullscreenMs, 0);
    assert.equal(P.parseHello(HELLO.replace('"overview":0', '"overview":0,"fullscreen":2')), null);
});

test("fullscreen_never_outlives_toile_or_the_socket", () => {
    // toile unloaded: `ready,0`, and no `fullscreen,0` after it.
    let s = P.applyHello(P.initialState(), P.parseHello(HELLO));
    s = P.applyEvent(s, P.parseEvent("fullscreen,1,400"));
    s = P.applyEvent(s, P.parseEvent("ready,0"));
    assert.equal(s.fullscreen, false);
    assert.equal(s.fullscreenMs, 0);
    // The event socket lost: events may be missed.
    s = P.applyHello(P.initialState(), P.parseHello(HELLO));
    s = P.applyEvent(s, P.parseEvent("fullscreen,1,400"));
    const lost = P.clearFullscreen(s);
    assert.equal(lost.fullscreen, false);
    assert.equal(lost.fullscreenMs, 0);
    assert.equal(lost.available, true, "only the fullscreen claim goes");
    assert.equal(s.fullscreen, true, "pure");
    // toile gone at the hello (no reply): no claim either.
    const gone = P.applyHello(s, null);
    assert.equal(gone.fullscreen, false);
});

test("fullscreen_held_over_the_hello_reply", () => {
    // An event during the hello wins over the reply.
    const held = P.holdEvent([], P.parseEvent("fullscreen,1,300"));
    const s = P.replayHello(P.initialState(), P.parseHello(HELLO), held);
    assert.equal(s.fullscreen, true);
    assert.equal(s.fullscreenMs, 300);
});

test("press_event", () => {
    assert.deepEqual(JSON.parse(JSON.stringify(P.parseLine("toile>>press"))), { kind: "press" });
    for (const bad of ["toile>>press,", "toile>>press,1", "toile>>presses", "toile>>Press", "toile>>press "])
        assert.equal(P.parseLine(bad), null, bad);
});

test("settings_event", () => {
    assert.deepEqual(JSON.parse(JSON.stringify(P.parseLine("toile>>settings"))), { kind: "settings" });
    for (const bad of ["toile>>settings,", "toile>>settings,1", "toile>>setting", "toile>>Settings", "toile>>settings "])
        assert.equal(P.parseLine(bad), null, bad);
    // No state of its own: the reducer leaves everything as it was.
    const s = P.applyEvent(P.initialState(), P.parseEvent("settings"));
    assert.deepEqual(JSON.parse(JSON.stringify(s)), JSON.parse(JSON.stringify(P.initialState())));
});

// Split decision 10: a toile whose resize hook passed its self-check names "hud_resize" last; an
// older toile (or one whose check has not passed yet) does not.
test("parseHello_hud_resize", () => {
    const with_ = P.parseHello(HELLO_NEW.replace('"show"]', '"show","names","hud_resize"]'));
    assert.equal(P.hasFeature(with_.features, "hud_resize"), true);
    assert.equal(P.hasFeature(P.parseHello(HELLO_NEW).features, "hud_resize"), false);
});
