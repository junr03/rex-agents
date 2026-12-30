# Store conversation metadata on the execution host

Extend [ADR 0001](0001-use-rex-as-the-source-of-agent-state.md) with a
per-user index keyed by application and native conversation ID. Rex Program
Status still determines live state. Trust a single verified Rex Program
Resume record only when its owner matches the status root. The execution
host owns the index, including future tag edits. A session owner must never
substitute its own store for a different execution host's store.

Register observation in the plugin before reading existing records. In the
[prototype trials](https://github.com/junr03/rex-agents/pull/31), detached
listeners duplicated work across config reloads. Rex restarted a crashed
plugin once. Neither that trial nor a successful restart guarantees replay.
