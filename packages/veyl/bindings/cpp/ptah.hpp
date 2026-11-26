#ifndef PTAH_CPP_VENEER_HPP
#define PTAH_CPP_VENEER_HPP

#include <cstdint>
#include <functional>
#include <memory>
#include <optional>
#include <string>
#include <string_view>
#include <utility>

#include "ptah/ptah.h"
#include "ptah/ptah_framework.h"

namespace ptah {

enum class Status : int32_t {
    Ok = PTAH_OK,
    Queued = PTAH_QUEUED,
    InvalidArgument = PTAH_INVALID_ARGUMENT,
    StaleHandle = PTAH_STALE_HANDLE,
    WrongThread = PTAH_WRONG_THREAD,
    VersionUnsupported = PTAH_VERSION_UNSUPPORTED,
    SchemaMismatch = PTAH_SCHEMA_MISMATCH,
    TypeMismatch = PTAH_TYPE_MISMATCH,
    ReadOnly = PTAH_READ_ONLY,
    MissingImport = PTAH_MISSING_IMPORT,
    Unsupported = PTAH_UNSUPPORTED,
    BudgetExhausted = PTAH_BUDGET_EXHAUSTED,
    CallbackFailed = PTAH_CALLBACK_FAILED,
    VmFailed = PTAH_VM_FAILED,
    Reentrant = PTAH_REENTRANT,
    BufferTooSmall = PTAH_BUFFER_TOO_SMALL,
    NotFound = PTAH_NOT_FOUND,
    Busy = PTAH_BUSY,
    EditActive = PTAH_EDIT_ACTIVE,
    ModelInconsistent = PTAH_MODEL_INCONSISTENT,
    DuplicateKey = PTAH_DUPLICATE_KEY,
    InvalidUtf8 = PTAH_INVALID_UTF8,
    NonFinite = PTAH_NON_FINITE,
    BundleInvalid = PTAH_BUNDLE_INVALID,
    AppClosed = PTAH_APP_CLOSED,
    OutOfMemory = PTAH_OUT_OF_MEMORY,
    Internal = PTAH_INTERNAL
};

constexpr bool is_ok(PtahStatus s) noexcept { return s >= 0; }

inline const char* status_name(const PtahEngineApi* eng, PtahStatus s) noexcept {
    if (eng != nullptr && eng->status_name != nullptr) {
        return eng->status_name(s);
    }
    return "UNKNOWN";
}

template <typename T>
class Result final {
public:
    static Result ok(T value) noexcept {
        return Result(std::move(value), PTAH_OK);
    }

    static Result err(PtahStatus s) noexcept {
        return Result(s);
    }

    bool is_ok() const noexcept { return status_ == PTAH_OK && value_.has_value(); }
    explicit operator bool() const noexcept { return is_ok(); }
    PtahStatus status() const noexcept { return status_; }

    const T& value() const & { return *value_; }
    T& value() & { return *value_; }
    T&& value() && { return std::move(*value_); }
    T take() && { return std::move(*value_); }

private:
    Result(T val, PtahStatus s) noexcept : value_(std::move(val)), status_(s) {}
    explicit Result(PtahStatus s) noexcept : value_(std::nullopt), status_(s) {}

    std::optional<T> value_;
    PtahStatus status_ = PTAH_OK;
};

template <>
class Result<void> final {
public:
    static Result<void> ok() noexcept { return Result<void>(PTAH_OK); }
    static Result<void> err(PtahStatus s) noexcept { return Result<void>(s); }

    bool is_ok() const noexcept { return status_ >= 0; }
    explicit operator bool() const noexcept { return is_ok(); }
    PtahStatus status() const noexcept { return status_; }

private:
    explicit Result(PtahStatus s) noexcept : status_(s) {}
    PtahStatus status_ = PTAH_OK;
};

struct Api final {
    const PtahEngineApi* eng = nullptr;
    const PtahFrameworkApi* fw = nullptr;

    using GetApiFn = PtahStatus (*)(uint32_t, uint32_t, uint32_t, const void**);

    static Result<Api> discover(GetApiFn fn = &ptah_get_api) noexcept {
        if (fn == nullptr) {
            return Result<Api>::err(PTAH_INVALID_ARGUMENT);
        }
        const void* raw_eng = nullptr;
        PtahStatus st = fn(PTAH_API_ENGINE, PTAH_ENGINE_ABI_MAJOR, sizeof(PtahEngineApi), &raw_eng);
        if (st != PTAH_OK || raw_eng == nullptr) {
            return Result<Api>::err(st == PTAH_OK ? PTAH_INTERNAL : st);
        }
        const void* raw_fw = nullptr;
        st = fn(PTAH_API_FRAMEWORK, PTAH_FRAMEWORK_ABI_MAJOR, sizeof(PtahFrameworkApi), &raw_fw);
        if (st != PTAH_OK || raw_fw == nullptr) {
            return Result<Api>::err(st == PTAH_OK ? PTAH_INTERNAL : st);
        }
        Api out;
        out.eng = static_cast<const PtahEngineApi*>(raw_eng);
        out.fw = static_cast<const PtahFrameworkApi*>(raw_fw);
        return Result<Api>::ok(out);
    }

    bool valid() const noexcept { return eng != nullptr && fw != nullptr; }
};

namespace detail {

struct CallbackState final {
    std::function<void(const PtahEvent&)> fn;

    static PtahStatus invoke(void* ud1, void* /*ud2*/, const void* ev_raw) noexcept {
        if (ud1 == nullptr || ev_raw == nullptr) {
            return PTAH_INVALID_ARGUMENT;
        }
        auto* state = static_cast<CallbackState*>(ud1);
        const auto* ev = static_cast<const PtahEvent*>(ev_raw);
        try {
            state->fn(*ev);
            return PTAH_OK;
        } catch (...) {
            return PTAH_CALLBACK_FAILED;
        }
    }

    static void drop(void* ud1, void* /*ud2*/) noexcept {
        delete static_cast<CallbackState*>(ud1);
    }
};

struct PostState final {
    std::function<void()> fn;

    static void invoke(void* ud1, void* /*ud2*/) noexcept {
        if (ud1 == nullptr) {
            return;
        }
        auto* state = static_cast<PostState*>(ud1);
        try {
            state->fn();
        } catch (...) {
        }
    }

    static void drop(void* ud1, void* /*ud2*/) noexcept {
        delete static_cast<PostState*>(ud1);
    }
};

inline PtahStr to_ptah_str(std::string_view sv) noexcept {
    return PtahStr{ sv.data(), sv.size() };
}

} // namespace detail

class Subscription final {
public:
    Subscription() noexcept = default;
    Subscription(Api api, PtahSub h) noexcept : api_(api), handle_(h) {}
    ~Subscription() { reset(); }

    Subscription(const Subscription&) = delete;
    Subscription& operator=(const Subscription&) = delete;

    Subscription(Subscription&& other) noexcept
        : api_(other.api_), handle_(other.handle_) {
        other.handle_ = 0;
    }

    Subscription& operator=(Subscription&& other) noexcept {
        if (this != &other) {
            reset();
            api_ = other.api_;
            handle_ = other.handle_;
            other.handle_ = 0;
        }
        return *this;
    }

    void reset() noexcept {
        if (handle_ != 0 && api_.fw != nullptr && api_.fw->off != nullptr) {
            (void)api_.fw->off(handle_);
        }
        handle_ = 0;
    }

    PtahSub handle() const noexcept { return handle_; }
    explicit operator bool() const noexcept { return handle_ != 0; }

private:
    Api api_{};
    PtahSub handle_ = 0;
};

class Plugin final {
public:
    Plugin() noexcept = default;
    Plugin(Api api, PtahPlugin h) noexcept : api_(api), handle_(h) {}
    ~Plugin() { reset(); }

    Plugin(const Plugin&) = delete;
    Plugin& operator=(const Plugin&) = delete;

    Plugin(Plugin&& other) noexcept : api_(other.api_), handle_(other.handle_) {
        other.handle_ = 0;
    }

    Plugin& operator=(Plugin&& other) noexcept {
        if (this != &other) {
            reset();
            api_ = other.api_;
            handle_ = other.handle_;
            other.handle_ = 0;
        }
        return *this;
    }

    void reset() noexcept {
        if (handle_ != 0 && api_.eng != nullptr && api_.eng->handle_release != nullptr) {
            (void)api_.eng->handle_release(handle_);
        }
        handle_ = 0;
    }

    const Api& api() const noexcept { return api_; }
    PtahPlugin handle() const noexcept { return handle_; }
    explicit operator bool() const noexcept { return handle_ != 0; }

private:
    Api api_{};
    PtahPlugin handle_ = 0;
};

class Poster final {
public:
    Poster() noexcept = default;
    Poster(Api api, PtahPoster h) noexcept : api_(api), handle_(h) {}
    ~Poster() { reset(); }

    Poster(const Poster&) = delete;
    Poster& operator=(const Poster&) = delete;

    Poster(Poster&& other) noexcept : api_(other.api_), handle_(other.handle_) {
        other.handle_ = 0;
    }

    Poster& operator=(Poster&& other) noexcept {
        if (this != &other) {
            reset();
            api_ = other.api_;
            handle_ = other.handle_;
            other.handle_ = 0;
        }
        return *this;
    }

    void reset() noexcept {
        if (handle_ != 0 && api_.eng != nullptr && api_.eng->poster_release != nullptr) {
            (void)api_.eng->poster_release(handle_);
        }
        handle_ = 0;
    }

    Result<void> post(std::function<void()> fn) const {
        if (handle_ == 0 || !api_.valid() || !fn) {
            return Result<void>::err(PTAH_INVALID_ARGUMENT);
        }
        auto state = std::make_unique<detail::PostState>(detail::PostState{ std::move(fn) });
        const PtahStatus st = api_.eng->post(
            handle_,
            &detail::PostState::invoke,
            state.get(),
            nullptr,
            &detail::PostState::drop
        );
        if (st == PTAH_OK) {
            state.release();
            return Result<void>::ok();
        }
        return Result<void>::err(st);
    }

    PtahPoster handle() const noexcept { return handle_; }
    explicit operator bool() const noexcept { return handle_ != 0; }

private:
    Api api_{};
    PtahPoster handle_ = 0;
};

class Window;
class Bundle;
class Component;
class Instance;

class Batch final {
public:
    Batch(Api api, PtahApp app) noexcept : api_(api), app_(app), active_(true) {}
    ~Batch() { abort(); }

    Batch(const Batch&) = delete;
    Batch& operator=(const Batch&) = delete;

    Batch(Batch&& other) noexcept
        : api_(other.api_), app_(other.app_), active_(other.active_) {
        other.active_ = false;
    }

    Result<void> commit() noexcept {
        if (!active_) {
            return Result<void>::err(PTAH_INVALID_ARGUMENT);
        }
        active_ = false;
        const PtahStatus st = api_.fw->batch_commit(app_);
        return st == PTAH_OK ? Result<void>::ok() : Result<void>::err(st);
    }

    void abort() noexcept {
        if (active_ && app_ != 0 && api_.fw != nullptr && api_.fw->batch_abort != nullptr) {
            (void)api_.fw->batch_abort(app_);
        }
        active_ = false;
    }

private:
    Api api_{};
    PtahApp app_ = 0;
    bool active_ = false;
};

class App final {
public:
    App() noexcept = default;
    App(Api api, PtahApp h) noexcept : api_(api), handle_(h) {}
    ~App() { reset(); }

    App(const App&) = delete;
    App& operator=(const App&) = delete;

    App(App&& other) noexcept : api_(other.api_), handle_(other.handle_) {
        other.handle_ = 0;
    }

    App& operator=(App&& other) noexcept {
        if (this != &other) {
            reset();
            api_ = other.api_;
            handle_ = other.handle_;
            other.handle_ = 0;
        }
        return *this;
    }

    static Result<App> create(Api api, const PtahAppDesc* desc = nullptr) noexcept {
        if (!api.valid()) {
            return Result<App>::err(PTAH_INVALID_ARGUMENT);
        }
        PtahApp h = 0;
        const PtahStatus st = api.eng->app_create(desc, &h);
        if (st != PTAH_OK) {
            return Result<App>::err(st);
        }
        return Result<App>::ok(App(api, h));
    }

    void reset() noexcept {
        if (handle_ != 0 && api_.eng != nullptr && api_.eng->handle_release != nullptr) {
            (void)api_.eng->handle_release(handle_);
        }
        handle_ = 0;
    }

    Result<uint32_t> pump(uint32_t timeout_ms = 0) const noexcept {
        uint32_t flags = 0;
        const PtahStatus st = api_.eng->app_pump(handle_, timeout_ms, &flags);
        if (st != PTAH_OK) {
            return Result<uint32_t>::err(st);
        }
        return Result<uint32_t>::ok(flags);
    }

    Result<void> quit() const noexcept {
        const PtahStatus st = api_.eng->app_quit(handle_);
        return st == PTAH_OK ? Result<void>::ok() : Result<void>::err(st);
    }

    Result<PtahWaitSource> wait_source() const noexcept {
        PtahWaitSource src{};
        src.struct_size = sizeof(PtahWaitSource);
        const PtahStatus st = api_.eng->app_wait_source(handle_, &src);
        if (st != PTAH_OK) {
            return Result<PtahWaitSource>::err(st);
        }
        return Result<PtahWaitSource>::ok(src);
    }

    Result<Poster> create_poster() const noexcept {
        PtahPoster p = 0;
        const PtahStatus st = api_.eng->poster_create(handle_, &p);
        if (st != PTAH_OK) {
            return Result<Poster>::err(st);
        }
        return Result<Poster>::ok(Poster(api_, p));
    }

    Result<Plugin> register_plugin(std::string_view qname, const PtahPluginDesc& desc) const noexcept {
        if (!api_.valid() || api_.fw->header.struct_size < sizeof(PtahFrameworkApi) || api_.fw->plugin_register == nullptr) {
            return Result<Plugin>::err(PTAH_VERSION_UNSUPPORTED);
        }
        PtahPlugin p = 0;
        const PtahStatus st = api_.fw->plugin_register(handle_, detail::to_ptah_str(qname), &desc, &p);
        if (st != PTAH_OK) {
            return Result<Plugin>::err(st);
        }
        return Result<Plugin>::ok(Plugin(api_, p));
    }

    Result<Batch> begin_batch() const noexcept {
        const PtahStatus st = api_.fw->batch_begin(handle_);
        if (st != PTAH_OK) {
            return Result<Batch>::err(st);
        }
        return Result<Batch>::ok(Batch(api_, handle_));
    }

    Result<std::pair<PtahDiag, std::string>> diagnostic(uint64_t serial_or_0 = 0) const {
        PtahDiag diag{};
        diag.struct_size = sizeof(PtahDiag);
        size_t needed = 0;
        PtahStatus st = api_.eng->diag_get(serial_or_0, &diag, nullptr, 0, &needed);
        if (st == PTAH_OK && needed == 0) {
            return Result<std::pair<PtahDiag, std::string>>::ok({ diag, std::string{} });
        }
        if (st != PTAH_BUFFER_TOO_SMALL && st != PTAH_OK) {
            return Result<std::pair<PtahDiag, std::string>>::err(st);
        }
        std::string buf(needed, '\0');
        st = api_.eng->diag_get(serial_or_0, &diag, buf.data(), buf.size(), &needed);
        if (st != PTAH_OK) {
            return Result<std::pair<PtahDiag, std::string>>::err(st);
        }
        buf.resize(needed);
        return Result<std::pair<PtahDiag, std::string>>::ok({ diag, std::move(buf) });
    }

    const Api& api() const noexcept { return api_; }
    PtahApp handle() const noexcept { return handle_; }
    explicit operator bool() const noexcept { return handle_ != 0; }

private:
    Api api_{};
    PtahApp handle_ = 0;
};

class Window final {
public:
    Window() noexcept = default;
    Window(Api api, PtahWindow h) noexcept : api_(api), handle_(h) {}
    ~Window() { reset(); }

    Window(const Window&) = delete;
    Window& operator=(const Window&) = delete;

    Window(Window&& other) noexcept : api_(other.api_), handle_(other.handle_) {
        other.handle_ = 0;
    }

    Window& operator=(Window&& other) noexcept {
        if (this != &other) {
            reset();
            api_ = other.api_;
            handle_ = other.handle_;
            other.handle_ = 0;
        }
        return *this;
    }

    static Result<Window> create(const App& app, const PtahWindowDesc* desc = nullptr) noexcept {
        PtahWindow h = 0;
        const PtahStatus st = app.api().eng->window_create(app.handle(), desc, &h);
        if (st != PTAH_OK) {
            return Result<Window>::err(st);
        }
        return Result<Window>::ok(Window(app.api(), h));
    }

    void reset() noexcept {
        if (handle_ != 0 && api_.eng != nullptr && api_.eng->handle_release != nullptr) {
            (void)api_.eng->handle_release(handle_);
        }
        handle_ = 0;
    }

    const Api& api() const noexcept { return api_; }
    PtahWindow handle() const noexcept { return handle_; }
    explicit operator bool() const noexcept { return handle_ != 0; }

private:
    Api api_{};
    PtahWindow handle_ = 0;
};

class Component final {
public:
    Component() noexcept = default;
    Component(Api api, PtahComponent h) noexcept : api_(api), handle_(h) {}
    ~Component() { reset(); }

    Component(const Component&) = delete;
    Component& operator=(const Component&) = delete;

    Component(Component&& other) noexcept : api_(other.api_), handle_(other.handle_) {
        other.handle_ = 0;
    }

    Component& operator=(Component&& other) noexcept {
        if (this != &other) {
            reset();
            api_ = other.api_;
            handle_ = other.handle_;
            other.handle_ = 0;
        }
        return *this;
    }

    void reset() noexcept {
        if (handle_ != 0 && api_.eng != nullptr && api_.eng->handle_release != nullptr) {
            (void)api_.eng->handle_release(handle_);
        }
        handle_ = 0;
    }

    const Api& api() const noexcept { return api_; }
    PtahComponent handle() const noexcept { return handle_; }
    explicit operator bool() const noexcept { return handle_ != 0; }

private:
    Api api_{};
    PtahComponent handle_ = 0;
};

class Bundle final {
public:
    Bundle() noexcept = default;
    Bundle(Api api, PtahBundle h) noexcept : api_(api), handle_(h) {}
    ~Bundle() { reset(); }

    Bundle(const Bundle&) = delete;
    Bundle& operator=(const Bundle&) = delete;

    Bundle(Bundle&& other) noexcept : api_(other.api_), handle_(other.handle_) {
        other.handle_ = 0;
    }

    Bundle& operator=(Bundle&& other) noexcept {
        if (this != &other) {
            reset();
            api_ = other.api_;
            handle_ = other.handle_;
            other.handle_ = 0;
        }
        return *this;
    }

    static Result<Bundle> load(const App& app, const uint8_t* data, size_t len) noexcept {
        PtahBundle h = 0;
        const PtahBytes bytes{ data, len };
        const PtahStatus st = app.api().fw->bundle_load(app.handle(), bytes, &h);
        if (st != PTAH_OK) {
            return Result<Bundle>::err(st);
        }
        return Result<Bundle>::ok(Bundle(app.api(), h));
    }

    Result<Component> find_component(std::string_view qname, uint64_t interface_hash = 0) const noexcept {
        PtahComponent comp = 0;
        const PtahStatus st = api_.fw->component_find(
            handle_,
            detail::to_ptah_str(qname),
            interface_hash,
            &comp
        );
        if (st != PTAH_OK) {
            return Result<Component>::err(st);
        }
        return Result<Component>::ok(Component(api_, comp));
    }

    void reset() noexcept {
        if (handle_ != 0 && api_.eng != nullptr && api_.eng->handle_release != nullptr) {
            (void)api_.eng->handle_release(handle_);
        }
        handle_ = 0;
    }

    const Api& api() const noexcept { return api_; }
    PtahBundle handle() const noexcept { return handle_; }
    explicit operator bool() const noexcept { return handle_ != 0; }

private:
    Api api_{};
    PtahBundle handle_ = 0;
};

class Instance final {
public:
    Instance() noexcept = default;
    Instance(Api api, PtahInstance h) noexcept : api_(api), handle_(h) {}
    ~Instance() { reset(); }

    Instance(const Instance&) = delete;
    Instance& operator=(const Instance&) = delete;

    Instance(Instance&& other) noexcept : api_(other.api_), handle_(other.handle_) {
        other.handle_ = 0;
    }

    Instance& operator=(Instance&& other) noexcept {
        if (this != &other) {
            reset();
            api_ = other.api_;
            handle_ = other.handle_;
            other.handle_ = 0;
        }
        return *this;
    }

    static Result<Instance> mount(
        const Window& window,
        const Component& comp,
        const PtahMountDesc* desc = nullptr
    ) noexcept {
        PtahInstance inst = 0;
        const PtahStatus st = window.api().fw->mount(window.handle(), comp.handle(), desc, &inst);
        if (st != PTAH_OK) {
            return Result<Instance>::err(st);
        }
        return Result<Instance>::ok(Instance(window.api(), inst));
    }

    void reset() noexcept {
        if (handle_ != 0 && api_.eng != nullptr && api_.eng->handle_release != nullptr) {
            (void)api_.eng->handle_release(handle_);
        }
        handle_ = 0;
    }

    Result<void> set_bool(uint32_t slot, bool value, uint64_t* out_rev = nullptr) const noexcept {
        const PtahStatus st = api_.fw->set_bool(handle_, slot, value ? 1u : 0u, out_rev);
        return st == PTAH_OK ? Result<void>::ok() : Result<void>::err(st);
    }

    Result<bool> get_bool(uint32_t slot, uint64_t* out_rev = nullptr) const noexcept {
        uint8_t v = 0;
        const PtahStatus st = api_.fw->get_bool(handle_, slot, &v, out_rev);
        if (st != PTAH_OK) {
            return Result<bool>::err(st);
        }
        return Result<bool>::ok(v != 0);
    }

    Result<void> set_i64(uint32_t slot, int64_t value, uint64_t* out_rev = nullptr) const noexcept {
        const PtahStatus st = api_.fw->set_i64(handle_, slot, value, out_rev);
        return st == PTAH_OK ? Result<void>::ok() : Result<void>::err(st);
    }

    Result<int64_t> get_i64(uint32_t slot, uint64_t* out_rev = nullptr) const noexcept {
        int64_t v = 0;
        const PtahStatus st = api_.fw->get_i64(handle_, slot, &v, out_rev);
        if (st != PTAH_OK) {
            return Result<int64_t>::err(st);
        }
        return Result<int64_t>::ok(v);
    }

    Result<void> set_f64(uint32_t slot, double value, uint64_t* out_rev = nullptr) const noexcept {
        const PtahStatus st = api_.fw->set_f64(handle_, slot, value, out_rev);
        return st == PTAH_OK ? Result<void>::ok() : Result<void>::err(st);
    }

    Result<double> get_f64(uint32_t slot, uint64_t* out_rev = nullptr) const noexcept {
        double v = 0.0;
        const PtahStatus st = api_.fw->get_f64(handle_, slot, &v, out_rev);
        if (st != PTAH_OK) {
            return Result<double>::err(st);
        }
        return Result<double>::ok(v);
    }

    Result<void> set_string(uint32_t slot, std::string_view value, uint64_t* out_rev = nullptr) const noexcept {
        const PtahStatus st = api_.fw->set_string(handle_, slot, detail::to_ptah_str(value), out_rev);
        return st == PTAH_OK ? Result<void>::ok() : Result<void>::err(st);
    }

    Result<std::string> get_string(uint32_t slot, uint64_t* out_rev = nullptr) const {
        size_t needed = 0;
        PtahStatus st = api_.fw->get_string(handle_, slot, nullptr, 0, &needed, out_rev);
        if (st == PTAH_OK && needed == 0) {
            return Result<std::string>::ok(std::string{});
        }
        if (st != PTAH_BUFFER_TOO_SMALL && st != PTAH_OK) {
            return Result<std::string>::err(st);
        }
        std::string buf(needed, '\0');
        st = api_.fw->get_string(handle_, slot, buf.data(), buf.size(), &needed, out_rev);
        if (st != PTAH_OK) {
            return Result<std::string>::err(st);
        }
        buf.resize(needed);
        return Result<std::string>::ok(std::move(buf));
    }

    Result<Subscription> on(uint32_t event_id, std::function<void(const PtahEvent&)> cb) const {
        if (!cb) {
            return Result<Subscription>::err(PTAH_INVALID_ARGUMENT);
        }
        auto state = std::make_unique<detail::CallbackState>(detail::CallbackState{ std::move(cb) });
        PtahCallback desc{};
        desc.struct_size = sizeof(PtahCallback);
        desc.reserved = 0;
        desc.fn = &detail::CallbackState::invoke;
        desc.ud1 = state.get();
        desc.ud2 = nullptr;
        desc.drop = &detail::CallbackState::drop;
        PtahSub sub = 0;
        const PtahStatus st = api_.fw->on(handle_, event_id, &desc, &sub);
        if (st == PTAH_OK) {
            state.release();
            return Result<Subscription>::ok(Subscription(api_, sub));
        }
        return Result<Subscription>::err(st);
    }

    Result<Subscription> on_change(uint32_t slot, std::function<void(const PtahEvent&)> cb) const {
        if (!cb) {
            return Result<Subscription>::err(PTAH_INVALID_ARGUMENT);
        }
        auto state = std::make_unique<detail::CallbackState>(detail::CallbackState{ std::move(cb) });
        PtahCallback desc{};
        desc.struct_size = sizeof(PtahCallback);
        desc.reserved = 0;
        desc.fn = &detail::CallbackState::invoke;
        desc.ud1 = state.get();
        desc.ud2 = nullptr;
        desc.drop = &detail::CallbackState::drop;
        PtahSub sub = 0;
        const PtahStatus st = api_.fw->on_change(handle_, slot, &desc, &sub);
        if (st == PTAH_OK) {
            state.release();
            return Result<Subscription>::ok(Subscription(api_, sub));
        }
        return Result<Subscription>::err(st);
    }

    Result<void> set_theme(uint32_t theme_index, uint8_t mode_bits = 0) const noexcept {
        const PtahStatus st = api_.fw->set_theme(handle_, theme_index, mode_bits);
        return st == PTAH_OK ? Result<void>::ok() : Result<void>::err(st);
    }

    const Api& api() const noexcept { return api_; }
    PtahInstance handle() const noexcept { return handle_; }
    explicit operator bool() const noexcept { return handle_ != 0; }

private:
    Api api_{};
    PtahInstance handle_ = 0;
};

} // namespace ptah

#endif // PTAH_CPP_VENEER_HPP
