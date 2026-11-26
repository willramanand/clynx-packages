module font_checks;
import text @public, gpui, ui, ui::elements @public, std::io, libc;
alias el=module ui::elements;
fn void check(bool value,String message)
{ if (!value) { io::eprintfn("FONT V128 CHECK FAILED: %s",message); libc::exit(1); } }
macro bool @fault_is(#expression,fault expected)
{ if (catch err=#expression) return err == expected; return false; }
fn void run()
{
    text::Font zero; text::Font canonical=zero.canonical()!!;
    check(text::same_font(canonical,text::font()!!),"Empty selector canonicalizes to explicit system font");
    char[5] family={'A','r','i','a','l'};
    text::Font selected=text::font((String)family[..],700,text::Slant.ITALIC,text::Stretch.CONDENSED)!!;
    family[0]='Z'; char[128] output;
    check(selected.copy_family(output[..])!! == 5 && (String)output[:5] == "Arial" && selected.weight == 700,"Selector owns family bytes and copied face attributes");
    text::Font noisy=selected; noisy.storage[100]='x';
    check(text::same_font(noisy.canonical()!!,selected),"Unused storage bytes cannot alter canonical font identity");
    noisy.length=128;
    check(@fault_is(noisy.canonical(),text::INVALID_TEXT),"Forged family length rejects before slice access");
    noisy=selected; noisy.weight=1000;
    check(@fault_is(noisy.canonical(),text::INVALID_TEXT),"Out-of-range weight rejects");
    check(@fault_is(text::font(""),text::INVALID_TEXT) && @fault_is(text::font("bad\nfamily"),text::INVALID_TEXT),"Empty/control family names reject");
    char[2] bad={0xc0,0x80};
    check(@fault_is(text::font((String)bad[..]),text::INVALID_TEXT),"Family validation uses strict UTF8");
    text::Font unicode=text::font("日本語")!!;
    check(unicode.copy_family(output[..])!! == 9 && (String)output[:9] == "日本語","Unicode family names remain exact copied bytes");
    gpui::App app; app.init()!!; el::Tree tree; tree.init(&app)!!;
    tree.@frame({0,0,100,40},el::box((el::Key)1,0).column(0,0); el::Frame frame)
    {
        check(@fault_is(frame.add(frame.root()!!,el::box((el::Key)2,20).shaped_label("X",18,ui::rgb(0xffffff)).font(noisy)),text::INVALID_TEXT),"Bad selector rejects before node admission");
        el::Node node=frame.add(frame.root()!!,el::box((el::Key)2,20).shaped_label("X",18,ui::rgb(0xffffff)).font(selected))!!;
        selected.storage[0]='?';
        check(frame.tree.state.nodes[node.index].style.font_face.storage[0] == 'A',"Frame captures canonical selector by value independently of caller");
    }!!;
    tree.close()!!; app.close()!!;
    io::printn("Font V128 portable checks passed: copied UTF8 families, canonical defaults/face keys, bounded validation and atomic Frame admission");
}
