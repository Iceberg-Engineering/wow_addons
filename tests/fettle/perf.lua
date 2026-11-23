-- Tests for /fettle perf (roadmap 1.14).
local T = dofile("tests/lib/wow.lua")
local tmp = os.tmpname(); os.remove(tmp)
os.execute("mkdir -p '" .. tmp .. "/Fettle_Units'")
local h = io.open(tmp .. "/Fettle_Units/Fettle_Units.toc", "w"); h:write("## LoadOnDemand: 1\n## Dependencies: Fettle\n"); h:close()
T.addon("Fettle_Units", { folder = tmp .. "/Fettle_Units" })
T.world.memory = { Fettle = 120.4, Fettle_Units = 300 }
T.world.cpu = { Fettle = 0.012, Fettle_Units = 0.05 }
local F = T.loadAddon("Fettle")
T.login()
local before = T.world.memoryUpdates or 0
SlashCmdList.FETTLE("perf")
T.eq(T.world.memoryUpdates, before + 1, "memory updated only when asked")
local rows, total = F.Perf.Report()
T.eq(#rows, 2, "core and loaded modules only")
T.eq(rows[2].name, "Unit frames", "module by title")
T.eq(rows[2].memoryKB, 300, "module memory")
T.check(math.abs(total - 420.4) < 1e-6, "total memory")
T.eq(rows[1].recentMs, 0.012, "CPU from the profiler")
_G.C_AddOnProfiler.IsEnabled = function() return false end
rows = F.Perf.Collect()
T.eq(rows[1].recentMs, nil, "no CPU when the profiler is off")
os.execute("rm -rf '" .. tmp .. "'")
T.done("perf")
