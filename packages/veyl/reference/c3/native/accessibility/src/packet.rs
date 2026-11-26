//! Private flat C3/Rust packets. No C3 public ABI or borrowed strings survive a call.
use std::mem::{offset_of,size_of};
pub const ABI:u32=2;
pub const NODES:usize=256;
pub const TEXT:usize=65536;
pub const CHARACTERS:usize=8192;
pub const RELATIONS:usize=256;
pub const REQUEST_TEXT:usize=2048;
pub const QUEUE:usize=128;
pub const ABSENT:u32=u32::MAX;
pub const OK:i32=0;
pub const INVALID:i32=1;
pub const CAPACITY:i32=2;
pub const STALE:i32=3;
pub const WRONG_THREAD:i32=4;
pub const CLOSED:i32=5;
pub const BUSY:i32=6;
pub const FAILED:i32=7;
pub const EXHAUSTED:i32=9;
#[repr(C)]#[derive(Clone,Copy,Default,Debug,PartialEq,Eq)]
pub struct Stamp {pub tree:u64,pub revision:u64,pub id:u64,pub incarnation:u64}
#[repr(C)]#[derive(Clone,Copy,Default)]
pub struct Range {pub offset:u32,pub length:u32,pub present:u32}
#[repr(C)]#[derive(Clone,Copy)]
pub struct Node {
    pub id:u64,pub incarnation:u64,pub parent:u64,pub role:u32,pub flags:u32,pub actions:u32,
    pub states:[u32;6],pub number_mask:u32,pub numbers:[f64;11],
    pub index_mask:u32,pub indices:[u64;9],pub strings:[Range;20],
    pub geometry:u32,pub bounds:[f64;4],pub character_offset:u32,pub character_count:u32,pub characters:u32,
    pub selection:u32,pub anchor:u64,pub anchor_character:u32,pub focus:u64,pub focus_character:u32,
}
impl Default for Node {fn default()->Self {Self{id:0,incarnation:1,parent:0,role:0,flags:0,actions:0,
    states:[ABSENT;6],number_mask:0,numbers:[0.;11],index_mask:0,indices:[0;9],strings:[Range::default();20],
    geometry:0,bounds:[0.;4],character_offset:0,character_count:0,characters:0,
    selection:0,anchor:0,anchor_character:0,focus:0,focus_character:0}}}
#[repr(C)]#[derive(Clone,Copy,Default)]
pub struct Relation {pub source:u64,pub target:u64,pub kind:u32}
#[repr(C)]
pub struct Snapshot {
    pub abi:u32,pub node_count:u32,pub text_count:u32,pub character_count:u32,pub relation_count:u32,pub reserved:u32,
    pub tree:u64,pub revision:u64,pub focus:u64,
    pub nodes:[Node;NODES],pub relations:[Relation;RELATIONS],pub text:[u8;TEXT],pub characters:[u8;CHARACTERS],
}
#[cfg(test)] impl Snapshot {
    pub fn empty_box()->Box<Self> {
        // All-zero is valid for these private integer/float byte packets.
        let mut result=Box::<Self>::new_uninit();
        unsafe {result.as_mut_ptr().write_bytes(0,1);let mut result=result.assume_init();result.abi=ABI;result}
    }
}
#[repr(C)]#[derive(Clone,Copy)]
pub struct Request {
    pub target:Stamp,pub action:u32,pub kind:u32,pub custom_id:i32,pub unit:u32,pub hint:u32,pub length:u32,
    pub number:f64,pub x:f64,pub y:f64,pub anchor:u64,pub anchor_character:u32,pub focus:u64,pub focus_character:u32,
    pub value:[u8;REQUEST_TEXT],
}
impl Default for Request {fn default()->Self{Self{target:Stamp::default(),action:0,kind:0,custom_id:0,unit:0,hint:0,length:0,
    number:0.,x:0.,y:0.,anchor:0,anchor_character:0,focus:0,focus_character:0,value:[0;REQUEST_TEXT]}}}
pub type WakeFn=unsafe extern "C" fn(usize,u64,u64,u32)->i32;
#[repr(C)]#[derive(Clone,Copy)]
pub struct Target {pub hwnd:usize,pub identity:u64,pub generation:u64,pub demand:u64,pub message:u32,pub thread:u32,pub focused:u32,pub reserved:u32,pub wake:Option<WakeFn>}
#[repr(C)]#[derive(Clone,Copy,Default)]
pub struct Status {
    pub flags:u32,pub pending:u32,pub generation:u64,pub demand:u64,pub tree:u64,pub revision:u64,
    pub dropped:u64,pub unsupported:u64,pub failed_wakes:u64,
}
pub fn fact(index:u32)->u32 {
    let facts=[ABI,size_of::<Range>() as u32,size_of::<Node>() as u32,size_of::<Snapshot>() as u32,
        size_of::<Request>() as u32,size_of::<Target>() as u32,size_of::<Status>() as u32,
        offset_of!(Node,states) as u32,offset_of!(Node,numbers) as u32,offset_of!(Node,indices) as u32,
        offset_of!(Node,strings) as u32,offset_of!(Node,bounds) as u32,offset_of!(Node,anchor) as u32,
        offset_of!(Node,focus) as u32,offset_of!(Snapshot,nodes) as u32,offset_of!(Snapshot,relations) as u32,
        offset_of!(Snapshot,text) as u32,offset_of!(Snapshot,characters) as u32,
        offset_of!(Request,number) as u32,offset_of!(Request,anchor) as u32,offset_of!(Request,focus) as u32,
        offset_of!(Request,value) as u32,offset_of!(Target,wake) as u32,
        NODES as u32,TEXT as u32,CHARACTERS as u32,RELATIONS as u32,REQUEST_TEXT as u32,QUEUE as u32];
    facts.get(index as usize).copied().unwrap_or(u32::MAX)
}
