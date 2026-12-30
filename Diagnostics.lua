-- On-demand measurements only. Never enables profiling or adds a timer.
local previousCPU,previousTime
local function read(fn,...)
    if type(fn)~="function" then return end
    local ok,value=pcall(fn,...)
    if ok and (not issecretvalue or not issecretvalue(value)) then return value end
end
local function say(s) DEFAULT_CHAT_FRAME:AddMessage("FQOL performance: "..s) end
function ForeverQOLPerformanceReport()
    local count=read(C_AddOns and C_AddOns.GetNumAddOns or GetNumAddOns)
    local index
    if type(count)=="number" then
        for i=1,count do
            if read(C_AddOns and C_AddOns.GetAddOnInfo or GetAddOnInfo,i)=="ForeverQOL" then index=i; break end
        end
    end
    if index then
        if UpdateAddOnMemoryUsage then pcall(UpdateAddOnMemoryUsage) end
        local memory=read(GetAddOnMemoryUsage,index)
        if type(memory)=="number" then say(string.format("memory %.2f MB (memory alone does not measure lag).",memory/1024)) end
        if read(GetCVar,"scriptProfile")=="1" then
            if UpdateAddOnCPUUsage then pcall(UpdateAddOnCPUUsage) end
            local cpu=read(GetAddOnCPUUsage,index)
            local now=GetTime()
            if type(cpu)=="number" then
                if previousCPU and cpu>=previousCPU and now>previousTime then
                    say(string.format("%.1f ms CPU over %.1f seconds since your last check.",cpu-previousCPU,now-previousTime))
                else say(string.format("%.1f ms CPU accumulated this session; run again after using the window to compare.",cpu)) end
                previousCPU,previousTime=cpu,now
            else say("CPU measurements unavailable on this client.") end
        else
            previousCPU,previousTime=nil,nil
            say("CPU profiling is off; no live CPU conclusion is available. Your profiling setting was left unchanged.")
        end
    else say("Addon usage measurements unavailable on this client.") end
    if ForeverQOLLFGPerformance then ForeverQOLLFGPerformance() end
end
