# Roblox Multiplayer Toolkit

[RewardGate](RewardGate.luau) protects a round reward from repeated delivery within one server. If two handlers try to pay the same player while a grant is waiting, only the first runs the callback. A failed acknowledgement leaves the claim blocked until you check the actual balance or transaction record.

[Module](RewardGate.luau) · [Test suite](tests.luau) · [MIT license](LICENSE)

## Quick start

Create a ModuleScript named `RewardGate` in ServerScriptService and paste in the contents of [RewardGate.luau](RewardGate.luau). Put this example in a server Script beside it.

```luau
local RewardGate = require(script.Parent.RewardGate)
local round = RewardGate.new()
local points = {}

local function awardWin(userId)
    return round.claim(userId, "win", function()
        points[userId] = (points[userId] or 0) + 50
        return true
    end)
end

assert(awardWin(101) == "granted")
assert(awardWin(101) == "duplicate")
assert(awardWin(202) == "granted")
assert(points[101] == 50 and points[202] == 50)
round.close()
assert(awardWin(303) == "closed")
```

Create one gate per round and capture it in that round’s handlers. Use a server-verified winner and a stable reward key. The server decides who qualifies, what the award is and how much to pay. Keep the same gate if a player disconnects and rejoins during the round.

## Callback contract

`gate.claim(userId, key, grant)` returns a status and an optional diagnostic string. Use dot calls. A callback can yield.

| Status | Meaning | Next step |
| --- | --- | --- |
| granted | Callback returned true after applying the reward | Done |
| duplicate | Already committed | Skip |
| busy | Another callback is running | Wait for that attempt |
| retry | Callback returned false and guarantees no change | Retry if appropriate |
| uncertain | Callback threw, returned a non-boolean or an earlier outcome is unresolved | Check the authoritative transaction record |
| closed | Round has ended | Ignore the late request |

If you verify that an uncertain payment succeeded, call `gate.resolve(userId, key, true)`. Use `false` only after verifying that nothing was applied. Resolution returns false for any state other than uncertain. Keep diagnostics on the server.

## Scope and limitations

- The ledger is in memory. All callers must share the same gate in one serial execution context. Separate actors, new servers and restarts do not share claims.
- For persistent purchases or currency, store the transaction ID and reward together atomically in durable storage. This module alone cannot guarantee a single payment across servers.
- Closing prevents new work. It does not cancel a running callback. A cancelled or permanently suspended callback can leave a claim busy. Finish or reconcile pending operations before discarding the gate.
- Use bounded, server-defined keys. Memory grows with the number of player and reward pairs in a round.

## Run locally

Using the [Luau CLI](https://github.com/luau-lang/luau/releases) from the repository root, run

```sh
luau-analyze RewardGate.luau tests.luau
luau tests.luau
```

The tests use coroutines to overlap requests and simulate failures before and after a write. They run without Studio or a live game. To propose a fix, include a minimal failing test with synthetic data.
