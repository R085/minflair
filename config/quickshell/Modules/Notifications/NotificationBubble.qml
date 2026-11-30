import QtQuick
import "../../Core/Components" as Components
import "../../Core/Utils/Morph.js" as Morph

// A bubble born from a seed: a small blob hidden in the capsule (the island's, or the Convex
// notch's body), that comes out of it and grows until it surrounds its content (a notification's
// icon and text), then folds back into it.
//
// The frame's EdgeMorph with the host's seed (`seedRect`) instead of a sliver of the frame's band:
// the same timeline, curves and durations, the content and its container on one course, and the
// content sharp on every frame (drawn at its scaled size inside a layer of the open rect's size,
// busy only). The content scales about the middle of its top side, the side facing the capsule.
// Both rectangles are live (the capsule changes size, the stack slides up): the morph follows
// them. Born and dismissed in the same turn, it tells foldDone at once.
Components.EdgeMorph {
    edge: Morph.TOP_EDGE
    along: 0.5
}
