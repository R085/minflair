// Loads a QML `.pragma library` JavaScript file into node, for unit tests.
//
// QML JS libraries start with `.pragma library` (and may hold `.import` lines), which node cannot
// parse. Those lines are blanked (line numbers are kept), then the source runs in a fresh vm
// context. Top-level `function` and `var` declarations become properties of that context, which
// is returned. The library must therefore be pure: no `Qt`, no QML types.
import { readFileSync } from "node:fs";
import { createContext, runInContext } from "node:vm";

export function loadQmlJs(path) {
    const source = readFileSync(path, "utf8")
        .split("\n")
        .map((line) => (/^\s*\.(pragma|import)\b/.test(line) ? "" : line))
        .join("\n");
    const context = createContext({});
    runInContext(source, context, { filename: path });
    return context;
}
