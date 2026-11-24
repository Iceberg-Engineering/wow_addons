-- Tests for /fathom perf (roadmap 1.14).
local T = dofile("tests/lib/wow.lua")
local tmp = os.tmpname(); os.remove(tmp)
os.execute("mkdir -p '" .. tmp .. "/Fathom_Units'")
local h = io.open(tmp .. "/Fathom_Units/Fathom_Units.toc", "w"); h:write("## LoadOnDemand: 1\n## Dependencies: Fathom\n"); h:close()
T.addon("Fathom_Units", { folder = tmp .. "/Fathom_Units" })
T.world.memory = { Fathom = 120.4, Fathom_Units = 300 }
T.world.cpu = { Fathom = { [1] = 0.012, [0] = 0.02 }, Fathom_Units = 0.05, Fathom_Options = 0.001 }
T.world.appCpu = { [1] = 4 }
T.world.memory.Fathom_Options = 250
-- An installed module that is switched off is left out.
os.execute("mkdir -p '" .. tmp .. "/Fathom_Bags'")
h = io.open(tmp .. "/Fathom_Bags/Fathom_Bags.toc", "w"); h:write("## LoadOnDemand: 1\n## Dependencies: Fathom\n"); h:close()
T.addon("Fathom_Bags", { folder = tmp .. "/Fathom_Bags" })
T.world.sv = { FathomDB = { modules = { Bags = false } } }
local F = T.loadAddon("Fathom", { modulesOn = true })
T.login()
local before = T.world.memoryUpdates or 0
SlashCmdList.FATHOM("perf")
T.eq(T.world.memoryUpdates, before + 1, "memory updated only when asked")
local rows, total = F.Perf.Report()
T.eq(#rows, 2, "core and loaded modules only")
T.eq(rows[2].name, "Unit frames", "module by title")
T.eq(rows[2].memoryKB, 300, "module memory")
T.check(math.abs(total - 420.4) < 1e-6, "total memory")
T.eq(rows[1].recentMs, 0.012, "recent CPU from the profiler")
T.eq(rows[1].averageMs, 0.02, "session CPU from the profiler")
-- The settings window is listed but kept out of the total.
T.world.loaded.Fathom_Options = true
rows, total = F.Perf.Report()
T.eq(rows[3].name, "Settings window", "settings window listed when loaded")
T.check(math.abs(total - 420.4) < 1e-6, "settings window not in the total")
-- In combat memory is not refreshed.
before = T.world.memoryUpdates
T.enterCombat()
F.Perf.Report()
T.eq(T.world.memoryUpdates, before, "no memory walk in combat")
T.leaveCombat()
_G.C_AddOnProfiler.IsEnabled = function() return false end
rows = F.Perf.Collect()
T.eq(rows[1].recentMs, nil, "no CPU when the profiler is off")
F.Perf.Report()
local said = false
for _, line in ipairs(T.world.printed) do if tostring(line):find("profiler, which is off", 1, true) then said = true end end
T.check(said, "says the profiler is off")
os.execute("rm -rf '" .. tmp .. "'")
T.done("perf")
