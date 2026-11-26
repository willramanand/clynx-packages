// CPU reference for the shader's binary triangle coverage and edge ownership.
module ui::path;
fn float edge(Point a,Point b,Point p) @private
{
    float sign=1;
    if (a.x > b.x || (a.x == b.x && a.y > b.y)) { Point swap=a; a=b; b=swap; sign=-1; }
    return sign*((b.x-a.x)*(p.y-a.y)-(b.y-a.y)*(p.x-a.x));
}
fn bool inside_edge(Point a,Point b,Point p) @private
{
    float value=edge(a,b,p);
    return value > 0 || (value == 0 && (b.y < a.y || (b.y == a.y && b.x > a.x)));
}
fn bool Triangle.covers(self,Point point) => inside_edge(self.a,self.b,point) && inside_edge(self.b,self.c,point) && inside_edge(self.c,self.a,point);
