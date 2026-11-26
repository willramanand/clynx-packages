// Private completion signal. Its lifetime is bounded by joined worker threads.
module platform::wake @private;
excuse { SIGNAL_FAILED }
struct Signal { void* state; }
// open, set, reset, wait(milliseconds), close supplied by selected backend.
// Manual reset: wait never consumes a signal. Only the app completion pump resets.
