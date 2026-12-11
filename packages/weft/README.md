# weft

Opinionated web application framework for Clynx built on `std::http` (`server`, `conditional`, `h3`, `websocket`, `compress`, `multipart`).

Provides:
- `App` router, `{param}` / `{*wildcard}` `RouteTemplate`, composable onion `MiddlewareFn` / `Next`, `RouteMeta` Stage 1 policies & Stage 5 after-hooks, `RequestContext` typed extensions (`set<T>` / `get<T>` / `get_mut<T>` / `remove<T>`), `App.ws(...)`, and `App.serve*` / `try_serve*` / `serve_tls*` / `serve_tls_reloadable`.
- `weft::controller` declarative attribute-based routing (`@Controller`, `@Get`, `@Post`, `@Put`, `@Patch`, `@Delete`, `@Endpoint`, `@Route`), parameter binding (`@Path`, `@Query`, `@Header`, `@Body`, `Bindable`, `FromParam`), validation (`std::validate`), `ControllerGroup`, `Json<T>`, `Created<T>`, `NoContent`, `HttpProblem`, `IntoResponse`, `IntoHttpError`, `register`, `register_with`.
- `weft::middleware` `CorsConfig`, `apply_cors`, `SecurityHeadersConfig`, `apply_security_headers`.
- `weft::static_files` `StaticConfig`, `StaticDir`, `StaticAssets`, `mime_for_path`.
- `weft::h3` HTTP/3 `App` serving wrappers (`serve`, `serve_with_drain`, `serve_endpoint`, `serve_endpoint_with_drain`).

## Check

```sh
python tools/check.py --clynx /path/to/crux
```
