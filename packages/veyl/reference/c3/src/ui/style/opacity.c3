module ui::style;
fn Refinement Refinement.with_opacity(self,float opacity)
{self.values.opacity=opacity;self.fields|=1UL<<(uint)Field.OPACITY;return self;}
