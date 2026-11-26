// Real grid/block containers over the existing checked Taffy frame route.
module ui::elements;
import ui::layout,std::math;
alias gr=module ui::layout;
fn Element? Element.grid(self,gr::GridTracks columns,gr::GridTracks rows={},float column_gap=0,float row_gap=0)
{
    columns.validate()!;rows.validate()!;
    if(!math::is_finite(column_gap)||column_gap<0||!math::is_finite(row_gap)||row_gap<0)return INVALID_ELEMENT~;
    self.is_container=true;self.is_grid=true;self.is_block=false;self.is_row=false;
    self.reverses=false;self.wraps=false;self.wrap_reverses=false;
    self.grid_options={.columns=columns,.rows=rows,.enabled=true};
    self.gap=column_gap;self.line_gap=row_gap;return self;
}
fn Element? Element.grid_auto(self,gr::GridTracks columns,gr::GridTracks rows,gr::GridFlow flow=gr::GridFlow.ROW)
{
    columns.validate()!;rows.validate()!;
    if(!self.is_grid || (uint)flow>(uint)gr::GridFlow.COLUMN_DENSE)return INVALID_ELEMENT~;
    self.grid_options.auto_columns=columns;self.grid_options.auto_rows=rows;self.grid_options.flow=flow;return self;
}
fn Element? Element.grid_place(self,gr::GridRange column,gr::GridRange row={})
{ column.start.validate()!;column.end.validate()!;row.start.validate()!;row.end.validate()!;self.grid_column=column;self.grid_row=row;return self; }
fn Element? Element.grid_align(self,gr::Align items,gr::Align justify_items=gr::Align.STRETCH)
{
    if(!self.is_grid || (uint)items>(uint)gr::Align.STRETCH || (uint)justify_items>(uint)gr::Align.STRETCH)return INVALID_ELEMENT~;
    self.grid_align_items=items;self.grid_justify_items=justify_items;return self;
}
fn Element? Element.grid_self(self,gr::Align align,gr::Align justify=gr::Align.STRETCH)
{
    if((uint)align>(uint)gr::Align.STRETCH || (uint)justify>(uint)gr::Align.STRETCH)return INVALID_ELEMENT~;
    self.grid_align_self=align;self.grid_justify_self=justify;return self;
}
fn Element Element.block(self,float padding=0)
{
    self.is_container=true;self.is_grid=false;self.is_block=true;self.is_row=false;
    self.reverses=false;self.wraps=false;self.wrap_reverses=false;self.grid_options={};self.padding=padding;self.gap=0;self.line_gap=0;return self;
}
fn bool valid_grid_element(Element e) @private
{
    if((e.is_grid&&e.is_block)||((e.is_grid||e.is_block)&&(!e.is_container||e.wraps||e.reverses)))return false;
    if((uint)e.grid_align_items>(uint)gr::Align.STRETCH || (uint)e.grid_justify_items>(uint)gr::Align.STRETCH ||
       (uint)e.grid_align_self>(uint)gr::Align.STRETCH || (uint)e.grid_justify_self>(uint)gr::Align.STRETCH)return false;
    if(catch e.grid_options.validate())return false;
    if(catch e.grid_column.start.validate())return false;if(catch e.grid_column.end.validate())return false;
    if(catch e.grid_row.start.validate())return false;if(catch e.grid_row.end.validate())return false;
    return true;
}
fn bool has_grid_placement(Element* e) @private =>
    e.grid_column.start.kind!=gr::GridPlacementKind.AUTO || e.grid_column.end.kind!=gr::GridPlacementKind.AUTO ||
    e.grid_row.start.kind!=gr::GridPlacementKind.AUTO || e.grid_row.end.kind!=gr::GridPlacementKind.AUTO;
