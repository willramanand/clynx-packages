// Private native font-set aggregation follows selected pinned GPUI add_fonts
// collection construction, Zed Industries, Apache-2.0. No font installation.
module platform::windows::dwrite @private;
import text @public, platform::windows::dwrite::slots @public;
Guid font_collection1_guid={0x53585141,0xd9f8,0x4095,{0x83,0x21,0xd7,0x3c,0xf6,0xbd,0x11,0x6c}};
fn bool append_source_set(Object* builder,Object* collection)
{
    Object* extended; Object* set;
    defer { release(&set); release(&extended); }
    int status=((QueryObject)collection.table[0])(collection,&font_collection1_guid,&extended);
    if (!acquired(status,extended)) return false;
    status=((CreateObject)extended.table[slots::IDWRITEFONTCOLLECTION1_GETFONTSET])(extended,&set);
    if (!acquired(status,set)) return false;
    return ((AddFile)builder.table[slots::IDWRITEFONTSETBUILDER_ADDFONTSET])(builder,set)>=0;
}
fn bool FontCollection.open_sources(&self,Object*[] sources)
{
    if (self.factory || sources.len>text::FONT_SET_FILE_LIMIT+1) return false;
    int status=create_factory(0,&factory5_guid,&self.factory);
    if (!acquired(status,self.factory)) return false;
    Object* builder; Object* set;
    defer { release(&set); release(&builder); }
    status=((CreateObject)self.factory.table[slots::IDWRITEFACTORY5_CREATEFONTSETBUILDER])(self.factory,&builder);
    if (!acquired(status,builder)) return false;
    foreach (source : sources) if (!source || !append_source_set(builder,source)) return false;
    status=((CreateObject)builder.table[slots::IDWRITEFONTSETBUILDER_CREATEFONTSET])(builder,&set);
    if (!acquired(status,set)) return false;
    status=((CollectionFromSet)self.factory.table[slots::IDWRITEFACTORY3_CREATEFONTCOLLECTIONFROMFONTSET])(self.factory,set,&self.collection);
    return acquired(status,self.collection);
}
fn bool FontCollection.open_system(&self)
{
    if (self.factory) return false;
    int status=create_factory(0,&factory5_guid,&self.factory);
    if (!acquired(status,self.factory)) return false;
    status=((GetCollection)self.factory.table[slots::IDWRITEFACTORY_GETSYSTEMFONTCOLLECTION])(self.factory,&self.collection,0);
    return acquired(status,self.collection);
}

module text::backend;
import text, platform::windows::dwrite @public;
alias dw=module platform::windows::dwrite;
fn bool FontData.open_sources(&self,FontData[] sources)
{
    if (self.state || sources.len>text::FONT_SET_FILE_LIMIT+1) return false;
    dw::Object*[text::FONT_SET_FILE_LIMIT+1] collections;
    foreach (i,source : sources)
    {
        dw::FontCollection* file=source.state;
        if (!file || !file.collection) return false;
        collections[i]=file.collection;
    }
    dw::FontCollection* state=mem::new(dw::FontCollection);
    if (!state.open_sources(collections[:sources.len])) { state.close(); mem::free(state); return false; }
    self.state=state; return true;
}
fn bool FontData.open_system(&self)
{
    if (self.state) return false;
    dw::FontCollection* state=mem::new(dw::FontCollection);
    if (!state.open_system()) { state.close(); mem::free(state); return false; }
    self.state=state; return true;
}
