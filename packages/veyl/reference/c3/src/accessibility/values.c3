// GPUI window/a11y.rs, element.rs and elements/div.rs at
// f0d896f2c18a543335eb155f729d36b624695591 (Zed Industries, Apache-2.0).
// Roles/actions/properties follow AccessKit0.24.1 common/src/lib.rs
// Copyright2021 The AccessKit Authors; MIT license selected (LICENSE.AccessKit-MIT).
// Derived schema: Copyright2018 The Chromium Authors, BSD (LICENSE.chromium).
// Original bounded C3 model;
// enum values are source identities, not a native ABI or provider binding.
module accessibility;
import gpui @public;
excuse { CLOSED, MOVED, BUSY, STALE_FRAME, STALE_NODE, STALE_SCOPE, INVALID_NODE,
    INVALID_PROPERTY, INVALID_SNAPSHOT, INVALID_REQUEST, INVALID_OUTPUT,
    CAPACITY, UNBALANCED_FRAME, DUPLICATE_NODE, INVALID_FOCUS, INACTIVE,
    NO_SNAPSHOT, MISSING_PROPERTY, GENERATION_EXHAUSTED }
const NODE_LIMIT=256;
const TEXT_LIMIT=65536;
const PROPERTY_TEXT_LIMIT=4096;
const CHARACTER_LIMIT=8192;
const RELATION_LIMIT=256;
const LISTENER_LIMIT=256;
const DEPTH_LIMIT=64;
const REQUEST_TEXT_LIMIT=2048;
typedef NodeId=ulong;
const NodeId ROOT=(NodeId)0;
enum Role : uint { UNKNOWN, TEXT_RUN, CELL, LABEL, IMAGE, LINK, ROW, LIST_ITEM, LIST_MARKER, TREE_ITEM, LIST_BOX_OPTION, MENU_ITEM, MENU_LIST_OPTION, PARAGRAPH, GENERIC_CONTAINER, CHECK_BOX, RADIO_BUTTON, TEXT_INPUT, BUTTON, DEFAULT_BUTTON, PANE, ROW_HEADER, COLUMN_HEADER, ROW_GROUP, LIST, TABLE, LAYOUT_TABLE_CELL, LAYOUT_TABLE_ROW, LAYOUT_TABLE, SWITCH, MENU, MULTILINE_TEXT_INPUT, SEARCH_INPUT, DATE_INPUT, DATE_TIME_INPUT, WEEK_INPUT, MONTH_INPUT, TIME_INPUT, EMAIL_INPUT, NUMBER_INPUT, PASSWORD_INPUT, PHONE_NUMBER_INPUT, URL_INPUT, ABBR, ALERT, ALERT_DIALOG, APPLICATION, ARTICLE, AUDIO, BANNER, BLOCKQUOTE, CANVAS, CAPTION, CARET, CODE, COLOR_WELL, COMBO_BOX, EDITABLE_COMBO_BOX, COMPLEMENTARY, COMMENT, CONTENT_DELETION, CONTENT_INSERTION, CONTENT_INFO, DEFINITION, DESCRIPTION_LIST, DETAILS, DIALOG, DISCLOSURE_TRIANGLE, DOCUMENT, EMBEDDED_OBJECT, EMPHASIS, FEED, FIGURE_CAPTION, FIGURE, FOOTER, FORM, GRID, GRID_CELL, GROUP, HEADER, HEADING, IFRAME, IFRAME_PRESENTATIONAL, IME_CANDIDATE, KEYBOARD, LEGEND, LINE_BREAK, LIST_BOX, LOG, MAIN, MARK, MARQUEE, MATH, MENU_BAR, MENU_ITEM_CHECK_BOX, MENU_ITEM_RADIO, MENU_LIST_POPUP, METER, NAVIGATION, NOTE, PLUGIN_OBJECT, PROGRESS_INDICATOR, RADIO_GROUP, REGION, ROOT_WEB_AREA, RUBY, RUBY_ANNOTATION, SCROLL_BAR, SCROLL_VIEW, SEARCH, SECTION, SECTION_FOOTER, SECTION_HEADER, SLIDER, SPIN_BUTTON, SPLITTER, STATUS, STRONG, SUGGESTION, SVG_ROOT, TAB, TAB_LIST, TAB_PANEL, TERM, TIME, TIMER, TITLE_BAR, TOOLBAR, TOOLTIP, TREE, TREE_GRID, VIDEO, WEB_VIEW, WINDOW, PDF_ACTIONABLE_HIGHLIGHT, PDF_ROOT, GRAPHICS_DOCUMENT, GRAPHICS_OBJECT, GRAPHICS_SYMBOL, DOC_ABSTRACT, DOC_ACKNOWLEDGEMENTS, DOC_AFTERWORD, DOC_APPENDIX, DOC_BACK_LINK, DOC_BIBLIO_ENTRY, DOC_BIBLIOGRAPHY, DOC_BIBLIO_REF, DOC_CHAPTER, DOC_COLOPHON, DOC_CONCLUSION, DOC_COVER, DOC_CREDIT, DOC_CREDITS, DOC_DEDICATION, DOC_ENDNOTE, DOC_ENDNOTES, DOC_EPIGRAPH, DOC_EPILOGUE, DOC_ERRATA, DOC_EXAMPLE, DOC_FOOTNOTE, DOC_FOREWORD, DOC_GLOSSARY, DOC_GLOSS_REF, DOC_INDEX, DOC_INTRODUCTION, DOC_NOTE_REF, DOC_NOTICE, DOC_PAGE_BREAK, DOC_PAGE_FOOTER, DOC_PAGE_HEADER, DOC_PAGE_LIST, DOC_PART, DOC_PREFACE, DOC_PROLOGUE, DOC_PULLQUOTE, DOC_QNA, DOC_SUBTITLE, DOC_TIP, DOC_TOC, LIST_GRID, TERMINAL }
enum Action : uint { CLICK, FOCUS, BLUR, COLLAPSE, EXPAND, CUSTOM_ACTION, DECREMENT, INCREMENT,
    HIDE_TOOLTIP, SHOW_TOOLTIP, REPLACE_SELECTED_TEXT, SCROLL_DOWN, SCROLL_LEFT, SCROLL_RIGHT,
    SCROLL_UP, SCROLL_INTO_VIEW, SCROLL_TO_POINT, SET_SCROLL_OFFSET, SET_TEXT_SELECTION,
    SET_SEQUENTIAL_FOCUS_NAVIGATION_STARTING_POINT, SET_VALUE, SHOW_CONTEXT_MENU }
enum StringProperty : uint { LABEL, DESCRIPTION, VALUE, ACCESS_KEY, AUTHOR_ID, CLASS_NAME, FONT_FAMILY,
    HTML_TAG, INNER_HTML, KEYBOARD_SHORTCUT, LANGUAGE, PLACEHOLDER, ROLE_DESCRIPTION, STATE_DESCRIPTION,
    TOOLTIP, URL, ROW_INDEX_TEXT, COLUMN_INDEX_TEXT, BRAILLE_LABEL, BRAILLE_ROLE_DESCRIPTION }
enum NumberProperty : uint { SCROLL_X, SCROLL_X_MIN, SCROLL_X_MAX, SCROLL_Y, SCROLL_Y_MIN, SCROLL_Y_MAX,
    VALUE, MIN, MAX, STEP, JUMP }
enum IndexProperty : uint { ROW_COUNT, COLUMN_COUNT, ROW_INDEX, COLUMN_INDEX, ROW_SPAN, COLUMN_SPAN,
    LEVEL, SIZE_OF_SET, POSITION_IN_SET }
enum Flag : uint { HIDDEN, MULTISELECTABLE, REQUIRED, VISITED, BUSY, LIVE_ATOMIC, MODAL, TOUCH_TRANSPARENT,
    READ_ONLY, DISABLED, ITALIC, CLIPS_CHILDREN, IS_LINE_BREAKING_OBJECT, IS_PAGE_BREAKING_OBJECT,
    IS_SPELLING_ERROR, IS_GRAMMAR_ERROR, IS_SEARCH_MATCH, IS_SUGGESTION }
enum Toggled : uint { FALSE, TRUE, MIXED }
enum Orientation : uint { HORIZONTAL, VERTICAL }
enum Live : uint { OFF, POLITE, ASSERTIVE }
enum TextDirection : uint { LEFT_TO_RIGHT, RIGHT_TO_LEFT, TOP_TO_BOTTOM, BOTTOM_TO_TOP }
enum RelationKind : uint { CONTROLS, DETAILS, DESCRIBED_BY, FLOW_TO, LABELLED_BY }
struct BoolValue { bool present,value; }
struct NumberValue { bool present; double value; }
struct IndexValue { bool present; ulong value; }
struct ToggledValue { bool present; Toggled value; }
struct OrientationValue { bool present; Orientation value; }
struct LiveValue { bool present; Live value; }
struct DirectionValue { bool present; TextDirection value; }
struct Rect { double x,y,width,height; }
struct Point { double x,y; }
struct Geometry { bool present; Rect logical,device; double scale; }
struct TextPosition { NodeId node; uint character; }
struct TextSelection { TextPosition anchor,focus; }
struct TextRef @private { uint offset,length; bool present; }
struct ByteRef @private { uint offset,length; bool present; }
struct Node
{
    NodeId id,parent; ulong incarnation; Role role; bool synthetic;
    uint actions,flags;
    BoolValue selected,expanded; ToggledValue toggled; OrientationValue orientation;
    LiveValue live; DirectionValue direction;
    NumberValue[11] numbers; IndexValue[9] indices; TextRef[20] strings;
    Geometry geometry; ByteRef characters;
    bool has_selection; TextSelection selection;
}
struct Relation { NodeId source,target; RelationKind kind; }
struct Data @private
{
    Node[NODE_LIMIT] nodes; uint count;
    char[TEXT_LIMIT] text; uint text_count;
    char[CHARACTER_LIMIT] characters; uint character_count;
    Relation[RELATION_LIMIT] relations; uint relation_count;
    NodeId real_focus,reported_focus; bool has_focus,has_active_descendant; NodeId active_descendant;
}
// A reader snapshot owns copied values only. Keep its storage alive while using
// its borrowed strings; it neither retains Store/App nor supplies thread safety.
struct Snapshot { ulong tree,revision; uint thread; Data data; }
struct NodeStamp { ulong tree,revision; NodeId id; ulong incarnation; }
struct Store { Store* anchor; gpui::App* app; ulong app_identity,identity; State* state; bool closed; }
struct Frame { Store* store; ulong identity,serial; }
struct StoreStatus { bool enabled,requested,active,building,needs_initial; ulong revision; }
enum DataKind : uint { NONE, CUSTOM_ACTION, VALUE, NUMERIC_VALUE, SCROLL_UNIT, SCROLL_HINT,
    SCROLL_TO_POINT, SCROLL_OFFSET, TEXT_SELECTION }
enum ScrollUnit : uint { ITEM, PAGE }
enum ScrollHint : uint { TOP_LEFT, BOTTOM_RIGHT, TOP_EDGE, BOTTOM_EDGE, LEFT_EDGE, RIGHT_EDGE }
struct ActionData
{
    DataKind kind; int custom_id; double number; Point point;
    ScrollUnit unit; ScrollHint hint; TextSelection selection;
    char[REQUEST_TEXT_LIMIT] value; uint length;
}
struct ActionRequest { NodeStamp target; Action action; ActionData data; }
enum Builtin : uint { NONE, CLICK, FOCUS, BLUR }
struct Dispatch { bool delivered; Builtin fallback; NodeStamp target; Point logical_point; }
struct ActionScope @private { Store* store; ulong identity,serial,revision; uint listener; }
alias DeliverFn @private=fn void?(void* capture,Store* store,ActionScope scope,ActionRequest request);
alias DropFn @private=fn void(void* capture);
struct Listener @private { NodeId node; Action action; void* capture; void* payload; typeid value_type; DeliverFn deliver; DropFn drop; }
struct Listeners @private { Listener[LISTENER_LIMIT] items; uint count; }
struct Draft @private
{
    Snapshot* snapshot; Listeners* listeners;
    NodeId[DEPTH_LIMIT] stack; uint depth;
    ulong serial,prepared_incarnation; bool active,prepared,publish; fault error;
}
struct State @private
{
    Snapshot* current; Listeners* listeners; Draft* draft;
    ulong frame_serial,revision,incarnation,invocation;
    uint running_listener;
    bool forced_disabled,requested,needs_initial,delivering,dropping;
}
