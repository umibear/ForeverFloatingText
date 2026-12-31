-- Runs the raid simulator outside the browser, the same as sim.html (the same counts: its random
-- numbers are exact in any Lua since 1.28.1). From the addon's folder, with Lua 5.3 or 5.1 (the game's):
--   lua5.3 sim/run.lua [others] [seed] [--fps n] [--details]
--                                         one fight, its report (--details: your hits by kind and
--                                         why others' were shown)
--   lua5.3 sim/run.lua --average [--fps n] [--seeds n] [--others 0,5,10,39]
--                                         shown and wrong summed over seeds 1 to n (10): for
--                                         judging a change, as one seed's counts swing a lot
--   lua5.3 sim/run.lua --check            CI: every fight in sim/baseline.lua must give exactly
--                                         its counts, and solo must show >= 98% and nothing wrong
--   lua5.3 sim/run.lua --update           print a new sim/baseline.lua (after a change that is
--                                         meant to change the counts; commit it with the change)

local load = loadstring or load -- 5.1's load takes no text
local READ = READ_FILE or function(path)
    local f = assert(io.open(path, "rb"), "can't open " .. path .. " (run from the addon's folder)")
    local text = f:read("*a")
    f:close()
    return text
end
local print = print -- the fake game's print (wowstub.lua) keeps the addon's chat messages instead

-- fps nil: the simulator's own 60 frames a second
local function Fight(others, seed, fps, details)
    ForeverFloatingTextDB, ForeverFloatingTextCharDB, ForeverFloatingTextLog = nil, nil, nil -- nothing carries over from the last fight
    for _, name in ipairs({"Core.lua", "Spells.lua", "Classes.lua", "Filter.lua", "GameSettings.lua", "Spots.lua", "Heals.lua", "Incoming.lua", "Alerts.lua", "Procs.lua"}) do
        _G["SRC_" .. name:gsub("%W", "_")] = READ(name)
    end
    SRC_wowstub_lua = READ("sim/wowstub.lua")
    SRC_scenario_lua = READ("sim/scenario.lua")
    SIM_CONFIG_SRC = ("return {others = %d, duration = 300, seed = %d, fps = %s, details = %s, swingDelay = {0.449, 0.468}, patches = {}}")
        :format(others, seed, fps and tostring(fps) or "nil", details and "true" or "false")
    assert(load(SRC_wowstub_lua, "@wowstub.lua"))()
    local ok, report = xpcall(assert(load(SRC_scenario_lua, "@scenario.lua")), debug.traceback)
    if not ok then return nil, "ERROR " .. tostring(report) end
    if #SIM.errors > 0 then return report, ("%d Lua errors in the fight, the first: %s"):format(#SIM.errors, SIM.errors[1]) end
    return report
end

-- the counts of a report: your hits, shown, missed, others' shown as yours
local function Counts(report)
    local yours, shown, missed, wrong = report:match("your hits (%d+), shown (%d+) %([%d.]+%%%), missed (%d+), others' shown as yours (%d+)")
    if not yours then return nil end
    return {yours = tonumber(yours), shown = tonumber(shown), missed = tonumber(missed), wrong = tonumber(wrong)}
end

-- the arguments: flags (--fps 30, --details) anywhere, the rest in order
local args, opts = {}, {}
do
    local given, i = arg or {}, 1
    while given[i] ~= nil do
        local a = given[i]
        if a == "--fps" or a == "--seeds" or a == "--others" then
            opts[a:sub(3)] = given[i + 1]
            i = i + 2
        else
            if a == "--details" then opts.details = true else args[#args + 1] = a end
            i = i + 1
        end
    end
end
local fps = tonumber(opts.fps)
local mode = args[1]
local status = 0

if mode == "--check" or mode == "--update" then
    local base = assert(load(READ("sim/baseline.lua"), "@baseline.lua"))()
    local lines = {}
    for _, run in ipairs(base.runs) do
        local report, err = Fight(run.others, run.seed, run.fps)
        local c = report and Counts(report)
        local summary = report and report:match("^[^\n]+") or "?"
        if err or not c then
            print("FAIL  " .. (err or ("couldn't read the report: " .. tostring(report))))
            status = 1
        elseif mode == "--update" then
            lines[#lines + 1] = ("    {others = %d, seed = %d,%s yours = %d, shown = %d, missed = %d, wrong = %d},")
                :format(run.others, run.seed, run.fps and (" fps = %d,"):format(run.fps) or "",
                    c.yours, c.shown, c.missed, c.wrong)
        else
            local same = c.yours == run.yours and c.shown == run.shown and c.missed == run.missed and c.wrong == run.wrong
            print((same and "ok    " or "FAIL  ") .. summary)
            if not same then
                print(("      the baseline says: your hits %d, shown %d, missed %d, others' shown as yours %d")
                    :format(run.yours, run.shown, run.missed, run.wrong))
                status = 1
            end
            if run.others == 0 and (c.shown < 0.98 * c.yours or c.wrong > 0) then
                print("FAIL  solo must show at least 98% of your hits and none of anyone else's")
                status = 1
            end
        end
    end
    if mode == "--update" then
        print("-- Exact simulator counts (sim/run.lua --check). Update with sim/run.lua --update only when")
        print("-- a change is meant to change them, and commit it with that change.")
        print("return {runs = {")
        for _, l in ipairs(lines) do print(l) end
        print("}}")
    elseif status == 0 then
        print("baseline: all counts the same")
    end
elseif mode == "--average" then
    -- summed, not the mean of each fight's share: a fight with more of your hits weighs more
    local seeds = tonumber(opts.seeds) or 10
    local list = {}
    for n in (opts.others or "0,5,10,39"):gmatch("%d+") do list[#list + 1] = tonumber(n) end
    for _, others in ipairs(list) do
        local sum = {yours = 0, shown = 0, wrong = 0}
        for seed = 1, seeds do
            local report, err = Fight(others, seed, fps)
            local c = report and Counts(report)
            if err or not c then
                print(("FAIL  %d others, seed %d: %s"):format(others, seed, err or "couldn't read the report"))
                status = 1
            else
                for k in pairs(sum) do sum[k] = sum[k] + c[k] end
            end
        end
        local shownAll = sum.shown + sum.wrong
        print(("%2d others, %d fps, seeds 1-%d: your hits %d, shown %d (%.1f%%), others' shown as yours %d (%.1f%% of what was shown)")
            :format(others, fps or 60, seeds, sum.yours, sum.shown, sum.yours > 0 and 100 * sum.shown / sum.yours or 100,
                sum.wrong, shownAll > 0 and 100 * sum.wrong / shownAll or 0))
    end
else
    local report, err = Fight(tonumber(args[1]) or 0, tonumber(args[2]) or 1, fps, opts.details)
    if report then print(report) end
    if err then print(err); status = 1 end
end
if status ~= 0 and os and os.exit then os.exit(status) end
return status
