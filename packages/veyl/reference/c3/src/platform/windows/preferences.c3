module platform::preferences;
import platform::windows::preferences @public;
alias native_preferences=module platform::windows::preferences;
fn Snapshot? read_snapshot() @private
{
    if(!native_preferences::verify_abi())return INVALID_SNAPSHOT~;
    native_preferences::Packet packet;int result=native_preferences::api.query(1,&packet);
    if(result==-4)return BUSY~;if(result==-3)return UNAVAILABLE~;if(result==-2)return APARTMENT_MISMATCH~;if(result!=1)return READ_FAILED~;
    if(packet.abi!=1||packet.appearance>1||(packet.flags&~3U))return INVALID_SNAPSHOT~;
    Snapshot value={(Appearance)packet.appearance,(bool)(packet.flags&1),(bool)(packet.flags&2),packet.foreground,packet.background,packet.accent,packet.contrast_foreground,packet.contrast_background,packet.highlight,packet.highlight_text,packet.disabled_text};
    if(!value.valid())return INVALID_SNAPSHOT~;return value;
}
