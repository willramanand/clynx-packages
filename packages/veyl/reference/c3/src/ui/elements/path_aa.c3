module ui::elements;
import ui::path;
fn void? CustomContext.path_aa(self,ui::path::Path path,ui::path::Point origin,ui::Color color)
{
    NodeData* node=custom_scope(self)!;
    if(self.step!=CustomStep.PAINT)return WRONG_PHASE~;
    origin.x+=node.bounds.x;origin.y+=node.bounds.y;
    self.frame.tree.state.staging.path_aa(path,origin,color,self.frame.tree.state.device_scale)!;
}
