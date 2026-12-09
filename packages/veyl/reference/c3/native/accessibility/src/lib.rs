// Private AccessKit reuse experiment. AccessKit Authors, MIT OR Apache-2.0.
// No exported platform handle or public C3 ABI is introduced here.
mod packet;
mod model;
mod bridge;
mod ffi;
#[cfg(test)] mod tests;
pub fn role_from_code(code:u8)->Option<accesskit::Role>{accesskit::Role::n(code)}
