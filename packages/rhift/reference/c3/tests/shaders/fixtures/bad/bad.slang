// Fixture: compile error on line 4 (undefined identifier).
[shader("fragment")]
float4 ps_main() : SV_Target {
    return undefined_thing;
}
