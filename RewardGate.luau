--!strict
-- One shared gate per round, owned by a single server execution context.
local RewardGate = {}

export type Status = "granted" | "duplicate" | "busy" | "retry" | "uncertain" | "closed"
type State = "pending" | "committed" | "unknown"
export type Gate = {
    read claim: (userId: number, key: string, grant: () -> boolean) -> (Status, string?),
    read resolve: (userId: number, key: string, committed: boolean) -> boolean,
    read close: () -> (),
}

local function validate(userId: number, key: string)
    assert(type(userId) == "number" and userId % 1 == 0, "expected integer user ID")
    assert(type(key) == "string" and #key > 0, "expected nonempty reward key")
end

function RewardGate.new(): Gate
    local ledger: {[number]: {[string]: State}} = {}
    local closed = false

    local function claim(userId: number, key: string, grant: () -> boolean): (Status, string?)
        validate(userId, key)
        if closed then return "closed", nil end
        local entries: {[string]: State} = ledger[userId] or {}
        local state = entries[key]
        if state == "pending" then return "busy", nil end
        if state == "committed" then return "duplicate", nil end
        if state == "unknown" then return "uncertain", nil end

        -- Reserve before calling user code, which can yield or re-enter claim.
        ledger[userId] = entries
        entries[key] = "pending"
        local ok, result = pcall(grant)
        if ok and result == true then
            entries[key] = "committed"
            return "granted", nil
        elseif ok and result == false then
            entries[key] = nil
            return "retry", nil
        end
        -- A thrown error may follow a successful side effect. Never retry blindly.
        entries[key] = "unknown"
        if ok then return "uncertain", "grant must return a boolean" end
        if type(result) == "string" then return "uncertain", result end
        return "uncertain", "grant raised a non-string error"
    end

    local function resolve(userId: number, key: string, committed: boolean): boolean
        validate(userId, key)
        assert(type(committed) == "boolean", "expected verified outcome")
        local entries = ledger[userId]
        if not entries or entries[key] ~= "unknown" then return false end
        if committed then
            entries[key] = "committed"
        else
            entries[key] = nil
        end
        return true
    end

    local function close()
        closed = true
    end

    return table.freeze({claim = claim, resolve = resolve, close = close})
end

return table.freeze(RewardGate)
