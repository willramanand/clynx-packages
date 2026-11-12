module fractional_element_checks;
import text, ui, ui::elements, ui::dynamic, gpui, fractional_text_checks, std::io;
alias el=module ui::elements;
alias dynamic=module ui::dynamic;
alias checks=module fractional_text_checks;
fn void run()
{
    el::Element plain=el::box((el::Key)1,20).shaped_label("m0",15.5f,ui::rgb(0xffffff));
    text::TextRun[1] runs={{.length=2,.color=ui::rgb(0xffffff)}};
    el::Element styled=el::box((el::Key)2,20).styled_label("m0",15.5f,runs[..]);
    el::Element editor=el::box((el::Key)3,20).text_field((ui::Action)1,"m0",15.5f,{1,1},ui::rgb(0xffffff));
    checks::check(plain.font_size==15.5f && styled.font_size==15.5f && editor.font_size==15.5f,"Public shaped, styled and editor descriptions preserve fractional sizes");
    gpui::App app; app.init()!!; dynamic::Registry registry; registry.init(&app)!!;
    dynamic::AnyElement owned=registry.element(editor)!!;
    editor.font_size=31;
    float[7] invalid={0,-0.0f,-1,128.0001f,bitcast(0x7fc00000U,float),bitcast(0x7f800000U,float),bitcast(0xff800000U,float)};
    foreach (size : invalid)
    {
        plain.font_size=size;
        checks::check(checks::@fault_is(registry.element(plain),el::INVALID_ELEMENT),"Invalid float size rejects before owned description publication");
    }
    owned.release()!!; registry.close()!!; app.close()!!;
    io::printn("Fractional elements V196 values passed: exact copied description sizes and invalid owned admission");
}
