// Independent facts from AccessKit tag accesskit-v0.24.1/common/src/lib.rs
// Role62ff, Action289ff, TextPosition771ff, CharacterLengths2025ff,
// ActionData2926ff. GPUI window/a11y.rs ROOT_NODE_ID is zero.
module accessibility_source_facts;
import accessibility, std::io, libc;
alias ax=module accessibility;
fn void check(bool value,String message) { if (!value) { io::eprintfn("ACCESSIBILITY SOURCE FACT FAILED: %s",message); libc::exit(1); } }
fn void run()
{
    check((ulong)ax::ROOT==0 && (uint)ax::Role.UNKNOWN==0 && (uint)ax::Role.TEXT_RUN==1 &&
        (uint)ax::Role.GENERIC_CONTAINER==14 && (uint)ax::Role.TEXT_INPUT==17 && (uint)ax::Role.BUTTON==18 &&
        (uint)ax::Role.WINDOW==133 && (uint)ax::Role.TERMINAL==181,"Pinned182-role identities match independent source ordinals");
    check((uint)ax::Action.CLICK==0 && (uint)ax::Action.FOCUS==1 && (uint)ax::Action.CUSTOM_ACTION==5 &&
        (uint)ax::Action.SET_TEXT_SELECTION==18 && (uint)ax::Action.SET_VALUE==20 && (uint)ax::Action.SHOW_CONTEXT_MENU==21,
        "Pinned22-action identities match independent source ordinals");
    check((uint)ax::Toggled.FALSE==0 && (uint)ax::Toggled.TRUE==1 && (uint)ax::Toggled.MIXED==2 &&
        (uint)ax::Orientation.HORIZONTAL==0 && (uint)ax::Orientation.VERTICAL==1 &&
        (uint)ax::ScrollUnit.ITEM==0 && (uint)ax::ScrollUnit.PAGE==1 && (uint)ax::ScrollHint.RIGHT_EDGE==5,
        "Optional state/scroll identities preserve AccessKit discriminants");
    // Independent FNV64 byte-fold oracle for the explicitly C3 ID adaptation;
    // these values are intentionally not Rust DefaultHasher compatibility.
    check(ax::child_id(ax::ROOT,42)==(ax::NodeId)4098100988957907311 &&
        ax::synthetic_id(ax::ROOT,42)==(ax::NodeId)13217642295202169597 &&
        ax::child_id((ax::NodeId)1,42)==(ax::NodeId)7714942767211537334,
        "C3 stable key derivation is deterministic and separates parent/synthetic namespaces");
    ax::ActionData none;
    check(none.valid(ax::Action.CLICK) && !none.valid(ax::Action.CUSTOM_ACTION) && !none.valid(ax::Action.SET_VALUE) &&
        !none.valid(ax::Action.SET_TEXT_SELECTION),"Actions with required payloads do not accept missing data");
    ax::ActionData numeric={.kind=ax::DataKind.NUMERIC_VALUE,.number=-7.25};
    check(numeric.valid(ax::Action.SET_VALUE) && !numeric.valid(ax::Action.REPLACE_SELECTED_TEXT),"SetValue permits numeric payload; ReplaceSelectedText requires a string");
    ax::ActionData custom={.kind=ax::DataKind.CUSTOM_ACTION,.custom_id=-7};
    check(custom.valid(ax::Action.CUSTOM_ACTION) && !custom.valid(ax::Action.CLICK),"Custom action IDs are source signed32-bit values");
    ax::ActionData hint={.kind=ax::DataKind.SCROLL_HINT,.hint=ax::ScrollHint.BOTTOM_RIGHT};
    check(hint.valid(ax::Action.SCROLL_INTO_VIEW) && !hint.valid(ax::Action.SCROLL_DOWN),"ScrollHint belongs to ScrollIntoView, not directional scrolling");
    io::printn("Accessibility V210 independent pinned facts passed: AccessKit0.24.1 roles/actions/state ordinals and required payload distinctions");
}
