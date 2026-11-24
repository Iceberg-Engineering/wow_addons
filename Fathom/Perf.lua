-- Fathom core: /fathom perf, memory and CPU per loaded part of Fathom
-- (docs/fathom/DESIGN.md, "Performance budget"). Runs only when asked:
-- UpdateAddOnMemoryUsage walks every addon's memory and can hitch.

local _, ns = ...

local Perf = {}
ns.Perf = Perf

local function metric(addon, which)
    if not (C_AddOnProfiler and C_AddOnProfiler.IsEnabled and C_AddOnProfiler.IsEnabled()) then return nil end
    local id = Enum.AddOnProfilerMetric and Enum.AddOnProfilerMetric[which]
    if not id then return nil end
    local ok, v = pcall(C_AddOnProfiler.GetAddOnMetric, addon, id)
    if ok and type(v) == "number" then return v end
end

-- Rows for the core, every loaded module and Fathom_Options when loaded:
-- { name, addon, memoryKB, recentMs, averageMs }.
-- In combat memory is not refreshed (the walk would hitch mid-fight); the
-- numbers are then from the last refresh.
function Perf.Collect()
    local fresh = not InCombatLockdown()
    if fresh then UpdateAddOnMemoryUsage() end
    local rows = { fresh = fresh }
    local function add(name, addon, separate)
        rows[#rows + 1] = {
            name = name, addon = addon, separate = separate,
            memoryKB = GetAddOnMemoryUsage(addon) or 0,
            recentMs = metric(addon, "RecentAverageTime"),
            averageMs = metric(addon, "SessionAverageTime"),
        }
    end
    add("Core", ns.ADDON)
    for _, m in ipairs(ns.Modules.list) do
        if ns.Modules.IsLoaded(m.key) then add(m.title, m.addon) end
    end
    if C_AddOns.IsAddOnLoaded("Fathom_Options") then add("Settings window", "Fathom_Options", true) end
    return rows
end

local function profilerOn()
    return C_AddOnProfiler and C_AddOnProfiler.IsEnabled and C_AddOnProfiler.IsEnabled() or false
end

local function cpu(v, app)
    if not v then return "n/a" end
    if app and app > 0 then return ("%.3f ms (%.2f%%)"):format(v, v / app * 100) end
    return ("%.3f ms"):format(v)
end

-- Prints one line per row. The total leaves out the settings window, which
-- the performance budget counts on its own.
function Perf.Report()
    local rows = Perf.Collect()
    local app
    if profilerOn() and C_AddOnProfiler.GetApplicationMetric and Enum.AddOnProfilerMetric then
        local ok, v = pcall(C_AddOnProfiler.GetApplicationMetric, Enum.AddOnProfilerMetric.RecentAverageTime)
        if ok and type(v) == "number" then app = v end
    end
    local total = 0
    ns.Print("memory in KB; CPU in ms per frame, last 60 frames / since the game started (share of frame time):")
    for _, r in ipairs(rows) do
        if not r.separate then
            total = total + r.memoryKB
            print(("  %s: %.0f KB, %s / %s"):format(r.name, r.memoryKB, cpu(r.recentMs, app), cpu(r.averageMs)))
        end
    end
    print(("  Total: %.0f KB"):format(total))
    for _, r in ipairs(rows) do
        if r.separate then
            print(("  %s (not in the total): %.0f KB, %s"):format(r.name, r.memoryKB, cpu(r.recentMs, app)))
        end
    end
    if not profilerOn() then
        print("  CPU times need the game's addon profiler, which is off.")
    end
    if not rows.fresh then print("  Memory not refreshed in combat.") end
    return rows, total
end

ns.AddCommand("perf", "/fathom perf", "show how much memory and CPU each part uses", function() Perf.Report() end)
