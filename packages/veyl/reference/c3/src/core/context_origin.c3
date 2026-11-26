// Shared AppContext origin checking. Original C3 structural forwarding;
// selected GPUI contracts: Zed Industries, Apache-2.0.
module gpui;

// No durable erased context or worker capture is created. A scoped origin's
// app accessor must still authorize this call when the adapter is entered.
macro App*? context_origin_app(origin) @private
{
    var value=origin;
    $if $Typeof(value)==App*:
        validate_app(value)!;
        return value;
    $else
        App* app=value.app()!;
        validate_app(app)!;
        return app;
    $endif
}
