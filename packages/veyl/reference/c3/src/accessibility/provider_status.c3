module accessibility;
// Active means AccessKit initialized this adapter or placeholder; Windows supplies no AT-detach
// callback. Demand serial changes on native activation and explicit retirement.
// Installed/unpublished has nonzero generation and zero tree/revision together.
const PROVIDER_QUEUE_LIMIT=128;
excuse { PROVIDER_UNAVAILABLE, PROVIDER_FAILED, PROVIDER_BUSY, STALE_PUBLICATION }
struct ProviderStatus
{
    bool installed,active,faulted;
    ulong generation,demand_serial,published_tree,published_revision;
    uint pending_actions;
    ulong dropped_actions,unsupported_actions,failed_wakes;
}
fn bool ProviderStatus.valid(self)
{
    return self.pending_actions<=PROVIDER_QUEUE_LIMIT && (!self.active || self.installed) &&
        (!self.installed || self.generation) && (!self.published_tree == !self.published_revision) &&
        (self.published_tree || !self.pending_actions) &&
        (self.installed || (!self.active && !self.pending_actions && !self.published_tree && !self.published_revision));
}
