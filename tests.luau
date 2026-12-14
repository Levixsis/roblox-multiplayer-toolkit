--!strict
local RewardGate = require("./RewardGate")
local count = 0
local function test(name: string, run: (RewardGate.Gate) -> ())
    run(RewardGate.new())
    count += 1
    print("PASS", name)
end
local function yes(): boolean return true end
local function crash(): boolean error("storage error") end

test("one payout across 1000 deliveries", function(g)
    local balance = 0
    for i = 1, 1000 do
        local status = g.claim(41, "win", function()
            balance += 50
            return true
        end)
        assert(status == (if i == 1 then "granted" else "duplicate"))
    end
    assert(balance == 50)
end)

test("separate users and keys", function(g)
    assert(g.claim(1, "win", yes) == "granted")
    assert(g.claim(2, "win", yes) == "granted")
    assert(g.claim(1, "bonus", yes) == "granted")
end)

test("overlap while the first grant yields", function(g)
    local worker = coroutine.create(function()
        assert(g.claim(1, "win", function()
            coroutine.yield()
            return true
        end) == "granted")
    end)
    assert(coroutine.resume(worker))
    assert(g.claim(1, "win", crash) == "busy")
    assert(not g.resolve(1, "win", false))
    assert(g.claim(2, "win", yes) == "granted")
    assert(coroutine.resume(worker))
    assert(coroutine.status(worker) == "dead")
    assert(g.claim(1, "win", crash) == "duplicate")
end)

test("reentrant delivery", function(g)
    assert(g.claim(1, "win", function()
        return g.claim(1, "win", crash) == "busy"
    end) == "granted")
end)

test("explicit no-write failure allows retry", function(g)
    assert(g.claim(1, "win", function() return false end) == "retry")
    assert(g.claim(1, "win", yes) == "granted")
end)

test("error after write blocks retry until verified", function(g)
    local balance = 0
    local function write(): boolean
        balance += 10
        error("lost acknowledgement")
    end
    local status, detail = g.claim(1, "win", write)
    assert(status == "uncertain" and detail ~= nil)
    assert(g.claim(1, "win", write) == "uncertain")
    assert(balance == 10)
    assert(g.resolve(1, "win", true))
    assert(not g.resolve(1, "win", false))
    assert(g.claim(1, "win", write) == "duplicate")
end)

test("verified no write releases unknown claim", function(g)
    assert(g.claim(1, "win", crash) == "uncertain")
    assert(g.resolve(1, "win", false))
    assert(g.claim(1, "win", yes) == "granted")
end)

test("missing callback return fails closed", function(g)
    local bad: any = function() end
    assert(g.claim(1, "win", bad) == "uncertain")
    assert(g.claim(1, "win", yes) == "uncertain")
end)

test("closed rounds reject late deliveries", function(g)
    g.close()
    assert(g.claim(1, "win", crash) == "closed")
    assert(RewardGate.new().claim(1, "win", yes) == "granted")
end)

test("invalid keys rejected before callback", function(g)
    assert(not pcall(g.claim, 1, "", yes))
    assert(not pcall(g.claim, 1.5, "win", yes))
end)
print(count, "tests passed")
