#!/usr/bin/lua

local uci    = require("uci")
local ubus   = require("ubus")
local uloop  = require("uloop")
local socket = require("socket.unix")

local c = uci.cursor() 
local conn
local registered = {}

local function read_clients(name)
        local path = "/var/run/openvpn." .. name .. ".status"
        local clients = {}
        local section

        local f = io.open(path, "r")
        if not f then return nil, "status file not found" end
        for line in f:lines() do
            if line:match("^OpenVPN CLIENT LIST") then section = "clients"
            elseif line:match("^ROUTING TABLE") then section = "routes"
            elseif line:match("^GLOBAL STATS") then section = nil
            elseif section == "clients" then
                local cn, real, rx, tx, since = line:match("^([^,]+),([^,]+),(%d+),(%d+),(.+)$")
                if cn then clients[cn] = { name = cn, real_address = real, bytes_received = tonumber(rx), bytes_sent = tonumber(tx), connected_since = since} end
            elseif section == "routes" then
                local vaddr, cn, real, lastref = line:match("^([^,]+),([^,]+),([^,]+),(.+)$")
                if vaddr and vaddr ~= "Virtual Address" and clients[cn] then
                    clients[cn].virtual_address = vaddr
                end
            end
        end

        f:close()
        return clients
end

local function disconnect_client(name, cn)
    local path = "/var/run/openvpn." .. name .. ".sock"
    local s = socket(); s:settimeout(2);
    
    local ok, err = s:connect(path)
    if not ok then s:close(); return nil, err end

    s:send("kill " .. cn .. "\n")

    while true do
        local line = s:receive("*l")
        if not line then s:close(); return nil, "no response" end
        if line:match("^SUCCESS:") or line:match("^ERROR:") then
            s:close()
            return line
        end
    end
end

local function is_running(name)
    local res = conn:call("service", "list", { name = "openvpn" })
    local inst = res and res.openvpn and res.openvpn.instances and res.openvpn.instances[name]
    return inst and inst.running
end

local function list_clients(req, name)
    if not is_running(name) then
        conn:reply(req, { success = false, error = "server not running" })
        return
    end

    local clients, err = read_clients(name)
    if not clients then
    conn:reply(req, { success = false, error = err })
    else
    conn:reply(req, { success = true, clients = clients })
    end
end

local function disconnect_req(req, name, client)
    if not client or client == "" then
        conn:reply(req, { success = false, error = "client name is required" })
        return
    end

    local c = uci.cursor()
    local mgmt = c:get("openvpn", name, "management")
    if not mgmt then return nil, "management interface not enabled for " .. name end
    local path, kind = mgmt:match("^(%S+)%s+(%S+)$")
    if kind ~= "unix" then return nil, "only unix management socket is supported" end

    if not is_running(name) then
        conn:reply(req, { success = false, error = "server not running" })
        return
    end

    local res, err = disconnect_client(name, client)
    if not res or res:match("^ERROR:") then
        conn:reply(req, { success = false, error = err or res })
    else
        conn:reply(req, { success = true, message = res })
    end
end

uloop.init()
conn = ubus.connect()

local function rescan()
    local c = uci.cursor()

    c:foreach("openvpn", "openvpn", function(s)
        if s.type == "server" and s.enable == "1" then
            local name = s[".name"]

            if not registered[name] then
                conn:add({ ["openvpn." .. name] = {
                    clients    = { function(req, msg) list_clients(req, name) end, {} },
                    disconnect = { function(req, msg) disconnect_req(req, name, msg.client) end, { client = ubus.STRING } },
                } })
                registered[name] = true
            end
        end
    end)
end

local timer
timer = uloop.timer(function()
    rescan()
    timer:set(5000)
end)

rescan()
timer:set(5000)

uloop.run()