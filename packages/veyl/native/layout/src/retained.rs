//! Original retained-tree adapter over the pinned Taffy kernel. Raw pointers
//! remain private to the bridge; callbacks and C3 IDs live only during a solve.
use super::*;
use taffy::tree::NodeId;

#[repr(C)]
#[derive(Clone,Copy,PartialEq)]
pub struct MeasureMeta { dynamic:u32, width:f32, height:f32 }
struct Cache {
    tree:TaffyTree<(u32,Size<f32>)>,
    ids:Vec<NodeId>, parents:Vec<u32>, metadata:Vec<MeasureMeta>,
    policy:Option<(f32,u32)>,
    // Created, removed, style writes, child writes, callback calls, solves, resets.
    stats:[u64;7],
}
impl Cache {
    fn new()->Self {
        let mut tree=TaffyTree::new();tree.disable_rounding();
        Self{tree,ids:Vec::new(),parents:Vec::new(),metadata:Vec::new(),policy:None,stats:[0;7]}
    }
    fn reset(&mut self) {
        if !self.ids.is_empty(){self.stats[6]=self.stats[6].saturating_add(1);}
        self.tree.clear();self.ids.clear();self.parents.clear();self.metadata.clear();self.policy=None;
    }
    fn solve(&mut self,nodes:&[RichNode],metadata:&[MeasureMeta],available:Size<AvailableSpace>,
        policy:(f32,u32),callback:MeasureFn,context:*mut c_void)->Result<Vec<BoxBounds>,i32> {
        // Complete copied-packet validation before touching the retained graph.
        let mut children=vec![Vec::new();nodes.len()];
        let mut depths=vec![0;nodes.len()];
        let mut styles=Vec::with_capacity(nodes.len());
        let mut parents=Vec::with_capacity(nodes.len());
        for (i,node) in nodes.iter().enumerate() {
            if (i==0 && node.parent!=u32::MAX)||(i>0 && node.parent as usize>=i){return Err(1);}
            if i>0 {
                let parent=node.parent as usize;depths[i]=depths[parent]+1;
                if depths[i]>DEPTH_LIMIT{return Err(1);}
                children[parent].push(i);
            }
            let meta=metadata[i];
            if meta.dynamic>1 || !nonnegative(meta.width)||!nonnegative(meta.height){return Err(1);}
            styles.push(style(&node.style)?);parents.push(node.parent);
        }
        let topology=self.parents!=parents;
        let mut changed=Vec::new();
        if topology {
            // Children are ordered by packet index. A changed edge affects the
            // ordered child lists of its old and new parents, including growth
            // and removal. Unchanged subtrees keep their relations and caches.
            changed.resize(self.parents.len().max(parents.len()),false);
            for i in 1..changed.len() {
                let old=self.parents.get(i);let new=parents.get(i);
                if old!=new {
                    if let Some(&parent)=old {changed[parent as usize]=true;}
                    if let Some(&parent)=new {changed[parent as usize]=true;}
                }
            }
            // Detach all changed old lists before any attachment, so moving a
            // subtree cannot leave a duplicate parent or an intermediate cycle.
            for (i,&id) in self.ids.iter().enumerate() {
                if changed[i] && self.tree.child_count(id)!=0 {
                    self.tree.set_children(id,&[]).map_err(|_|2)?;
                    self.stats[3]=self.stats[3].saturating_add(1);
                }
            }
            while self.ids.len()>nodes.len() {
                self.tree.remove(self.ids.pop().unwrap()).map_err(|_|2)?;
                self.stats[1]=self.stats[1].saturating_add(1);
            }
            while self.ids.len()<nodes.len() {
                let i=self.ids.len();
                self.ids.push(self.tree.new_leaf_with_context(styles[i].clone(),(i as u32,Size::ZERO)).map_err(|_|2)?);
                self.stats[0]=self.stats[0].saturating_add(1);
            }
        }
        for (i,style) in styles.into_iter().enumerate() {
            let id=self.ids[i];
            if self.tree.style(id).map_err(|_|2)?!=&style {
                self.tree.set_style(id,style).map_err(|_|2)?;
                self.stats[2]=self.stats[2].saturating_add(1);
            }
            // Dynamic callbacks may depend on arbitrary host state. Intrinsic
            // leaves can cache only with unchanged metadata and device policy.
            if metadata[i].dynamic!=0 || self.metadata.get(i)!=Some(&metadata[i]) || self.policy!=Some(policy) {
                self.tree.mark_dirty(id).map_err(|_|2)?;
            }
        }
        if topology {
            for i in (0..nodes.len()).rev() {
                if changed[i] && !children[i].is_empty() {
                    let ids:Vec<_>=children[i].iter().map(|&child|self.ids[child]).collect();
                    self.tree.set_children(self.ids[i],&ids).map_err(|_|2)?;
                    self.stats[3]=self.stats[3].saturating_add(1);
                }
            }
        }
        self.parents=parents;self.metadata=metadata.to_vec();self.policy=Some(policy);
        let mut delivery=Delivery{callback,context,calls:0};
        self.stats[5]=self.stats[5].saturating_add(1);
        let depth=depths.iter().copied().max().unwrap_or(0);
        let result=layout_tree_boxes(&mut self.tree,&self.ids,depth,available,Some(deliver),&mut delivery as *mut _ as *mut c_void);
        self.stats[4]=self.stats[4].saturating_add(delivery.calls);
        result
    }
}
struct Delivery { callback:MeasureFn,context:*mut c_void,calls:u64 }
unsafe extern "C" fn deliver(input:*const Measurement,output:*mut MeasuredSize,context:*mut c_void)->i32 {
    let state=&mut *(context as *mut Delivery);state.calls=state.calls.saturating_add(1);
    match state.callback {Some(callback)=>callback(input,output,state.context),None=>1}
}

#[no_mangle]
pub extern "C" fn gpui_c3_layout_cache_abi(field:u32)->u32 {
    match field {0=>5,1=>std::mem::size_of::<MeasureMeta>() as u32,2=>std::mem::align_of::<MeasureMeta>() as u32,
        3=>std::mem::offset_of!(MeasureMeta,width) as u32,
        4=>LIMIT as u32,5=>DEPTH_LIMIT as u32,_=>0}
}
#[no_mangle]
pub extern "C" fn gpui_c3_layout_cache_create(version:u32)->*mut c_void {
    if version!=1{return std::ptr::null_mut();}Box::into_raw(Box::new(Cache::new())) as *mut c_void
}
#[no_mangle]
pub unsafe extern "C" fn gpui_c3_layout_cache_destroy(cache:*mut c_void) {
    if !cache.is_null(){drop(Box::from_raw(cache as *mut Cache));}
}
#[no_mangle]
pub unsafe extern "C" fn gpui_c3_layout_cache_reset(cache:*mut c_void) {
    if !cache.is_null(){(*(cache as *mut Cache)).reset();}
}
#[no_mangle]
pub unsafe extern "C" fn gpui_c3_layout_cache_stats(version:u32,cache:*mut c_void,output:*mut u64,capacity:u32)->i32 {
    if version!=1 || cache.is_null() || output.is_null() || capacity<7{return 1;}
    std::ptr::copy_nonoverlapping((*(cache as *mut Cache)).stats.as_ptr(),output,7);0
}
#[no_mangle]
pub unsafe extern "C" fn gpui_c3_layout_compute_cached_v4(version:u32,cache:*mut c_void,nodes:*const RichNode,
    metadata:*const MeasureMeta,count:u32,space:*const Space,scale:f32,snap:u32,callback:MeasureFn,context:*mut c_void,
    output:*mut BoxBounds,capacity:u32)->i32 {
    // Version admission precedes all pointer access, preserving older exports.
    if version!=4{return 1;}
    if cache.is_null()||nodes.is_null()||metadata.is_null()||space.is_null()||output.is_null()||callback.is_none()||context.is_null()
        ||count==0||count as usize>LIMIT||capacity<count||!scale.is_finite()||scale<=0.0||snap>1{return 1;}
    let width=match decode_space((*space).width_kind,(*space).width){Ok(v)=>v,Err(code)=>return code};
    let height=match decode_space((*space).height_kind,(*space).height){Ok(v)=>v,Err(code)=>return code};
    let cache=&mut *(cache as *mut Cache);
    match catch_unwind(AssertUnwindSafe(||cache.solve(std::slice::from_raw_parts(nodes,count as usize),
        std::slice::from_raw_parts(metadata,count as usize),Size{width,height},(scale,snap),callback,context))) {
        Ok(Ok(bounds))=>copy_out(&bounds,output,capacity),
        Ok(Err(code))=>{cache.reset();code},Err(_)=>{cache.reset();3}
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    struct Sample { sizes:Vec<Size<f32>>,fail:bool }
    unsafe extern "C" fn measure(input:*const Measurement,output:*mut MeasuredSize,context:*mut c_void)->i32 {
        let sample=&*(context as *const Sample);if sample.fail{return 1;}
        let input=&*input;let size=sample.sizes[input.node as usize];
        *output=MeasuredSize{width:if input.known_mask&1!=0{input.known_width}else{size.width},
            height:if input.known_mask&2!=0{input.known_height}else{size.height}};0
    }
    fn packet(parent:u32,width:f32,height:f32)->RichNode {
        let mut node:RichNode=unsafe{std::mem::zeroed()};node.parent=parent;
        // Pixel zero is valid for metrics, while dimension zero tags mean auto.
        let zero=Value{kind:1,value:0.0};let edges=Edges{left:zero,top:zero,right:zero,bottom:zero};
        node.style.padding=edges;node.style.border=edges;node.style.gap_x=zero;node.style.gap_y=zero;
        if width>0.0{node.style.width=Value{kind:1,value:width};}
        if height>0.0{node.style.height=Value{kind:1,value:height};}node
    }
    fn compare(a:&[BoxBounds],b:&[BoxBounds]) {
        assert_eq!(a.len(),b.len());
        for (a,b) in a.iter().zip(b) {
            assert_eq!((a.bounds.x,a.bounds.y,a.bounds.width,a.bounds.height),(b.bounds.x,b.bounds.y,b.bounds.width,b.bounds.height));
            assert_eq!((a.content.left,a.content.top,a.content.right,a.content.bottom),(b.content.left,b.content.top,b.content.right,b.content.bottom));
            assert_eq!((a.border.left,a.border.top,a.border.right,a.border.bottom),(b.border.left,b.border.top,b.border.right,b.border.bottom));
        }
    }
    fn solve(cache:&mut Cache,nodes:&[RichNode],metadata:&[MeasureMeta],sample:&mut Sample)->Vec<BoxBounds> {
        let available=Size{width:AvailableSpace::MaxContent,height:AvailableSpace::MaxContent};
        let context=sample as *mut _ as *mut c_void;
        let actual=cache.solve(nodes,metadata,available,(1.0,0),Some(measure),context).unwrap();
        let parents:Vec<_>=nodes.iter().map(|n|n.parent).collect();
        let styles:Vec<_>=nodes.iter().map(|n|style(&n.style).unwrap()).collect();
        let expected=solve_tree_boxes(&parents,&styles,&vec![Size::ZERO;nodes.len()],available,Some(measure),context).unwrap();
        compare(&actual,&expected);actual
    }
    #[test]
    fn retained_nodes_reconcile_styles_topology_intrinsics_and_dynamic_callbacks() {
        let mut cache=Cache::new();let mut nodes=vec![packet(u32::MAX,0.0,0.0),packet(0,0.0,0.0),packet(0,0.0,0.0)];
        let mut meta=vec![MeasureMeta{dynamic:0,width:30.0,height:10.0};3];
        let mut sample=Sample{sizes:vec![Size{width:30.0,height:10.0};3],fail:false};
        solve(&mut cache,&nodes,&meta,&mut sample);let ids=cache.ids.clone();let calls=cache.stats[4];
        solve(&mut cache,&nodes,&meta,&mut sample);
        assert_eq!(cache.ids,ids);assert_eq!(cache.stats[0],3);assert_eq!(cache.stats[2],0);assert_eq!(cache.stats[4],calls);
        meta[2].width=70.0;sample.sizes[2].width=70.0;
        solve(&mut cache,&nodes,&meta,&mut sample);assert!(cache.stats[4]>calls);assert_eq!(cache.stats[2],0);
        nodes[1].style.height=Value{kind:1,value:42.0};
        solve(&mut cache,&nodes,&meta,&mut sample);assert_eq!(cache.stats[2],1);
        nodes[2].parent=1;solve(&mut cache,&nodes,&meta,&mut sample);assert_eq!(cache.ids,ids);assert_eq!(cache.stats[0],3);
        nodes.pop();meta.pop();sample.sizes.pop();solve(&mut cache,&nodes,&meta,&mut sample);assert_eq!(cache.stats[1],1);
        nodes.push(packet(0,0.0,0.0));meta.push(MeasureMeta{dynamic:1,width:10.0,height:10.0});sample.sizes.push(Size{width:10.0,height:10.0});
        solve(&mut cache,&nodes,&meta,&mut sample);assert_eq!(cache.stats[0],4);
        let calls=cache.stats[4];sample.sizes[2].height=81.0;
        solve(&mut cache,&nodes,&meta,&mut sample);assert!(cache.stats[4]>calls);
    }
    #[test]
    fn retained_graph_matches_fresh_tree_through_many_reconciliations() {
        let mut cache=Cache::new();let mut seed=473u32;
        for round in 0..150 {
            seed=seed.wrapping_mul(1664525).wrapping_add(1013904223);
            let count=(seed as usize%12)+1;let mut nodes=Vec::new();let mut meta=Vec::new();let mut sizes=Vec::new();
            for i in 0..count {
                seed=seed.wrapping_mul(1664525).wrapping_add(1013904223);
                let parent=if i==0{u32::MAX}else{seed%i as u32};
                let mut node=packet(parent,if round%3==0{(seed%100+1) as f32}else{0.0},0.0);
                node.style.direction=seed%4;
                if round%5==0{node.style.display=1;node.style.columns=3;node.style.rows=2;}
                let size=Size{width:(seed%67+1) as f32,height:(seed%29+1) as f32};
                nodes.push(node);meta.push(MeasureMeta{dynamic:0,width:size.width,height:size.height});sizes.push(size);
            }
            solve(&mut cache,&nodes,&meta,&mut Sample{sizes,fail:false});
        }
        assert!(cache.stats[0]>12 && cache.stats[1]>0 && cache.stats[3]>0);
    }
    #[test]
    fn sparse_topology_changes_touch_only_affected_ordered_child_lists() {
        let mut cache=Cache::new();
        let mut nodes=vec![packet(u32::MAX,0.0,0.0)];
        for _ in 0..4 {nodes.push(packet(0,0.0,0.0));}
        for parent in 1..=4 {nodes.push(packet(parent,0.0,0.0));}
        let mut meta=vec![MeasureMeta{dynamic:0,width:30.0,height:10.0};nodes.len()];
        let mut sample=Sample{sizes:vec![Size{width:30.0,height:10.0};nodes.len()],fail:false};
        solve(&mut cache,&nodes,&meta,&mut sample);let ids=cache.ids.clone();
        // Move a leaf between branches. The root and other branches keep their
        // child lists. The donor becomes a leaf, then regains its only child.
        for parent in [3,4] {
            let writes=cache.stats[3];nodes[8].parent=parent;
            solve(&mut cache,&nodes,&meta,&mut sample);
            assert_eq!(cache.stats[3]-writes,3);assert_eq!(cache.ids,ids);
            for i in 0..nodes.len() {
                let expected:Vec<_>=nodes.iter().enumerate().filter(|(_,n)|n.parent==i as u32).map(|(i,_)|cache.ids[i]).collect();
                assert_eq!(cache.tree.children(cache.ids[i]).unwrap(),expected);
            }
        }
        // Append a new branch with a child: only the root and added branch
        // change. Removing them also detaches the disappearing nonleaf.
        let writes=cache.stats[3];
        nodes.push(packet(0,0.0,0.0));nodes.push(packet(9,0.0,0.0));
        meta.resize(nodes.len(),meta[0]);sample.sizes.resize(nodes.len(),sample.sizes[0]);
        solve(&mut cache,&nodes,&meta,&mut sample);
        assert_eq!(cache.stats[3]-writes,3);assert_eq!(&cache.ids[..ids.len()],ids.as_slice());
        let writes=cache.stats[3];nodes.truncate(9);meta.truncate(9);sample.sizes.truncate(9);
        solve(&mut cache,&nodes,&meta,&mut sample);
        assert_eq!(cache.stats[3]-writes,3);assert_eq!(cache.ids,ids);
        let writes=cache.stats[3];let calls=cache.stats[4];
        solve(&mut cache,&nodes,&meta,&mut sample);
        assert_eq!(cache.stats[3],writes);assert_eq!(cache.stats[4],calls);
        assert_eq!(cache.stats[0],11);assert_eq!(cache.stats[1],2);
    }
    #[test]
    fn sparse_reparent_callback_failure_resets_cache_and_preserves_published_boxes() {
        unsafe {
            let handle=gpui_c3_layout_cache_create(1);
            let mut nodes=[packet(u32::MAX,0.0,0.0),packet(0,0.0,0.0),packet(0,0.0,0.0)];
            let meta=[MeasureMeta{dynamic:1,width:10.0,height:10.0};3];
            let space=Space{width_kind:2,height_kind:2,width:0.0,height:0.0};
            let mut sample=Sample{sizes:vec![Size{width:10.0,height:10.0};3],fail:false};
            let context=&mut sample as *mut _ as *mut c_void;
            let mut output=[BoxBounds::default();3];
            assert_eq!(gpui_c3_layout_compute_cached_v4(4,handle,nodes.as_ptr(),meta.as_ptr(),3,&space,1.0,0,Some(measure),context,output.as_mut_ptr(),3),0);
            let previous=output;nodes[2].parent=1;sample.fail=true;
            assert_eq!(gpui_c3_layout_compute_cached_v4(4,handle,nodes.as_ptr(),meta.as_ptr(),3,&space,1.0,0,Some(measure),context,output.as_mut_ptr(),3),4);
            compare(&output,&previous);
            let cache=&*(handle as *const Cache);assert!(cache.ids.is_empty());assert_eq!(cache.stats[6],1);
            sample.fail=false;
            assert_eq!(gpui_c3_layout_compute_cached_v4(4,handle,nodes.as_ptr(),meta.as_ptr(),3,&space,1.0,0,Some(measure),context,output.as_mut_ptr(),3),0);
            compare(&output,&solve(&mut *(handle as *mut Cache),&nodes,&meta,&mut sample));
            gpui_c3_layout_cache_destroy(handle);
        }
    }
    #[test]
    fn private_cache_admission_and_failure_leave_output_atomic_and_recover() {
        unsafe {
            let null=std::ptr::null_mut();let dangling=1usize as *mut c_void;
            assert!(gpui_c3_layout_cache_create(0).is_null());
            assert_eq!(gpui_c3_layout_compute_cached_v4(3,dangling,dangling as _,dangling as _,1,dangling as _,1.0,0,Some(measure),dangling,dangling as _,1),1);
            let handle=gpui_c3_layout_cache_create(1);assert!(!handle.is_null());
            let nodes=[packet(u32::MAX,0.0,0.0)];let meta=[MeasureMeta{dynamic:1,width:10.0,height:10.0}];
            let space=Space{width_kind:2,height_kind:2,width:0.0,height:0.0};
            let mut sample=Sample{sizes:vec![Size{width:10.0,height:10.0}],fail:false};
            let context=&mut sample as *mut _ as *mut c_void;
            let mut output:BoxBounds=std::mem::zeroed();output.bounds.width=999.0;
            assert_eq!(gpui_c3_layout_compute_cached_v4(4,handle,nodes.as_ptr(),meta.as_ptr(),1,&space,1.0,0,Some(measure),context,&mut output,0),1);
            assert_eq!(output.bounds.width,999.0);
            assert_eq!(gpui_c3_layout_compute_cached_v4(4,handle,nodes.as_ptr(),meta.as_ptr(),1,&space,1.0,0,Some(measure),context,&mut output,1),0);
            assert_eq!(output.bounds.width,10.0);sample.fail=true;
            assert_eq!(gpui_c3_layout_compute_cached_v4(4,handle,nodes.as_ptr(),meta.as_ptr(),1,&space,1.0,0,Some(measure),context,&mut output,1),4);
            assert_eq!(output.bounds.width,10.0);let cache=&*(handle as *const Cache);assert!(cache.ids.is_empty());assert_eq!(cache.stats[6],1);
            sample.fail=false;sample.sizes[0].width=23.0;
            assert_eq!(gpui_c3_layout_compute_cached_v4(4,handle,nodes.as_ptr(),meta.as_ptr(),1,&space,1.0,0,Some(measure),context,&mut output,1),0);
            assert_eq!(output.bounds.width,23.0);
            let mut stats=[0u64;7];assert_eq!(gpui_c3_layout_cache_stats(1,handle,stats.as_mut_ptr(),7),0);assert_eq!(stats[0],2);
            assert_eq!(gpui_c3_layout_cache_stats(0,dangling,dangling as _,7),1);
            gpui_c3_layout_cache_destroy(handle);gpui_c3_layout_cache_destroy(null);
        }
    }
    // Security: the raised LIMIT is still enforced before any caller memory is
    // read, and results are written only when they fit the declared capacity.
    #[test]
    fn node_limit_and_output_capacity_are_checked_before_access() {
        assert_eq!(gpui_c3_layout_cache_abi(4),LIMIT as u32);assert_eq!(gpui_c3_layout_cache_abi(5),DEPTH_LIMIT as u32);
        unsafe {
            let handle=gpui_c3_layout_cache_create(1);
            let node=[packet(u32::MAX,0.0,0.0)];let meta=[MeasureMeta{dynamic:0,width:1.0,height:1.0}];
            let space=Space{width_kind:0,height_kind:0,width:10.0,height:10.0};
            let mut sample=Sample{sizes:vec![Size{width:1.0,height:1.0}],fail:false};
            let context=&mut sample as *mut _ as *mut c_void;
            let mut out=[BoxBounds::default();1];
            // count above LIMIT: rejected without touching the 1-element buffers.
            assert_eq!(gpui_c3_layout_compute_cached_v4(4,handle,node.as_ptr(),meta.as_ptr(),(LIMIT+1) as u32,&space,1.0,0,Some(measure),context,out.as_mut_ptr(),(LIMIT+1) as u32),1);
            // capacity below count: rejected.
            assert_eq!(gpui_c3_layout_compute_cached_v4(4,handle,node.as_ptr(),meta.as_ptr(),1,&space,1.0,0,Some(measure),context,out.as_mut_ptr(),0),1);
            assert_eq!(gpui_c3_layout_compute_cached_v4(4,handle,node.as_ptr(),meta.as_ptr(),1,&space,1.0,0,Some(measure),context,out.as_mut_ptr(),1),0);
            gpui_c3_layout_cache_destroy(handle);
            let values=[1u32,2,3];let mut small=[0u32;2];
            assert_eq!(copy_out(&values,small.as_mut_ptr(),2),1);assert_eq!(small,[0,0]);
        }
    }
    // Above the former 4096 cap: a flat 5000-node tree solves through the cache.
    #[test]
    fn trees_above_former_cap_solve() {
        let count=5000;let mut cache=Cache::new();
        let mut nodes=vec![packet(u32::MAX,0.0,0.0)];for _ in 1..count{nodes.push(packet(0,4.0,2.0));}
        let meta=vec![MeasureMeta{dynamic:0,width:4.0,height:2.0};count];
        let mut sample=Sample{sizes:vec![Size{width:4.0,height:2.0};count],fail:false};
        let out=solve(&mut cache,&nodes,&meta,&mut sample);assert_eq!(out.len(),count);
        // Through the C export (the cap lives at the ABI boundary).
        let space=Space{width_kind:0,height_kind:0,width:100.0,height:100.0};
        let context=&mut sample as *mut _ as *mut c_void;let mut out=vec![BoxBounds::default();count];
        unsafe {
            let handle=gpui_c3_layout_cache_create(1);
            assert_eq!(gpui_c3_layout_compute_cached_v4(4,handle,nodes.as_ptr(),meta.as_ptr(),count as u32,&space,1.0,0,Some(measure),context,out.as_mut_ptr(),count as u32),0);
            gpui_c3_layout_cache_destroy(handle);
        }
    }
    #[test]
    fn depth_limit_chain_solves_on_a_short_stack() {
        // 256 KB cannot hold DEPTH_LIMIT Taffy levels (~3.3 KB each); without
        // stack::run this thread overflows and aborts the test process.
        let chain=std::thread::Builder::new().stack_size(256*1024).spawn(||{
            let count=DEPTH_LIMIT+1;let mut cache=Cache::new();
            let mut nodes=vec![packet(u32::MAX,0.0,0.0)];for i in 1..count{nodes.push(packet(i as u32-1,0.0,0.0));}
            let meta=vec![MeasureMeta{dynamic:0,width:4.0,height:2.0};count];
            let mut sample=Sample{sizes:vec![Size{width:4.0,height:2.0};count],fail:false};
            let out=solve(&mut cache,&nodes,&meta,&mut sample);
            (out.len(),out[count-1].bounds.width,out[0].bounds.height)
        }).unwrap().join().unwrap();
        assert_eq!(chain,(DEPTH_LIMIT+1,4.0,2.0));
    }
}
