// Copied optional grid refinements; unspecified and explicitly cleared differ.
module ui::style;
import ui::layout;
alias gs=module ui::layout;
fn Refinement Refinement.with_grid_options(self,gs::GridOptions value){self.values.grid_options=value;self.fields|=1UL<<50;return self;}
fn Refinement Refinement.with_grid_column(self,gs::GridRange value){self.values.grid_column=value;self.fields|=1UL<<51;return self;}
fn Refinement Refinement.with_grid_row(self,gs::GridRange value){self.values.grid_row=value;self.fields|=1UL<<52;return self;}
fn Refinement Refinement.with_grid_align_items(self,gs::Align value){self.values.grid_align_items=value;self.fields|=1UL<<53;return self;}
fn Refinement Refinement.with_grid_justify_items(self,gs::Align value){self.values.grid_justify_items=value;self.fields|=1UL<<54;return self;}
fn Refinement Refinement.with_grid_align_self(self,gs::Align value){self.values.grid_align_self=value;self.fields|=1UL<<55;return self;}
fn Refinement Refinement.with_grid_justify_self(self,gs::Align value){self.values.grid_justify_self=value;self.fields|=1UL<<56;return self;}
fn Refinement Refinement.grid(self,gs::GridTracks columns,gs::GridTracks rows={},float column_gap=0,float row_gap=0)
{return self.with_container(Container.GRID).with_reverse(false).with_wrap(Wrap.NONE).with_gap(column_gap).with_line_gap(row_gap).with_grid_options({.columns=columns,.rows=rows,.enabled=true});}
fn Refinement Refinement.block(self,float padding=0)
{return self.with_container(Container.BLOCK).with_reverse(false).with_wrap(Wrap.NONE).with_padding(padding).with_gap(0).with_line_gap(0).with_grid_options({});}
