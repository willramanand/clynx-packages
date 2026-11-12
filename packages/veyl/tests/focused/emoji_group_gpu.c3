import emoji_group_pixel_checks, std::io;
fn int main()
{ if(catch err=emoji_group_pixel_checks::run()) { std::io::eprintfn("Emoji group GPU failed: %s",err); return 1; } return 0; }
