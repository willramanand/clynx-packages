<* doc contract: import gpu; ui::elements::raw::X *>
module fw::app;
import ui::elements @norecurse, std::io;
import stdx::text;
import fw::util;
/* outer /* nested: import gpu; */ still comment: ui::elements::raw::X */
char[*] LOGO = $embed("framework/fw/assets/logo.png");
fn void run()
{
    ui::elements::thing();
    io::printn("import ui::elements::raw; gpu::Device");
    String s = `raw ``import gpu;`` ui::elements::raw::handle`;
    char c = '"';
    char d = '\'';
    std::io::printn("x");
    fw::util::help();
}
