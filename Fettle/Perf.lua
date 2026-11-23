-- Fettle core: /fettle perf, memory and CPU per loaded part of Fettle
-- (docs/fettle/DESIGN.md, "Performance budget"). Runs only when asked:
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

-- Rows for the core, every loaded module and Fettle_Options when loaded:
-- { name, addon, memoryKB, recentMs, averageMs }.
function Perf.Collect()
    UpdateAddOnMemoryUsage()
    local rows = {}
    local function add(name, addon)
        rows[#rows + 1] = {
            name = name, addon = addon,
            memoryKB = GetAddOnMemoryUsage(addon) or 0,
            recentMs = metric(addon, "RecentAverageTime"),
            averageMs = metric(addon, "SessionAverageTime"),
        }
    end
    add("Core", ns.ADDON)
    for _, m in ipairs(ns.Modules.list) do
        if ns.Modules.IsLoaded(m.key) then add(m.title, m.addon) end
    end
    if C_AddOns.IsAddOnLoaded("Fettle_Options") then add("Settings window", "Fettle_Options") end
    return rows
end

local function ms(v)
    return v and ("%.3f ms"):format(v) or "n/a"
end

function Perf.Report()
    local rows = Perf.Collect()
    local total = 0
    ns.Print("memory and CPU per frame (recent / session average):")
    for _, r in ipairs(rows) do
        total = total + r.memoryKB
        print(("  %s: %.0f KB, %s / %s"):format(r.name, r.memoryKB, ms(r.recentMs), ms(r.averageMs)))
    end
    print(("  Total: %.0f KB"):format(total))
    if not metric(ns.ADDON, "RecentAverageTime") then
        print("  CPU times need the game's addon profiler, which is off.")
    end
    return rows, total
end

ns.commands = ns.commands or {}
ns.commands.perf = function() Perf.Report() end
